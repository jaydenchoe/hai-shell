#!/usr/bin/env zsh
# test_helpers.zsh — Assert functions for hai-shell tests

# --- Counters ---
HAI_TEST_PASS=0
HAI_TEST_FAIL=0
HAI_TEST_SKIP=0
HAI_TEST_CURRENT=""

# --- Colors ---
_hai_c_green='\033[32m'
_hai_c_red='\033[31m'
_hai_c_yellow='\033[33m'
_hai_c_reset='\033[0m'

# --- Test lifecycle ---

hai_test_begin() {
  HAI_TEST_CURRENT="$1"
}

hai_test_pass() {
  (( HAI_TEST_PASS++ ))
  printf "${_hai_c_green}  PASS${_hai_c_reset} %s\n" "${HAI_TEST_CURRENT}"
}

hai_test_fail() {
  local reason="${1:-}"
  (( HAI_TEST_FAIL++ ))
  printf "${_hai_c_red}  FAIL${_hai_c_reset} %s\n" "${HAI_TEST_CURRENT}"
  [[ -n "$reason" ]] && printf "       %s\n" "$reason"
}

hai_test_skip() {
  local reason="${1:-}"
  (( HAI_TEST_SKIP++ ))
  printf "${_hai_c_yellow}  SKIP${_hai_c_reset} %s\n" "${HAI_TEST_CURRENT}"
  [[ -n "$reason" ]] && printf "       [SKIP: %s]\n" "$reason"
}

# --- Assertions ---

assert_eq() {
  local expected="$1" actual="$2" msg="${3:-}"
  if [[ "$expected" == "$actual" ]]; then
    hai_test_pass
  else
    hai_test_fail "expected: '$expected', got: '$actual'${msg:+ — $msg}"
  fi
}

assert_neq() {
  local unexpected="$1" actual="$2" msg="${3:-}"
  if [[ "$unexpected" != "$actual" ]]; then
    hai_test_pass
  else
    hai_test_fail "expected NOT '$unexpected', but got it${msg:+ — $msg}"
  fi
}

assert_match() {
  local pattern="$1" actual="$2" msg="${3:-}"
  if [[ "$actual" =~ $pattern ]]; then
    hai_test_pass
  else
    hai_test_fail "expected match '$pattern', got: '$actual'${msg:+ — $msg}"
  fi
}

assert_contains() {
  local needle="$1" haystack="$2" msg="${3:-}"
  if [[ "$haystack" == *"$needle"* ]]; then
    hai_test_pass
  else
    hai_test_fail "expected to contain '$needle' in '$haystack'${msg:+ — $msg}"
  fi
}

assert_true() {
  local label="$1"
  shift
  if "$@"; then
    hai_test_pass
  else
    hai_test_fail "expected true: $label"
  fi
}

assert_false() {
  local label="$1"
  shift
  if ! "$@"; then
    hai_test_pass
  else
    hai_test_fail "expected false: $label"
  fi
}

assert_exit_code() {
  local expected="$1" actual="$2" msg="${3:-}"
  if [[ "$expected" == "$actual" ]]; then
    hai_test_pass
  else
    hai_test_fail "expected exit code $expected, got $actual${msg:+ — $msg}"
  fi
}

assert_json_field() {
  local json="$1" field="$2" expected="$3" msg="${4:-}"
  local actual
  actual="$(echo "$json" | jq -r "$field" 2>/dev/null)"
  if [[ "$expected" == "$actual" ]]; then
    hai_test_pass
  else
    hai_test_fail "JSON $field: expected '$expected', got '$actual'${msg:+ — $msg}"
  fi
}

# --- Summary ---

hai_test_summary() {
  local total=$(( HAI_TEST_PASS + HAI_TEST_FAIL + HAI_TEST_SKIP ))
  echo ""
  echo "=== Test Summary ==="
  printf "  Total: %d  " "$total"
  printf "${_hai_c_green}Pass: %d${_hai_c_reset}  " "$HAI_TEST_PASS"
  printf "${_hai_c_red}Fail: %d${_hai_c_reset}  " "$HAI_TEST_FAIL"
  printf "${_hai_c_yellow}Skip: %d${_hai_c_reset}\n" "$HAI_TEST_SKIP"
  echo "===================="

  [[ "$HAI_TEST_FAIL" -eq 0 ]]
}

# --- Setup / Teardown helpers ---

hai_test_setup_tmpdir() {
  HAI_TEST_TMPDIR="$(mktemp -d)"
}

hai_test_cleanup_tmpdir() {
  [[ -n "${HAI_TEST_TMPDIR:-}" && -d "$HAI_TEST_TMPDIR" ]] && rm -rf "$HAI_TEST_TMPDIR"
}
