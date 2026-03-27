# claude-upgrade — Design Spec
Date: 2026-03-27

## Problem

Claude Code has a set of well-documented, high-frequency breakpoints that can be fixed or
significantly mitigated through community tooling — without requiring Anthropic to change the
model or core product. No single repo packages these fixes together into a one-command install.

### Top issues this repo fixes

| # | Issue | What breaks |
|---|-------|-------------|
| 1 | CLAUDE.md instructions ignored at scale | Adherence degrades as instruction count grows |
| 2 | Auto-compact destroys session context | Compaction discards in-progress state without saving it |
| 3 | Full file rewrites instead of surgical edits | `Write` overwrites entire files; silently deletes code |
| 4 | Zero cross-session memory | Every session starts blank; CLAUDE.md goes stale |
| 5 | Scope creep / over-engineering | Claude touches out-of-scope files autonomously |
| 6 | Agentic loops abandon plans mid-task | Creates a plan, executes 3 steps, stops |
| 7 | False completion / ghost file hallucinations | Claims task done when it isn't; files not written |
| 8 | Poor discoverability / steep learning curve | <20% of capability used by most developers |
| 9 | Excessive token consumption | Verbose narration, full-file reads, trailing summaries |
| 10 | /tmp/ memory leak | `claude-*-cwd` temp files accumulate across sessions |

---

## Solution

**claude-upgrade** is an all-in-one install script that applies a layered config system:
- **Global layer** (`~/.claude/`) — applies to every project immediately after install
- **Per-project layer** (`.claude/` + `CLAUDE.md`) — inherits global, can override per-repo

---

## Repo Structure

```
claude-upgrade/
├── install.sh                  # Global installer → writes to ~/.claude/
├── project-init.sh             # Per-project initializer → writes .claude/ + CLAUDE.md
├── uninstall.sh                # Clean removal
│
├── global/
│   ├── settings.json           # Base settings: hooks registered, permissions, MCP
│   ├── CLAUDE.md               # Global instruction baseline
│   └── hooks/
│       ├── pre-tool-use/
│       │   └── scope-guard.sh          # Blocks writes to out-of-scope files
│       ├── post-tool-use/
│       │   ├── verify-edits.sh         # Detects destructive full-file rewrites
│       │   └── cleanup-tmp.sh          # Removes /tmp/claude-*-cwd leaks
│       └── stop/
│           └── session-snapshot.sh     # Saves session state when session ends (Stop hook)
│
├── project-template/
│   ├── CLAUDE.md               # Per-project template (inherits + can override global)
│   └── .claude/
│       └── settings.json       # Per-project overrides
│
└── docs/
    ├── what-this-fixes.md      # Maps each file to the issue it solves
    └── contributing.md
```

---

## Component Details

### Global `CLAUDE.md`

Addresses: instruction adherence, token efficiency, scope creep, false completions.

Content principles:
- Instructions use XML tags and priority markers to maximize adherence at scale
- Explicit: always use `Edit` over `Write`, never touch files outside task scope
- Explicit: verify task completion before claiming done
- Explicit: ask before refactoring unrelated code
- Token rules: no trailing summaries, no pre-action narration, no unsolicited explanations
- Read only files needed — no speculative full-directory reads

### `scope-guard.sh` (pre-tool-use)

Addresses: scope creep (#5).

- Intercepts every file write/edit tool call
- Checks target file against task scope (set at session start via `TASK_SCOPE` env var or `.claude/scope.txt`)
- Blocks and emits a one-line warning if out-of-scope
- Output kept to one line to avoid injecting tokens back into context

### `verify-edits.sh` (post-tool-use)

Addresses: destructive full-file rewrites (#3).

- After every `Write` tool call, diffs result against original
- If change is >80% of file size, flags as destructive rewrite and pauses for confirmation
- Logs all writes to `.claude/edit-log.txt` (gitignored)
- Warning output: one line only

### `session-snapshot.sh` (Stop hook)

Addresses: auto-compact destroying session context (#2).

- Fires on the `Stop` hook event when the session ends
- Prompts Claude to write current task state, open decisions, and in-progress notes to `.claude/session-snapshot.md`
- Output format: minimal bullet points, not prose (saves tokens on re-read)
- Global `CLAUDE.md` instructs Claude to re-read this file at the start of every new session
- Note: Claude Code does not expose a pre-compact hook — this is the closest available mechanism

### `cleanup-tmp.sh` (post-tool-use)

Addresses: /tmp/ memory leak.

- Runs after session ends
- Removes stale `claude-*-cwd` temp files from `/tmp/`

### Per-project `CLAUDE.md` template

Addresses: cross-session memory (#4), discoverability (#8).

Scaffolded sections:
- Project overview (one paragraph)
- Tech stack and conventions
- Active tasks / in-progress work
- Off-limits files (never read these)
- Decision log (architectural choices and why)
- Session snapshot pointer (re-read `.claude/session-snapshot.md` on start)

---

## Token Efficiency Design

Every component is designed to minimize token consumption:

**`CLAUDE.md` instruction style:**
- No trailing summaries after responses
- No pre-action narration ("I'm going to...") — just act
- No unsolicited explanations — explain only when asked
- Concise tool calls — read only files needed
- No re-reading already-read files in same session

**`settings.json`:**
- `autoCompact` threshold set to 70% (not 95%) — compacts while context is still healthy
- Verbose mode off by default
- MCP server auto-injection disabled — only explicitly listed servers load

**Hook output discipline:**
- All hook warning/error output is one line maximum
- Hooks that produce long output inject those tokens back into context — this repo avoids that

**Per-project `CLAUDE.md` template:**
- Tight headings + bullet points, no prose paragraphs
- `## Off-limits` section lists files Claude must never read speculatively

---

## Install Flow

### Global install (`./install.sh`)
1. Back up existing `~/.claude/settings.json` if present
2. Merge new settings non-destructively (register hooks, set permissions)
3. Copy hooks into `~/.claude/hooks/`
4. Append global `CLAUDE.md` content to `~/.claude/CLAUDE.md` (does not overwrite)
5. Print one-line summary of changes made

### Per-project init (`./project-init.sh`)
1. Create `.claude/settings.json` with per-project overrides
2. Create `CLAUDE.md` from template if none exists; append `## claude-upgrade` section if one exists
3. Create `.claude/session-snapshot.md` as empty placeholder
4. Add `.claude/edit-log.txt` to `.gitignore`

### Update (`./install.sh --update`)
- `git pull` + re-runs install, preserving user customizations via backup/merge

### Uninstall (`./uninstall.sh`)
- Removes hooks from `~/.claude/hooks/`
- Reverts `settings.json` to pre-install backup
- Removes injected sections from `~/.claude/CLAUDE.md`

---

## Out of Scope

Issues that require Anthropic to fix — this repo does NOT attempt to fix:
- Usage limit throttling / rate limits
- `.claudeignore` security bypass
- 1M context window hard-cap at 200K
- CVE-level RCE vulnerabilities
- Terminal rendering / IME lag
- VS Code extension concurrency errors

---

## Success Criteria

- One-command install: `git clone ... && ./install.sh`
- Zero destructive changes to existing user config (always backs up first)
- Each fix is a single auditable file — easy to disable or contribute to
- Measurable reduction in: full-file rewrites, out-of-scope edits, post-compact confusion
- Per-project init works on any existing repo without breaking existing CLAUDE.md
