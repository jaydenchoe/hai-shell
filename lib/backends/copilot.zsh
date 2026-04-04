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

  # Strip trailing usage stats (lines starting with blank line + "Total usage")
  local clean_response
  clean_response=$(echo "$response" | sed '/^$/,/^Total session time/d; /^API time/d; /^Total usage/d; /^Total code/d; /^Breakdown/d; /^ *claude-/d; /^ *gpt-/d; /^ *o[0-9]/d')

  jq -cn --arg text "$clean_response" '{ type: "text", content: $text, tool: null }'
}
