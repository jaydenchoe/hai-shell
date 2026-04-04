# copilot.zsh — GitHub Copilot CLI fallback (text-only, no tool use)

__hai_call_copilot() {
  emulate -L zsh

  local prompt="$1"
  local response
  response=$(copilot -p "$prompt" 2>&1)

  local exit_code=$?
  if [[ $exit_code -ne 0 ]]; then
    jq -cn --arg msg "Copilot CLI error: $response" \
      '{ type: "error", content: $msg, tool: null }'
    return 1
  fi

  # Strip trailing usage stats block (starts with "Total usage est:")
  local clean_response
  clean_response=$(echo "$response" | sed '/^Total usage est:/,$ d; /^API time spent:/,$ d')

  jq -cn --arg text "$clean_response" '{ type: "text", content: $text, tool: null }'
}
