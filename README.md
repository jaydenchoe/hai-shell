# h.ai — ZSH AI Shell Plugin

Warp-style AI integration for your existing terminal. Type shell commands normally, or ask AI in natural language — hai routes it automatically.

## Features

- **Auto mode**: Automatically classifies input as shell command or AI query
- **Shell mode**: Standard shell, use `hai "question"` for explicit AI calls
- **Ctrl+Space**: Toggle between modes
- **BYOK**: Bring your own API key (Anthropic, OpenAI, Copilot, Ollama)
- **Tool use**: AI can suggest commands (with confirmation), read/edit files
- **Starship compatible**: Shows current mode via environment variable

## Requirements

- ZSH 5.0+
- `curl` and `jq`
- An API key (set `ANTHROPIC_API_KEY` or `OPENAI_API_KEY` in your environment)

## Install

### zinit

```zsh
zinit light jaehunchoe/hai-shell
```

### oh-my-zsh

```bash
git clone https://github.com/jaehunchoe/hai-shell.git ${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/plugins/hai-shell
```

Add to `.zshrc`:

```zsh
plugins=(... hai-shell)
```

### Manual

```bash
git clone https://github.com/jaehunchoe/hai-shell.git ~/.hai-shell
echo 'source ~/.hai-shell/hai.plugin.zsh' >> ~/.zshrc
```

### Script

```bash
curl -fsSL https://raw.githubusercontent.com/jaehunchoe/hai-shell/main/install.sh | bash
```

## Configuration

Config file: `~/.config/hai/config.yaml`

```yaml
# AI backend: anthropic | openai | copilot | ollama
backend: anthropic

# Model name (leave empty for backend default)
model: ""

# Default mode: auto | shell
mode: auto
```

## Usage

### Auto mode (default)

Just type naturally — hai classifies your input:

```
$ ls -la              # recognized as shell command → runs directly
$ git status          # shell command → runs directly
$ explain this error  # natural language → routes to AI
```

### Explicit AI call

```
$ hai "what does this error mean"
$ hai "change the port in config.json to 3000"
$ hai "check disk usage"
```

### Mode toggle

Press **Ctrl+Space** to switch between `auto` and `shell` modes.

## Starship Integration

Add to `~/.config/starship.toml`:

```toml
[custom.hai]
command = "echo $HAI_PROMPT_MODE"
when = '[[ -n "$HAI_PROMPT_MODE" ]]'
format = "[$output]($style) "
style = "bold purple"
```

## License

MIT
