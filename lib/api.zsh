# api.zsh — backend detection, routing, and shared API error handling

# Load backend implementations from lib/backends when present.
if [[ -n "${HAI_ROOT:-}" ]]; then
  for _hai_backend_lib in "$HAI_ROOT"/lib/backends/*.zsh(N); do
    [[ -f "$_hai_backend_lib" ]] && source "$_hai_backend_lib"
  done
  unset _hai_backend_lib
fi

__hai_emit_error_json() {
  emulate -L zsh

  local message="${1:-Unknown error}"
  jq -cn --arg content "$message" \
    '{type: "error", content: $content, tool: null}'
}

__hai_detect_backend() {
  emulate -L zsh

  if [[ -n "${HAI_BACKEND:-}" ]]; then
    print -r -- "$HAI_BACKEND"
    return 0
  fi

  if command -v gh >/dev/null 2>&1 && gh auth token >/dev/null 2>&1; then
    print -r -- "copilot-api"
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

  if curl -sf http://localhost:11434/api/tags >/dev/null 2>&1; then
    print -r -- "ollama"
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
    copilot-api)
      handler="__hai_call_copilot_api"
      ;;
    copilot)
      handler="__hai_call_copilot"
      ;;
    ollama)
      handler="__hai_call_ollama"
      ;;
    none)
      __hai_emit_error_json \
        "No AI backend available. Set HAI_BACKEND, configure ANTHROPIC_API_KEY or OPENAI_API_KEY, install Copilot CLI, or run Ollama locally."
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
