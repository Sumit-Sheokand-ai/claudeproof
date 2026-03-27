#!/usr/bin/env bash
# install.sh — global installer for claude-upgrade
# Writes to ~/.claude/ — backs up existing config before any changes
# Requires: node (comes with Claude Code)

set -euo pipefail
REPO="$(cd "$(dirname "$0")" && pwd)"
CLAUDE_DIR="$HOME/.claude"

echo "claude-upgrade: installing to $CLAUDE_DIR"

# 1. Create hook subdirs
mkdir -p "$CLAUDE_DIR/hooks/pre-tool-use"
mkdir -p "$CLAUDE_DIR/hooks/post-tool-use"
mkdir -p "$CLAUDE_DIR/hooks/stop"

# 2. Merge settings.json (non-destructive, idempotent)
src_settings="$REPO/global/settings.json"
dst_settings="$CLAUDE_DIR/settings.json"

if [[ -f "$dst_settings" ]]; then
  cp "$dst_settings" "${dst_settings}.backup"
  # Merge: append hook arrays (dedup by command), keep user's other keys
  merged=$(node -e "
    const fs = require('fs');
    const existing = JSON.parse(fs.readFileSync(process.argv[1], 'utf8'));
    const incoming = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
    const eh = existing.hooks || {};
    const nh = incoming.hooks || {};
    const merged = Object.assign({}, incoming, existing);
    merged.hooks = Object.assign({}, eh);
    for (const event of Object.keys(nh)) {
      const existingGroups = eh[event] || [];
      const existingCmds = existingGroups.flatMap(g => (g.hooks||[]).map(h => h.command));
      const newGroups = nh[event].filter(g =>
        !(g.hooks||[]).every(h => existingCmds.includes(h.command))
      );
      merged.hooks[event] = existingGroups.concat(newGroups);
    }
    process.stdout.write(JSON.stringify(merged, null, 2));
  " "$dst_settings" "$src_settings")
  echo "$merged" > "$dst_settings"
else
  cp "$src_settings" "$dst_settings"
fi

# 3. Copy hook scripts and make executable
cp "$REPO/global/hooks/pre-tool-use/scope-guard.sh"     "$CLAUDE_DIR/hooks/pre-tool-use/scope-guard.sh"
cp "$REPO/global/hooks/post-tool-use/verify-edits.sh"   "$CLAUDE_DIR/hooks/post-tool-use/verify-edits.sh"
cp "$REPO/global/hooks/stop/cleanup-tmp.sh"             "$CLAUDE_DIR/hooks/stop/cleanup-tmp.sh"
cp "$REPO/global/hooks/stop/session-snapshot.sh"        "$CLAUDE_DIR/hooks/stop/session-snapshot.sh"
chmod +x "$CLAUDE_DIR/hooks/pre-tool-use/scope-guard.sh"
chmod +x "$CLAUDE_DIR/hooks/post-tool-use/verify-edits.sh"
chmod +x "$CLAUDE_DIR/hooks/stop/cleanup-tmp.sh"
chmod +x "$CLAUDE_DIR/hooks/stop/session-snapshot.sh"

# 4. Append global CLAUDE.md (idempotent — marker check)
dst_claude="$CLAUDE_DIR/CLAUDE.md"
src_claude="$REPO/global/CLAUDE.md"
marker="<!-- claude-upgrade: global instructions"
if [[ -f "$dst_claude" ]]; then
  if ! grep -qF "$marker" "$dst_claude"; then
    printf '\n' >> "$dst_claude"
    cat "$src_claude" >> "$dst_claude"
  fi
else
  cp "$src_claude" "$dst_claude"
fi

echo "claude-upgrade: done."
echo "  hooks installed to: $CLAUDE_DIR/hooks/"
echo "  settings merged at: $dst_settings"
if [[ -f "${dst_settings}.backup" ]]; then
  echo "  backup saved at:    ${dst_settings}.backup"
fi
