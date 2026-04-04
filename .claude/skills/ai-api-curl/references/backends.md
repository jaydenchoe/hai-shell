# AI 백엔드별 구현 상세

## OpenAI Chat Completions API

Anthropic과 동일한 공통 응답 형식으로 변환한다. function calling 사용.

```zsh
__hai_call_openai() {
  local prompt="$1"
  local model="${HAI_MODEL:-gpt-4o}"
  local functions_json
  functions_json=$(__hai_get_openai_functions_json)

  local response
  response=$(curl --fail-with-body -sS \
    -H "Authorization: Bearer $OPENAI_API_KEY" \
    -H "Content-Type: application/json" \
    -d "$(jq -n \
      --arg model "$model" \
      --arg prompt "$prompt" \
      --argjson functions "$functions_json" \
      '{
        model: $model,
        messages: [{ role: "user", content: $prompt }],
        functions: $functions,
        function_call: "auto"
      }')" \
    "https://api.openai.com/v1/chat/completions" 2>&1)

  local exit_code=$?
  [[ $exit_code -ne 0 ]] && { __hai_handle_api_error "$response" "$exit_code"; return 1; }
  __hai_parse_openai_response "$response"
}

__hai_parse_openai_response() {
  local response="$1"
  local finish_reason
  finish_reason=$(echo "$response" | jq -r '.choices[0].finish_reason')

  if [[ "$finish_reason" == "function_call" ]]; then
    local func_call
    func_call=$(echo "$response" | jq '.choices[0].message.function_call')
    local func_name func_args
    func_name=$(echo "$func_call" | jq -r '.name')
    func_args=$(echo "$func_call" | jq '.arguments | fromjson')
    jq -n --arg name "$func_name" --argjson input "$func_args" \
      '{ type: "tool_use", content: "", tool: { name: $name, input: $input } }'
  else
    local text
    text=$(echo "$response" | jq -r '.choices[0].message.content')
    jq -n --arg text "$text" '{ type: "text", content: $text, tool: null }'
  fi
}
```

## Copilot CLI Fallback

`copilot` 바이너리가 PATH에 있으면 프로세스를 spawn한다. tool use 미지원 — 텍스트 응답만.

```zsh
__hai_call_copilot() {
  local prompt="$1"
  local response
  response=$(echo "$prompt" | copilot suggest -t shell 2>&1)
  local exit_code=$?
  [[ $exit_code -ne 0 ]] && {
    jq -n --arg msg "Copilot CLI 오류: $response" \
      '{ type: "error", content: $msg, tool: null }'
    return 1
  }
  jq -n --arg text "$response" '{ type: "text", content: $text, tool: null }'
}
```

## Ollama 로컬 모델

`http://localhost:11434` 에 REST API 호출. 오프라인/기업 환경용. tool use 미지원.

```zsh
__hai_call_ollama() {
  local prompt="$1"
  local model="${HAI_MODEL:-llama3}"

  local response
  response=$(curl --fail-with-body -sS \
    -d "$(jq -n --arg model "$model" --arg prompt "$prompt" \
      '{ model: $model, prompt: $prompt, stream: false }')" \
    "http://localhost:11434/api/generate" 2>&1)

  local exit_code=$?
  [[ $exit_code -ne 0 ]] && {
    jq -n '{ type: "error", content: "Ollama 연결 실패. ollama serve가 실행 중인지 확인하세요.", tool: null }'
    return 1
  }

  local text
  text=$(echo "$response" | jq -r '.response')
  jq -n --arg text "$text" '{ type: "text", content: $text, tool: null }'
}
```

## OpenAI Functions JSON 형식

Anthropic의 tools와 구조가 다르므로 별도 변환:

```zsh
__hai_get_openai_functions_json() {
  cat <<'FUNCTIONS'
[
  {
    "name": "execute_command",
    "description": "셸 명령을 실행한다",
    "parameters": {
      "type": "object",
      "properties": {
        "command": { "type": "string", "description": "실행할 셸 명령" }
      },
      "required": ["command"]
    }
  },
  {
    "name": "read_file",
    "description": "파일 내용을 읽는다",
    "parameters": {
      "type": "object",
      "properties": {
        "path": { "type": "string" }
      },
      "required": ["path"]
    }
  },
  {
    "name": "edit_file",
    "description": "파일을 수정한다",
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
]
FUNCTIONS
}
```
