# openai.zsh — OpenAI Chat Completions API backend with tool calling

__hai_call_openai() {
  emulate -L zsh

  local prompt="$1"
  local model="${HAI_MODEL:-gpt-4o}"
  local tools_json
  tools_json=$(__hai_get_openai_tools_json)

  local response
  response=$(curl --fail-with-body -sS \
    -H "Authorization: Bearer $OPENAI_API_KEY" \
    -H "Content-Type: application/json" \
    -d "$(jq -n \
      --arg model "$model" \
      --arg prompt "$prompt" \
      --argjson tools "$tools_json" \
      '{
        model: $model,
        messages: [{ role: "user", content: $prompt }],
        tools: $tools,
        tool_choice: "auto"
      }')" \
    "https://api.openai.com/v1/chat/completions" 2>&1)

  local exit_code=$?
  if [[ $exit_code -ne 0 ]]; then
    __hai_handle_api_error "$response" "$exit_code"
    return 1
  fi

  __hai_parse_openai_response "$response"
}

__hai_parse_openai_response() {
  emulate -L zsh

  local response="$1"
  local finish_reason
  finish_reason=$(jq -r '.choices[0].finish_reason' <<< "$response")

  if [[ "$finish_reason" == "tool_calls" ]]; then
    local tool_call
    tool_call=$(jq '.choices[0].message.tool_calls[0]' <<< "$response")
    local func_name func_args
    func_name=$(jq -r '.function.name' <<< "$tool_call")
    func_args=$(jq -r '.function.arguments | fromjson' <<< "$tool_call")
    jq -n --arg name "$func_name" --argjson input "$func_args" \
      '{ type: "tool_use", content: "", tool: { name: $name, input: $input } }'
  else
    local text
    text=$(jq -r '.choices[0].message.content' <<< "$response")
    jq -n --arg text "$text" '{ type: "text", content: $text, tool: null }'
  fi
}
