# classifier_llm.zsh — LLM-based classifier (fallback layer for hybrid classifier)
# Only called for ambiguous inputs. Modify only this file to improve the algorithm.

: ${HAI_LLM_CLASSIFY:=1}
: ${HAI_LLM_CLASSIFY_MODEL:=gemma4:e4b}
: ${HAI_LLM_CLASSIFY_API_URL:=${HAI_OLLAMA_URL:-http://localhost:11434}/v1/chat/completions}

__hai_classify_with_llm() {
  emulate -L zsh
  local input="$1"

  # Disabled: conservative fallback
  [[ "${HAI_LLM_CLASSIFY:-1}" == "0" ]] && print "shell" && return 0

  if ! command -v jq >/dev/null 2>&1; then
    print "shell"
    return 0
  fi

  if ! curl -sf "${HAI_OLLAMA_URL:-http://localhost:11434}/api/tags" >/dev/null 2>&1; then
    print "shell"
    return 0
  fi

  local system_prompt
  system_prompt=$'You classify raw terminal input.\nRespond with exactly one word: shell or natural.\nPrefer shell unless the input clearly addresses an assistant in conversational language.\nTreat command names followed by files, paths, revisions, branch names, search strings, or other bare arguments as shell.'

  local user_prompt
  user_prompt=$'Classify this terminal input.\n\nInput:\n'"$input"

  local body
  body=$(jq -cn \
    --arg model "$HAI_LLM_CLASSIFY_MODEL" \
    --arg system "$system_prompt" \
    --arg prompt "$user_prompt" \
    '{
      model: $model,
      temperature: 0,
      max_tokens: 5,
      messages: [
        {role: "system", content: $system},
        {role: "user", content: $prompt}
      ]
    }')

  local response
  response=$(curl -sS \
    -H "Content-Type: application/json" \
    -d "$body" \
    "$HAI_LLM_CLASSIFY_API_URL" 2>/dev/null)

  local answer normalized
  answer=$(printf '%s' "$response" | jq -r '
    .choices[0].message.content // "" |
    if type == "string" then
      .
    else
      map(.text // .content // "") | join(" ")
    end
  ' 2>/dev/null)

  normalized="${answer:l}"
  normalized="${normalized//[^a-z]/ }"

  local -a words
  words=(${=normalized})

  case "${words[1]:-}" in
    natural) print "natural" ;;
    shell)   print "shell"   ;;
    *)       print "shell"   ;;
  esac
}
