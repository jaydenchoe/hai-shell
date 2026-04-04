# hai.plugin.zsh — hai-shell ZSH AI plugin entrypoint
# oh-my-zsh / zinit / manual source 호환

HAI_ROOT="${0:A:h}"
HAI_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hai"

# lib/*.zsh를 알파벳 순으로 source (config → classifier → mode → prompt 순)
for _hai_lib in "$HAI_ROOT"/lib/*.zsh; do
  [[ -f "$_hai_lib" ]] && source "$_hai_lib"
done
unset _hai_lib

# 설정 로드
__hai_set_defaults
__hai_ensure_config_dir
__hai_load_config

# 모드 시스템 초기화
__hai_init_mode

# 프롬프트 훅 등록
__hai_init_prompt

# hai 메인 명령어
hai() {
  local input="$*"

  if [[ -z "$input" ]]; then
    echo "Usage: hai \"your question\""
    echo "  Current mode: $HAI_MODE"
    echo "  Toggle mode: Ctrl+Space"
    return 0
  fi

  # AI 쿼리 호출
  local response
  response="$(__hai_query "$input")"
  local rc=$?

  if [[ $rc -ne 0 ]]; then
    printf '\033[31mError: %s\033[0m\n' "$(printf '%s' "$response" | jq -r '.content // "Unknown error"' 2>/dev/null || echo "$response")"
    return 1
  fi

  local type
  type="$(printf '%s' "$response" | jq -r '.type' 2>/dev/null)"

  case "$type" in
    text)
      printf '%s' "$response" | jq -r '.content'
      ;;
    tool_use)
      local tool_name tool_input
      tool_name="$(printf '%s' "$response" | jq -r '.tool.name')"
      tool_input="$(echo "$response" | jq -c '.tool.input')"
      __hai_handle_tool_use "$tool_name" "$tool_input"
      ;;
    error)
      printf '\033[31m%s\033[0m\n' "$(printf '%s' "$response" | jq -r '.content')"
      return 1
      ;;
    *)
      echo "$response"
      ;;
  esac
}

# auto 모드 accept-line 위젯: 입력을 분류 후 라우팅
__hai_accept_line() {
  local input="$BUFFER"

  # shell 모드이거나 빈 입력이면 그대로 실행
  if [[ "$HAI_MODE" == "shell" || -z "$input" ]]; then
    zle .accept-line
    return
  fi

  # auto 모드: 셸 명령이면 그대로, 아니면 AI 라우팅
  if __hai_is_shell_command "$input"; then
    zle .accept-line
  else
    BUFFER="hai $input"
    zle .accept-line
  fi
}
zle -N accept-line __hai_accept_line
