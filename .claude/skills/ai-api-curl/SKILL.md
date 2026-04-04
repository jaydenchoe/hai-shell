---
name: ai-api-curl
description: "curl+jq로 AI API를 호출하는 스킬. Anthropic Messages API (tool use), OpenAI Chat Completions (function calling), Copilot CLI, Ollama REST API를 ZSH 셸 스크립트에서 호출하는 패턴을 제공한다. hai-shell의 AI 백엔드를 구현하거나 수정할 때 반드시 이 스킬을 참조할 것."
---

# AI API Integration via curl+jq

ZSH 셸 스크립트에서 curl과 jq를 사용하여 AI API를 호출하는 패턴.

## 백엔드 감지 및 fallback 체인

환경변수 기반으로 사용 가능한 백엔드를 자동 감지한다:

```zsh
__hai_detect_backend() {
  # 설정 파일에서 명시적 지정이 있으면 우선
  [[ -n "$HAI_BACKEND" ]] && { echo "$HAI_BACKEND"; return; }
  # 환경변수 기반 자동 감지
  [[ -n "$ANTHROPIC_API_KEY" ]] && { echo "anthropic"; return; }
  [[ -n "$OPENAI_API_KEY" ]]    && { echo "openai"; return; }
  command -v copilot &>/dev/null && { echo "copilot"; return; }
  curl -sf http://localhost:11434/api/tags &>/dev/null && { echo "ollama"; return; }
  echo "none"
}
```

## 공통 응답 형식

모든 백엔드는 동일한 형식으로 결과를 반환해야 한다. core-dev가 이 형식을 파싱:

```json
{
  "type": "text | tool_use | error",
  "content": "AI 응답 텍스트",
  "tool": {
    "name": "execute_command | read_file | edit_file",
    "input": { ... }
  }
}
```

## Anthropic Messages API

1순위 백엔드. tool use를 네이티브로 지원한다.

**Tool 정의:**

```json
{
  "tools": [
    {
      "name": "execute_command",
      "description": "셸 명령을 실행한다. 사용자 확인이 필요하다.",
      "input_schema": {
        "type": "object",
        "properties": {
          "command": { "type": "string", "description": "실행할 셸 명령" }
        },
        "required": ["command"]
      }
    },
    {
      "name": "read_file",
      "description": "파일 내용을 읽는다.",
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
      "description": "파일을 수정한다.",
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
}
```

**호출 패턴:**

```zsh
__hai_call_anthropic() {
  local prompt="$1"
  local model="${HAI_MODEL:-claude-sonnet-4-20250514}"
  local tools_json
  tools_json=$(__hai_get_tools_json)

  local response
  response=$(curl --fail-with-body -sS \
    -H "x-api-key: $ANTHROPIC_API_KEY" \
    -H "anthropic-version: 2023-06-01" \
    -H "content-type: application/json" \
    -d "$(jq -n \
      --arg model "$model" \
      --arg prompt "$prompt" \
      --argjson tools "$tools_json" \
      '{
        model: $model,
        max_tokens: 4096,
        tools: $tools,
        messages: [{ role: "user", content: $prompt }]
      }')" \
    "https://api.anthropic.com/v1/messages" 2>&1)

  local exit_code=$?
  if [[ $exit_code -ne 0 ]]; then
    __hai_handle_api_error "$response" "$exit_code"
    return 1
  fi

  __hai_parse_anthropic_response "$response"
}
```

**응답 파싱:** `stop_reason`으로 분기한다.

```zsh
__hai_parse_anthropic_response() {
  local response="$1"
  local stop_reason
  stop_reason=$(echo "$response" | jq -r '.stop_reason')

  if [[ "$stop_reason" == "tool_use" ]]; then
    # tool_use 블록 추출
    local tool_block
    tool_block=$(echo "$response" | jq '.content[] | select(.type == "tool_use")')
    local tool_name tool_input
    tool_name=$(echo "$tool_block" | jq -r '.name')
    tool_input=$(echo "$tool_block" | jq '.input')
    jq -n --arg name "$tool_name" --argjson input "$tool_input" \
      '{ type: "tool_use", content: "", tool: { name: $name, input: $input } }'
  else
    # 텍스트 응답
    local text
    text=$(echo "$response" | jq -r '.content[] | select(.type == "text") | .text')
    jq -n --arg text "$text" '{ type: "text", content: $text, tool: null }'
  fi
}
```

## 에러 핸들링 패턴

```zsh
__hai_handle_api_error() {
  local response="$1" exit_code="$2"
  local http_status error_type error_message

  # curl 자체 에러 (네트워크 등)
  if [[ $exit_code -eq 7 ]]; then
    echo '{"type":"error","content":"네트워크 연결 실패. 인터넷 연결을 확인하세요.","tool":null}'
    return
  fi

  # HTTP 에러
  http_status=$(echo "$response" | jq -r '.error.type // empty' 2>/dev/null)
  error_message=$(echo "$response" | jq -r '.error.message // empty' 2>/dev/null)

  case "$http_status" in
    authentication_error)
      echo "{\"type\":\"error\",\"content\":\"API 키가 유효하지 않습니다. $HAI_CONFIG_DIR/config.yaml 또는 ANTHROPIC_API_KEY를 확인하세요.\",\"tool\":null}" ;;
    rate_limit_error)
      echo '{"type":"error","content":"API 요청 한도 초과. 잠시 후 다시 시도하세요.","tool":null}' ;;
    *)
      echo "{\"type\":\"error\",\"content\":\"API 오류: ${error_message:-알 수 없는 오류}\",\"tool\":null}" ;;
  esac
}
```

## Tool Use 핸들러

AI 응답에서 tool_use가 나오면 해당 도구를 실행하고 결과를 AI에 돌려보낸다:

```zsh
__hai_handle_tool_use() {
  local tool_name="$1" tool_input="$2"
  case "$tool_name" in
    execute_command)
      local cmd
      cmd=$(echo "$tool_input" | jq -r '.command')
      __hai_confirm "$cmd"
      ;;
    read_file)
      local path
      path=$(echo "$tool_input" | jq -r '.path')
      cat "$path" 2>/dev/null || echo "파일을 읽을 수 없습니다: $path"
      ;;
    edit_file)
      local path old_text new_text
      path=$(echo "$tool_input" | jq -r '.path')
      old_text=$(echo "$tool_input" | jq -r '.old_text')
      new_text=$(echo "$tool_input" | jq -r '.new_text')
      # sed로 교체 (macOS/GNU 호환)
      if [[ "$(uname)" == "Darwin" ]]; then
        sed -i '' "s|${old_text}|${new_text}|g" "$path"
      else
        sed -i "s|${old_text}|${new_text}|g" "$path"
      fi
      ;;
  esac
}
```

상세 백엔드별 구현은 `references/backends.md` 참조.
