#!/usr/bin/env zsh
# test_history.zsh — conversation history tests

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/test_helpers.zsh"

HAI_ROOT="$SCRIPT_DIR/.."
source "$HAI_ROOT/lib/context.zsh"
source "$HAI_ROOT/lib/api.zsh"

__hai_detect_backend() {
  print -r -- "ollama"
}

__hai_handle_tool_use() {
  print -r -- "mock tool result"
}

__hai_call_ollama_with_messages() {
  emulate -L zsh

  local messages_json="$1"
  local call_count next_index
  call_count=$(find "$HAI_HISTORY_TEST_LOG_DIR" -maxdepth 1 -name 'call-*.json' | wc -l | tr -d '[:space:]')
  next_index=$(( call_count + 1 ))

  printf '%s' "$messages_json" > "$HAI_HISTORY_TEST_LOG_DIR/call-$next_index.json"

  if [[ ! -f "$HAI_HISTORY_TEST_LOG_DIR/response-$next_index.json" ]]; then
    __hai_emit_error_json "Missing mock response #$next_index"
    return 1
  fi

  cat "$HAI_HISTORY_TEST_LOG_DIR/response-$next_index.json"
}

history_test_setup() {
  HAI_HISTORY_TEST_DIR="$(mktemp -d)"
  HAI_HISTORY_TEST_LOG_DIR="$HAI_HISTORY_TEST_DIR/mock"
  mkdir -p "$HAI_HISTORY_TEST_LOG_DIR"
  HAI_HISTORY_TURNS=10
  __hai_history_clear >/dev/null
}

history_test_teardown() {
  __hai_history_clear >/dev/null
  rm -rf "$HAI_HISTORY_TEST_DIR"
  unset HAI_HISTORY_TEST_DIR HAI_HISTORY_TEST_LOG_DIR HAI_HISTORY_TURNS
}

history_write_response() {
  local index="$1"
  local body="$2"
  printf '%s' "$body" > "$HAI_HISTORY_TEST_LOG_DIR/response-$index.json"
}

echo "=== History Tests ==="

history_test_setup
hai_test_begin "history: initial value is empty array"
assert_eq "[]" "$_HAI_HISTORY_JSON"
history_test_teardown

history_test_setup
__hai_history_add_user "hello"
hai_test_begin "history: add_user sets length to one"
assert_eq "1" "$(printf '%s' "$_HAI_HISTORY_JSON" | jq -r 'length')"
history_test_teardown

history_test_setup
__hai_history_add_user "hello"
__hai_history_add_assistant "world"
hai_test_begin "history: add_assistant extends length to two"
assert_eq "2" "$(printf '%s' "$_HAI_HISTORY_JSON" | jq -r 'length')"
history_test_teardown

history_test_setup
__hai_history_add_user "hello"
__hai_history_add_assistant "world"
hai_test_begin "history: roles are stored as user then assistant"
assert_eq "user assistant" "$(printf '%s' "$_HAI_HISTORY_JSON" | jq -r '.[0].role + " " + .[1].role')"
history_test_teardown

history_test_setup
__hai_history_add_user "first prompt"
__hai_history_add_assistant "first reply"
hai_test_begin "history: content values are stored correctly"
assert_eq "first prompt|first reply" "$(printf '%s' "$_HAI_HISTORY_JSON" | jq -r '.[0].content + "|" + .[1].content')"
history_test_teardown

history_test_setup
__hai_history_add_user "hello"
__hai_history_clear >/dev/null
hai_test_begin "history: clear resets to empty array"
assert_eq "[]" "$_HAI_HISTORY_JSON"
history_test_teardown

history_test_setup
HAI_HISTORY_TURNS=1
__hai_history_add_user "u1"
__hai_history_add_assistant "a1"
__hai_history_add_user "u2"
__hai_history_add_assistant "a2"
__hai_history_add_user "u3"
__hai_history_add_assistant "a3"
__hai_history_trim
hai_test_begin "history: trim removes messages beyond configured turns"
assert_eq "u3|a3" "$(printf '%s' "$_HAI_HISTORY_JSON" | jq -r '.[0].content + "|" + .[1].content')"
history_test_teardown

history_test_setup
__hai_history_add_tool_exchange "call_1" "list_files" '{"path":"/tmp"}' "tool result"
hai_test_begin "history: tool exchange adds assistant and tool messages"
assert_eq "assistant tool" "$(printf '%s' "$_HAI_HISTORY_JSON" | jq -r '.[0].role + " " + .[1].role')"
history_test_teardown

history_test_setup
history_write_response 1 '{"type":"text","content":"first answer","tool":null}'
history_write_response 2 '{"type":"text","content":"second answer","tool":null}'
__hai_query_loop "first question" >/dev/null
__hai_query_loop "second question" >/dev/null
hai_test_begin "history: messages_json is assembled as system then prior history then current user"
assert_eq "system|user:first question|assistant:first answer|user:second question" "$(jq -r '[.[0].role, .[1].role + ":" + .[1].content, .[2].role + ":" + .[2].content, .[3].role + ":" + .[3].content] | join("|")' "$HAI_HISTORY_TEST_LOG_DIR/call-2.json")"
history_test_teardown

history_test_setup
history_write_response 1 '{"type":"text","content":"only answer","tool":null}'
__hai_query_loop "single question" >/dev/null
hai_test_begin "history: empty history produces system and user only"
assert_eq "2|system|user|single question" "$(jq -r 'length|tostring' "$HAI_HISTORY_TEST_LOG_DIR/call-1.json")|$(jq -r '.[0].role' "$HAI_HISTORY_TEST_LOG_DIR/call-1.json")|$(jq -r '.[1].role' "$HAI_HISTORY_TEST_LOG_DIR/call-1.json")|$(jq -r '.[1].content' "$HAI_HISTORY_TEST_LOG_DIR/call-1.json")"
history_test_teardown

history_test_setup
__hai_history_add_user "안녕하세요"
__hai_history_add_assistant "반갑습니다"
hai_test_begin "history: Korean content round-trips correctly"
assert_eq "안녕하세요|반갑습니다" "$(printf '%s' "$_HAI_HISTORY_JSON" | jq -r '.[0].content + "|" + .[1].content')"
history_test_teardown

history_test_setup
HAI_HISTORY_TURNS=2
__hai_history_add_user "u1"
__hai_history_add_assistant "a1"
__hai_history_add_user "u2"
__hai_history_add_assistant "a2"
__hai_history_add_user "u3"
__hai_history_add_assistant "a3"
__hai_history_trim
hai_test_begin "history: HAI_HISTORY_TURNS=2 trims to four messages"
assert_eq "4|u2|a2|u3|a3" "$(printf '%s' "$_HAI_HISTORY_JSON" | jq -r '[(length|tostring), .[0].content, .[1].content, .[2].content, .[3].content] | join("|")')"
history_test_teardown

hai_test_summary
