#!/usr/bin/env zsh
# test_classifier_llm.zsh — Tests for lib/classifier.zsh + lib/classifier_llm.zsh hybrid behavior

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/test_helpers.zsh"
source "$SCRIPT_DIR/../lib/classifier.zsh"
source "$SCRIPT_DIR/../lib/classifier_llm.zsh"

echo "=== Hybrid Classifier Tests ==="

typeset -g HAI_LLM_MOCK_RESULT=""
typeset -g HAI_LLM_MOCK_RESPONSE=""

hai_test_setup_tmpdir
trap 'hai_test_cleanup_tmpdir' EXIT

typeset -g HAI_LLM_CALLS_FILE="$HAI_TEST_TMPDIR/llm_calls"
typeset -g HAI_CURL_CALLS_FILE="$HAI_TEST_TMPDIR/curl_calls"
typeset -g HAI_LLM_OUTPUT_FILE="$HAI_TEST_TMPDIR/llm_output"

__hai_counter_reset() {
  emulate -L zsh
  local path="$1"
  print "0" >| "$path"
}

__hai_counter_inc() {
  emulate -L zsh
  local path="$1"
  local value=0
  [[ -f "$path" ]] && value="$(<"$path")"
  print "$(( value + 1 ))" >| "$path"
}

__hai_counter_get() {
  emulate -L zsh
  local path="$1"
  [[ -f "$path" ]] && print -r -- "$(<"$path")" || print "0"
}

__hai_reset_mocks() {
  emulate -L zsh
  HAI_LLM_CLASSIFY=1
  HAI_LLM_MOCK_RESULT=""
  HAI_LLM_MOCK_RESPONSE=""
  __hai_counter_reset "$HAI_LLM_CALLS_FILE"
  __hai_counter_reset "$HAI_CURL_CALLS_FILE"
  : >| "$HAI_LLM_OUTPUT_FILE"
  source "$SCRIPT_DIR/../lib/classifier_llm.zsh"
}

curl() {
  emulate -L zsh
  if [[ "$*" == *"/api/tags"* ]]; then
    return 0
  fi
  __hai_counter_inc "$HAI_CURL_CALLS_FILE"
  print -r -- "${HAI_LLM_MOCK_RESPONSE:-}"
}

python() {
  emulate -L zsh
  return 0
}

run_llm_case() {
  emulate -L zsh
  local label="$1"
  local expected="$2"
  local expected_curl_calls="$3"
  local input="$4"

  hai_test_begin "$label"
  local actual
  __hai_classify_with_llm "$input" >| "$HAI_LLM_OUTPUT_FILE"
  actual="$(<"$HAI_LLM_OUTPUT_FILE")"
  if [[ "$actual" != "$expected" ]]; then
    hai_test_fail "expected: '$expected', got: '$actual'"
    return
  fi
  local curl_calls
  curl_calls="$(__hai_counter_get "$HAI_CURL_CALLS_FILE")"
  if [[ "$curl_calls" -ne "$expected_curl_calls" ]]; then
    hai_test_fail "expected curl calls $expected_curl_calls, got $curl_calls"
    return
  fi
  hai_test_pass
}

run_classifier_case() {
  emulate -L zsh
  local label="$1"
  local input="$2"
  local expected_exit="$3"
  local expected_calls="$4"
  local expected_result="$5"

  __hai_classify_with_llm() {
    emulate -L zsh
    __hai_counter_inc "$HAI_LLM_CALLS_FILE"
    print -- "$HAI_LLM_MOCK_RESULT"
  }

  hai_test_begin "$label"
  __hai_is_shell_command "$input"
  local exit_code=$?

  if [[ "$exit_code" -ne "$expected_exit" ]]; then
    hai_test_fail "expected exit code $expected_exit, got $exit_code"
    return
  fi
  local llm_calls
  llm_calls="$(__hai_counter_get "$HAI_LLM_CALLS_FILE")"
  if [[ "$llm_calls" -ne "$expected_calls" ]]; then
    hai_test_fail "expected LLM calls $expected_calls, got $llm_calls"
    return
  fi
  if [[ "$expected_calls" -gt 0 && "$HAI_LLM_MOCK_RESULT" != "$expected_result" ]]; then
    hai_test_fail "expected mock result '$expected_result', got '$HAI_LLM_MOCK_RESULT'"
    return
  fi
  hai_test_pass
}

__hai_reset_mocks
HAI_LLM_CLASSIFY=0
run_llm_case "1. HAI_LLM_CLASSIFY=0 returns shell without API calls" "shell" 0 "python run.py"

__hai_reset_mocks
HAI_LLM_MOCK_RESPONSE='{"choices":[{"message":{"content":"natural"}}]}'
run_llm_case "2. LLM natural response stays natural" "natural" 1 "python run.py"

__hai_reset_mocks
HAI_LLM_MOCK_RESPONSE='{"choices":[{"message":{"content":"shell"}}]}'
run_llm_case "3. LLM shell response stays shell" "shell" 1 "python run.py"

__hai_reset_mocks
HAI_LLM_MOCK_RESPONSE='{"choices":[{"message":{"content":"Natural"}}]}'
run_llm_case "4. LLM uppercase Natural normalizes to natural" "natural" 1 "python run.py"

__hai_reset_mocks
HAI_LLM_MOCK_RESPONSE='{"choices":[{"message":{"content":""}}]}'
run_llm_case "5. Empty LLM response falls back to shell" "shell" 1 "python run.py"

__hai_reset_mocks
HAI_LLM_MOCK_RESULT="natural"
run_classifier_case "6. ls -la bypasses LLM because args are flags" "ls -la" 0 0 "natural"

__hai_reset_mocks
HAI_LLM_MOCK_RESULT="natural"
run_classifier_case "7. ls bypasses LLM because there are no args" "ls" 0 0 "natural"

__hai_reset_mocks
HAI_LLM_MOCK_RESULT="shell"
run_classifier_case "8. python run.py is ambiguous and calls LLM" "python run.py" 0 1 "shell"

__hai_reset_mocks
HAI_LLM_MOCK_RESULT="natural"
run_classifier_case "9. git log file.txt is ambiguous and can become natural" "git log file.txt" 1 1 "natural"

__hai_reset_mocks
HAI_LLM_MOCK_RESULT="shell"
run_classifier_case "10. cat README is ambiguous and calls LLM" "cat README" 0 1 "shell"

__hai_reset_mocks
HAI_LLM_MOCK_RESULT="shell"
run_classifier_case "11. Korean input stays natural upstream and bypasses LLM" "ls 실행해" 1 0 "shell"

hai_test_summary
