---
name: zsh-plugin-dev
description: "ZSH 플러그인 개발 패턴과 컨벤션을 제공하는 스킬. hai-shell의 ZSH 플러그인 구조, 함수 네이밍, sourcing 메커니즘, 키바인딩, precmd 훅, Starship 호환성을 다룬다. ZSH 플러그인을 작성하거나 수정할 때 반드시 이 스킬을 참조할 것."
---

# ZSH Plugin Development — hai-shell 컨벤션

hai-shell ZSH 플러그인 개발 시 따르는 구조와 패턴.

## 프로젝트 파일 구조

```
hai-shell/
├── hai.plugin.zsh          # 엔트리포인트. oh-my-zsh/zinit 호환
├── lib/
│   ├── classifier.zsh      # 입력 분류기 (is_shell_command)
│   ├── mode.zsh            # auto/shell 모드 관리
│   ├── config.zsh          # ~/.config/hai/config.yaml 파서
│   ├── prompt.zsh          # 모드 표시 (Starship 호환)
│   ├── api.zsh             # AI 백엔드 라우터
│   ├── tools.zsh           # tool use 핸들러
│   └── backends/
│       ├── anthropic.zsh   # Anthropic Messages API
│       ├── openai.zsh      # OpenAI Chat Completions
│       ├── copilot.zsh     # GitHub Copilot CLI fallback
│       └── ollama.zsh      # Ollama 로컬 모델
├── tests/
│   ├── test_helpers.zsh    # assert 함수들
│   ├── test_classifier.zsh
│   ├── test_api_mock.zsh
│   └── test_integration.zsh
├── docs/
│   └── PRD.md
├── install.sh              # 설치 스크립트
└── README.md
```

## 함수 네이밍 컨벤션

| 범위 | 접두사 | 예시 |
|------|--------|------|
| 내부 함수 | `__hai_` | `__hai_classify_input`, `__hai_call_api` |
| 사용자 명령 | `hai` | `hai` (유일한 public 함수) |
| 글로벌 변수 | `HAI_` | `HAI_MODE`, `HAI_BACKEND`, `HAI_CONFIG_DIR` |
| 로컬 변수 | `local` 키워드 | `local response`, `local exit_code` |

## 엔트리포인트 패턴

`hai.plugin.zsh`는 다른 파일을 source하는 로더 역할만 수행한다:

```zsh
# hai.plugin.zsh
HAI_ROOT="${0:A:h}"
HAI_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hai"

# 지연 로딩: 함수 정의만 source, 초기화는 첫 호출 시
for _hai_lib in "$HAI_ROOT"/lib/*.zsh; do
  source "$_hai_lib"
done
unset _hai_lib
```

## 입력 분류기 패턴

`command -v`로 PATH에 있는 바이너리인지 확인한다. 첫 번째 토큰(단어)만 검사:

```zsh
__hai_is_shell_command() {
  local first_token="${1%% *}"
  # 빈 입력, 파이프, 리다이렉션, 변수 할당은 셸 명령
  [[ -z "$first_token" ]] && return 0
  [[ "$first_token" == *"|"* || "$first_token" == *">"* || "$first_token" == *"="* ]] && return 0
  # PATH에 있는 바이너리 또는 셸 빌트인이면 셸 명령
  command -v "$first_token" &>/dev/null
}
```

## 모드 전환 패턴

ZSH의 `zle` 위젯으로 Ctrl+Space 키바인딩 구현:

```zsh
__hai_toggle_mode() {
  if [[ "$HAI_MODE" == "auto" ]]; then
    HAI_MODE="shell"
  else
    HAI_MODE="auto"
  fi
  zle reset-prompt
}
zle -N __hai_toggle_mode
bindkey '^ ' __hai_toggle_mode  # Ctrl+Space
```

## Starship 호환 프롬프트

Starship이 `PROMPT`/`RPROMPT`를 관리하므로 직접 덮어쓰지 않는다. 대신 Starship의 `custom` 모듈 또는 환경변수를 활용:

```zsh
# precmd 훅에서 환경변수만 설정
__hai_precmd() {
  export HAI_PROMPT_MODE="$HAI_MODE"
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd __hai_precmd
```

Starship 설정 (`~/.config/starship.toml`)에서 이 변수를 읽도록 안내:
```toml
[custom.hai]
command = "echo $HAI_PROMPT_MODE"
when = '[[ -n "$HAI_PROMPT_MODE" ]]'
format = "[$output]($style) "
style = "bold purple"
```

## 설정 파일 파싱

순수 셸로 YAML을 완전히 파싱하는 건 비현실적이다. 단순 key-value만 지원하는 경량 파서를 사용:

```zsh
__hai_load_config() {
  local config_file="$HAI_CONFIG_DIR/config.yaml"
  [[ -f "$config_file" ]] || return 0
  while IFS=': ' read -r key value; do
    [[ "$key" == "#"* || -z "$key" ]] && continue
    key="${key// /}"
    value="${value#\"}" ; value="${value%\"}"  # 따옴표 제거
    case "$key" in
      backend)   HAI_BACKEND="$value" ;;
      model)     HAI_MODEL="$value" ;;
      mode)      HAI_MODE="$value" ;;
    esac
  done < "$config_file"
}
```

## 사용자 확인 패턴

AI가 셸 명령 실행을 제안할 때 반드시 사용자 확인:

```zsh
__hai_confirm() {
  local cmd="$1"
  printf '\033[33m▶ %s\033[0m\n' "$cmd"
  printf '[실행(y) / 취소(n) / 수정(e)] '
  read -r choice
  case "$choice" in
    y|Y) eval "$cmd" ;;
    e|E) vared -p "$ " cmd && eval "$cmd" ;;
    *)   echo "취소됨" ;;
  esac
}
```
