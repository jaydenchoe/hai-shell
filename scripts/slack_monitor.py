#!/usr/bin/env python3
"""
Slack Daily Monitor - Hermes Agent Integration
매일 새벽 6시에 Slack 채널/DM을 모니터링하고 Telegram으로 요약 전송

Usage:
    python3 slack_monitor.py

Environment Variables:
    SLACK_USER_TOKEN - Slack User Token
    TELEGRAM_BOT_TOKEN - Telegram Bot Token
    TELEGRAM_CHAT_ID - Telegram Chat ID
"""

import os
import sys
import requests
from datetime import datetime, timedelta
import json
import logging
from typing import List, Dict, Optional

# 로깅 설정
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[
        logging.FileHandler('/tmp/slack_monitor.log'),
        logging.StreamHandler(sys.stdout)
    ]
)
logger = logging.getLogger(__name__)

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

# 액션 키워드
ACTION_KEYWORDS = [
    '요청', '확인', '공유', '업데이트', '필요', '해주', '부탁',
    '검토', '리뷰', '피드백', '승인', '완료', '작성', '제출',
    '멘토링', '컨설팅', '질문', '일정', '미팅'
]


def validate_env_vars():
    """환경 변수 검증"""
    missing = []
    if not SLACK_TOKEN:
        missing.append('SLACK_USER_TOKEN')
    if not TELEGRAM_BOT_TOKEN:
        missing.append('TELEGRAM_BOT_TOKEN')
    if not TELEGRAM_CHAT_ID:
        missing.append('TELEGRAM_CHAT_ID')

    if missing:
        logger.error(f"Missing environment variables: {', '.join(missing)}")
        return False
    return True


def get_slack_messages(channel_id: str, hours: int = 24) -> List[Dict]:
    """Slack 채널 또는 DM에서 최근 메시지 조회

    Args:
        channel_id: Slack 채널 또는 DM ID
        hours: 조회할 시간 범위 (기본 24시간)

    Returns:
        메시지 리스트
    """
    url = 'https://slack.com/api/conversations.history'

    # 지정된 시간 전 타임스탬프
    past_time = datetime.now() - timedelta(hours=hours)
    oldest = past_time.timestamp()

    headers = {
        'Authorization': f'Bearer {SLACK_TOKEN}',
        'Content-Type': 'application/json'
    }

    params = {
        'channel': channel_id,
        'oldest': oldest,
        'limit': 100
    }

    try:
        response = requests.get(url, headers=headers, params=params, timeout=10)
        data = response.json()

        if not data.get('ok'):
            logger.error(f"Error fetching {channel_id}: {data.get('error')}")
            return []

        messages = data.get('messages', [])
        logger.info(f"Fetched {len(messages)} messages from {channel_id}")
        return messages

    except Exception as e:
        logger.error(f"Exception fetching messages from {channel_id}: {str(e)}")
        return []


def analyze_messages(messages: List[Dict], channel_name: str) -> Optional[Dict]:
    """메시지 분석 및 액션 아이템 추출

    Args:
        messages: 메시지 리스트
        channel_name: 채널 이름

    Returns:
        분석 결과 딕셔너리
    """
    if not messages:
        return None

    action_items = []

    for msg in messages:
        text = msg.get('text', '')

        # 액션 키워드 포함 여부 확인
        if any(keyword in text for keyword in ACTION_KEYWORDS):
            action_items.append({
                'text': text[:200],  # 최대 200자
                'user': msg.get('user', 'Unknown'),
                'ts': datetime.fromtimestamp(float(msg['ts'])).strftime('%m/%d %H:%M'),
                'full_text': text  # 전체 텍스트 보관
            })

    return {
        'channel': channel_name,
        'message_count': len(messages),
        'action_items': action_items
    }


def generate_summary() -> str:
    """전체 요약 생성

    Returns:
        Markdown 형식의 요약 문자열
    """
    now = datetime.now()
    summary = f"📊 *Slack 모니터링 리포트*\n"
    summary += f"📅 {now.strftime('%Y년 %m월 %d일 %H:%M')}\n"
    summary += "━━━━━━━━━━━━━━━━━━━━\n\n"

    all_results = []
    total_messages = 0

    # 채널 모니터링
    summary += "📢 *채널 업데이트*\n\n"
    for channel_id, channel_name in CHANNELS.items():
        messages = get_slack_messages(channel_id)
        result = analyze_messages(messages, channel_name)

        if result and result['message_count'] > 0:
            all_results.append(result)
            total_messages += result['message_count']

            summary += f"*{channel_name}*\n"
            summary += f"  📨 메시지: {result['message_count']}개\n"

            if result['action_items']:
                summary += f"  ⚠️ 액션: {len(result['action_items'])}개\n"
            else:
                summary += f"  ✅ 액션 없음\n"
            summary += "\n"

    # DM 모니터링
    summary += "💬 *DM 업데이트*\n\n"
    for dm_id, dm_name in DMS.items():
        messages = get_slack_messages(dm_id)
        result = analyze_messages(messages, dm_name)

        if result and result['message_count'] > 0:
            all_results.append(result)
            total_messages += result['message_count']

            summary += f"*{dm_name}*\n"
            summary += f"  📨 메시지: {result['message_count']}개\n"

            if result['action_items']:
                summary += f"  ⚠️ 액션: {len(result['action_items'])}개\n"
            else:
                summary += f"  ✅ 액션 없음\n"
            summary += "\n"

    # 전체 통계
    total_actions = sum(len(r['action_items']) for r in all_results)
    summary += "━━━━━━━━━━━━━━━━━━━━\n"
    summary += f"📊 *전체 통계*\n"
    summary += f"  • 총 메시지: {total_messages}개\n"
    summary += f"  • 액션 아이템: {total_actions}개\n\n"

    # 액션 아이템 상세
    if total_actions > 0:
        summary += "⚠️ *대응 필요 항목*\n\n"

        action_count = 0
        for result in all_results:
            if result['action_items']:
                summary += f"*[{result['channel']}]*\n"

                # 채널별 최대 3개까지만 표시
                for item in result['action_items'][:3]:
                    action_count += 1
                    text = item['text'].replace('\n', ' ')[:100]
                    summary += f"{action_count}. {item['ts']} - {text}...\n"

                # 더 많은 액션이 있으면 표시
                if len(result['action_items']) > 3:
                    remaining = len(result['action_items']) - 3
                    summary += f"   _...외 {remaining}개 더 있음_\n"

                summary += "\n"

        summary += "💡 Slack에서 상세 내용을 확인해주세요.\n"
    else:
        summary += "✅ *대응이 필요한 항목이 없습니다.*\n"

    return summary


def send_telegram(message: str) -> bool:
    """Telegram으로 메시지 전송

    Args:
        message: 전송할 메시지

    Returns:
        성공 여부
    """
    url = f'https://api.telegram.org/bot{TELEGRAM_BOT_TOKEN}/sendMessage'

    payload = {
        'chat_id': TELEGRAM_CHAT_ID,
        'text': message,
        'parse_mode': 'Markdown'
    }

    try:
        response = requests.post(url, json=payload, timeout=10)
        data = response.json()

        if data.get('ok'):
            logger.info("✅ Telegram 전송 성공")
            return True
        else:
            logger.error(f"❌ Telegram 전송 실패: {data.get('description')}")
            return False

    except Exception as e:
        logger.error(f"❌ Telegram 전송 중 오류: {str(e)}")
        return False


def main():
    """메인 실행 함수"""
    logger.info("=" * 50)
    logger.info("Slack Monitor Started")
    logger.info("=" * 50)

    # 환경 변수 검증
    if not validate_env_vars():
        sys.exit(1)

    try:
        # 요약 생성
        logger.info("Generating summary...")
        summary = generate_summary()

        # 로그에 요약 출력
        logger.info("\n" + summary)

        # Telegram 전송
        logger.info("Sending to Telegram...")
        success = send_telegram(summary)

        if success:
            logger.info(f"✅ 리포트 전송 완료: {datetime.now()}")
            return 0
        else:
            logger.error("❌ 리포트 전송 실패")
            return 1

    except Exception as e:
        error_msg = f"❌ 오류 발생: {str(e)}"
        logger.error(error_msg, exc_info=True)

        # 오류도 Telegram으로 전송 시도
        try:
            send_telegram(f"🚨 *Slack Monitor 오류*\n\n{error_msg}")
        except:
            pass

        return 1

    finally:
        logger.info("=" * 50)
        logger.info("Slack Monitor Finished")
        logger.info("=" * 50)


if __name__ == '__main__':
    sys.exit(main())
