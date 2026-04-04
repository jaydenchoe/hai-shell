#!/usr/bin/env zsh
# test_api_mock.zsh — API module tests with mock responses (no real API calls)

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/test_helpers.zsh"

# Source all lib modules with minimal init
HAI_ROOT="$SCRIPT_DIR/.."
HAI_CONFIG_DIR="$(mktemp -d)"
source "$HAI_ROOT/lib/config.zsh"
source "$HAI_ROOT/lib/tools.zsh"
source "$HAI_ROOT/lib/api.zsh"

echo "=== API Mock Tests ==="

# ============================================================
# Test: __hai_detect_backend — environment variable detection
# ============================================================

hai_test_begin "detect_backend: returns anthropic when ANTHROPIC_API_KEY set"
(
  unset HAI_BACKEND OPENAI_API_KEY
  ANTHROPIC_API_KEY="test-key"
  local result="$(__hai_detect_backend)"
  [[ "$result" == "anthropic" ]]
)
assert_exit_code 0 $?

hai_test_begin "detect_backend: returns openai when OPENAI_API_KEY set (no Anthropic)"
(
  unset HAI_BACKEND ANTHROPIC_API_KEY
  OPENAI_API_KEY="test-key"
  local result="$(__hai_detect_backend)"
  [[ "$result" == "openai" ]]
)
assert_exit_code 0 $?

hai_test_begin "detect_backend: HAI_BACKEND overrides env detection"
(
  HAI_BACKEND="ollama"
  ANTHROPIC_API_KEY="test-key"
  local result="$(__hai_detect_backend)"
  [[ "$result" == "ollama" ]]
)
assert_exit_code 0 $?

hai_test_begin "detect_backend: returns none when nothing available"
(
  unset HAI_BACKEND ANTHROPIC_API_KEY OPENAI_API_KEY
  # Override copilot and ollama detection
  command() { return 1; }
  curl() { return 1; }
  local result="$(__hai_detect_backend)"
  [[ "$result" == "none" ]]
)
assert_exit_code 0 $?

# ============================================================
# Test: __hai_query — error when no backend
# ============================================================

hai_test_begin "query: returns error JSON when no backend available"
(
  unset HAI_BACKEND ANTHROPIC_API_KEY OPENAI_API_KEY
  command() { return 1; }
  curl() { return 1; }
  local result="$(__hai_query "hello")"
  local type="$(echo "$result" | jq -r '.type')"
  [[ "$type" == "error" ]]
)
assert_exit_code 0 $?

hai_test_begin "query: error JSON contains helpful message"
(
  unset HAI_BACKEND ANTHROPIC_API_KEY OPENAI_API_KEY
  command() { return 1; }
  curl() { return 1; }
  local result="$(__hai_query "hello")"
  local content="$(echo "$result" | jq -r '.content')"
  [[ "$content" == *"No AI backend"* ]]
)
assert_exit_code 0 $?

hai_test_begin "query: returns error for unsupported backend"
(
  HAI_BACKEND="unsupported_backend_xyz"
  local result="$(__hai_query "hello")"
  local type="$(echo "$result" | jq -r '.type')"
  [[ "$type" == "error" ]]
)
assert_exit_code 0 $?

# ============================================================
# Test: __hai_parse_anthropic_response — response parsing
# ============================================================

hai_test_begin "parse_anthropic: text response"
local mock_text_response='{
  "stop_reason": "end_turn",
  "content": [{ "type": "text", "text": "Hello, world!" }]
}'
local parsed="$(__hai_parse_anthropic_response "$mock_text_response")"
assert_json_field "$parsed" '.type' "text"

hai_test_begin "parse_anthropic: text content value"
assert_json_field "$parsed" '.content' "Hello, world!"

hai_test_begin "parse_anthropic: tool_use response"
local mock_tool_response='{
  "stop_reason": "tool_use",
  "content": [
    { "type": "text", "text": "Let me run that." },
    { "type": "tool_use", "name": "execute_command", "input": { "command": "ls -la" } }
  ]
}'
local parsed_tool="$(__hai_parse_anthropic_response "$mock_tool_response")"
assert_json_field "$parsed_tool" '.type' "tool_use"

hai_test_begin "parse_anthropic: tool name extracted"
assert_json_field "$parsed_tool" '.tool.name' "execute_command"

hai_test_begin "parse_anthropic: tool input extracted"
assert_json_field "$parsed_tool" '.tool.input.command' "ls -la"

# ============================================================
# Test: __hai_parse_openai_response — response parsing
# ============================================================

hai_test_begin "parse_openai: text response"
local mock_openai_text='{
  "choices": [{
    "finish_reason": "stop",
    "message": { "content": "Hi there!", "role": "assistant" }
  }]
}'
local parsed_oai="$(__hai_parse_openai_response "$mock_openai_text")"
assert_json_field "$parsed_oai" '.type' "text"

hai_test_begin "parse_openai: text content value"
assert_json_field "$parsed_oai" '.content' "Hi there!"

hai_test_begin "parse_openai: tool_calls response"
local mock_openai_tool='{
  "choices": [{
    "finish_reason": "tool_calls",
    "message": {
      "content": null,
      "tool_calls": [{
        "id": "call_abc123",
        "type": "function",
        "function": {
          "name": "execute_command",
          "arguments": "{\"command\": \"df -h\"}"
        }
      }]
    }
  }]
}'
local parsed_oai_tool="$(__hai_parse_openai_response "$mock_openai_tool")"
assert_json_field "$parsed_oai_tool" '.type' "tool_use"

hai_test_begin "parse_openai: tool name extracted"
assert_json_field "$parsed_oai_tool" '.tool.name' "execute_command"

hai_test_begin "parse_openai: tool args extracted"
assert_json_field "$parsed_oai_tool" '.tool.input.command' "df -h"

# ============================================================
# Test: __hai_emit_error_json — error format
# ============================================================

hai_test_begin "emit_error_json: produces valid JSON"
local err="$(__hai_emit_error_json "test error")"
assert_json_field "$err" '.type' "error"

hai_test_begin "emit_error_json: contains message"
assert_json_field "$err" '.content' "test error"

hai_test_begin "emit_error_json: tool is null"
assert_json_field "$err" '.tool' "null"

# ============================================================
# Test: __hai_handle_api_error — error classification
# ============================================================

hai_test_begin "handle_api_error: network error (exit code 7)"
local net_err="$(__hai_handle_api_error "" "7")"
assert_json_field "$net_err" '.type' "error"

hai_test_begin "handle_api_error: network error message"
assert_contains "Network" "$(echo "$net_err" | jq -r '.content')"

hai_test_begin "handle_api_error: authentication error"
local auth_err_response='{"error":{"type":"authentication_error","message":"Invalid API key"}}'
local auth_err="$(__hai_handle_api_error "$auth_err_response" "22")"
assert_contains "Invalid API key" "$(echo "$auth_err" | jq -r '.content')"

hai_test_begin "handle_api_error: rate limit error"
local rate_response='{"error":{"type":"rate_limit_error","message":"Too many requests"}}'
local rate_err="$(__hai_handle_api_error "$rate_response" "22")"
assert_contains "Rate limit" "$(echo "$rate_err" | jq -r '.content')"

# ============================================================
# Test: __hai_get_tools_json — tool definitions
# ============================================================

hai_test_begin "tools_json: is valid JSON array"
local tools="$(__hai_get_tools_json)"
local tool_count="$(echo "$tools" | jq 'length')"
assert_eq "3" "$tool_count" "should have 3 tools"

hai_test_begin "tools_json: has execute_command"
local has_exec="$(echo "$tools" | jq '[.[] | select(.name == "execute_command")] | length')"
assert_eq "1" "$has_exec"

hai_test_begin "tools_json: has edit_file with old_text/new_text"
local edit_tool="$(echo "$tools" | jq '.[] | select(.name == "edit_file")')"
local has_old="$(echo "$edit_tool" | jq '.input_schema.properties | has("old_text")')"
local has_new="$(echo "$edit_tool" | jq '.input_schema.properties | has("new_text")')"
assert_eq "true" "$has_old"

hai_test_begin "tools_json: edit_file has new_text"
assert_eq "true" "$has_new"

# ============================================================
# Test: __hai_get_openai_functions_json — OpenAI format
# ============================================================

hai_test_begin "openai_tools_json: is valid JSON array"
local oai_tools="$(__hai_get_openai_tools_json)"
local oai_tool_count="$(echo "$oai_tools" | jq 'length')"
assert_eq "3" "$oai_tool_count" "should have 3 tools"

hai_test_begin "openai_tools_json: uses tools format with type=function"
local has_type="$(echo "$oai_tools" | jq '.[0].type')"
assert_eq '"function"' "$has_type"

hai_test_begin "openai_tools_json: function has parameters field"
local has_params="$(echo "$oai_tools" | jq '.[0].function | has("parameters")')"
assert_eq "true" "$has_params"

# --- Cleanup ---
rm -rf "$HAI_CONFIG_DIR"

# --- Summary ---
hai_test_summary
