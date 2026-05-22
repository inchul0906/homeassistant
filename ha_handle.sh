#!/bin/bash

HA_DIR="$HOME/homeassistant"

function show_usage() {
    echo "================================================="
    echo " SmartHome Docker 통합 제어 스크립트 (ha) - v2.0"
    echo "================================================="
    echo "Usage: ha [up|down|restart|logs|status]"
    echo "  up      : 전체 컨테이너 통합 시작"
    echo "  down    : 전체 컨테이너 안전 정지"
    echo "  restart : 좀비 프로세스 강제 사살 후 안전 재시작"
    echo "  logs    : 실시간 통합 로그 출력"
    echo "  status  : 컨테이너 상태 확인"
    exit 1
}

if [ -z "$1" ]; then
    show_usage
fi

if [ ! -d "$HA_DIR" ]; then
    echo "❌ 에러: 스마트홈 폴더($HA_DIR)를 찾을 수 없습니다."
    exit 1
fi

cd "$HA_DIR" || exit 1

case "$1" in
    up)
        echo "🔄 [시작] 스마트홈 서비스를 구동합니다..."
        docker compose up -d
        ;;
    down)
        echo "🛑 [중지] 서비스를 정지합니다..."
        docker compose down -t 5 || {
            echo "⚠️ 일반 종료 실패! 강제 사살(Kill) 모드를 발동합니다..."
            docker kill frigate homeassistant mosquitto go2rtc 2>/dev/null
            docker compose down
        }
        ;;
    restart)
        echo "♻️ [강제 재시작] 좀비 컨테이너 파괴 및 초기화를 시작합니다..."
        # 1. 굳어버린 컨테이너들을 강제로 즉시 사살
        echo "💥 1/3: 실행 중인 모든 컨테이너 강제 정지(Kill) 명령 송신..."
        docker kill frigate homeassistant mosquitto go2rtc 2>/dev/null
        
        # 2. 도커 컴포즈 리소스 클린 정리
        echo "🧹 2/3: 찌꺼기 리소스 네트워크 및 컨테이너 전면 해제..."
        docker compose down --remove-orphans
        
        # 3. 깨끗한 상태에서 다시 올리기
        echo "🚀 3/3: 스마트홈 인프라 깨끗하게 새로 고정 부팅..."
        docker compose up -d
        echo "✅ 재시작 완료! 유령 루프와 좀비 프로세스가 모두 청소되었습니다."
        ;;
    logs)
        echo "📋 [로그] 실시간 로그 출력 (종료: Ctrl+C)"
        docker compose logs -f --tail=100
        ;;
    status)
        docker compose ps
        ;;
    *)
        show_usage
        ;;
esac

