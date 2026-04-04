# mode.zsh — auto/shell 모드 전환 + Ctrl+Space 토글

__hai_init_mode() {
  : ${HAI_MODE:="auto"}
}

# Ctrl+Space로 모드 전환 (zle 위젯)
__hai_toggle_mode() {
  if [[ "$HAI_MODE" == "auto" ]]; then
    HAI_MODE="shell"
  else
    HAI_MODE="auto"
  fi
  zle reset-prompt
}
zle -N __hai_toggle_mode
bindkey '^ ' __hai_toggle_mode
