# tools.zsh — Tool definitions and tool use handler

__hai_get_tools_json() {
  cat <<'TOOLS'
[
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
    "name": "write_to_file",
    "description": "Write file contents. Requires user confirmation.",
    "input_schema": {
      "type": "object",
      "properties": {
        "path": { "type": "string" },
        "content": { "type": "string" }
      },
      "required": ["path", "content"]
    }
  },
  {
    "name": "list_files",
    "description": "List files in a directory.",
    "input_schema": {
      "type": "object",
      "properties": {
        "path": { "type": "string" },
        "recursive": { "type": "boolean", "default": false }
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
      "name": "write_to_file",
      "description": "Write file contents",
      "parameters": {
        "type": "object",
        "properties": {
          "path": { "type": "string" },
          "content": { "type": "string" }
        },
        "required": ["path", "content"]
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "list_files",
      "description": "List files in a directory",
      "parameters": {
        "type": "object",
        "properties": {
          "path": { "type": "string" },
          "recursive": { "type": "boolean", "default": false }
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

  print -P "%F{yellow}[hai]%f Execute: %F{cyan}${cmd}%f" >/dev/tty
  print -nP "%F{yellow}[hai]%f Confirm? [y/N] " >/dev/tty
  read -r reply </dev/tty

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
    read_file)
      local target_path
      target_path=$(jq -r '.path' <<< "$tool_input")
      if [[ -f "$target_path" ]]; then
        cat "$target_path"
      else
        print "File not found: $target_path"
      fi
      ;;
    write_to_file)
      local target_path content parent_dir
      target_path=$(jq -r '.path' <<< "$tool_input")
      content=$(jq -r '.content' <<< "$tool_input")
      parent_dir="${target_path:h}"
      if [[ ! -d "$parent_dir" ]]; then
        mkdir -p "$parent_dir"
      fi
      if __hai_confirm "write $target_path"; then
        printf '%s' "$content" > "$target_path"
        print "File written: $target_path"
      else
        print "Write cancelled."
      fi
      ;;
    list_files)
      local target_path recursive
      target_path=$(jq -r '.path' <<< "$tool_input")
      recursive=$(jq -r '.recursive // false' <<< "$tool_input")
      if [[ ! -e "$target_path" ]]; then
        print "Path not found: $target_path"
        return
      fi
      if [[ "$recursive" == "true" ]]; then
        find "$target_path" -type f | sort
      else
        ls -1 "$target_path"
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
