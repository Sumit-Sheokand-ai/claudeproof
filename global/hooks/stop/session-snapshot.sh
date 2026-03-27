#!/usr/bin/env bash
# Stop hook: prompts Claude to write a session snapshot before ending
# Uses stop_hook_active to prevent infinite loop (fires once only)

set -euo pipefail
input=$(cat)
stop_hook_active=$(node -e "try{process.stdout.write(String(JSON.parse(process.argv[1]).stop_hook_active||false))}catch(e){process.stdout.write('false')}" "$input" 2>/dev/null || echo "false")

# Second invocation — Claude has written the snapshot, allow stop
[[ "$stop_hook_active" == "true" ]] && exit 0

snapshot_path=".claude/session-snapshot.md"
today=$(date -u +%Y-%m-%d)

node -e "
const path = process.argv[1];
const date = process.argv[2];
const msg = [
  'Before stopping, write a session snapshot to ' + path + '. Use this exact format (bullet points only, no prose, max 20 bullets total):',
  '',
  '## Session Snapshot ' + date,
  '',
  '### Active tasks',
  '- <in-progress task>',
  '',
  '### Open decisions',
  '- <unresolved decision>',
  '',
  '### Where we left off',
  '- <one key state item per bullet>',
  '',
  'Keep it concise — this file is re-read at the start of every new session.'
].join('\n');
console.log(JSON.stringify({decision:'block', reason: msg}));
" "$snapshot_path" "$today"
