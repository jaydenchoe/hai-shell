# api.zsh — backend detection, routing, and shared API error handling

# Load backend implementations from lib/backends when present.
if [[ -n "${HAI_ROOT:-}" ]]; then
  for _hai_backend_lib in "$HAI_ROOT"/lib/backends/*.zsh(N); do
    [[ -f "$_hai_backend_lib" ]] && source "$_hai_backend_lib"
  done
  unset _hai_backend_lib
fi

if ! typeset -f __hai_build_system_prompt >/dev/null 2>&1; then
  if [[ -n "${HAI_ROOT:-}" && -f "$HAI_ROOT/lib/context.zsh" ]]; then
    source "$HAI_ROOT/lib/context.zsh"
  fi
fi

__hai_emit_error_json() {
  emulate -L zsh

  local message="${1:-Unknown error}"
  jq -cn --arg content "$message" \
    '{type: "error", content: $content, tool: null}' 2>/dev/null
}

_HAI_LAST_RESPONSE=''

__hai_store_and_emit() {
  emulate -L zsh

  local payload="$1"
  local rc="${2:-0}"
  _HAI_LAST_RESPONSE="$payload"
  print -r -- "$payload"
  return "$rc"
}

__hai_store_error() {
  emulate -L zsh

  local payload
  payload="$(__hai_emit_error_json "$1")"
  __hai_store_and_emit "$payload" 1
}

__hai_detect_backend() {
  emulate -L zsh

  if [[ -n "${HAI_BACKEND:-}" ]]; then
    print -r -- "$HAI_BACKEND"
    return 0
  fi

  if curl -sf "${HAI_OLLAMA_URL:-http://localhost:11434}/api/tags" >/dev/null 2>&1; then
    print -r -- "ollama"
    return 0
  fi

  if [[ -n "${ANTHROPIC_API_KEY:-}" ]]; then
    print -r -- "anthropic"
    return 0
  fi

  if [[ -n "${OPENAI_API_KEY:-}" ]]; then
    print -r -- "openai"
    return 0
  fi

  if command -v copilot >/dev/null 2>&1; then
    print -r -- "copilot"
    return 0
  fi

  print -r -- "none"
}

__hai_query() {
  emulate -L zsh

  local prompt="$1"
  local backend
  local handler

  backend="$(__hai_detect_backend)"

  case "$backend" in
    anthropic)
      handler="__hai_call_anthropic"
      ;;
    openai)
      handler="__hai_call_openai"
      ;;
    copilot)
      handler="__hai_call_copilot"
      ;;
    ollama)
      handler="__hai_call_ollama"
      ;;
    none)
      __hai_emit_error_json \
        "No AI backend available. Set HAI_BACKEND, run Ollama locally, configure ANTHROPIC_API_KEY or OPENAI_API_KEY, or install Copilot CLI."
      return 1
      ;;
    *)
      __hai_emit_error_json "Unsupported backend: $backend"
      return 1
      ;;
  esac

  if ! typeset -f "$handler" >/dev/null 2>&1; then
    __hai_emit_error_json "Backend '$backend' is selected, but its implementation is not loaded."
    return 1
  fi

  "$handler" "$prompt"
}

__hai_query_loop() {
  emulate -L zsh

  local prompt="$1"
  local backend messages_handler
  local response response_rc
  _HAI_LAST_RESPONSE=''
  backend="$(__hai_detect_backend)"
  messages_handler="__hai_call_${backend//-/_}_with_messages"

  if ! typeset -f "$messages_handler" >/dev/null 2>&1; then
    response="$(__hai_query "$prompt")"
    response_rc=$?
    __hai_store_and_emit "$response" "$response_rc"
    return "$response_rc"
  fi

  if ! command -v jq >/dev/null 2>&1; then
    __hai_store_error "jq is required for multi-turn tool use."
    return 1
  fi

  if ! typeset -f __hai_handle_tool_use >/dev/null 2>&1; then
    __hai_store_error "Tool handler is not loaded."
    return 1
  fi

  if ! typeset -f __hai_build_system_prompt >/dev/null 2>&1; then
    __hai_store_error "Context helpers are not loaded."
    return 1
  fi

  local system_prompt
  system_prompt="$(__hai_build_system_prompt)"

  local history_json
  history_json="$(__hai_history_json_or_empty "${_HAI_HISTORY_JSON:-[]}")"
  local messages_json
  messages_json=$(jq -cn \
    --arg sys "$system_prompt" \
    --argjson history "$history_json" \
    --arg user_prompt "$prompt" \
    '[{role: "system", content: $sys}] + $history + [{role: "user", content: $user_prompt}]' 2>/dev/null) || {
      __hai_store_error "Failed to build message list."
      return 1
    }

  local max_turns=5
  local turn
  local response_type text_content
  local tool_name tool_input tool_call_id tool_result
  local turn_history_json='[]'
  local turn_user_recorded=0
  local saved_history_json candidate_turn_history build_rc merged_history_json
  for (( turn = 1; turn <= max_turns; turn++ )); do
    response="$($messages_handler "$messages_json")"
    response_rc=$?
    if [[ $response_rc -ne 0 ]]; then
      __hai_store_and_emit "$response" 1
      return 1
    fi

    response_type=$(printf '%s' "$response" | jq -r '.type // empty' 2>/dev/null)

    case "$response_type" in
      text)
        text_content=$(printf '%s' "$response" | jq -r '.content // empty' 2>/dev/null)

        saved_history_json="$(__hai_history_json_or_empty "${_HAI_HISTORY_JSON:-[]}")"
        candidate_turn_history="$(__hai_history_json_or_empty "$turn_history_json")"
        build_rc=0

        _HAI_HISTORY_JSON="$candidate_turn_history"
        if (( ! turn_user_recorded )); then
          __hai_history_add_user "$prompt" || build_rc=$?
        fi
        if (( build_rc == 0 )); then
          __hai_history_add_assistant "$text_content" || build_rc=$?
        fi
        candidate_turn_history="$_HAI_HISTORY_JSON"
        _HAI_HISTORY_JSON="$saved_history_json"

        if (( build_rc == 0 )); then
          merged_history_json=$(jq -cn \
            --argjson history "$saved_history_json" \
            --argjson turn "$candidate_turn_history" \
            '$history + $turn' 2>/dev/null)
          if [[ $? -eq 0 && -n "$merged_history_json" ]]; then
            _HAI_HISTORY_JSON="$merged_history_json"
            __hai_history_trim >/dev/null 2>&1 || true
          else
            _HAI_HISTORY_JSON="$saved_history_json"
          fi
        fi

        __hai_store_and_emit "$response" 0
        return 0
        ;;
      tool_use)
        tool_name=$(printf '%s' "$response" | jq -r '.tool.name // empty' 2>/dev/null)
        tool_input=$(printf '%s' "$response" | jq -c '.tool.input // {}' 2>/dev/null)
        tool_call_id=$(printf '%s' "$response" | jq -r '.tool.id // empty' 2>/dev/null)
        [[ -z "$tool_input" ]] && tool_input='{}'

        if [[ -z "$tool_name" || -z "$tool_call_id" ]]; then
          __hai_store_error "Incomplete tool call received from model."
          return 1
        fi

        tool_result="$(__hai_handle_tool_use "$tool_name" "$tool_input" 2>&1)"

        messages_json=$(jq -cn \
          --argjson messages "$messages_json" \
          --arg tool_call_id "$tool_call_id" \
          --arg tool_name "$tool_name" \
          --argjson tool_input "$tool_input" \
          --arg tool_result "$tool_result" \
          '$messages + [
            {
              role: "assistant",
              content: null,
              tool_calls: [
                {
                  id: $tool_call_id,
                  type: "function",
                  function: {
                    name: $tool_name,
                    arguments: ($tool_input | tostring)
                  }
                }
              ]
            },
            {
              role: "tool",
              tool_call_id: $tool_call_id,
              content: $tool_result
            }
          ]' 2>/dev/null) || {
            __hai_store_error "Failed to append tool messages."
            return 1
          }

        saved_history_json="$(__hai_history_json_or_empty "${_HAI_HISTORY_JSON:-[]}")"
        candidate_turn_history="$(__hai_history_json_or_empty "$turn_history_json")"
        build_rc=0

        _HAI_HISTORY_JSON="$candidate_turn_history"
        if (( ! turn_user_recorded )); then
          __hai_history_add_user "$prompt" || build_rc=$?
        fi
        if (( build_rc == 0 )); then
          __hai_history_add_tool_exchange "$tool_call_id" "$tool_name" "$tool_input" "$tool_result" || build_rc=$?
        fi
        candidate_turn_history="$_HAI_HISTORY_JSON"
        _HAI_HISTORY_JSON="$saved_history_json"

        if (( build_rc == 0 )); then
          turn_history_json="$candidate_turn_history"
          turn_user_recorded=1
        fi
        ;;
      *)
        __hai_store_and_emit "$response" 1
        return 1
        ;;
    esac
  done

  __hai_store_error "Tool loop exceeded max turns (5)"
  return 1
}

__hai_handle_api_error() {
  emulate -L zsh

  local response="$1"
  local exit_code="${2:-0}"
  local error_type error_message

  if [[ "$exit_code" == "7" ]]; then
    __hai_emit_error_json "Network error: unable to reach the API endpoint."
    return 0
  fi

  error_type="$(
    jq -r '.error.type // empty' <<< "$response" 2>/dev/null
  )"
  error_message="$(
    jq -r '.error.message // empty' <<< "$response" 2>/dev/null
  )"

  case "$error_type" in
    authentication_error)
      __hai_emit_error_json "Invalid API key. Check your backend credentials and try again."
      ;;
    rate_limit_error)
      __hai_emit_error_json "Rate limit exceeded. Please wait and try again."
      ;;
    *)
      if [[ -n "$error_message" ]]; then
        __hai_emit_error_json "API error: $error_message"
      else
        __hai_emit_error_json "API error: request failed."
      fi
      ;;
  esac
}
