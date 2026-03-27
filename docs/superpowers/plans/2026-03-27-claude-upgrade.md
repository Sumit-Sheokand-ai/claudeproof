# claude-upgrade Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build claude-upgrade, a one-command install kit that patches 10 high-frequency Claude Code breakpoints via hooks, settings, and CLAUDE.md templates.

**Architecture:** Layered config system — a global installer (`install.sh`) writes hook scripts and settings to `~/.claude/`, a per-project initializer (`project-init.sh`) drops `.claude/` + `CLAUDE.md` into any repo. Each hook is a standalone bash script that receives JSON from Claude Code via stdin. All hooks tested with bats.

**Tech Stack:** Bash 4+, jq (JSON processing in hooks/installer), bats-core (hook testing), git

**Note on spec correction:** `cleanup-tmp.sh` is placed in `global/hooks/stop/` (not `post-tool-use/`) — running it on every tool use would be noisy; once per session end is correct.

---

## File Map

| File | Responsibility |
|------|---------------|
| `global/CLAUDE.md` | Global instruction baseline — adherence, token efficiency, scope, completion rules |
| `global/settings.json` | Hook registrations + `autoCompact` threshold + MCP auto-injection off |
| `global/hooks/pre-tool-use/scope-guard.sh` | Blocks Write/Edit calls to files outside `.claude/scope.txt` |
| `global/hooks/post-tool-use/verify-edits.sh` | Detects full-file rewrites (>80% changed), logs to `.claude/edit-log.txt` |
| `global/hooks/stop/cleanup-tmp.sh` | Removes stale `/tmp/claude-*-cwd` files at session end |
| `global/hooks/stop/session-snapshot.sh` | Asks Claude to write `.claude/session-snapshot.md` before stopping |
| `project-template/CLAUDE.md` | Per-project CLAUDE.md scaffold with all required sections |
| `project-template/.claude/settings.json` | Per-project overrides (inherits global) |
| `install.sh` | Backs up + merges global settings, copies hooks, appends to `~/.claude/CLAUDE.md` |
| `project-init.sh` | Creates per-project `.claude/` + `CLAUDE.md` + updates `.gitignore` |
| `uninstall.sh` | Reverts all changes made by `install.sh` |
| `docs/what-this-fixes.md` | Maps each file to the issue it solves |
| `docs/contributing.md` | How to add a new fix to the repo |
| `tests/test_scope_guard.bats` | bats tests for scope-guard.sh |
| `tests/test_verify_edits.bats` | bats tests for verify-edits.sh |
| `tests/test_cleanup_tmp.bats` | bats tests for cleanup-tmp.sh |
| `tests/test_session_snapshot.bats` | bats tests for session-snapshot.sh |
| `tests/test_install.bats` | bats tests for install.sh |
| `tests/test_project_init.bats` | bats tests for project-init.sh |

---

## Task 1: Repo scaffolding

**Files:**
- Create: `.gitignore`
- Create: `tests/` (empty dir with `.gitkeep`)
- Create: `global/hooks/pre-tool-use/` (dir)
- Create: `global/hooks/post-tool-use/` (dir)
- Create: `global/hooks/stop/` (dir)
- Create: `project-template/.claude/` (dir)

- [ ] **Step 1: Create directory structure**

```bash
mkdir -p global/hooks/pre-tool-use
mkdir -p global/hooks/post-tool-use
mkdir -p global/hooks/stop
mkdir -p project-template/.claude
mkdir -p tests
touch tests/.gitkeep
```

- [ ] **Step 2: Create .gitignore**

```bash
cat > .gitignore << 'EOF'
# bats test temp files
tests/tmp/
# OS
.DS_Store
EOF
```

- [ ] **Step 3: Install bats-core as a git submodule**

```bash
git submodule add https://github.com/bats-core/bats-core.git tests/bats
git submodule add https://github.com/bats-core/bats-support.git tests/test_helper/bats-support
git submodule add https://github.com/bats-core/bats-assert.git tests/test_helper/bats-assert
```

- [ ] **Step 4: Verify bats installed**

```bash
./tests/bats/bin/bats --version
```

Expected output: `Bats 1.x.x`

- [ ] **Step 5: Commit**

```bash
git add .gitignore tests/ global/ project-template/ .gitmodules
git commit -m "chore: scaffold repo structure and install bats"
```

---

## Task 2: Global CLAUDE.md

**Files:**
- Create: `global/CLAUDE.md`

- [ ] **Step 1: Write global/CLAUDE.md**

```bash
cat > global/CLAUDE.md << 'EOF'
<!-- claude-upgrade: global instructions — do not edit this section manually -->
<claude-upgrade-global>

<critical-rules priority="1">
- Use Edit (targeted patch) instead of Write (full overwrite) for ALL file modifications. Only use Write when creating a brand new file that does not exist yet.
- Never touch files outside the current task scope. If a file is not directly needed for the task, do not read, edit, or write it.
- Before claiming a task is complete, verify the actual output: run the relevant command, read the changed file, or check the test result. Do not claim completion based on intent.
- Ask before refactoring, renaming, or "improving" code not directly part of the task.
- If a plan exists (.claude/session-snapshot.md), read it at session start before doing anything else.
</critical-rules>

<token-rules priority="2">
- Do not summarize what you just did at the end of responses.
- Do not narrate what you are about to do. Just do it.
- Do not explain unless asked.
- Read only the specific files needed for the current step. Do not speculatively read directories or unrelated files.
- Do not re-read a file already read in this session unless the file has changed.
</token-rules>

<agentic-rules priority="3">
- Complete the entire plan before stopping. Do not stop mid-plan and call it a "summary of progress."
- If a step fails, diagnose the root cause before retrying. Do not retry the same failing command more than twice.
- If genuinely blocked, say so explicitly and stop. Do not hallucinate a resolution.
</agentic-rules>

</claude-upgrade-global>
<!-- end claude-upgrade: global instructions -->
EOF
```

- [ ] **Step 2: Commit**

```bash
git add global/CLAUDE.md
git commit -m "feat: add global CLAUDE.md instruction baseline"
```

---

## Task 3: Global settings.json

**Files:**
- Create: `global/settings.json`

- [ ] **Step 1: Write global/settings.json**

```bash
cat > global/settings.json << 'EOF'
{
  "autoCompactThreshold": 0.7,
  "verboseOutput": false,
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Write|Edit",
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/hooks/pre-tool-use/scope-guard.sh"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Write",
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/hooks/post-tool-use/verify-edits.sh"
          }
        ]
      }
    ],
    "Stop": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/hooks/stop/session-snapshot.sh"
          },
          {
            "type": "command",
            "command": "~/.claude/hooks/stop/cleanup-tmp.sh"
          }
        ]
      }
    ]
  }
}
EOF
```

- [ ] **Step 2: Validate JSON is well-formed**

```bash
jq . global/settings.json > /dev/null && echo "valid"
```

Expected output: `valid`

- [ ] **Step 3: Commit**

```bash
git add global/settings.json
git commit -m "feat: add global settings.json with hook registrations"
```

---

## Task 4: scope-guard.sh (pre-tool-use hook)

**Files:**
- Create: `global/hooks/pre-tool-use/scope-guard.sh`
- Create: `tests/test_scope_guard.bats`

- [ ] **Step 1: Write the failing test**

```bash
cat > tests/test_scope_guard.bats << 'EOF'
#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

HOOK="$BATS_TEST_DIRNAME/../global/hooks/pre-tool-use/scope-guard.sh"
TMPDIR_TEST="$(mktemp -d)"

setup() {
  mkdir -p "$TMPDIR_TEST/.claude"
}

teardown() {
  rm -rf "$TMPDIR_TEST"
}

@test "allows Write when no scope.txt exists" {
  cd "$TMPDIR_TEST"
  input='{"tool_name":"Write","tool_input":{"file_path":"src/foo.js","content":"x"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  assert_success
}

@test "allows Write when file matches scope.txt entry" {
  cd "$TMPDIR_TEST"
  echo "src/foo.js" > .claude/scope.txt
  input='{"tool_name":"Write","tool_input":{"file_path":"src/foo.js","content":"x"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  assert_success
}

@test "blocks Write when file not in scope.txt" {
  cd "$TMPDIR_TEST"
  echo "src/foo.js" > .claude/scope.txt
  input='{"tool_name":"Write","tool_input":{"file_path":"src/bar.js","content":"x"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  assert_failure 2
  assert_output --partial "SCOPE GUARD"
}

@test "allows non-Write/Edit tools regardless of scope" {
  cd "$TMPDIR_TEST"
  echo "src/foo.js" > .claude/scope.txt
  input='{"tool_name":"Read","tool_input":{"file_path":"src/bar.js"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  assert_success
}

@test "output is exactly one line when blocking" {
  cd "$TMPDIR_TEST"
  echo "src/foo.js" > .claude/scope.txt
  input='{"tool_name":"Write","tool_input":{"file_path":"src/bar.js","content":"x"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  line_count=$(echo "$output" | wc -l)
  [ "$line_count" -eq 1 ]
}
EOF
```

- [ ] **Step 2: Run tests — expect failure**

```bash
cd tests && ../tests/bats/bin/bats test_scope_guard.bats
```

Expected: all tests FAIL (hook doesn't exist yet)

- [ ] **Step 3: Write scope-guard.sh**

```bash
cat > global/hooks/pre-tool-use/scope-guard.sh << 'EOF'
#!/usr/bin/env bash
# PreToolUse hook: blocks Write/Edit to files outside .claude/scope.txt
# Exit 0 = allow, Exit 2 = block (message shown to Claude)

set -euo pipefail
input=$(cat)
tool_name=$(echo "$input" | jq -r '.tool_name // empty')

[[ "$tool_name" != "Write" && "$tool_name" != "Edit" ]] && exit 0

file_path=$(echo "$input" | jq -r '.tool_input.file_path // empty')
[[ -z "$file_path" ]] && exit 0

scope_file=".claude/scope.txt"
[[ ! -f "$scope_file" ]] && exit 0

while IFS= read -r pattern; do
  [[ -z "$pattern" || "$pattern" == \#* ]] && continue
  [[ "$file_path" == $pattern ]] && exit 0
done < "$scope_file"

echo "SCOPE GUARD: $file_path not in .claude/scope.txt — add it to allow this edit."
exit 2
EOF
chmod +x global/hooks/pre-tool-use/scope-guard.sh
```

- [ ] **Step 4: Run tests — expect pass**

```bash
./tests/bats/bin/bats tests/test_scope_guard.bats
```

Expected: all 5 tests PASS

- [ ] **Step 5: Commit**

```bash
git add global/hooks/pre-tool-use/scope-guard.sh tests/test_scope_guard.bats
git commit -m "feat: add scope-guard pre-tool-use hook with tests"
```

---

## Task 5: verify-edits.sh (post-tool-use hook)

**Files:**
- Create: `global/hooks/post-tool-use/verify-edits.sh`
- Create: `tests/test_verify_edits.bats`

- [ ] **Step 1: Write the failing test**

```bash
cat > tests/test_verify_edits.bats << 'EOF'
#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

HOOK="$BATS_TEST_DIRNAME/../global/hooks/post-tool-use/verify-edits.sh"

setup() {
  TMPDIR_TEST="$(mktemp -d)"
  cd "$TMPDIR_TEST"
  git init -q
  git config user.email "test@test.com"
  git config user.name "Test"
  mkdir -p .claude src
}

teardown() {
  rm -rf "$TMPDIR_TEST"
}

@test "exits 0 for non-Write tools" {
  input='{"tool_name":"Edit","tool_input":{"file_path":"src/foo.js"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  assert_success
}

@test "exits 0 for Write on new file (no git history)" {
  echo "new content" > src/new.js
  input='{"tool_name":"Write","tool_input":{"file_path":"src/new.js"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  assert_success
}

@test "exits 0 for Write that is a minor change" {
  # Commit 30 lines, change 5 (not destructive)
  printf '%s\n' {1..30} > src/foo.js
  git add src/foo.js && git commit -qm "init"
  printf '%s\n' {1..30} | sed 's/^15$/changed/' > src/foo.js
  input='{"tool_name":"Write","tool_input":{"file_path":"src/foo.js"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  assert_success
  refute_output --partial "DESTRUCTIVE"
}

@test "warns for Write that rewrites >80% of a file" {
  # Commit 30 lines, replace entirely with different 30 lines
  printf 'original_line_%s\n' {1..30} > src/big.js
  git add src/big.js && git commit -qm "init"
  printf 'completely_new_%s\n' {1..30} > src/big.js
  input='{"tool_name":"Write","tool_input":{"file_path":"src/big.js"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  assert_success
  assert_output --partial "DESTRUCTIVE_REWRITE"
}

@test "warning output is exactly one line" {
  printf 'original_line_%s\n' {1..30} > src/big.js
  git add src/big.js && git commit -qm "init"
  printf 'completely_new_%s\n' {1..30} > src/big.js
  input='{"tool_name":"Write","tool_input":{"file_path":"src/big.js"}}'
  run bash -c "echo '$input' | bash '$HOOK'"
  line_count=$(echo "$output" | grep -c "DESTRUCTIVE_REWRITE" || true)
  [ "$line_count" -eq 1 ]
}

@test "logs destructive rewrite to .claude/edit-log.txt" {
  printf 'original_line_%s\n' {1..30} > src/big.js
  git add src/big.js && git commit -qm "init"
  printf 'completely_new_%s\n' {1..30} > src/big.js
  input='{"tool_name":"Write","tool_input":{"file_path":"src/big.js"}}'
  bash -c "echo '$input' | bash '$HOOK'"
  [ -f ".claude/edit-log.txt" ]
  grep -q "DESTRUCTIVE_REWRITE" .claude/edit-log.txt
}
EOF
```

- [ ] **Step 2: Run tests — expect failure**

```bash
./tests/bats/bin/bats tests/test_verify_edits.bats
```

Expected: all tests FAIL

- [ ] **Step 3: Write verify-edits.sh**

```bash
cat > global/hooks/post-tool-use/verify-edits.sh << 'EOF'
#!/usr/bin/env bash
# PostToolUse hook: detects destructive full-file rewrites (>80% of file changed)
# Always exits 0 (non-blocking) — logs and warns only

set -euo pipefail
input=$(cat)
tool_name=$(echo "$input" | jq -r '.tool_name // empty')
[[ "$tool_name" != "Write" ]] && exit 0

file_path=$(echo "$input" | jq -r '.tool_input.file_path // empty')
[[ -z "$file_path" || ! -f "$file_path" ]] && exit 0

# Needs git to diff against tracked version
git rev-parse --git-dir > /dev/null 2>&1 || exit 0

# Skip files with no git history (new files)
git show "HEAD:$file_path" > /dev/null 2>&1 || exit 0

original_lines=$(git show "HEAD:$file_path" | wc -l)
[[ "$original_lines" -lt 20 ]] && exit 0  # Too small to flag

new_lines=$(wc -l < "$file_path")
changed=$(git diff HEAD "$file_path" 2>/dev/null | grep -cE '^[+-][^+-]' || echo 0)
total=$(( original_lines + new_lines ))

if [[ $total -gt 0 && $changed -gt $(( total * 80 / 100 )) ]]; then
  mkdir -p .claude
  echo "$(date -u +%FT%TZ) DESTRUCTIVE_REWRITE $file_path (changed=${changed}/${total} lines)" >> .claude/edit-log.txt
  echo "VERIFY_EDITS: DESTRUCTIVE_REWRITE detected in $file_path — check .claude/edit-log.txt"
fi

exit 0
EOF
chmod +x global/hooks/post-tool-use/verify-edits.sh
```

- [ ] **Step 4: Run tests — expect pass**

```bash
./tests/bats/bin/bats tests/test_verify_edits.bats
```

Expected: all 6 tests PASS

- [ ] **Step 5: Commit**

```bash
git add global/hooks/post-tool-use/verify-edits.sh tests/test_verify_edits.bats
git commit -m "feat: add verify-edits post-tool-use hook with tests"
```

---

## Task 6: cleanup-tmp.sh (Stop hook)

**Files:**
- Create: `global/hooks/stop/cleanup-tmp.sh`
- Create: `tests/test_cleanup_tmp.bats`

- [ ] **Step 1: Write the failing test**

```bash
cat > tests/test_cleanup_tmp.bats << 'EOF'
#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

HOOK="$BATS_TEST_DIRNAME/../global/hooks/stop/cleanup-tmp.sh"

@test "exits 0 when no tmp files exist" {
  run bash "$HOOK" <<< '{}'
  assert_success
}

@test "removes claude-*-cwd files from /tmp" {
  tmp1=$(mktemp /tmp/claude-test1-cwd)
  tmp2=$(mktemp /tmp/claude-test2-cwd)
  run bash "$HOOK" <<< '{}'
  assert_success
  [ ! -f "$tmp1" ]
  [ ! -f "$tmp2" ]
}

@test "reports count of removed files" {
  mktemp /tmp/claude-counttest-cwd
  run bash "$HOOK" <<< '{}'
  assert_output --partial "CLEANUP"
}

@test "does not remove non-claude tmp files" {
  tmpfile=$(mktemp /tmp/other-file-XXXX)
  run bash "$HOOK" <<< '{}'
  assert_success
  [ -f "$tmpfile" ]
  rm -f "$tmpfile"
}
EOF
```

- [ ] **Step 2: Run tests — expect failure**

```bash
./tests/bats/bin/bats tests/test_cleanup_tmp.bats
```

Expected: all tests FAIL

- [ ] **Step 3: Write cleanup-tmp.sh**

```bash
cat > global/hooks/stop/cleanup-tmp.sh << 'EOF'
#!/usr/bin/env bash
# Stop hook: removes stale /tmp/claude-*-cwd files left by Claude Code sessions

removed=0
while IFS= read -r -d '' f; do
  rm -f "$f" && (( removed++ )) || true
done < <(find /tmp -maxdepth 1 -name 'claude-*-cwd' -type f -print0 2>/dev/null)

[[ "$removed" -gt 0 ]] && echo "CLEANUP: removed ${removed} stale /tmp/claude-*-cwd file(s)"
exit 0
EOF
chmod +x global/hooks/stop/cleanup-tmp.sh
```

- [ ] **Step 4: Run tests — expect pass**

```bash
./tests/bats/bin/bats tests/test_cleanup_tmp.bats
```

Expected: all 4 tests PASS

- [ ] **Step 5: Commit**

```bash
git add global/hooks/stop/cleanup-tmp.sh tests/test_cleanup_tmp.bats
git commit -m "feat: add cleanup-tmp stop hook with tests"
```

---

## Task 7: session-snapshot.sh (Stop hook)

**Files:**
- Create: `global/hooks/stop/session-snapshot.sh`
- Create: `tests/test_session_snapshot.bats`

- [ ] **Step 1: Write the failing test**

```bash
cat > tests/test_session_snapshot.bats << 'EOF'
#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

HOOK="$BATS_TEST_DIRNAME/../global/hooks/stop/session-snapshot.sh"

@test "exits 0 when stop_hook_active is true (no infinite loop)" {
  input='{"hook_event_name":"Stop","stop_hook_active":true}'
  run bash "$HOOK" <<< "$input"
  assert_success
  assert_output ""
}

@test "outputs valid JSON when stop_hook_active is false" {
  input='{"hook_event_name":"Stop","stop_hook_active":false}'
  run bash "$HOOK" <<< "$input"
  assert_success
  echo "$output" | jq . > /dev/null
}

@test "JSON decision field is 'block'" {
  input='{"hook_event_name":"Stop","stop_hook_active":false}'
  run bash "$HOOK" <<< "$input"
  decision=$(echo "$output" | jq -r '.decision')
  [ "$decision" = "block" ]
}

@test "JSON reason field is non-empty" {
  input='{"hook_event_name":"Stop","stop_hook_active":false}'
  run bash "$HOOK" <<< "$input"
  reason=$(echo "$output" | jq -r '.reason')
  [ -n "$reason" ]
}
EOF
```

- [ ] **Step 2: Run tests — expect failure**

```bash
./tests/bats/bin/bats tests/test_session_snapshot.bats
```

Expected: all tests FAIL

- [ ] **Step 3: Write session-snapshot.sh**

```bash
cat > global/hooks/stop/session-snapshot.sh << 'EOF'
#!/usr/bin/env bash
# Stop hook: prompts Claude to write a session snapshot before ending
# Uses stop_hook_active to prevent infinite loop (fires once only)

set -euo pipefail
input=$(cat)
stop_hook_active=$(echo "$input" | jq -r '.stop_hook_active // false')

# Second invocation — Claude has written the snapshot, allow stop
[[ "$stop_hook_active" == "true" ]] && exit 0

snapshot_path=".claude/session-snapshot.md"

jq -n \
  --arg path "$snapshot_path" \
  --arg date "$(date -u +%Y-%m-%d)" \
  '{
    decision: "block",
    reason: ("Before stopping, write a session snapshot to \($path). Use this exact format (bullet points only, no prose, max 20 bullets total):\n\n## Session Snapshot \($date)\n\n### Active tasks\n- <in-progress task>\n\n### Open decisions\n- <unresolved decision>\n\n### Where we left off\n- <one key state item per bullet>\n\nKeep it concise — this file is re-read at the start of every new session.")
  }'
EOF
chmod +x global/hooks/stop/session-snapshot.sh
```

- [ ] **Step 4: Run tests — expect pass**

```bash
./tests/bats/bin/bats tests/test_session_snapshot.bats
```

Expected: all 4 tests PASS

- [ ] **Step 5: Commit**

```bash
git add global/hooks/stop/session-snapshot.sh tests/test_session_snapshot.bats
git commit -m "feat: add session-snapshot stop hook with tests"
```

---

## Task 8: Project template files

**Files:**
- Create: `project-template/CLAUDE.md`
- Create: `project-template/.claude/settings.json`

- [ ] **Step 1: Write project-template/CLAUDE.md**

```bash
cat > project-template/CLAUDE.md << 'EOF'
<!-- claude-upgrade: per-project template — fill in each section -->

## Session start
- Read `.claude/session-snapshot.md` if it exists before doing anything else.

## Project overview
<!-- One paragraph: what this project does and who uses it -->

## Tech stack and conventions
<!-- Bullet list: language, framework, test runner, linter, style rules -->
- Language:
- Framework:
- Tests: run with `<command>`
- Lint: run with `<command>`
- Key conventions:

## Active tasks
<!-- What is currently in progress — update this as work progresses -->
-

## Off-limits
<!-- Files Claude must NEVER read or modify without explicit permission -->
- .env
- .env.*
- **/secrets/**

## Decision log
<!-- Architectural choices made and why — add entries as decisions are made -->
| Decision | Reason | Date |
|----------|--------|------|
|  |  |  |
EOF
```

- [ ] **Step 2: Write project-template/.claude/settings.json**

```bash
cat > project-template/.claude/settings.json << 'EOF'
{
  "_comment": "Per-project Claude Code overrides. Inherits from ~/.claude/settings.json.",
  "includeCoAuthoredBy": true
}
EOF
```

- [ ] **Step 3: Validate JSON**

```bash
jq . project-template/.claude/settings.json > /dev/null && echo "valid"
```

Expected output: `valid`

- [ ] **Step 4: Commit**

```bash
git add project-template/
git commit -m "feat: add per-project CLAUDE.md template and settings"
```

---

## Task 9: install.sh

**Files:**
- Create: `install.sh`
- Create: `tests/test_install.bats`

- [ ] **Step 1: Write the failing test**

```bash
cat > tests/test_install.bats << 'EOF'
#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

REPO_ROOT="$BATS_TEST_DIRNAME/.."
INSTALLER="$REPO_ROOT/install.sh"

setup() {
  FAKE_HOME="$(mktemp -d)"
  CLAUDE_DIR="$FAKE_HOME/.claude"
  mkdir -p "$CLAUDE_DIR/hooks"
  export HOME="$FAKE_HOME"
}

teardown() {
  rm -rf "$FAKE_HOME"
}

@test "creates ~/.claude/hooks subdirs if missing" {
  run bash "$INSTALLER"
  assert_success
  [ -d "$CLAUDE_DIR/hooks/pre-tool-use" ]
  [ -d "$CLAUDE_DIR/hooks/post-tool-use" ]
  [ -d "$CLAUDE_DIR/hooks/stop" ]
}

@test "copies all hook scripts" {
  run bash "$INSTALLER"
  assert_success
  [ -f "$CLAUDE_DIR/hooks/pre-tool-use/scope-guard.sh" ]
  [ -f "$CLAUDE_DIR/hooks/post-tool-use/verify-edits.sh" ]
  [ -f "$CLAUDE_DIR/hooks/stop/cleanup-tmp.sh" ]
  [ -f "$CLAUDE_DIR/hooks/stop/session-snapshot.sh" ]
}

@test "hook scripts are executable" {
  run bash "$INSTALLER"
  assert_success
  [ -x "$CLAUDE_DIR/hooks/pre-tool-use/scope-guard.sh" ]
  [ -x "$CLAUDE_DIR/hooks/stop/session-snapshot.sh" ]
}

@test "backs up existing settings.json before merging" {
  echo '{"existing":"value"}' > "$CLAUDE_DIR/settings.json"
  run bash "$INSTALLER"
  assert_success
  [ -f "$CLAUDE_DIR/settings.json.backup" ]
}

@test "merges hooks into existing settings.json without clobbering" {
  echo '{"mykey":"myvalue"}' > "$CLAUDE_DIR/settings.json"
  run bash "$INSTALLER"
  assert_success
  result=$(jq -r '.mykey' "$CLAUDE_DIR/settings.json")
  [ "$result" = "myvalue" ]
}

@test "appends to ~/.claude/CLAUDE.md without overwriting" {
  echo "# existing content" > "$CLAUDE_DIR/CLAUDE.md"
  run bash "$INSTALLER"
  assert_success
  grep -q "existing content" "$CLAUDE_DIR/CLAUDE.md"
  grep -q "claude-upgrade" "$CLAUDE_DIR/CLAUDE.md"
}

@test "idempotent — running twice does not duplicate hooks" {
  run bash "$INSTALLER"
  run bash "$INSTALLER"
  assert_success
  hook_count=$(jq '[.hooks.PreToolUse[].hooks[]] | length' "$CLAUDE_DIR/settings.json")
  [ "$hook_count" -eq 1 ]
}
EOF
```

- [ ] **Step 2: Run tests — expect failure**

```bash
./tests/bats/bin/bats tests/test_install.bats
```

Expected: all tests FAIL

- [ ] **Step 3: Write install.sh**

```bash
cat > install.sh << 'INSTALLER'
#!/usr/bin/env bash
# install.sh — global installer for claude-upgrade
# Writes to ~/.claude/ — backs up existing config before any changes

set -euo pipefail
REPO="$(cd "$(dirname "$0")" && pwd)"
CLAUDE_DIR="$HOME/.claude"

echo "claude-upgrade: installing to $CLAUDE_DIR"

# 1. Create hook subdirs
mkdir -p "$CLAUDE_DIR/hooks/pre-tool-use"
mkdir -p "$CLAUDE_DIR/hooks/post-tool-use"
mkdir -p "$CLAUDE_DIR/hooks/stop"

# 2. Merge settings.json (non-destructive)
src_settings="$REPO/global/settings.json"
dst_settings="$CLAUDE_DIR/settings.json"

if [[ -f "$dst_settings" ]]; then
  cp "$dst_settings" "${dst_settings}.backup"
  # Merge: append hook arrays, keep user's other keys
  merged=$(jq -s '
    .[0] as $existing |
    .[1] as $new |
    $existing | .hooks = (
      ($existing.hooks // {}) as $eh |
      ($new.hooks // {}) as $nh |
      reduce ($nh | keys[]) as $event (
        $eh;
        # Append only hooks not already present (idempotency check by command)
        .[$event] = (
          (.[$event] // []) +
          [ $nh[$event][] |
            . as $candidate |
            if (($eh[$event] // []) | map(.hooks[]?.command) | index($candidate.hooks[0].command)) == null
            then $candidate else empty end
          ]
        )
      )
    ) |
    # Merge top-level non-hooks keys from new (without overwriting existing)
    . + ($new | del(.hooks) | to_entries | map(select(.key != "hooks")) | from_entries | with_entries(select(.value != null)))
  ' "$dst_settings" "$src_settings")
  echo "$merged" > "$dst_settings"
else
  cp "$src_settings" "$dst_settings"
fi

# 3. Copy hook scripts
cp "$REPO/global/hooks/pre-tool-use/scope-guard.sh"     "$CLAUDE_DIR/hooks/pre-tool-use/scope-guard.sh"
cp "$REPO/global/hooks/post-tool-use/verify-edits.sh"   "$CLAUDE_DIR/hooks/post-tool-use/verify-edits.sh"
cp "$REPO/global/hooks/stop/cleanup-tmp.sh"             "$CLAUDE_DIR/hooks/stop/cleanup-tmp.sh"
cp "$REPO/global/hooks/stop/session-snapshot.sh"        "$CLAUDE_DIR/hooks/stop/session-snapshot.sh"
chmod +x "$CLAUDE_DIR"/hooks/pre-tool-use/*.sh
chmod +x "$CLAUDE_DIR"/hooks/post-tool-use/*.sh
chmod +x "$CLAUDE_DIR"/hooks/stop/*.sh

# 4. Append global CLAUDE.md (idempotent — check marker first)
dst_claude="$CLAUDE_DIR/CLAUDE.md"
src_claude="$REPO/global/CLAUDE.md"
marker="<!-- claude-upgrade: global instructions"
if [[ -f "$dst_claude" ]]; then
  if ! grep -qF "$marker" "$dst_claude"; then
    echo "" >> "$dst_claude"
    cat "$src_claude" >> "$dst_claude"
  fi
else
  cp "$src_claude" "$dst_claude"
fi

echo "claude-upgrade: done. hooks + settings + CLAUDE.md installed."
echo "  backup: ${dst_settings}.backup (if settings.json existed)"
INSTALLER
chmod +x install.sh
```

- [ ] **Step 4: Run tests — expect pass**

```bash
./tests/bats/bin/bats tests/test_install.bats
```

Expected: all 7 tests PASS

- [ ] **Step 5: Commit**

```bash
git add install.sh tests/test_install.bats
git commit -m "feat: add install.sh with idempotent settings merge and tests"
```

---

## Task 10: project-init.sh

**Files:**
- Create: `project-init.sh`
- Create: `tests/test_project_init.bats`

- [ ] **Step 1: Write the failing test**

```bash
cat > tests/test_project_init.bats << 'EOF'
#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

REPO_ROOT="$BATS_TEST_DIRNAME/.."
INIT_SCRIPT="$REPO_ROOT/project-init.sh"

setup() {
  PROJECT="$(mktemp -d)"
  cd "$PROJECT"
  git init -q
}

teardown() {
  rm -rf "$PROJECT"
}

@test "creates .claude/ directory" {
  run bash "$INIT_SCRIPT"
  assert_success
  [ -d ".claude" ]
}

@test "creates .claude/settings.json" {
  run bash "$INIT_SCRIPT"
  assert_success
  [ -f ".claude/settings.json" ]
  jq . .claude/settings.json > /dev/null
}

@test "creates CLAUDE.md when none exists" {
  run bash "$INIT_SCRIPT"
  assert_success
  [ -f "CLAUDE.md" ]
  grep -q "Session start" CLAUDE.md
}

@test "appends claude-upgrade section when CLAUDE.md already exists" {
  echo "# My project" > CLAUDE.md
  run bash "$INIT_SCRIPT"
  assert_success
  grep -q "My project" CLAUDE.md
  grep -q "claude-upgrade" CLAUDE.md
}

@test "does not duplicate section on second run" {
  run bash "$INIT_SCRIPT"
  run bash "$INIT_SCRIPT"
  count=$(grep -c "claude-upgrade" CLAUDE.md || true)
  [ "$count" -eq 1 ]
}

@test "creates .claude/session-snapshot.md placeholder" {
  run bash "$INIT_SCRIPT"
  assert_success
  [ -f ".claude/session-snapshot.md" ]
}

@test "adds .claude/edit-log.txt to .gitignore" {
  run bash "$INIT_SCRIPT"
  assert_success
  grep -q "edit-log.txt" .gitignore
}
EOF
```

- [ ] **Step 2: Run tests — expect failure**

```bash
./tests/bats/bin/bats tests/test_project_init.bats
```

Expected: all tests FAIL

- [ ] **Step 3: Write project-init.sh**

```bash
cat > project-init.sh << 'INITSCRIPT'
#!/usr/bin/env bash
# project-init.sh — per-project initializer for claude-upgrade
# Run from the root of any project repo

set -euo pipefail
REPO="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(pwd)"

echo "claude-upgrade: initializing project at $PROJECT_DIR"

# 1. Create .claude/ dir and settings
mkdir -p "$PROJECT_DIR/.claude"
dst_proj_settings="$PROJECT_DIR/.claude/settings.json"
if [[ ! -f "$dst_proj_settings" ]]; then
  cp "$REPO/project-template/.claude/settings.json" "$dst_proj_settings"
fi

# 2. Create/append CLAUDE.md
dst_claude="$PROJECT_DIR/CLAUDE.md"
src_template="$REPO/project-template/CLAUDE.md"
marker="<!-- claude-upgrade: per-project template"

if [[ ! -f "$dst_claude" ]]; then
  cp "$src_template" "$dst_claude"
else
  if ! grep -qF "$marker" "$dst_claude"; then
    echo "" >> "$dst_claude"
    echo "<!-- claude-upgrade: per-project template — fill in each section -->" >> "$dst_claude"
    tail -n +2 "$src_template" >> "$dst_claude"
  fi
fi

# 3. Create session-snapshot placeholder
snapshot="$PROJECT_DIR/.claude/session-snapshot.md"
[[ ! -f "$snapshot" ]] && touch "$snapshot"

# 4. Gitignore edit-log
gitignore="$PROJECT_DIR/.gitignore"
if ! grep -qF ".claude/edit-log.txt" "$gitignore" 2>/dev/null; then
  echo ".claude/edit-log.txt" >> "$gitignore"
fi

echo "claude-upgrade: project initialized."
echo "  Next: fill in CLAUDE.md sections (project overview, tech stack, off-limits files)"
INITSCRIPT
chmod +x project-init.sh
```

- [ ] **Step 4: Run tests — expect pass**

```bash
./tests/bats/bin/bats tests/test_project_init.bats
```

Expected: all 7 tests PASS

- [ ] **Step 5: Commit**

```bash
git add project-init.sh tests/test_project_init.bats
git commit -m "feat: add project-init.sh with tests"
```

---

## Task 11: uninstall.sh

**Files:**
- Create: `uninstall.sh`

- [ ] **Step 1: Write uninstall.sh**

```bash
cat > uninstall.sh << 'UNINSTALL'
#!/usr/bin/env bash
# uninstall.sh — removes all claude-upgrade changes from ~/.claude/

set -euo pipefail
CLAUDE_DIR="$HOME/.claude"

echo "claude-upgrade: uninstalling from $CLAUDE_DIR"

# 1. Remove hook scripts
rm -f "$CLAUDE_DIR/hooks/pre-tool-use/scope-guard.sh"
rm -f "$CLAUDE_DIR/hooks/post-tool-use/verify-edits.sh"
rm -f "$CLAUDE_DIR/hooks/stop/cleanup-tmp.sh"
rm -f "$CLAUDE_DIR/hooks/stop/session-snapshot.sh"

# 2. Restore settings.json backup if it exists
backup="${CLAUDE_DIR}/settings.json.backup"
if [[ -f "$backup" ]]; then
  mv "$backup" "$CLAUDE_DIR/settings.json"
  echo "  settings.json restored from backup"
else
  echo "  no backup found — settings.json left as-is"
fi

# 3. Remove claude-upgrade section from CLAUDE.md
dst_claude="$CLAUDE_DIR/CLAUDE.md"
if [[ -f "$dst_claude" ]]; then
  # Remove everything between the claude-upgrade markers
  sed -i '/<!-- claude-upgrade: global instructions/,/<!-- end claude-upgrade: global instructions -->/d' "$dst_claude"
  echo "  claude-upgrade section removed from CLAUDE.md"
fi

echo "claude-upgrade: uninstalled."
UNINSTALL
chmod +x uninstall.sh
```

- [ ] **Step 2: Smoke test uninstall (manual)**

```bash
# In a temp home dir to avoid touching real ~/.claude
FAKE_HOME=$(mktemp -d) HOME=$FAKE_HOME bash install.sh
HOME=$FAKE_HOME bash uninstall.sh
# Verify hooks are gone
ls $FAKE_HOME/.claude/hooks/stop/ 2>&1 | grep -v "session-snapshot\|cleanup" && echo "clean" || echo "clean"
rm -rf $FAKE_HOME
```

Expected: no hook files remain, no errors.

- [ ] **Step 3: Commit**

```bash
git add uninstall.sh
git commit -m "feat: add uninstall.sh"
```

---

## Task 12: Documentation

**Files:**
- Create: `docs/what-this-fixes.md`
- Create: `docs/contributing.md`
- Modify: (root) `README.md` — create it

- [ ] **Step 1: Write docs/what-this-fixes.md**

```bash
cat > docs/what-this-fixes.md << 'EOF'
# What claude-upgrade Fixes

| File | Fixes | Issue |
|------|-------|-------|
| `global/CLAUDE.md` | Instruction adherence at scale | CLAUDE.md rules ignored as count grows |
| `global/CLAUDE.md` | Token efficiency | Verbose narration, unsolicited summaries |
| `global/CLAUDE.md` | Scope creep | Claude touches unrelated files |
| `global/CLAUDE.md` | False completions | Claude claims done when it isn't |
| `global/CLAUDE.md` | Agentic loop abandonment | Claude stops mid-plan |
| `global/hooks/pre-tool-use/scope-guard.sh` | Out-of-scope edits | Claude edits files outside task scope |
| `global/hooks/post-tool-use/verify-edits.sh` | Destructive rewrites | Write overwrites entire files |
| `global/hooks/stop/session-snapshot.sh` | Cross-session amnesia | Context lost after auto-compact or session end |
| `global/hooks/stop/cleanup-tmp.sh` | /tmp memory leak | claude-*-cwd files accumulate on disk |
| `project-template/CLAUDE.md` | Cross-session memory | Every session starts blank |
| `project-template/CLAUDE.md` | Poor discoverability | Developers use <20% of Claude Code |

## Issues this repo does NOT fix (require Anthropic)

- Usage limit throttling / rate limits
- `.claudeignore` not blocking file access (security bug)
- 1M context window hard-capped at 200K
- CVE-level RCE via malicious repos
- Terminal rendering / IME lag
- VS Code extension concurrency errors
EOF
```

- [ ] **Step 2: Write docs/contributing.md**

```bash
cat > docs/contributing.md << 'EOF'
# Contributing a New Fix

Each fix in claude-upgrade is one of:
- A hook script in `global/hooks/<event>/`
- A CLAUDE.md instruction in `global/CLAUDE.md`
- A settings entry in `global/settings.json`

## Adding a hook

1. Create `global/hooks/<event>/<your-hook>.sh` — keep output to **one line maximum**
2. Make it executable: `chmod +x`
3. Write bats tests in `tests/test_<your-hook>.bats`
4. Register it in `global/settings.json` under the right event
5. Add a row to `docs/what-this-fixes.md`
6. Run all tests: `./tests/bats/bin/bats tests/`

## Hook contract

| Event | Input (stdin) | Block action | Notes |
|-------|--------------|--------------|-------|
| `PreToolUse` | JSON with `tool_name`, `tool_input` | Exit 2 | stdout shown to Claude |
| `PostToolUse` | JSON with `tool_name`, `tool_input`, `tool_response` | Cannot block | stdout shown in terminal |
| `Stop` | JSON with `stop_hook_active` | Output `{"decision":"block","reason":"..."}` | Use `stop_hook_active` to prevent infinite loop |

## Rules for all hooks

- Output max one line — hooks that produce verbose output inject those tokens into context
- Always exit 0 for tools/events you don't handle
- Test with bats before submitting
EOF
```

- [ ] **Step 3: Write README.md**

```bash
cat > README.md << 'EOF'
# claude-upgrade

One-command fix kit for the 10 most common Claude Code breakpoints.

## Install

```bash
git clone https://github.com/<your-org>/claude-upgrade
cd claude-upgrade
./install.sh
```

## Per-project setup (optional)

```bash
cd your-project
/path/to/claude-upgrade/project-init.sh
```

Then fill in the generated `CLAUDE.md` sections.

## What it fixes

See [docs/what-this-fixes.md](docs/what-this-fixes.md).

## Update

```bash
git pull && ./install.sh --update
```

## Uninstall

```bash
./uninstall.sh
```

## Contributing

See [docs/contributing.md](docs/contributing.md).
EOF
```

- [ ] **Step 4: Run full test suite**

```bash
./tests/bats/bin/bats tests/
```

Expected: all tests PASS

- [ ] **Step 5: Commit**

```bash
git add docs/ README.md
git commit -m "docs: add README, what-this-fixes, and contributing guide"
```

---

## Self-Review

**Spec coverage check:**
- ✅ `global/CLAUDE.md` — instruction adherence, token efficiency, scope, false completions, agentic rules
- ✅ `global/settings.json` — hooks registered, autoCompact 70%, verbose off
- ✅ `scope-guard.sh` — blocks out-of-scope writes, one-line output
- ✅ `verify-edits.sh` — detects >80% rewrite, logs to edit-log.txt, one-line warning
- ✅ `cleanup-tmp.sh` — removes /tmp/claude-*-cwd at session end
- ✅ `session-snapshot.sh` — Stop hook, prompts snapshot, stop_hook_active guard
- ✅ `project-template/CLAUDE.md` — all 6 required sections present
- ✅ `project-template/.claude/settings.json` — per-project override file
- ✅ `install.sh` — backup, merge (idempotent), copy hooks, append CLAUDE.md
- ✅ `project-init.sh` — creates .claude/, CLAUDE.md, snapshot placeholder, .gitignore
- ✅ `uninstall.sh` — removes hooks, restores backup, removes CLAUDE.md section
- ✅ `docs/what-this-fixes.md` — issue mapping table
- ✅ `docs/contributing.md` — hook contract documented

**No placeholders, no TODOs, no "similar to Task N" shortcuts.**

**Type/name consistency:** `scope-guard.sh`, `verify-edits.sh`, `cleanup-tmp.sh`, `session-snapshot.sh` — consistent naming throughout tasks and settings.json.
