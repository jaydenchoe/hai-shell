#!/usr/bin/env bash
# hai-shell installer — zinit / oh-my-zsh / manual source

set -euo pipefail

HAI_REPO="https://github.com/jaehunchoe/hai-shell.git"
HAI_INSTALL_DIR="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/hai-shell"
HAI_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hai"

info()  { printf '\033[34m[hai]\033[0m %s\n' "$1"; }
error() { printf '\033[31m[hai]\033[0m %s\n' "$1" >&2; }

check_deps() {
  for cmd in curl jq git zsh; do
    if ! command -v "$cmd" &>/dev/null; then
      error "Required: $cmd is not installed."
      exit 1
    fi
  done
}

install_manual() {
  info "Installing to $HAI_INSTALL_DIR ..."
  if [[ -d "$HAI_INSTALL_DIR" ]]; then
    info "Updating existing installation..."
    git -C "$HAI_INSTALL_DIR" pull --ff-only
  else
    git clone "$HAI_REPO" "$HAI_INSTALL_DIR"
  fi

  info "Add this line to your .zshrc:"
  echo ""
  echo "  source \"$HAI_INSTALL_DIR/hai.plugin.zsh\""
  echo ""
}

install_zinit() {
  info "zinit detected. Add this to your .zshrc:"
  echo ""
  echo '  zinit light jaehunchoe/hai-shell'
  echo ""
}

install_ohmyzsh() {
  info "oh-my-zsh detected. Installing as custom plugin..."
  if [[ -d "$HAI_INSTALL_DIR" ]]; then
    git -C "$HAI_INSTALL_DIR" pull --ff-only
  else
    git clone "$HAI_REPO" "$HAI_INSTALL_DIR"
  fi
  info "Add 'hai-shell' to your plugins in .zshrc:"
  echo ""
  echo '  plugins=(... hai-shell)'
  echo ""
}

setup_config() {
  mkdir -p "$HAI_CONFIG_DIR"
  if [[ ! -f "$HAI_CONFIG_DIR/config.yaml" ]]; then
    cat > "$HAI_CONFIG_DIR/config.yaml" <<'YAML'
# hai-shell configuration
# backend: ollama | anthropic | openai | copilot
backend: ollama

# ollama_url: http://localhost:11434

# model: model name (leave empty for backend default)
model: ""

# mode: auto | shell
mode: auto
YAML
    info "Created config: $HAI_CONFIG_DIR/config.yaml"
  fi
}

main() {
  info "hai-shell installer"
  check_deps
  setup_config

  if [[ -n "${ZINIT+x}" ]] || [[ -n "${ZINIT_HOME+x}" ]]; then
    install_zinit
  elif [[ -d "${ZSH:-$HOME/.oh-my-zsh}" ]]; then
    install_ohmyzsh
  else
    install_manual
  fi

  info "Done! Restart your shell or run: exec zsh"
}

main "$@"
