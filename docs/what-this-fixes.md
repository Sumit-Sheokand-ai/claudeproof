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
