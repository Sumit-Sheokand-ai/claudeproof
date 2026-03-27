#!/usr/bin/env bats
load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

REPO_ROOT="$BATS_TEST_DIRNAME/.."
INIT_SCRIPT="$REPO_ROOT/project-init.sh"

setup() {
  PROJECT="$(mktemp -d)"
  cd "$PROJECT"
  git init -q
  git config user.email "test@test.com"
  git config user.name "Test"
}

teardown() {
  rm -rf "$PROJECT"
}

@test "creates .claude directory" {
  run bash "$INIT_SCRIPT"
  assert_success
  [ -d ".claude" ]
}

@test "creates .claude/settings.json with valid JSON" {
  run bash "$INIT_SCRIPT"
  assert_success
  [ -f ".claude/settings.json" ]
  grep -q "{" .claude/settings.json
}

@test "creates CLAUDE.md when none exists" {
  run bash "$INIT_SCRIPT"
  assert_success
  [ -f "CLAUDE.md" ]
  grep -q "Session start" CLAUDE.md
}

@test "appends claude-upgrade section when CLAUDE.md already exists" {
  echo "# My project" > CLAUDE.md
  run bash "$INIT_SCRIPT"
  assert_success
  grep -q "My project" CLAUDE.md
  grep -q "claude-upgrade" CLAUDE.md
}

@test "does not duplicate section on second run" {
  run bash "$INIT_SCRIPT"
  run bash "$INIT_SCRIPT"
  count=$(grep -c "claude-upgrade" CLAUDE.md || true)
  [ "$count" -eq 1 ]
}

@test "creates .claude/session-snapshot.md placeholder" {
  run bash "$INIT_SCRIPT"
  assert_success
  [ -f ".claude/session-snapshot.md" ]
}

@test "adds .claude/edit-log.txt to .gitignore" {
  run bash "$INIT_SCRIPT"
  assert_success
  grep -q "edit-log.txt" .gitignore
}
