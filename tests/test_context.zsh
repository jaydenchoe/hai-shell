#!/usr/bin/env zsh

assert_eq() { local desc="$1" got="$2" expected="$3"; if [[ "$got" == "$expected" ]]; then print "PASS: $desc"; else print "FAIL: $desc\n  got: $got\n  expected: $expected"; fi }
assert_contains() { local desc="$1" haystack="$2" needle="$3"; if [[ "$haystack" == *"$needle"* ]]; then print "PASS: $desc"; else print "FAIL: $desc\n  '$needle' not found in output"; fi }
assert_not_contains() { local desc="$1" haystack="$2" needle="$3"; if [[ "$haystack" != *"$needle"* ]]; then print "PASS: $desc"; else print "FAIL: $desc\n  '$needle' unexpectedly found in output"; fi }

SCRIPT_DIR="${0:A:h}"
CONTEXT_LIB="$SCRIPT_DIR/../lib/context.zsh"
source "$CONTEXT_LIB"

test_1_collect_context_includes_os() {
  local output
  output="$(__hai_collect_context)"
  assert_contains "1. collect_context includes os" "$output" "os:"
}

test_2_collect_context_includes_user() {
  local output
  output="$(__hai_collect_context)"
  assert_contains "2. collect_context includes user" "$output" "user:"
}

test_3_collect_context_includes_host() {
  local output
  output="$(__hai_collect_context)"
  assert_contains "3. collect_context includes host" "$output" "host:"
}

test_4_collect_context_includes_shell() {
  local output
  output="$(__hai_collect_context)"
  assert_contains "4. collect_context includes shell" "$output" "shell: zsh"
}

test_5_collect_context_includes_cwd() {
  local output
  output="$(__hai_collect_context)"
  assert_contains "5. collect_context includes cwd" "$output" "cwd:"
}

test_6_collect_context_includes_datetime() {
  local output
  output="$(__hai_collect_context)"
  assert_contains "6. collect_context includes datetime" "$output" "datetime:"
}

test_7_collect_context_includes_git_branch_inside_repo() {
  local tmpdir output
  tmpdir=$(mktemp -d)

  (
    cd "$tmpdir" || return 1
    git init >/dev/null 2>&1 || return 1
    touch tracked.txt
    git add tracked.txt >/dev/null 2>&1 || return 1
    git -c user.name="HAI Test" -c user.email="hai@example.com" commit -m "init" >/dev/null 2>&1 || return 1
    git branch -M test-branch >/dev/null 2>&1 || return 1
    __hai_collect_context
  ) > "$tmpdir/output.txt"

  output="$(<"$tmpdir/output.txt")"
  assert_contains "7. collect_context includes git branch inside repo" "$output" "git_branch:"

  rm -rf "$tmpdir"
}

test_8_collect_context_omits_git_branch_outside_repo() {
  local tmpdir output
  tmpdir=$(mktemp -d)
  output="$(
    cd "$tmpdir" || exit 1
    __hai_collect_context
  )"
  assert_not_contains "8. collect_context omits git branch outside repo" "$output" "git_branch:"
  rm -rf "$tmpdir"
}

test_9_collect_context_includes_virtualenv_when_set() {
  local output
  VIRTUAL_ENV="/tmp/hai-test-venv" output="$(__hai_collect_context)"
  assert_contains "9. collect_context includes virtualenv when set" "$output" "virtualenv: /tmp/hai-test-venv"
}

test_10_collect_context_omits_virtualenv_when_unset() {
  local output
  output="$(env -u VIRTUAL_ENV zsh -c 'source "$1"; __hai_collect_context' _ "$CONTEXT_LIB")"
  assert_not_contains "10. collect_context omits virtualenv when unset" "$output" "virtualenv:"
}

test_11_build_system_prompt_includes_environment_block() {
  local output
  output="$(__hai_build_system_prompt)"
  assert_contains "11. build_system_prompt includes environment block" "$output" "<environment>"
}

test_12_build_system_prompt_includes_base_prompt() {
  local output
  output="$(__hai_build_system_prompt)"
  assert_contains "12. build_system_prompt includes base prompt" "$output" "$HAI_BASE_SYSTEM_PROMPT"
}

test_13_build_system_prompt_respects_custom_base_prompt() {
  local output custom_prompt
  custom_prompt="Custom system prompt for test"
  output="$(HAI_BASE_SYSTEM_PROMPT="$custom_prompt" zsh -c 'source "$1"; __hai_build_system_prompt' _ "$CONTEXT_LIB")"
  assert_contains "13. build_system_prompt respects custom base prompt" "$output" "$custom_prompt"
}

test_1_collect_context_includes_os
test_2_collect_context_includes_user
test_3_collect_context_includes_host
test_4_collect_context_includes_shell
test_5_collect_context_includes_cwd
test_6_collect_context_includes_datetime
test_7_collect_context_includes_git_branch_inside_repo
test_8_collect_context_omits_git_branch_outside_repo
test_9_collect_context_includes_virtualenv_when_set
test_10_collect_context_omits_virtualenv_when_unset
test_11_build_system_prompt_includes_environment_block
test_12_build_system_prompt_includes_base_prompt
test_13_build_system_prompt_respects_custom_base_prompt
