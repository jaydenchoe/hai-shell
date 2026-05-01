# classifier.zsh — 입력 분류기. 셸 명령 vs 자연어를 판별

__hai_is_shell_command() {
  local input="$1"
  local first_token="${input%% *}"

  # 빈 입력은 셸에 위임
  [[ -z "$first_token" ]] && return 0

  # 파이프, 리다이렉션, 변수 할당 패턴은 셸 명령
  [[ "$input" == *"|"* ]] && return 0
  [[ "$input" == *">"* ]] && return 0
  [[ "$input" == *"<"* ]] && return 0
  [[ "$first_token" == *"="* ]] && return 0

  # sudo, env 등은 두 번째 토큰으로 판별
  if [[ "$first_token" == "sudo" || "$first_token" == "env" ]]; then
    local rest="${input#* }"
    local second_token="${rest%% *}"
    [[ -n "$second_token" ]] && command -v "$second_token" &>/dev/null && return 0
  fi

  # PATH 바이너리 또는 셸 빌트인
  if command -v "$first_token" &>/dev/null; then
    local rest="${input#* }"
    [[ "$rest" != "$first_token" ]] && [[ "$rest" = *[^[:ascii:]]* ]] && return 1

    # No args or args are all flags → shell
    if [[ "$first_token" == "$input" || -z "$rest" ]]; then
      return 0
    fi
    local all_flags=1
    local token
    for token in ${=rest}; do
      [[ "$token" != -* ]] && all_flags=0 && break
    done
    [[ $all_flags -eq 1 ]] && return 0

    # Keep standalone classifier tests safe when only classifier.zsh is sourced.
    if (( ! $+functions[__hai_classify_with_llm] )); then
      return 0
    fi

    # ASCII non-flag args present → ambiguous → ask LLM
    local llm_result
    llm_result="$(__hai_classify_with_llm "$input")"
    [[ "$llm_result" == "shell" ]] && return 0
    return 1
  fi

  # 셸 명령이 아님 → 자연어
  return 1
}
