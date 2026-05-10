#!/bin/bash
# Slack Monitor 설정 스크립트
# Usage: ./setup_monitor.sh

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "🚀 Slack Monitor 설정 시작..."
echo "================================"
echo ""

# 1. Python 확인
echo "1️⃣  Python 버전 확인..."
if command -v python3 &> /dev/null; then
    PYTHON_VERSION=$(python3 --version)
    echo "   ✅ $PYTHON_VERSION"
else
    echo "   ❌ Python3가 설치되어 있지 않습니다."
    exit 1
fi

# 2. 필수 패키지 설치
echo ""
echo "2️⃣  필수 패키지 설치..."
pip3 install -q requests
echo "   ✅ requests 설치 완료"

# 3. 환경 변수 파일 생성
echo ""
echo "3️⃣  환경 변수 설정..."
if [ ! -f "$SCRIPT_DIR/.env" ]; then
    cp "$SCRIPT_DIR/.env.example" "$SCRIPT_DIR/.env"
    echo "   ✅ .env 파일이 생성되었습니다."
    echo "   ⚠️  $SCRIPT_DIR/.env 파일을 열어 토큰 값을 입력해주세요!"
    echo ""
    echo "   필요한 값:"
    echo "     - SLACK_USER_TOKEN"
    echo "     - TELEGRAM_BOT_TOKEN"
    echo "     - TELEGRAM_CHAT_ID"
else
    echo "   ✅ .env 파일이 이미 존재합니다."
fi

# 4. 스크립트 실행 권한 부여
echo ""
echo "4️⃣  실행 권한 설정..."
chmod +x "$SCRIPT_DIR/slack_monitor.py"
chmod +x "$SCRIPT_DIR/test_monitor.sh"
echo "   ✅ 실행 권한 부여 완료"

# 5. 테스트 실행 안내
echo ""
echo "================================"
echo "✅ 설정 완료!"
echo ""
echo "다음 단계:"
echo "  1. $SCRIPT_DIR/.env 파일 편집"
echo "  2. 토큰 값 입력"
echo "  3. 테스트: ./scripts/test_monitor.sh"
echo "  4. Cron 설정: crontab -e"
echo ""
echo "Cron 설정 예시:"
echo "  0 6 * * * $SCRIPT_DIR/slack_monitor.py >> /tmp/slack_monitor_cron.log 2>&1"
echo ""
