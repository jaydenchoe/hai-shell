# ollama.zsh — Ollama local model backend (text-only, no tool use)

__hai_call_ollama() {
  emulate -L zsh

  local prompt="$1"
  local model="${HAI_MODEL:-llama3}"

  local response
  response=$(curl --fail-with-body -sS \
    -d "$(jq -n --arg model "$model" --arg prompt "$prompt" \
      '{ model: $model, prompt: $prompt, stream: false }')" \
    "http://localhost:11434/api/generate" 2>&1)

  local exit_code=$?
  if [[ $exit_code -ne 0 ]]; then
    jq -cn '{ type: "error", content: "Ollama connection failed. Ensure ollama serve is running.", tool: null }'
    return 1
  fi

  local text
  text=$(jq -r '.response' <<< "$response")
  jq -cn --arg text "$text" '{ type: "text", content: $text, tool: null }'
}
