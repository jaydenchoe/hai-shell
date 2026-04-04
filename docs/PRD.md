# hai-shell — ZSH AI Shell Plugin (Warp-style AI 통합 터미널 경험)

**프로젝트명: hai-shell**

**CLI 명령어: `hai`**

이름 유래: hi + ai = hai. 영어 인사 "hi"와 "AI"의 합성어. 브랜딩 표기: `h.ai`

## 배경 및 동기

Warp Terminal처럼 터미널 입력창 자체에서 셸 명령과 AI 자연어 입력이 통합된 경험을 원함. Warp는 월 구독 필요하고 클로즈드 소스이고 강제 로그인이라 삼성 KORCO 환경과 충돌. 오픈소스 + BYOK(자기 API 키)로 동일한 경험을 만들고 싶음. 기존 대안인 Wave Terminal은 AI가 별도 패널이라 입력 통합이 안 됨. Lacy Shell은 컨셉은 맞지만 설치가 깨지고 코드 품질이 낮음. 그래서 직접 만들기로 결정.

## 핵심 아키텍처

터미널 에뮬레이터를 새로 만드는 게 아니라 기존 Ghostty + tmux 스택 위에 ZSH 플러그인으로 AI 라우터를 얹는 구조.

사용자 입력 → 분류기(classifier) → 셸 명령이면 그대로 실행 / 자연어면 AI API로 라우팅

## 두 가지 사용 모드

auto 모드에서는 입력을 자동 분류해서 셸 명령이면 바로 실행하고 자연어면 AI로 라우팅. shell 모드에서는 `hai "질문"`으로 명시적으로 AI 호출. Ctrl+Space로 모드 전환.

## 명시적 호출 예시

```bash
hai "이 에러 왜 나"                    # 질문
hai "config.json 포트 3000으로 바꿔"    # tool calling으로 파일 수정
hai "디스크 용량 확인해"                # AI가 셸 명령 생성 → 확인 후 실행
```

## 입력 분류 전략

기본은 로컬 패턴 매칭(`command -v`로 PATH에 있는 바이너리인지 확인)으로 즉시 분류. 명시적 AI 트리거로 `hai "질문"` 명령어 지원해서 애매한 경우 사용자가 의도를 명확히 표현 가능. LLM 기반 분류는 레이턴시 때문에 매 입력마다는 부적합.

## AI 라우터 및 백엔드

Anthropic API tool use 활용. AI가 "셸 명령으로 실행해야 한다"고 판단하면 `execute_command` 툴 호출하고 "파일을 수정해야 한다"면 `edit_file` 툴 호출하고 "설명이 필요하다"면 텍스트로 응답하는 식으로 분기. BYOK 구조라 환경변수로 자기 키 사용.

백엔드 우선순위:
1. `ANTHROPIC_API_KEY`가 있으면 Anthropic API 직접 호출 (tool use 네이티브 지원)
2. `OPENAI_API_KEY`가 있으면 OpenAI API 직접 호출 (function calling 지원)
3. 둘 다 없으면 Copilot CLI로 fallback (`copilot` 바이너리 프로세스 spawn)
4. Ollama 로컬 모델 (오프라인/기업 환경용)

## 기능 범위 (MVP)

- 모드 전환 (auto/shell) + Ctrl+Space 토글
- 프롬프트에 현재 모드 표시 (셸=초록 / AI=보라 등)
- `hai "질문"` 명령어로 명시적 AI 호출
- tool calling으로 AI가 셸 명령 생성 시 확인 후 실행
- tool calling으로 파일 읽기/수정 지원
- 설정 파일 (`~/.config/hai/config.yaml`)
- 여러 AI 백엔드 지원 (Anthropic / OpenAI / Copilot CLI / Ollama 로컬 모델)

## 기술 스택

- ZSH 플러그인 (순수 셸 스크립트)
- `curl`로 API 호출
- `jq`로 JSON 파싱
- Ghostty + tmux + Starship과 호환

## 참고 사항

Warp는 Rust + Metal로 자체 UI 프레임워크까지 만들어서 구현했지만 그건 팀 단위 수년 프로젝트. 터미널 에뮬레이터 자체를 만드는 건 VT100 이스케이프 시퀀스 수백 개 구현이 필요해서 비현실적. ZSH 플러그인 접근이 혼자서 주말에 MVP 낼 수 있는 유일한 현실적 경로. Lacy Shell (MIT 라이선스)의 구조를 참고하되 처음부터 새로 짜는 게 나음.

## 할 일 목록

1. 프로젝트 구조 생성 — GitHub repo `hai-shell` + `~/.config/hai/` 설정 디렉토리
2. 핵심 분류기 구현 — `command -v`로 PATH 바이너리 체크하는 `is_shell_command()` 함수
3. `hai` 명령어 구현 — 명시적 AI 호출 함수 (`hai "질문"`)
4. AI API 호출 모듈 — `curl` + `jq`로 Anthropic Messages API 호출하는 래퍼 함수
5. tool use 통합 — AI가 셸 명령 생성하면 사용자 확인 후 실행 + 파일 읽기/수정 툴
6. 모드 시스템 — auto/shell 2가지 모드 + Ctrl+Space 토글 키바인딩
7. 프롬프트 통합 — Starship과 충돌 없이 현재 모드를 표시하는 방법
8. 설정 파일 — YAML config로 API 키와 기본 모델과 모드와 백엔드 우선순위 저장
9. 백엔드 fallback 체인 — Anthropic → OpenAI → Copilot CLI → Ollama 순서로 자동 감지
10. 에러 핸들링 — API 타임아웃과 네트워크 오류와 잘못된 키 처리
11. README + 설치 스크립트 — `source hai.plugin.zsh` 한 줄로 설치되는 구조
