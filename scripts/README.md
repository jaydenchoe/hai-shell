# Slack Monitor Scripts

Hermes Agent를 위한 Slack 자동 모니터링 스크립트 모음입니다.

## 🎯 기능

- 📊 매일 새벽 6시 자동 Slack 모니터링
- 📱 Telegram으로 요약 리포트 자동 전송
- ⚠️ 액션 아이템 자동 추출
- 🔄 완전 자동화 (클릭 불필요)

## 📁 파일 구조

```
scripts/
├── README.md                    # 이 파일
├── slack_monitor.py            # 메인 모니터링 스크립트
├── setup_monitor.sh            # 초기 설정 스크립트
├── test_monitor.sh             # 테스트 스크립트
├── .env.example                # 환경 변수 템플릿
└── .env                        # 실제 환경 변수 (gitignored)
```

## 🚀 빠른 시작 (5분)

### 1단계: 초기 설정

```bash
cd /home/user/hai-shell/scripts
./setup_monitor.sh
```

### 2단계: 토큰 설정

`.env` 파일을 열어 다음 값을 입력:

```bash
# Slack User Token 얻기
# 방법 1: Claude.ai Slack 연동에서 추출
# 방법 2: https://api.slack.com/custom-integrations/legacy-tokens

# Telegram Bot Token 얻기
# 1. Telegram에서 @BotFather 검색
# 2. /newbot 명령어로 봇 생성
# 3. 받은 토큰 복사

# Telegram Chat ID 얻기
# 1. 봇과 대화 시작 (/start)
# 2. https://api.telegram.org/bot<토큰>/getUpdates 접속
# 3. "chat":{"id":123456} 에서 ID 복사
```

편집:
```bash
nano .env
```

### 3단계: 테스트

```bash
./test_monitor.sh
```

Telegram 앱에서 메시지 수신 확인!

### 4단계: Cron 설정 (자동화)

```bash
crontab -e
```

다음 줄 추가:
```cron
# 매일 새벽 6시에 실행
0 6 * * * /home/user/hai-shell/scripts/slack_monitor.py >> /tmp/slack_monitor_cron.log 2>&1
```

완료! 이제 매일 새벽 6시에 자동으로 리포트가 Telegram으로 전송됩니다.

## 🔧 고급 설정

### 다른 시간대로 변경

```cron
# 매일 아침 8시
0 8 * * * /home/user/hai-shell/scripts/slack_monitor.py

# 평일 오전 9시만
0 9 * * 1-5 /home/user/hai-shell/scripts/slack_monitor.py

# 하루 2번 (오전 9시, 오후 6시)
0 9,18 * * * /home/user/hai-shell/scripts/slack_monitor.py
```

### 모니터링 채널 추가/변경

`slack_monitor.py` 편집:

```python
# 채널 추가
CHANNELS = {
    'C09PR14EC6M': '#취정사-전체공지',
    'C0A79F65QNL': '#n-임연지님',
    'C09PVQ2C8BH': '#n-양연규님',
    'C12345678': '#새로운-채널',  # 추가
}

# DM 추가
DMS = {
    'D0AEKQ96TCJ': '편서영 매니저',
    'D0A7F6H7T9U': '최서영 매니저',
    'D12345678': '새로운 사람',  # 추가
}
```

채널 ID 확인 방법:
```bash
# Slack 웹에서 채널 열기 → URL에서 확인
# https://workspace.slack.com/archives/C12345678
#                                      ^^^^^^^^^^
```

### 액션 키워드 커스터마이징

```python
ACTION_KEYWORDS = [
    '요청', '확인', '공유', '업데이트', '필요',
    '커스텀', '키워드', '추가',  # 원하는 키워드 추가
]
```

## 🐛 트러블슈팅

### 메시지가 안 옴

```bash
# 1. 로그 확인
tail -f /tmp/slack_monitor.log
tail -f /tmp/slack_monitor_cron.log

# 2. Cron 실행 확인
sudo tail -f /var/log/syslog | grep CRON

# 3. 수동 실행 테스트
./test_monitor.sh
```

### Slack 권한 오류

```bash
# 토큰 검증
curl -H "Authorization: Bearer $SLACK_USER_TOKEN" \
  https://slack.com/api/auth.test
```

필요한 Scopes:
- `channels:history`
- `groups:history`
- `im:history`
- `channels:read`
- `users:read`

### Telegram 전송 실패

```bash
# 봇 토큰 검증
curl https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/getMe

# Chat ID 재확인
curl https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/getUpdates
```

## 📊 리포트 예시

```
📊 Slack 모니터링 리포트
📅 2026년 05월 10일 06:00
━━━━━━━━━━━━━━━━━━━━

📢 채널 업데이트

#취정사-전체공지
  📨 메시지: 3개
  ✅ 액션 없음

#n-임연지님
  📨 메시지: 5개
  ⚠️ 액션: 2개

#n-양연규님
  📨 메시지: 7개
  ⚠️ 액션: 1개

💬 DM 업데이트

편서영 매니저
  📨 메시지: 2개
  ⚠️ 액션: 1개

최서영 매니저
  📨 메시지: 0개
  ✅ 액션 없음

━━━━━━━━━━━━━━━━━━━━
📊 전체 통계
  • 총 메시지: 17개
  • 액션 아이템: 4개

⚠️ 대응 필요 항목

[#n-임연지님]
1. 05/09 14:30 - 첫 멘토링 일정 확정 필요...
2. 05/09 18:00 - 이력서 검토 요청...

[#n-양연규님]
3. 05/10 09:00 - 취업 지원 현황 표 업데이트...

[편서영 매니저]
4. 05/08 15:00 - 김시아님 멘토링 추가 요청 확인...

💡 Slack에서 상세 내용을 확인해주세요.
```

## 📖 상세 가이드

전체 문서: [docs/HERMES_SLACK_MONITOR_GUIDE.md](../docs/HERMES_SLACK_MONITOR_GUIDE.md)

## 🔐 보안

- ⚠️ `.env` 파일은 절대 Git에 커밋하지 마세요
- 🔒 토큰은 환경 변수로만 관리
- 🛡️ 스크립트 권한: `chmod 700`

## 📝 라이선스

MIT License

## 💬 문의

- 이슈: GitHub Issues
- 이메일: jayden.choe@gmail.com
