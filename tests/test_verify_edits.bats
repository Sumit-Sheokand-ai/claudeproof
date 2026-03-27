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

hook_run() {
  local json="$1"
  echo "$json" > "$TMPDIR_TEST/input.json"
  run bash "$HOOK" < "$TMPDIR_TEST/input.json"
}

@test "exits 0 for non-Write tools" {
  hook_run '{"tool_name":"Edit","tool_input":{"file_path":"src/foo.js"}}'
  assert_success
}

@test "exits 0 for Write on new file with no git history" {
  echo "new content" > src/new.js
  hook_run '{"tool_name":"Write","tool_input":{"file_path":"src/new.js"}}'
  assert_success
}

@test "exits 0 for Write that is a minor change" {
  printf '%s\n' {1..30} > src/foo.js
  git add src/foo.js && git commit -qm "init"
  printf '%s\n' {1..30} | sed 's/^15$/changed/' > src/foo.js
  hook_run '{"tool_name":"Write","tool_input":{"file_path":"src/foo.js"}}'
  assert_success
  refute_output --partial "DESTRUCTIVE"
}

@test "warns for Write that rewrites more than 80 percent of a file" {
  printf 'original_line_%s\n' {1..30} > src/big.js
  git add src/big.js && git commit -qm "init"
  printf 'completely_new_%s\n' {1..30} > src/big.js
  hook_run '{"tool_name":"Write","tool_input":{"file_path":"src/big.js"}}'
  assert_success
  assert_output --partial "DESTRUCTIVE_REWRITE"
}

@test "warning output is exactly one line" {
  printf 'original_line_%s\n' {1..30} > src/big.js
  git add src/big.js && git commit -qm "init"
  printf 'completely_new_%s\n' {1..30} > src/big.js
  hook_run '{"tool_name":"Write","tool_input":{"file_path":"src/big.js"}}'
  line_count=$(echo "$output" | grep -c "DESTRUCTIVE_REWRITE" || true)
  [ "$line_count" -eq 1 ]
}

@test "logs destructive rewrite to .claude/edit-log.txt" {
  printf 'original_line_%s\n' {1..30} > src/big.js
  git add src/big.js && git commit -qm "init"
  printf 'completely_new_%s\n' {1..30} > src/big.js
  bash "$HOOK" < <(echo '{"tool_name":"Write","tool_input":{"file_path":"src/big.js"}}')
  [ -f ".claude/edit-log.txt" ]
  grep -q "DESTRUCTIVE_REWRITE" .claude/edit-log.txt
}
