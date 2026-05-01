#!/usr/bin/env zsh
# test_classifier.zsh — Tests for lib/classifier.zsh (__hai_is_shell_command)

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/test_helpers.zsh"
source "$SCRIPT_DIR/../lib/classifier.zsh"

echo "=== Classifier Tests ==="

run_case() {
  local input="$1"
  local expected="$2"
  local label="$3"

  hai_test_begin "$label"
  __hai_is_shell_command "$input"
  assert_exit_code "$expected" $?
}

run_case "ls" 0 "ls -> shell command"
run_case "ls -la" 0 "ls -la -> shell command"
run_case "ls 실행해" 1 "ls 실행해 -> natural language"
run_case "grep hello file.txt" 0 "grep hello file.txt -> shell command"
run_case "ls 목록 보여줘" 1 "ls 목록 보여줘 -> natural language"
run_case "git status 확인해줘" 1 "git status 확인해줘 -> natural language"
run_case "git status" 0 "git status -> shell command"
run_case "git commit -m \"fix bug\"" 0 "git commit -m \"fix bug\" -> shell command"
run_case "디스크 용량 알려줘" 1 "디스크 용량 알려줘 -> natural language"
run_case "pwd" 0 "pwd -> shell command"
run_case "cat README.md" 0 "cat README.md -> shell command"
run_case "cat 읽어줘" 1 "cat 읽어줘 -> natural language"

hai_test_summary
