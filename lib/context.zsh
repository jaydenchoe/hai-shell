# context.zsh — 환경 컨텍스트 수집 및 시스템 프롬프트 조립

# OS 정보: 세션 내 불변이므로 source 시 1회만 수집
_HAI_CTX_OS="$(uname -sr)"

# 베이스 시스템 프롬프트 (백엔드 독립)
HAI_BASE_SYSTEM_PROMPT="${HAI_BASE_SYSTEM_PROMPT:-You are a terminal assistant. Be concise. Answer directly without asking follow-up questions unless absolutely necessary. No explanations unless asked. Terminal-style short responses only. When the user asks you to create, read, or list files, use the appropriate tools. Reply in the same language as the user.}"

__hai_collect_context() {
  emulate -L zsh

  local ctx=""
  ctx+="os: $_HAI_CTX_OS\n"
  ctx+="user: $USER\n"
  ctx+="host: ${HOST%%.*}\n"
  ctx+="shell: zsh $ZSH_VERSION\n"
  ctx+="cwd: $PWD\n"
  ctx+="datetime: $(print -P '%D{%Y-%m-%d %H:%M %Z}')\n"

  # git 정보 (조건부, .git 있을 때만)
  if [[ -d .git ]] || git rev-parse --is-inside-work-tree &>/dev/null; then
    local branch
    branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
    [[ -n "$branch" ]] && ctx+="git_branch: $branch\n"

    local status_output
    status_output=$(git status --short --branch --no-ahead-behind 2>/dev/null | head -20)
    if [[ -n "$status_output" ]]; then
      ctx+="git_status: |\n"
      while IFS= read -r line; do
        ctx+="  $line\n"
      done <<< "$status_output"
    fi

    local remote
    remote=$(git remote get-url origin 2>/dev/null)
    [[ -n "$remote" ]] && ctx+="git_remote: $remote\n"
  fi

  # Python 가상환경 (조건부)
  [[ -n "${VIRTUAL_ENV:-}" ]] && ctx+="virtualenv: $VIRTUAL_ENV\n"
  [[ -n "${CONDA_DEFAULT_ENV:-}" ]] && ctx+="conda_env: $CONDA_DEFAULT_ENV\n"

  printf '%b' "$ctx"
}

__hai_build_system_prompt() {
  emulate -L zsh

  local context
  context="$(__hai_collect_context)"
  printf '%s\n\n<environment>\n%s</environment>' "$HAI_BASE_SYSTEM_PROMPT" "$context"
}

__hai_history_json_or_empty() {
  emulate -L zsh

  local history_json="${1:-${_HAI_HISTORY_JSON:-}}"
  local normalized_history

  if [[ -z "$history_json" ]]; then
    print -r -- '[]'
    return 0
  fi

  if ! command -v jq >/dev/null 2>&1; then
    print -r -- '[]'
    return 0
  fi

  normalized_history=$(printf '%s' "$history_json" | jq -c 'if type == "array" then . else [] end' 2>/dev/null) || normalized_history='[]'
  print -r -- "${normalized_history:-[]}"
}

# 대화 히스토리 (JSON array, 전역 유지)
_HAI_HISTORY_JSON="$(__hai_history_json_or_empty "${_HAI_HISTORY_JSON:-[]}")"

# 히스토리 최대 유지 턴 수 (user+assistant 쌍 기준)
: ${HAI_HISTORY_TURNS:=10}

# 히스토리에 user 메시지 추가
__hai_history_add_user() {
  emulate -L zsh
  local content="$1"
  local history_json next_history
  history_json="$(__hai_history_json_or_empty)"
  next_history=$(jq -cn \
    --argjson history "$history_json" \
    --arg content "$content" \
    '$history + [{role: "user", content: $content}]' 2>/dev/null) || return 1
  _HAI_HISTORY_JSON="$next_history"
}

# 히스토리에 assistant 메시지 추가 (텍스트 응답)
__hai_history_add_assistant() {
  emulate -L zsh
  local content="$1"
  local history_json next_history
  history_json="$(__hai_history_json_or_empty)"
  next_history=$(jq -cn \
    --argjson history "$history_json" \
    --arg content "$content" \
    '$history + [{role: "assistant", content: $content}]' 2>/dev/null) || return 1
  _HAI_HISTORY_JSON="$next_history"
}

# 히스토리에 tool use 관련 메시지 추가
__hai_history_add_tool_exchange() {
  emulate -L zsh
  local tool_call_id="$1"
  local tool_name="$2"
  local tool_input_json="$3"
  local tool_result="$4"
  local history_json next_history
  history_json="$(__hai_history_json_or_empty)"
  next_history=$(jq -cn \
    --argjson history "$history_json" \
    --arg id "$tool_call_id" \
    --arg name "$tool_name" \
    --argjson input "$tool_input_json" \
    --arg result "$tool_result" \
    '$history + [
      {
        role: "assistant",
        content: null,
        tool_calls: [{
          id: $id,
          type: "function",
          function: {name: $name, arguments: ($input | tostring)}
        }]
      },
      {
        role: "tool",
        tool_call_id: $id,
        content: $result
      }
    ]' 2>/dev/null) || return 1
  _HAI_HISTORY_JSON="$next_history"
}

# 히스토리 초기화
__hai_history_clear() {
  emulate -L zsh
  _HAI_HISTORY_JSON='[]'
  print "[hai] Conversation history cleared."
}

# 히스토리를 HAI_HISTORY_TURNS 기준으로 trim
__hai_history_trim() {
  emulate -L zsh
  local max_messages=$(( HAI_HISTORY_TURNS * 2 ))
  local history_json count next_history
  history_json="$(__hai_history_json_or_empty)"
  count=$(printf '%s' "$history_json" | jq 'length' 2>/dev/null) || return 1
  if (( count > max_messages )); then
    next_history=$(printf '%s' "$history_json" | jq -c ".[-${max_messages}:]" 2>/dev/null) || return 1
    _HAI_HISTORY_JSON="$next_history"
  else
    _HAI_HISTORY_JSON="$history_json"
  fi
}
