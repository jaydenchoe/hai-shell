#!/bin/bash
# Slack Monitor 테스트 스크립트
# Usage: ./test_monitor.sh

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "🧪 Slack Monitor 테스트..."
echo "================================"
echo ""

# .env 파일 로드
if [ -f "$SCRIPT_DIR/.env" ]; then
    echo "✅ .env 파일 로드 중..."
    export $(grep -v '^#' "$SCRIPT_DIR/.env" | xargs)
else
    echo "❌ .env 파일이 없습니다."
    echo "   먼저 ./setup_monitor.sh를 실행하고 .env 파일을 설정해주세요."
    exit 1
fi

# 환경 변수 확인
echo ""
echo "🔍 환경 변수 검증..."

if [ -z "$SLACK_USER_TOKEN" ]; then
    echo "❌ SLACK_USER_TOKEN이 설정되지 않았습니다."
    exit 1
fi
echo "✅ SLACK_USER_TOKEN: ${SLACK_USER_TOKEN:0:10}..."

if [ -z "$TELEGRAM_BOT_TOKEN" ]; then
    echo "❌ TELEGRAM_BOT_TOKEN이 설정되지 않았습니다."
    exit 1
fi
echo "✅ TELEGRAM_BOT_TOKEN: ${TELEGRAM_BOT_TOKEN:0:10}..."

if [ -z "$TELEGRAM_CHAT_ID" ]; then
    echo "❌ TELEGRAM_CHAT_ID가 설정되지 않았습니다."
    exit 1
fi
echo "✅ TELEGRAM_CHAT_ID: $TELEGRAM_CHAT_ID"

# Slack API 테스트
echo ""
echo "🔌 Slack API 연결 테스트..."
SLACK_TEST=$(curl -s -H "Authorization: Bearer $SLACK_USER_TOKEN" \
    https://slack.com/api/auth.test)

if echo "$SLACK_TEST" | grep -q '"ok":true'; then
    SLACK_USER=$(echo "$SLACK_TEST" | grep -o '"user":"[^"]*"' | cut -d'"' -f4)
    echo "✅ Slack 연결 성공! (User: $SLACK_USER)"
else
    echo "❌ Slack 연결 실패:"
    echo "$SLACK_TEST" | grep -o '"error":"[^"]*"'
    exit 1
fi

# Telegram API 테스트
echo ""
echo "📱 Telegram API 연결 테스트..."
TELEGRAM_TEST=$(curl -s "https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/getMe")

if echo "$TELEGRAM_TEST" | grep -q '"ok":true'; then
    BOT_NAME=$(echo "$TELEGRAM_TEST" | grep -o '"username":"[^"]*"' | cut -d'"' -f4)
    echo "✅ Telegram 연결 성공! (Bot: @$BOT_NAME)"
else
    echo "❌ Telegram 연결 실패:"
    echo "$TELEGRAM_TEST"
    exit 1
fi

# Python 스크립트 실행
echo ""
echo "🐍 Python 스크립트 실행..."
echo "================================"
echo ""

python3 "$SCRIPT_DIR/slack_monitor.py"

RESULT=$?

echo ""
echo "================================"
if [ $RESULT -eq 0 ]; then
    echo "✅ 테스트 성공!"
    echo ""
    echo "Telegram 앱에서 메시지를 확인하세요."
    echo ""
    echo "다음 단계: Cron Job 설정"
    echo "  crontab -e"
    echo ""
    echo "  # 매일 새벽 6시에 실행"
    echo "  0 6 * * * $SCRIPT_DIR/slack_monitor.py >> /tmp/slack_monitor_cron.log 2>&1"
else
    echo "❌ 테스트 실패 (Exit Code: $RESULT)"
    echo ""
    echo "로그 확인:"
    echo "  tail -f /tmp/slack_monitor.log"
fi
echo ""
