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
  # Portable sed: works on both macOS (-i '') and Linux (-i)
  if sed --version 2>/dev/null | grep -q GNU; then
    sed -i '/<!-- claude-upgrade: global instructions/,/<!-- end claude-upgrade: global instructions -->/d' "$dst_claude"
  else
    sed -i '' '/<!-- claude-upgrade: global instructions/,/<!-- end claude-upgrade: global instructions -->/d' "$dst_claude"
  fi
  echo "  claude-upgrade section removed from ~/.claude/CLAUDE.md"
fi

echo "claude-upgrade: uninstalled."
