#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

HOOK="$BATS_TEST_DIRNAME/../global/hooks/stop/cleanup-tmp.sh"

@test "exits 0 when no tmp files exist" {
  run bash "$HOOK" <<< '{}'
  assert_success
}

@test "removes claude-*-cwd files from /tmp" {
  tmp1="/tmp/claude-batstest1-$$-cwd"
  tmp2="/tmp/claude-batstest2-$$-cwd"
  touch "$tmp1" "$tmp2"
  run bash "$HOOK" <<< '{}'
  assert_success
  [ ! -f "$tmp1" ]
  [ ! -f "$tmp2" ]
}

@test "reports count of removed files" {
  touch "/tmp/claude-batscount-$$-cwd"
  run bash "$HOOK" <<< '{}'
  assert_output --partial "CLEANUP"
}

@test "does not remove non-claude tmp files" {
  tmpfile=$(mktemp /tmp/other-file-XXXX)
  run bash "$HOOK" <<< '{}'
  assert_success
  [ -f "$tmpfile" ]
  rm -f "$tmpfile"
}
