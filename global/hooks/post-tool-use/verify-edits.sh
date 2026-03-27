#!/usr/bin/env bash
# PostToolUse hook: detects destructive full-file rewrites (>80% of file changed)
# Always exits 0 (non-blocking) — logs and warns only

set -euo pipefail
input=$(cat)
tool_name=$(node -e "try{process.stdout.write(JSON.parse(process.argv[1]).tool_name||'')}catch(e){}" "$input" 2>/dev/null || echo "")
[[ "$tool_name" != "Write" ]] && exit 0

file_path=$(node -e "try{process.stdout.write(JSON.parse(process.argv[1]).tool_input.file_path||'')}catch(e){}" "$input" 2>/dev/null || echo "")
[[ -z "$file_path" || ! -f "$file_path" ]] && exit 0

# Needs git to diff against tracked version
git rev-parse --git-dir > /dev/null 2>&1 || exit 0

# Skip files with no git history (new files)
git show "HEAD:$file_path" > /dev/null 2>&1 || exit 0

original_lines=$(git show "HEAD:$file_path" | wc -l)
[[ "$original_lines" -lt 20 ]] && exit 0

new_lines=$(wc -l < "$file_path")
changed=$(git diff HEAD "$file_path" 2>/dev/null | grep -cE '^[+-][^+-]' || echo 0)
total=$(( original_lines + new_lines ))

if [[ $total -gt 0 && $changed -gt $(( total * 80 / 100 )) ]]; then
  mkdir -p .claude
  echo "$(date -u +%FT%TZ) DESTRUCTIVE_REWRITE $file_path (changed=${changed}/${total} lines)" >> .claude/edit-log.txt
  echo "VERIFY_EDITS: DESTRUCTIVE_REWRITE detected in $file_path — check .claude/edit-log.txt"
fi

exit 0
