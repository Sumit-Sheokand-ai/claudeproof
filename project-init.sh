#!/usr/bin/env bash
# project-init.sh — per-project initializer for claude-upgrade
# Run from the root of any project repo

set -euo pipefail
REPO="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(pwd)"

echo "claude-upgrade: initializing project at $PROJECT_DIR"

# 1. Create .claude/ and copy per-project settings
mkdir -p "$PROJECT_DIR/.claude"
dst_proj_settings="$PROJECT_DIR/.claude/settings.json"
if [[ ! -f "$dst_proj_settings" ]]; then
  cp "$REPO/project-template/.claude/settings.json" "$dst_proj_settings"
fi

# 2. Create/append CLAUDE.md (idempotent — marker check)
dst_claude="$PROJECT_DIR/CLAUDE.md"
src_template="$REPO/project-template/CLAUDE.md"
marker="<!-- claude-upgrade: per-project template"

if [[ ! -f "$dst_claude" ]]; then
  cp "$src_template" "$dst_claude"
else
  if ! grep -qF "$marker" "$dst_claude"; then
    printf '\n' >> "$dst_claude"
    cat "$src_template" >> "$dst_claude"
  fi
fi

# 3. Create session-snapshot placeholder
snapshot="$PROJECT_DIR/.claude/session-snapshot.md"
if [[ ! -f "$snapshot" ]]; then
  touch "$snapshot"
fi

# 4. Add edit-log.txt to .gitignore (idempotent)
gitignore="$PROJECT_DIR/.gitignore"
if ! grep -qF ".claude/edit-log.txt" "$gitignore" 2>/dev/null; then
  echo ".claude/edit-log.txt" >> "$gitignore"
fi

echo "claude-upgrade: project initialized."
echo "  Next: fill in CLAUDE.md sections (project overview, tech stack, off-limits files)"
