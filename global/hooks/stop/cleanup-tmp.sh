#!/usr/bin/env bash
# Stop hook: removes stale /tmp/claude-*-cwd files left by Claude Code sessions

removed=0
while IFS= read -r -d '' f; do
  rm -f "$f" && (( removed++ )) || true
done < <(find /tmp -maxdepth 1 -name 'claude-*-cwd' -type f -print0 2>/dev/null)

[[ "$removed" -gt 0 ]] && echo "CLEANUP: removed ${removed} stale /tmp/claude-*-cwd file(s)"
exit 0
