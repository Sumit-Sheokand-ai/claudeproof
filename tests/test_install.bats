#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

REPO_ROOT="$BATS_TEST_DIRNAME/.."
INSTALLER="$REPO_ROOT/install.sh"

setup() {
  FAKE_HOME="$(mktemp -d)"
  CLAUDE_DIR="$FAKE_HOME/.claude"
  mkdir -p "$CLAUDE_DIR/hooks"
  export HOME="$FAKE_HOME"
}

teardown() {
  rm -rf "$FAKE_HOME"
}

@test "creates hook subdirs" {
  run bash "$INSTALLER"
  assert_success
  [ -d "$CLAUDE_DIR/hooks/pre-tool-use" ]
  [ -d "$CLAUDE_DIR/hooks/post-tool-use" ]
  [ -d "$CLAUDE_DIR/hooks/stop" ]
}

@test "copies all hook scripts" {
  run bash "$INSTALLER"
  assert_success
  [ -f "$CLAUDE_DIR/hooks/pre-tool-use/scope-guard.sh" ]
  [ -f "$CLAUDE_DIR/hooks/post-tool-use/verify-edits.sh" ]
  [ -f "$CLAUDE_DIR/hooks/stop/cleanup-tmp.sh" ]
  [ -f "$CLAUDE_DIR/hooks/stop/session-snapshot.sh" ]
}

@test "hook scripts are executable" {
  run bash "$INSTALLER"
  assert_success
  [ -x "$CLAUDE_DIR/hooks/pre-tool-use/scope-guard.sh" ]
  [ -x "$CLAUDE_DIR/hooks/stop/session-snapshot.sh" ]
}

@test "backs up existing settings.json" {
  echo '{"existing":"value"}' > "$CLAUDE_DIR/settings.json"
  run bash "$INSTALLER"
  assert_success
  [ -f "$CLAUDE_DIR/settings.json.backup" ]
}

@test "preserves existing keys in settings.json after merge" {
  echo '{"mykey":"myvalue"}' > "$CLAUDE_DIR/settings.json"
  run bash "$INSTALLER"
  assert_success
  # Use grep to avoid Windows path issues with node
  grep -q '"mykey"' "$CLAUDE_DIR/settings.json"
  grep -q '"myvalue"' "$CLAUDE_DIR/settings.json"
}

@test "appends to CLAUDE.md without overwriting existing content" {
  echo "# existing content" > "$CLAUDE_DIR/CLAUDE.md"
  run bash "$INSTALLER"
  assert_success
  grep -q "existing content" "$CLAUDE_DIR/CLAUDE.md"
  grep -q "claude-upgrade" "$CLAUDE_DIR/CLAUDE.md"
}

@test "running twice does not duplicate hook registrations" {
  bash "$INSTALLER"
  run bash "$INSTALLER"
  assert_success
  # Count occurrences of scope-guard command — should be exactly 1
  count=$(grep -c "scope-guard" "$CLAUDE_DIR/settings.json")
  [ "$count" -eq 1 ]
}
