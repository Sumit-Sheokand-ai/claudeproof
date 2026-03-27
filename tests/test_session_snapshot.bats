#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

HOOK="$BATS_TEST_DIRNAME/../global/hooks/stop/session-snapshot.sh"

@test "exits 0 silently when stop_hook_active is true" {
  run bash "$HOOK" <<< '{"hook_event_name":"Stop","stop_hook_active":true}'
  assert_success
  assert_output ""
}

@test "outputs valid JSON when stop_hook_active is false" {
  run bash "$HOOK" <<< '{"hook_event_name":"Stop","stop_hook_active":false}'
  assert_success
  echo "$output" | node -e "let d=''; process.stdin.on('data',c=>d+=c).on('end',()=>{JSON.parse(d);console.log('valid')})"
}

@test "JSON decision field is block" {
  run bash "$HOOK" <<< '{"hook_event_name":"Stop","stop_hook_active":false}'
  decision=$(echo "$output" | node -e "let d='';process.stdin.on('data',c=>d+=c).on('end',()=>process.stdout.write(JSON.parse(d).decision))")
  [ "$decision" = "block" ]
}

@test "JSON reason field is non-empty" {
  run bash "$HOOK" <<< '{"hook_event_name":"Stop","stop_hook_active":false}'
  reason=$(echo "$output" | node -e "let d='';process.stdin.on('data',c=>d+=c).on('end',()=>process.stdout.write(JSON.parse(d).reason||''))")
  [ -n "$reason" ]
}
