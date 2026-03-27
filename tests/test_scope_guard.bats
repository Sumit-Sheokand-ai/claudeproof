#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

HOOK="$BATS_TEST_DIRNAME/../global/hooks/pre-tool-use/scope-guard.sh"

setup() {
  TMPDIR_TEST="$(mktemp -d)"
  mkdir -p "$TMPDIR_TEST/.claude"
}

teardown() {
  rm -rf "$TMPDIR_TEST"
}

hook_run() {
  local json="$1"
  echo "$json" > "$TMPDIR_TEST/input.json"
  run bash "$HOOK" < "$TMPDIR_TEST/input.json"
}

@test "allows Write when no scope.txt exists" {
  cd "$TMPDIR_TEST"
  hook_run '{"tool_name":"Write","tool_input":{"file_path":"src/foo.js","content":"x"}}'
  assert_success
}

@test "allows Write when file matches scope.txt entry" {
  cd "$TMPDIR_TEST"
  echo "src/foo.js" > .claude/scope.txt
  hook_run '{"tool_name":"Write","tool_input":{"file_path":"src/foo.js","content":"x"}}'
  assert_success
}

@test "blocks Write when file not in scope.txt" {
  cd "$TMPDIR_TEST"
  echo "src/foo.js" > .claude/scope.txt
  hook_run '{"tool_name":"Write","tool_input":{"file_path":"src/bar.js","content":"x"}}'
  assert_failure 2
  assert_output --partial "SCOPE GUARD"
}

@test "allows non-Write/Edit tools regardless of scope" {
  cd "$TMPDIR_TEST"
  echo "src/foo.js" > .claude/scope.txt
  hook_run '{"tool_name":"Read","tool_input":{"file_path":"src/bar.js"}}'
  assert_success
}

@test "output is exactly one line when blocking" {
  cd "$TMPDIR_TEST"
  echo "src/foo.js" > .claude/scope.txt
  hook_run '{"tool_name":"Write","tool_input":{"file_path":"src/bar.js","content":"x"}}'
  line_count=$(echo "$output" | wc -l | tr -d ' ')
  [ "$line_count" -eq 1 ]
}
