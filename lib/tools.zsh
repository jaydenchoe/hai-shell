# tools.zsh — Tool definitions and tool use handler

__hai_get_tools_json() {
  cat <<'TOOLS'
[
  {
    "name": "execute_command",
    "description": "Execute a shell command. Requires user confirmation.",
    "input_schema": {
      "type": "object",
      "properties": {
        "command": { "type": "string", "description": "Shell command to execute" }
      },
      "required": ["command"]
    }
  },
  {
    "name": "read_file",
    "description": "Read file contents.",
    "input_schema": {
      "type": "object",
      "properties": {
        "path": { "type": "string" }
      },
      "required": ["path"]
    }
  },
  {
    "name": "edit_file",
    "description": "Edit a file by replacing text.",
    "input_schema": {
      "type": "object",
      "properties": {
        "path": { "type": "string" },
        "old_text": { "type": "string" },
        "new_text": { "type": "string" }
      },
      "required": ["path", "old_text", "new_text"]
    }
  }
]
TOOLS
}

__hai_get_openai_tools_json() {
  cat <<'TOOLS'
[
  {
    "type": "function",
    "function": {
      "name": "execute_command",
      "description": "Execute a shell command",
      "parameters": {
        "type": "object",
        "properties": {
          "command": { "type": "string", "description": "Shell command to execute" }
        },
        "required": ["command"]
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "read_file",
      "description": "Read file contents",
      "parameters": {
        "type": "object",
        "properties": {
          "path": { "type": "string" }
        },
        "required": ["path"]
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "edit_file",
      "description": "Edit a file by replacing text",
      "parameters": {
        "type": "object",
        "properties": {
          "path": { "type": "string" },
          "old_text": { "type": "string" },
          "new_text": { "type": "string" }
        },
        "required": ["path", "old_text", "new_text"]
      }
    }
  }
]
TOOLS
}

__hai_confirm() {
  emulate -L zsh

  local cmd="$1"
  local reply

  print -P "%F{yellow}[hai]%f Execute: %F{cyan}${cmd}%f"
  print -nP "%F{yellow}[hai]%f Confirm? [y/N] "
  read -r reply

  case "$reply" in
    [yY]|[yY][eE][sS])
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

__hai_handle_tool_use() {
  emulate -L zsh

  local tool_name="$1"
  local tool_input="$2"

  case "$tool_name" in
    execute_command)
      local cmd
      cmd=$(jq -r '.command' <<< "$tool_input")
      if __hai_confirm "$cmd"; then
        eval "$cmd" 2>&1
      else
        print "Command cancelled by user."
      fi
      ;;
    read_file)
      local target_path
      target_path=$(jq -r '.path' <<< "$tool_input")
      if [[ -f "$target_path" ]]; then
        cat "$target_path"
      else
        print "File not found: $target_path"
      fi
      ;;
    edit_file)
      local target_path old_text new_text
      target_path=$(jq -r '.path' <<< "$tool_input")
      old_text=$(jq -r '.old_text' <<< "$tool_input")
      new_text=$(jq -r '.new_text' <<< "$tool_input")
      if [[ ! -f "$target_path" ]]; then
        print "File not found: $target_path"
        return 1
      fi
      printf '\033[33m▶ Edit %s\033[0m\n' "$target_path"
      printf '  \033[31m-%s\033[0m\n  \033[32m+%s\033[0m\n' "$old_text" "$new_text"
      if __hai_confirm "edit $target_path"; then
        if [[ "$(uname)" == "Darwin" ]]; then
          sed -i '' "s|${old_text}|${new_text}|g" "$target_path"
        else
          sed -i "s|${old_text}|${new_text}|g" "$target_path"
        fi
        print "File updated: $target_path"
      else
        print "Edit cancelled by user."
      fi
      ;;
    *)
      print "Unknown tool: $tool_name"
      return 1
      ;;
  esac
}
