#!/usr/bin/env zsh
# test_integration.zsh — End-to-end integration tests for hai-shell
# Tests the full flow: config → classify → route → parse → handle
# No real API calls — uses mock backends

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/test_helpers.zsh"

# --- Setup: source all modules ---
HAI_ROOT="$SCRIPT_DIR/.."
hai_test_setup_tmpdir
HAI_CONFIG_DIR="$HAI_TEST_TMPDIR/config"
mkdir -p "$HAI_CONFIG_DIR"

# Source all lib files (same order as hai.plugin.zsh)
for _hai_lib in "$HAI_ROOT"/lib/*.zsh; do
  [[ -f "$_hai_lib" ]] && source "$_hai_lib"
done
unset _hai_lib

echo "=== Integration Tests ==="

# ============================================================
# Test: Config loading end-to-end
# ============================================================

hai_test_begin "config: set_defaults initializes HAI_MODE"
unset HAI_MODE
__hai_set_defaults
assert_eq "auto" "$HAI_MODE"

hai_test_begin "config: load_config reads from file"
cat > "$HAI_CONFIG_DIR/config.yaml" <<'EOF'
backend: openai
model: gpt-4o
mode: shell
EOF
unset HAI_BACKEND HAI_MODEL HAI_MODE
__hai_set_defaults
__hai_load_config
assert_eq "openai" "$HAI_BACKEND"

hai_test_begin "config: model loaded from file"
assert_eq "gpt-4o" "$HAI_MODEL"

hai_test_begin "config: mode loaded from file"
assert_eq "shell" "$HAI_MODE"

hai_test_begin "config: handles colon without space"
cat > "$HAI_CONFIG_DIR/config.yaml" <<'EOF'
backend:anthropic
model:claude-sonnet-4-20250514
mode:auto
EOF
unset HAI_BACKEND HAI_MODEL HAI_MODE
__hai_set_defaults
__hai_load_config
assert_eq "anthropic" "$HAI_BACKEND"

hai_test_begin "config: ensure_config_dir creates example"
rm -rf "$HAI_CONFIG_DIR"
__hai_ensure_config_dir
assert_true "config.yaml exists" test -f "$HAI_CONFIG_DIR/config.yaml"

hai_test_begin "config: ensure_config_dir recreates if dir exists but file missing"
rm -f "$HAI_CONFIG_DIR/config.yaml"
__hai_ensure_config_dir
assert_true "config.yaml recreated" test -f "$HAI_CONFIG_DIR/config.yaml"

# ============================================================
# Test: Classifier → Router integration
# ============================================================

hai_test_begin "classify+route: shell command not sent to AI"
local shell_input="ls -la"
if __hai_is_shell_command "$shell_input"; then
  hai_test_pass
else
  hai_test_fail "ls -la should be classified as shell command"
fi

hai_test_begin "classify+route: natural language triggers AI path"
local nl_input="explain this error"
if ! __hai_is_shell_command "$nl_input"; then
  hai_test_pass
else
  hai_test_fail "'explain this error' should NOT be classified as shell command"
fi

# ============================================================
# Test: Mock backend → response parsing → tool handling
# ============================================================

# Mock a full Anthropic text response flow
hai_test_begin "e2e: Anthropic text response parsed correctly"
local mock_anthropic_text='{
  "stop_reason": "end_turn",
  "content": [{ "type": "text", "text": "Use ls -la to list files." }]
}'
local result="$(__hai_parse_anthropic_response "$mock_anthropic_text")"
assert_json_field "$result" '.type' "text"

hai_test_begin "e2e: Anthropic text content preserved"
assert_json_field "$result" '.content' "Use ls -la to list files."

# Mock a full Anthropic tool_use response flow
hai_test_begin "e2e: Anthropic tool_use → read_file handled"
local mock_tool_resp='{
  "stop_reason": "tool_use",
  "content": [
    { "type": "tool_use", "name": "read_file", "input": { "path": "/etc/hostname" } }
  ]
}'
local tool_result="$(__hai_parse_anthropic_response "$mock_tool_resp")"
assert_json_field "$tool_result" '.tool.name' "read_file"

hai_test_begin "e2e: Anthropic tool_use → edit_file fields"
local mock_edit_resp='{
  "stop_reason": "tool_use",
  "content": [
    {
      "type": "tool_use",
      "name": "edit_file",
      "input": { "path": "/tmp/test.txt", "old_text": "foo", "new_text": "bar" }
    }
  ]
}'
local edit_result="$(__hai_parse_anthropic_response "$mock_edit_resp")"
assert_json_field "$edit_result" '.tool.name' "edit_file"

hai_test_begin "e2e: edit_file old_text/new_text extracted"
assert_json_field "$edit_result" '.tool.input.old_text' "foo"

# Mock OpenAI function_call → normalized response
hai_test_begin "e2e: OpenAI tool_calls normalized to tool_use"
local mock_oai='{
  "choices": [{
    "finish_reason": "tool_calls",
    "message": {
      "content": null,
      "tool_calls": [{
        "id": "call_xyz",
        "type": "function",
        "function": { "name": "execute_command", "arguments": "{\"command\":\"pwd\"}" }
      }]
    }
  }]
}'
local oai_result="$(__hai_parse_openai_response "$mock_oai")"
assert_json_field "$oai_result" '.type' "tool_use"

hai_test_begin "e2e: OpenAI response matches Anthropic format"
assert_json_field "$oai_result" '.tool.name' "execute_command"

hai_test_begin "e2e: OpenAI tool input extracted"
assert_json_field "$oai_result" '.tool.input.command' "pwd"

# ============================================================
# Test: __hai_handle_tool_use — read_file / edit_file
# ============================================================

hai_test_begin "tool_use: read_file reads existing file"
local test_file="$HAI_TEST_TMPDIR/read_test.txt"
echo "hello world" > "$test_file"
local read_output="$(__hai_handle_tool_use "read_file" "{\"path\":\"$test_file\"}")"
assert_contains "hello world" "$read_output"

hai_test_begin "tool_use: read_file reports missing file"
local missing_output="$(__hai_handle_tool_use "read_file" '{"path":"/nonexistent/file.txt"}')"
assert_contains "File not found" "$missing_output"

hai_test_begin "tool_use: edit_file replaces text"
local edit_test_file="$HAI_TEST_TMPDIR/edit_test.txt"
echo "old_value=hello" > "$edit_test_file"
# Mock __hai_confirm to auto-approve
__hai_confirm() { return 0; }
__hai_handle_tool_use "edit_file" "{\"path\":\"$edit_test_file\",\"old_text\":\"old_value\",\"new_text\":\"new_value\"}" >/dev/null 2>&1
local edit_content="$(cat "$edit_test_file")"
assert_contains "new_value" "$edit_content"

hai_test_begin "tool_use: edit_file reports missing file"
local edit_missing="$(__hai_handle_tool_use "edit_file" '{"path":"/nonexistent/file.txt","old_text":"a","new_text":"b"}')"
assert_contains "File not found" "$edit_missing"

hai_test_begin "tool_use: unknown tool returns error"
local unknown_output="$(__hai_handle_tool_use "nonexistent_tool" '{}')"
assert_contains "Unknown tool" "$unknown_output"

# ============================================================
# Test: Error JSON format consistency
# ============================================================

hai_test_begin "error format: all error responses have type=error"
local err1="$(__hai_emit_error_json "test")"
local err2="$(__hai_handle_api_error "" "7")"
local err3="$(__hai_handle_api_error '{"error":{"type":"authentication_error","message":"bad key"}}' "22")"
assert_json_field "$err1" '.type' "error"

hai_test_begin "error format: network error has type=error"
assert_json_field "$err2" '.type' "error"

hai_test_begin "error format: auth error has type=error"
assert_json_field "$err3" '.type' "error"

hai_test_begin "error format: all errors have tool=null"
local t1="$(echo "$err1" | jq -r '.tool')"
local t2="$(echo "$err2" | jq -r '.tool')"
local t3="$(echo "$err3" | jq -r '.tool')"
assert_eq "null" "$t1"

hai_test_begin "error format: network error tool=null"
assert_eq "null" "$t2"

hai_test_begin "error format: auth error tool=null"
assert_eq "null" "$t3"

# ============================================================
# Test: Tool JSON schema consistency across backends
# ============================================================

hai_test_begin "schema: Anthropic and OpenAI define same tool names"
local anthropic_names="$(__hai_get_tools_json | jq -r '[.[].name] | sort | join(",")')"
local openai_names="$(__hai_get_openai_tools_json | jq -r '[.[].function.name] | sort | join(",")')"
assert_eq "$anthropic_names" "$openai_names"

hai_test_begin "schema: both have execute_command, read_file, edit_file"
assert_eq "edit_file,execute_command,read_file" "$anthropic_names"

# --- Cleanup ---
hai_test_cleanup_tmpdir

# --- Summary ---
hai_test_summary
