# ollama.zsh — Ollama local model backend (OpenAI-compatible, local HTTP API)

HAI_OLLAMA_URL="${HAI_OLLAMA_URL:-http://localhost:11434}"
HAI_OLLAMA_API_URL="${HAI_OLLAMA_URL}/v1/chat/completions"
HAI_OLLAMA_MODEL="${HAI_MODEL:-gemma4:e4b}"

__hai_call_ollama_with_messages() {
  emulate -L zsh

  local messages_json="$1"

  if ! command -v jq >/dev/null 2>&1; then
    __hai_emit_error_json "jq is required for Ollama requests."
    return 1
  fi

  if ! typeset -f __hai_get_openai_tools_json >/dev/null 2>&1; then
    if [[ -n "${HAI_ROOT:-}" && -f "$HAI_ROOT/lib/tools.zsh" ]]; then
      source "$HAI_ROOT/lib/tools.zsh"
    fi
  fi

  if ! typeset -f __hai_get_openai_tools_json >/dev/null 2>&1; then
    __hai_emit_error_json "Tool definitions are not loaded."
    return 1
  fi

  local tools_json
  tools_json=$(__hai_get_openai_tools_json)

  local body
  body=$(jq -cn \
    --arg model "$HAI_OLLAMA_MODEL" \
    --argjson messages "$messages_json" \
    --argjson tools "$tools_json" \
    '{
      model: $model,
      messages: $messages,
      tools: $tools
    }' 2>/dev/null) || {
      __hai_emit_error_json "Failed to build Ollama request body."
      return 1
    }

  local raw_response response_body http_status curl_rc
  raw_response=$(curl -sS \
    -w $'\n%{http_code}' \
    -H "Content-Type: application/json" \
    -d "$body" \
    "$HAI_OLLAMA_API_URL" 2>/dev/null)
  curl_rc=$?

  http_status="${raw_response##*$'\n'}"
  response_body="${raw_response%$'\n'*}"

  if [[ "${HAI_DEBUG:-0}" == "1" ]]; then
    print -u2 -- "[hai][debug] HTTP $http_status"
    print -u2 -r -- "[hai][debug] $response_body"
  fi

  if (( curl_rc == 7 )); then
    __hai_emit_error_json "Ollama connection failed. Run 'ollama serve' first."
    return 1
  fi

  if [[ -z "$response_body" ]]; then
    __hai_emit_error_json "Network error: no response from Ollama."
    return 1
  fi

  if (( http_status == 403 )); then
    __hai_emit_error_json "Rate limit exceeded. Please wait a moment and try again."
    return 1
  fi

  if (( http_status < 200 || http_status >= 300 )); then
    local err_msg
    err_msg=$(printf '%s' "$response_body" | jq -r '.error.message // .error // .message // empty' 2>/dev/null)
    if (( http_status == 404 )) && [[ "$err_msg" == *"model"* && "$err_msg" == *"not found"* ]]; then
      __hai_emit_error_json "Ollama model '$HAI_OLLAMA_MODEL' not found. Run 'ollama pull $HAI_OLLAMA_MODEL' first."
    elif [[ -n "$err_msg" ]]; then
      __hai_emit_error_json "Ollama error (HTTP $http_status): $err_msg"
    else
      __hai_emit_error_json "Ollama request failed with HTTP $http_status."
    fi
    return 1
  fi

  # OpenAI-compatible response parsing
  local finish_reason
  finish_reason=$(printf '%s' "$response_body" | jq -r '.choices[0].finish_reason // empty' 2>/dev/null)

  if [[ -z "$finish_reason" ]]; then
    local err_msg
    err_msg=$(printf '%s' "$response_body" | jq -r '.error.message // .error // empty' 2>/dev/null)
    if [[ -n "$err_msg" ]]; then
      __hai_emit_error_json "$err_msg"
    else
      __hai_emit_error_json "Malformed Ollama response: missing finish_reason."
    fi
    return 1
  fi

  case "$finish_reason" in
    tool_calls)
      local tool_name tool_args tool_call_id
      tool_name=$(printf '%s' "$response_body" | jq -r '.choices[0].message.tool_calls[0].function.name // empty' 2>/dev/null)
      tool_args=$(printf '%s' "$response_body" | jq -c '
        (.choices[0].message.tool_calls[0].function.arguments // "{}") |
        if type == "string" then (fromjson? // {}) else . end
      ' 2>/dev/null)
      tool_call_id=$(printf '%s' "$response_body" | jq -r '.choices[0].message.tool_calls[0].id // empty' 2>/dev/null)
      [[ -z "$tool_args" ]] && tool_args='{}'

      if [[ -z "$tool_name" || -z "$tool_call_id" ]]; then
        __hai_emit_error_json "Ollama returned an incomplete tool call."
        return 1
      fi

      jq -cn \
        --arg name "$tool_name" \
        --arg id "$tool_call_id" \
        --argjson input "$tool_args" \
        '{type: "tool_use", tool: {name: $name, input: $input, id: $id}, content: null}' 2>/dev/null
      ;;
    stop)
      local text
      text=$(printf '%s' "$response_body" | jq -r '.choices[0].message.content // ""' 2>/dev/null)
      jq -cn --arg text "$text" '{ type: "text", content: $text, tool: null }' 2>/dev/null
      ;;
    *)
      __hai_emit_error_json "Unsupported Ollama finish_reason: $finish_reason"
      return 1
      ;;
  esac
}

__hai_call_ollama() {
  emulate -L zsh

  if ! command -v jq >/dev/null 2>&1; then
    __hai_emit_error_json "jq is required for Ollama requests."
    return 1
  fi

  local prompt="$1"
  if ! typeset -f __hai_build_system_prompt >/dev/null 2>&1; then
    if [[ -n "${HAI_ROOT:-}" && -f "$HAI_ROOT/lib/context.zsh" ]]; then
      source "$HAI_ROOT/lib/context.zsh"
    fi
  fi

  if ! typeset -f __hai_build_system_prompt >/dev/null 2>&1; then
    __hai_emit_error_json "Context helpers are not loaded."
    return 1
  fi

  local system_prompt
  system_prompt="$(__hai_build_system_prompt)"

  local messages_json
  messages_json=$(jq -cn \
    --arg sys "$system_prompt" \
    --arg prompt "$prompt" \
    '[
      {role: "system", content: $sys},
      {role: "user", content: $prompt}
    ]' 2>/dev/null) || {
      __hai_emit_error_json "Failed to build Ollama request messages."
      return 1
    }

  __hai_call_ollama_with_messages "$messages_json"
}
