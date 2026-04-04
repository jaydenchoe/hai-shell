# copilot-api.zsh — GitHub Copilot API direct curl (OpenAI-compatible, uses gh auth token)
# No extra cost: uses base models (gpt-4.1) included in Copilot subscription

HAI_COPILOT_API_URL="https://api.githubcopilot.com/chat/completions"
HAI_COPILOT_API_INTEGRATION="copilot-chat"
HAI_COPILOT_API_MODEL="${HAI_COPILOT_API_MODEL:-gpt-4.1}"
HAI_COPILOT_API_SYSTEM="You are a terminal assistant. Reply with ONLY the command and a one-line explanation. Maximum 2 lines total. No markdown, no lists, no extra text. Reply in the same language as the user."

__hai_get_copilot_token() {
  emulate -L zsh
  # gh auth token is fast (~10ms) and handles token refresh
  gh auth token 2>/dev/null
}

__hai_call_copilot_api() {
  emulate -L zsh

  local prompt="$1"
  local token
  token=$(__hai_get_copilot_token)

  if [[ -z "$token" ]]; then
    __hai_emit_error_json "GitHub CLI not authenticated. Run 'gh auth login' first."
    return 1
  fi

  local body
  body=$(jq -cn \
    --arg model "$HAI_COPILOT_API_MODEL" \
    --arg sys "$HAI_COPILOT_API_SYSTEM" \
    --arg prompt "$prompt" \
    '{
      model: $model,
      max_tokens: 200,
      messages: [
        { role: "system", content: $sys },
        { role: "user", content: $prompt }
      ]
    }')

  local response
  response=$(curl --fail-with-body -sS \
    -H "Authorization: Bearer $token" \
    -H "Content-Type: application/json" \
    -H "Copilot-Integration-Id: $HAI_COPILOT_API_INTEGRATION" \
    -d "$body" \
    "$HAI_COPILOT_API_URL" 2>&1)

  local exit_code=$?
  if [[ $exit_code -ne 0 ]]; then
    __hai_handle_api_error "$response" "$exit_code"
    return 1
  fi

  # OpenAI-compatible response parsing
  local finish_reason
  finish_reason=$(printf '%s' "$response" | jq -r '.choices[0].finish_reason // empty')

  if [[ -z "$finish_reason" ]]; then
    local err_msg
    err_msg=$(printf '%s' "$response" | jq -r '.error.message // "Unknown Copilot API error"')
    __hai_emit_error_json "$err_msg"
    return 1
  fi

  local text
  text=$(printf '%s' "$response" | jq -r '.choices[0].message.content // ""')
  jq -cn --arg text "$text" '{ type: "text", content: $text, tool: null }'
}
