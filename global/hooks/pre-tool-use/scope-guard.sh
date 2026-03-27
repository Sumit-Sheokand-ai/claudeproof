#!/usr/bin/env bash
# PreToolUse hook: blocks Write/Edit to files outside .claude/scope.txt
# Exit 0 = allow, Exit 2 = block (message shown to Claude)

set -euo pipefail
input=$(cat)
tool_name=$(node -e "try{process.stdout.write(JSON.parse(process.argv[1]).tool_name||'')}catch(e){}" "$input" 2>/dev/null || echo "")

[[ "$tool_name" != "Write" && "$tool_name" != "Edit" ]] && exit 0

file_path=$(node -e "try{process.stdout.write(JSON.parse(process.argv[1]).tool_input.file_path||'')}catch(e){}" "$input" 2>/dev/null || echo "")
[[ -z "$file_path" ]] && exit 0

scope_file=".claude/scope.txt"
[[ ! -f "$scope_file" ]] && exit 0

while IFS= read -r pattern; do
  [[ -z "$pattern" || "$pattern" == \#* ]] && continue
  [[ "$file_path" == $pattern ]] && exit 0
done < "$scope_file"

echo "SCOPE GUARD: $file_path not in .claude/scope.txt — add it to allow this edit."
exit 2
