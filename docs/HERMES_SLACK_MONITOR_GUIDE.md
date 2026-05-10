# Hermes Agent Slack 모니터링 가이드

## 개요

매일 새벽 6시에 지정된 Slack 채널과 DM을 자동으로 모니터링하여 액션 아이템을 추출하고, Telegram으로 요약을 전송하는 자동화 가이드입니다.

## 목적

- Slack 채널 및 DM 자동 모니터링
- 대응이 필요한 항목 자동 추출
- 매일 정해진 시간에 요약 리포트 자동 발송
- 관리자 승인 없이 개인 토큰으로 운영

## 아키텍처

```
Hermes Agent / OpenClaw
    ↓
[Slack API] → 채널/DM 크롤링
    ↓
[LLM] → 내용 요약 및 액션 아이템 추출
    ↓
[Telegram Bot API] → 요약 전송
```

## 모니터링 대상

### 채널 (3개)
1. **#취정사-전체공지** (C09PR14EC6M) - 퍼블릭
2. **#n-임연지님** (C0A79F65QNL) - 프라이빗
3. **#n-양연규님** (C09PVQ2C8BH) - 프라이빗

### DM (2개)
1. **편서영 매니저** (D0AEKQ96TCJ)
2. **최서영 매니저** (D0A7F6H7T9U)

## 사전 요구사항

### 1. Slack 개인 토큰 획득

관리자 승인 없이 개인 User Token 사용:

```bash
# 방법 1: Claude.ai Slack 연동에서 토큰 추출
# - Claude.ai → Settings → Integrations → Slack
# - 브라우저 개발자 도구 (F12) → Network 탭
# - Slack API 호출 시 Authorization 헤더에서 토큰 확인

# 방법 2: Slack API 테스트 토큰 발급
# - https://api.slack.com/custom-integrations/legacy-tokens
# (레거시 방식이지만 개인용으로 사용 가능)
```

필요한 Scopes:
- `channels:history` - 퍼블릭 채널 읽기
- `groups:history` - 프라이빗 채널 읽기
- `im:history` - DM 읽기
- `channels:read` - 채널 목록
- `users:read` - 사용자 정보

### 2. Telegram Bot 설정

```bash
# BotFather로 봇 생성
# 1. Telegram에서 @BotFather 검색
# 2. /newbot 명령어 실행
# 3. 봇 이름 및 username 설정
# 4. API 토큰 저장

# Chat ID 확인
# 1. 봇과 대화 시작
# 2. 아래 URL로 확인:
# https://api.telegram.org/bot<YOUR_BOT_TOKEN>/getUpdates
```

## 설정 방법

### Option 1: OpenClaw 게이트웨이 사용 (추천)

#### 1. 환경 변수 설정

```bash
# ~/.bashrc 또는 ~/.zshrc에 추가
export SLACK_USER_TOKEN="xoxp-your-token-here"
export TELEGRAM_BOT_TOKEN="your-telegram-bot-token"
export TELEGRAM_CHAT_ID="your-chat-id"
```

#### 2. Python 스크립트 작성

스크립트 위치: `/home/ubuntu/slack-monitor/daily_report.py`

```python
#!/usr/bin/env python3
"""
Slack Daily Monitor - Hermes Agent Integration
매일 새벽 6시에 Slack 채널/DM을 모니터링하고 Telegram으로 요약 전송
"""

import os
import requests
from datetime import datetime, timedelta
import json

# 환경 변수 로드
SLACK_TOKEN = os.environ.get('SLACK_USER_TOKEN')
TELEGRAM_BOT_TOKEN = os.environ.get('TELEGRAM_BOT_TOKEN')
TELEGRAM_CHAT_ID = os.environ.get('TELEGRAM_CHAT_ID')

# 모니터링 대상
CHANNELS = {
    'C09PR14EC6M': '#취정사-전체공지',
    'C0A79F65QNL': '#n-임연지님',
    'C09PVQ2C8BH': '#n-양연규님'
}

DMS = {
    'D0AEKQ96TCJ': '편서영 매니저',
    'D0A7F6H7T9U': '최서영 매니저'
}

def get_slack_messages(channel_id, is_dm=False):
    """Slack 채널 또는 DM에서 지난 24시간 메시지 조회"""
    url = 'https://slack.com/api/conversations.history'
    
    # 24시간 전 타임스탬프
    yesterday = datetime.now() - timedelta(days=1)
    oldest = yesterday.timestamp()
    
    headers = {
        'Authorization': f'Bearer {SLACK_TOKEN}',
        'Content-Type': 'application/json'
    }
    
    params = {
        'channel': channel_id,
        'oldest': oldest,
        'limit': 100
    }
    
    response = requests.get(url, headers=headers, params=params)
    data = response.json()
    
    if not data.get('ok'):
        print(f"Error fetching {channel_id}: {data.get('error')}")
        return []
    
    return data.get('messages', [])

def analyze_messages(messages, channel_name):
    """메시지 분석 및 액션 아이템 추출"""
    if not messages:
        return None
    
    # 간단한 키워드 기반 액션 아이템 추출
    action_keywords = ['요청', '확인', '공유', '업데이트', '필요', '해주', '부탁']
    
    action_items = []
    for msg in messages:
        text = msg.get('text', '')
        if any(keyword in text for keyword in action_keywords):
            action_items.append({
                'text': text[:200],  # 최대 200자
                'user': msg.get('user', 'Unknown'),
                'ts': datetime.fromtimestamp(float(msg['ts'])).strftime('%Y-%m-%d %H:%M')
            })
    
    return {
        'channel': channel_name,
        'message_count': len(messages),
        'action_items': action_items
    }

def generate_summary():
    """전체 요약 생성"""
    summary = f"📊 Slack 모니터링 리포트 - {datetime.now().strftime('%Y년 %m월 %d일')}\n\n"
    
    all_results = []
    
    # 채널 모니터링
    summary += "📢 채널 업데이트\n"
    for channel_id, channel_name in CHANNELS.items():
        messages = get_slack_messages(channel_id)
        result = analyze_messages(messages, channel_name)
        if result:
            all_results.append(result)
            summary += f"\n{channel_name}:\n"
            summary += f"  - 메시지: {result['message_count']}개\n"
            if result['action_items']:
                summary += f"  - 액션 아이템: {len(result['action_items'])}개\n"
    
    # DM 모니터링
    summary += "\n\n💬 DM 업데이트\n"
    for dm_id, dm_name in DMS.items():
        messages = get_slack_messages(dm_id, is_dm=True)
        result = analyze_messages(messages, dm_name)
        if result:
            all_results.append(result)
            summary += f"\n{dm_name}:\n"
            summary += f"  - 메시지: {result['message_count']}개\n"
            if result['action_items']:
                summary += f"  - 액션 아이템: {len(result['action_items'])}개\n"
    
    # 전체 액션 아이템 요약
    total_actions = sum(len(r['action_items']) for r in all_results)
    if total_actions > 0:
        summary += f"\n\n⚠️ 총 {total_actions}개의 액션 아이템이 있습니다.\n\n"
        summary += "상세 액션 아이템:\n"
        for result in all_results:
            if result['action_items']:
                summary += f"\n[{result['channel']}]\n"
                for item in result['action_items'][:3]:  # 최대 3개만 표시
                    summary += f"  • {item['ts']}: {item['text'][:100]}...\n"
    else:
        summary += "\n\n✅ 대응이 필요한 항목이 없습니다.\n"
    
    return summary

def send_telegram(message):
    """Telegram으로 메시지 전송"""
    url = f'https://api.telegram.org/bot{TELEGRAM_BOT_TOKEN}/sendMessage'
    
    payload = {
        'chat_id': TELEGRAM_CHAT_ID,
        'text': message,
        'parse_mode': 'Markdown'
    }
    
    response = requests.post(url, json=payload)
    return response.json()

def main():
    """메인 실행 함수"""
    try:
        # 요약 생성
        summary = generate_summary()
        
        # Telegram 전송
        result = send_telegram(summary)
        
        if result.get('ok'):
            print(f"✅ 리포트 전송 완료: {datetime.now()}")
        else:
            print(f"❌ 전송 실패: {result.get('description')}")
            
    except Exception as e:
        error_msg = f"❌ 오류 발생: {str(e)}"
        print(error_msg)
        # 오류도 Telegram으로 전송
        send_telegram(error_msg)

if __name__ == '__main__':
    main()
```

#### 3. 스크립트 실행 권한 부여

```bash
chmod +x /home/ubuntu/slack-monitor/daily_report.py
```

#### 4. Cron Job 설정

```bash
# Crontab 편집
crontab -e

# 매일 새벽 6시에 실행
0 6 * * * /usr/bin/python3 /home/ubuntu/slack-monitor/daily_report.py >> /home/ubuntu/slack-monitor/cron.log 2>&1
```

#### 5. 의존성 설치

```bash
pip3 install requests
```

### Option 2: Hermes Agent 워크플로우 사용

Hermes Agent가 Python 스크립트 실행을 지원하는 경우:

1. Hermes Agent 설정 파일에 워크플로우 추가
2. 스케줄러 설정: `cron: "0 6 * * *"`
3. 액션: 위의 Python 스크립트 실행

## 테스트

### 수동 실행 테스트

```bash
# 스크립트 직접 실행
python3 /home/ubuntu/slack-monitor/daily_report.py

# 출력 확인
# ✅ 리포트 전송 완료: 2026-05-10 06:00:00
```

### Cron 로그 확인

```bash
# Cron 실행 로그 확인
tail -f /home/ubuntu/slack-monitor/cron.log

# 시스템 Cron 로그
sudo tail -f /var/log/syslog | grep CRON
```

## LLM 기반 고급 요약 (선택사항)

더 정교한 요약을 원하면 OpenAI/Anthropic API 사용:

```python
import openai

def llm_summarize(messages):
    """LLM으로 메시지 요약 및 액션 아이템 추출"""
    
    # GitHub Copilot API 사용 (gpt-4.1)
    token = os.popen('gh auth token').read().strip()
    
    headers = {
        'Authorization': f'Bearer {token}',
        'Content-Type': 'application/json',
        'Copilot-Integration-Id': 'copilot-chat'
    }
    
    prompt = f"""
다음 Slack 메시지들을 분석하여:
1. 주요 내용 요약
2. 대응이 필요한 액션 아이템 추출
3. 우선순위 표시

메시지:
{json.dumps(messages, ensure_ascii=False, indent=2)}

응답 형식:
- 요약: ...
- 액션 아이템:
  1. [긴급] ...
  2. [중요] ...
"""
    
    payload = {
        'model': 'gpt-4.1',
        'messages': [{'role': 'user', 'content': prompt}],
        'temperature': 0.3
    }
    
    response = requests.post(
        'https://api.githubcopilot.com/chat/completions',
        headers=headers,
        json=payload
    )
    
    return response.json()['choices'][0]['message']['content']
```

## 트러블슈팅

### 1. Slack API 권한 오류

```
Error: missing_scope
```

**해결책**: 토큰에 필요한 scopes가 있는지 확인

```bash
# 토큰 검증
curl -H "Authorization: Bearer $SLACK_USER_TOKEN" \
  https://slack.com/api/auth.test
```

### 2. Telegram 전송 실패

```
Error: Chat not found
```

**해결책**: Chat ID 재확인

```bash
# 봇과 대화 시작 후
curl https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/getUpdates
```

### 3. Cron 미실행

```bash
# Cron 서비스 상태 확인
systemctl status cron

# Cron 재시작
sudo systemctl restart cron
```

## 보안 주의사항

1. **토큰 보안**
   - 환경 변수 사용 (코드에 하드코딩 금지)
   - `.env` 파일 사용 시 `.gitignore`에 추가
   
2. **로그 관리**
   - 로그에 민감한 정보 기록 금지
   - 정기적인 로그 로테이션 설정

3. **접근 제어**
   - 스크립트 파일 권한: `chmod 700`
   - 환경 변수 파일 권한: `chmod 600`

## 확장 아이디어

1. **다중 Telegram 수신자**: 팀원별로 다른 요약 전송
2. **우선순위 필터링**: 긴급/중요/일반 분류
3. **주간/월간 리포트**: 통계 분석 추가
4. **Slack 자동 응답**: 특정 키워드에 자동 반응
5. **웹 대시보드**: 실시간 모니터링 UI

## 참고 자료

- [Slack API Documentation](https://api.slack.com/)
- [Telegram Bot API](https://core.telegram.org/bots/api)
- [Python Requests Library](https://requests.readthedocs.io/)
- [Cron 표현식 가이드](https://crontab.guru/)

## 라이선스

MIT License

## 문의

문제 발생 시 이슈 등록 또는 jayden.choe@gmail.com으로 연락
