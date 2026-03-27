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
