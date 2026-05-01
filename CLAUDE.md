# hai-shell Project Rules

## Fixed Decisions (Do Not Change Without Explicit User Approval)

- **Default model**: `gpt-4.1` — included in Copilot subscription, supports native tool_calls
- **API endpoint**: `https://api.githubcopilot.com/chat/completions`
- **Auth**: `gh auth token` (OAuth token via GitHub CLI)
- **Required curl headers**: `Authorization: Bearer $token`, `Content-Type: application/json`, `Copilot-Integration-Id: copilot-chat`
- **Forbidden**: Adding extra headers like `editor-version`, `editor-plugin-version`, `user-agent`, `openai-intent` — these cause HTTP 403
