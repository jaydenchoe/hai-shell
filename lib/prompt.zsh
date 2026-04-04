# prompt.zsh — Starship 호환 모드 표시 (precmd 훅)

__hai_init_prompt() {
  autoload -Uz add-zsh-hook
  add-zsh-hook precmd __hai_precmd
}

# precmd 훅: 환경변수로 현재 모드를 노출 (Starship custom module에서 읽음)
__hai_precmd() {
  export HAI_PROMPT_MODE="$HAI_MODE"
}
