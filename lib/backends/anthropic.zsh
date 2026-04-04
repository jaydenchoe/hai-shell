# anthropic.zsh — Anthropic Messages API backend with tool use support

__hai_call_anthropic() {
  emulate -L zsh

  local prompt="$1"
  local model="${HAI_MODEL:-claude-sonnet-4-20250514}"
  local tools_json
  tools_json=$(__hai_get_tools_json)

  local response
  response=$(curl --fail-with-body -sS \
    -H "x-api-key: $ANTHROPIC_API_KEY" \
    -H "anthropic-version: 2023-06-01" \
    -H "content-type: application/json" \
    -d "$(jq -n \
      --arg model "$model" \
      --arg prompt "$prompt" \
      --argjson tools "$tools_json" \
      '{
        model: $model,
        max_tokens: 4096,
        tools: $tools,
        messages: [{ role: "user", content: $prompt }]
      }')" \
    "https://api.anthropic.com/v1/messages" 2>&1)

  local exit_code=$?
  if [[ $exit_code -ne 0 ]]; then
    __hai_handle_api_error "$response" "$exit_code"
    return 1
  fi

  __hai_parse_anthropic_response "$response"
}

__hai_parse_anthropic_response() {
  emulate -L zsh

  local response="$1"
  local stop_reason
  stop_reason=$(jq -r '.stop_reason' <<< "$response")

  if [[ "$stop_reason" == "tool_use" ]]; then
    local tool_block
    tool_block=$(jq '.content[] | select(.type == "tool_use")' <<< "$response")
    local tool_name tool_input
    tool_name=$(jq -r '.name' <<< "$tool_block")
    tool_input=$(jq '.input' <<< "$tool_block")
    jq -n --arg name "$tool_name" --argjson input "$tool_input" \
      '{ type: "tool_use", content: "", tool: { name: $name, input: $input } }'
  else
    local text
    text=$(jq -r '.content[] | select(.type == "text") | .text' <<< "$response")
    jq -n --arg text "$text" '{ type: "text", content: $text, tool: null }'
  fi
}
