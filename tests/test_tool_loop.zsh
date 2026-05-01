#!/usr/bin/env zsh
# test_tool_loop.zsh — multi-turn tool loop tests

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/test_helpers.zsh"

HAI_ROOT="$SCRIPT_DIR/.."
source "$HAI_ROOT/lib/tools.zsh"
source "$HAI_ROOT/lib/api.zsh"

functions[__hai_handle_tool_use_original]=$functions[__hai_handle_tool_use]

__hai_confirm() {
  return 0
}

__hai_detect_backend() {
  print -r -- "ollama"
}

__hai_call_ollama_with_messages() {
  emulate -L zsh

  local messages_json="$1"
  local call_count next_index
  call_count=$(find "$HAI_LOOP_TEST_LOG_DIR" -maxdepth 1 -name 'call-*.json' | wc -l | tr -d '[:space:]')
  next_index=$(( call_count + 1 ))

  printf '%s' "$messages_json" > "$HAI_LOOP_TEST_LOG_DIR/call-$next_index.json"

  if [[ ! -f "$HAI_LOOP_TEST_LOG_DIR/response-$next_index.json" ]]; then
    __hai_emit_error_json "Missing mock response #$next_index"
    return 1
  fi

  cat "$HAI_LOOP_TEST_LOG_DIR/response-$next_index.json"
}

hai_loop_test_setup() {
  HAI_LOOP_TEST_DIR="$(mktemp -d)"
  HAI_LOOP_TEST_LOG_DIR="$HAI_LOOP_TEST_DIR/mock"
  mkdir -p "$HAI_LOOP_TEST_LOG_DIR"
  functions[__hai_handle_tool_use]=$functions[__hai_handle_tool_use_original]
}

hai_loop_test_teardown() {
  rm -rf "$HAI_LOOP_TEST_DIR"
  unset HAI_LOOP_TEST_DIR HAI_LOOP_TEST_LOG_DIR
}

hai_loop_write_response() {
  local index="$1"
  local body="$2"
  printf '%s' "$body" > "$HAI_LOOP_TEST_LOG_DIR/response-$index.json"
}

test_simple_text_response() {
  local result rc first_call

  hai_loop_test_setup
  hai_loop_write_response 1 '{"type":"text","content":"plain reply","tool":null}'

  result="$(__hai_query_loop "hello")"
  rc=$?
  first_call="$(<"$HAI_LOOP_TEST_LOG_DIR/call-1.json")"

  hai_test_begin "query_loop: simple text response exits successfully"
  assert_exit_code 0 "$rc"

  hai_test_begin "query_loop: simple text response is preserved"
  assert_json_field "$result" '.content' "plain reply"

  hai_test_begin "query_loop: initial message array has system and user messages"
  assert_eq "2" "$(printf '%s' "$first_call" | jq -r 'length')"

  hai_test_begin "query_loop: initial system role is present"
  assert_eq "system" "$(printf '%s' "$first_call" | jq -r '.[0].role')"

  hai_test_begin "query_loop: initial user prompt is present"
  assert_eq "hello" "$(printf '%s' "$first_call" | jq -r '.[1].content')"

  hai_loop_test_teardown
}

test_tool_use_round_trip() {
  local result rc second_call

  hai_loop_test_setup
  hai_loop_write_response 1 '{"type":"tool_use","tool":{"name":"list_files","input":{"path":"/tmp"},"id":"call_123"},"content":null}'
  hai_loop_write_response 2 '{"type":"text","content":"done","tool":null}'
  __hai_handle_tool_use() {
    print -r -- "mocked tool result"
  }

  result="$(__hai_query_loop "list tmp")"
  rc=$?
  second_call="$(<"$HAI_LOOP_TEST_LOG_DIR/call-2.json")"

  hai_test_begin "query_loop: tool round-trip exits successfully"
  assert_exit_code 0 "$rc"

  hai_test_begin "query_loop: tool round-trip returns final text response"
  assert_json_field "$result" '.content' "done"

  hai_test_begin "query_loop: second request includes four messages"
  assert_eq "4" "$(printf '%s' "$second_call" | jq -r 'length')"

  hai_test_begin "query_loop: assistant tool call role is appended"
  assert_eq "assistant" "$(printf '%s' "$second_call" | jq -r '.[2].role')"

  hai_test_begin "query_loop: assistant tool call id is preserved"
  assert_eq "call_123" "$(printf '%s' "$second_call" | jq -r '.[2].tool_calls[0].id')"

  hai_test_begin "query_loop: assistant tool call arguments stay JSON-compatible"
  assert_eq "/tmp" "$(printf '%s' "$second_call" | jq -r '.[2].tool_calls[0].function.arguments | fromjson | .path')"

  hai_test_begin "query_loop: tool result message role is appended"
  assert_eq "tool" "$(printf '%s' "$second_call" | jq -r '.[3].role')"

  hai_test_begin "query_loop: tool result is fed back to the model"
  assert_eq "mocked tool result" "$(printf '%s' "$second_call" | jq -r '.[3].content')"

  hai_loop_test_teardown
}

test_max_turns_exceeded() {
  local result rc index

  hai_loop_test_setup
  for index in 1 2 3 4 5; do
    hai_loop_write_response "$index" '{"type":"tool_use","tool":{"name":"read_file","input":{"path":"/tmp/missing"},"id":"loop_call"},"content":null}'
  done
  __hai_handle_tool_use() {
    print -r -- "loop result"
  }

  result="$(__hai_query_loop "keep going")"
  rc=$?

  hai_test_begin "query_loop: max turn overflow exits with failure"
  assert_exit_code 1 "$rc"

  hai_test_begin "query_loop: max turn overflow returns error JSON"
  assert_json_field "$result" '.type' "error"

  hai_test_begin "query_loop: max turn overflow has clear message"
  assert_json_field "$result" '.content' "Tool loop exceeded max turns (5)"

  hai_loop_test_teardown
}

test_write_to_file_creates_file() {
  local target_path result rc second_call

  hai_loop_test_setup
  target_path="$HAI_LOOP_TEST_DIR/output.txt"
  hai_loop_write_response 1 "$(jq -cn --arg path "$target_path" --arg content "hello from loop" '{type:"tool_use", tool:{name:"write_to_file", input:{path:$path, content:$content}, id:"call_write"}, content:null}')"
  hai_loop_write_response 2 '{"type":"text","content":"created","tool":null}'

  result="$(__hai_query_loop "create a file")"
  rc=$?
  second_call="$(<"$HAI_LOOP_TEST_LOG_DIR/call-2.json")"

  hai_test_begin "query_loop: write_to_file flow exits successfully"
  assert_exit_code 0 "$rc"

  hai_test_begin "query_loop: write_to_file creates the target file"
  assert_true "target file exists" test -f "$target_path"

  hai_test_begin "query_loop: write_to_file persists the expected contents"
  assert_eq "hello from loop" "$(<"$target_path")"

  hai_test_begin "query_loop: write_to_file tool output is returned to the model"
  assert_contains "File written: $target_path" "$(printf '%s' "$second_call" | jq -r '.[3].content')"

  hai_test_begin "query_loop: write_to_file returns final text response"
  assert_json_field "$result" '.content' "created"

  hai_loop_test_teardown
}

test_list_files_returns_directory_listing() {
  local list_dir result rc second_call

  hai_loop_test_setup
  list_dir="$HAI_LOOP_TEST_DIR/listing"
  mkdir -p "$list_dir"
  touch "$list_dir/a.txt" "$list_dir/b.txt"
  hai_loop_write_response 1 "$(jq -cn --arg path "$list_dir" '{type:"tool_use", tool:{name:"list_files", input:{path:$path}, id:"call_list"}, content:null}')"
  hai_loop_write_response 2 '{"type":"text","content":"listed","tool":null}'

  result="$(__hai_query_loop "list files")"
  rc=$?
  second_call="$(<"$HAI_LOOP_TEST_LOG_DIR/call-2.json")"

  hai_test_begin "query_loop: list_files flow exits successfully"
  assert_exit_code 0 "$rc"

  hai_test_begin "query_loop: list_files includes a.txt in tool output"
  assert_contains "a.txt" "$(printf '%s' "$second_call" | jq -r '.[3].content')"

  hai_test_begin "query_loop: list_files includes b.txt in tool output"
  assert_contains "b.txt" "$(printf '%s' "$second_call" | jq -r '.[3].content')"

  hai_test_begin "query_loop: list_files returns final text response"
  assert_json_field "$result" '.content' "listed"

  hai_loop_test_teardown
}

echo "=== Tool Loop Tests ==="

test_simple_text_response
test_tool_use_round_trip
test_max_turns_exceeded
test_write_to_file_creates_file
test_list_files_returns_directory_listing

hai_test_summary
