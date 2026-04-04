#!/usr/bin/env zsh
# test_classifier.zsh — Tests for lib/classifier.zsh (__hai_is_shell_command)

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/test_helpers.zsh"
source "$SCRIPT_DIR/../lib/classifier.zsh"

echo "=== Classifier Tests ==="

# --- Shell commands (should return 0) ---

hai_test_begin "recognizes common binary (ls)"
__hai_is_shell_command "ls -la"
assert_exit_code 0 $?

hai_test_begin "recognizes binary with path args (grep)"
__hai_is_shell_command "grep -r pattern ."
assert_exit_code 0 $?

hai_test_begin "recognizes shell builtin (cd)"
__hai_is_shell_command "cd /tmp"
assert_exit_code 0 $?

hai_test_begin "recognizes pipe as shell command"
__hai_is_shell_command "cat file.txt | grep hello"
assert_exit_code 0 $?

hai_test_begin "recognizes output redirect as shell command"
__hai_is_shell_command "echo hello > output.txt"
assert_exit_code 0 $?

hai_test_begin "recognizes input redirect as shell command"
__hai_is_shell_command "sort < input.txt"
assert_exit_code 0 $?

hai_test_begin "recognizes variable assignment as shell command"
__hai_is_shell_command "FOO=bar"
assert_exit_code 0 $?

hai_test_begin "recognizes sudo command"
__hai_is_shell_command "sudo ls /root"
assert_exit_code 0 $?

hai_test_begin "recognizes env command"
__hai_is_shell_command "env ls"
assert_exit_code 0 $?

hai_test_begin "recognizes empty input as shell (passthrough)"
__hai_is_shell_command ""
assert_exit_code 0 $?

hai_test_begin "recognizes git as shell command"
__hai_is_shell_command "git status"
assert_exit_code 0 $?

# --- Natural language (should return 1) ---

hai_test_begin "detects natural language question"
__hai_is_shell_command "how do I list files"
assert_exit_code 1 $?

hai_test_begin "detects Korean natural language"
__hai_is_shell_command "이 에러 왜 나"
assert_exit_code 1 $?

hai_test_begin "detects English question"
__hai_is_shell_command "explain the disk usage"
assert_exit_code 1 $?

hai_test_begin "detects unknown first token"
__hai_is_shell_command "xyznonexistent something"
assert_exit_code 1 $?

hai_test_begin "detects please-style request"
__hai_is_shell_command "please show me the logs"
assert_exit_code 1 $?

# --- Summary ---

hai_test_summary
