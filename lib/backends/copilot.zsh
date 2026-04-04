# copilot.zsh — GitHub Copilot CLI fallback (text-only, no tool use)

__hai_call_copilot() {
  emulate -L zsh

  local prompt="$1"
  local response
  response=$(echo "$prompt" | copilot suggest -t shell 2>&1)

  local exit_code=$?
  if [[ $exit_code -ne 0 ]]; then
    jq -cn --arg msg "Copilot CLI error: $response" \
      '{ type: "error", content: $msg, tool: null }'
    return 1
  fi

  jq -cn --arg text "$response" '{ type: "text", content: $text, tool: null }'
}
