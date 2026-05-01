__hai_spinner_start() {
  emulate -L zsh
  setopt LOCAL_OPTIONS NO_MONITOR NO_NOTIFY

  local -a frames=(
    "⠋" "⠙" "⠹" "⠸" "⠼"
    "⠴" "⠦" "⠧" "⠇" "⠏"
  )

  (
    emulate -L zsh
    local i=1

    while true; do
      printf '\r[hai] %s thinking...' "${frames[i]}" > /dev/tty
      sleep 0.1
      i=$(( (i % ${#frames}) + 1 ))
    done
  ) >/dev/null 2>&1 &

  _HAI_SPINNER_PID=$!
  disown "$_HAI_SPINNER_PID" 2>/dev/null || true
}

__hai_spinner_stop() {
  emulate -L zsh
  setopt LOCAL_OPTIONS NO_MONITOR NO_NOTIFY

  if [[ -n "${_HAI_SPINNER_PID:-}" ]]; then
    kill "$_HAI_SPINNER_PID" 2>/dev/null
    wait "$_HAI_SPINNER_PID" 2>/dev/null
    unset _HAI_SPINNER_PID
  fi

  printf '\r%*s\r' 24 '' > /dev/tty
}
