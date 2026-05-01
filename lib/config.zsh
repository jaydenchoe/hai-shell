# config.zsh — ~/.config/hai/config.yaml 경량 파서

# 기본값 설정
__hai_set_defaults() {
  : ${HAI_BACKEND:=""}
  : ${HAI_MODEL:=""}
  : ${HAI_MODE:="auto"}
  : ${HAI_CONFIG_DIR:="${XDG_CONFIG_HOME:-$HOME/.config}/hai"}
}

# config.yaml에서 key: value 형식을 파싱하여 HAI_ 변수에 설정
__hai_load_config() {
  local config_file="$HAI_CONFIG_DIR/config.yaml"
  [[ -f "$config_file" ]] || return 0

  local key value
  while IFS= read -r line || [[ -n "$line" ]]; do
    # 빈 줄, 주석 스킵
    [[ -z "$line" || "$line" == "#"* || "$line" == " "* ]] && continue

    key="${line%%:*}"
    value="${line#*:}"
    value="${value## }"

    # 키에 공백 제거
    key="${key// /}"
    # 값의 앞뒤 공백, 따옴표 제거
    value="${value## }"
    value="${value%% }"
    value="${value#\"}" ; value="${value%\"}"
    value="${value#\'}" ; value="${value%\'}"

    case "$key" in
      backend)   HAI_BACKEND="$value" ;;
      ollama_url) HAI_OLLAMA_URL="$value" ;;
      model)     HAI_MODEL="$value" ;;
      mode)      HAI_MODE="$value" ;;
    esac
  done < "$config_file"
}

# 설정 디렉토리가 없으면 생성하고 예제 config 생성
__hai_ensure_config_dir() {
  mkdir -p "$HAI_CONFIG_DIR"
  if [[ ! -f "$HAI_CONFIG_DIR/config.yaml" ]]; then
    cat > "$HAI_CONFIG_DIR/config.yaml" <<'YAML'
# hai-shell configuration
# backend: ollama | anthropic | openai | copilot
# leave empty to auto-detect based on available credentials/tools
backend: ""

# ollama_url: http://localhost:11434

# model: model name (leave empty for backend default)
model: ""

# mode: auto | shell
mode: auto
YAML
  fi
}
