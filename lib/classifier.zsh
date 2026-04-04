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
  command -v "$first_token" &>/dev/null && return 0

  # 셸 명령이 아님 → 자연어
  return 1
}