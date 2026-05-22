# 🏠 리눅스 Ubuntu 24.04 LTS 스마트홈 구축 및 운영 가이드

이 문서는 우분투 24.04 환경에서 Docker 컨테이너 기반으로 **Home Assistant**, **Zigbee 3.0 동글(ZG-808Z)**, **MQTT Broker**, **Frigate AI NVR(Hikvision 카메라)** 통합 인프라를 구축하고 최적화한 전 과정을 기록한 마스터 가이드입니다.

---

## 📂 1. 시스템 디렉토리 및 권한 구조

안전한 데이터 격리와 유지보수를 위해 호스트(Ubuntu) 홈 디렉토리 아래에 통합 작업 공간을 구성하였으며, 내부 중요 작업 공간을 호스트와 공유 매핑했습니다.

*   **설치 루트 경로:** `~/homeassistant/`
*   **볼륨 매핑 구조:**
    *   `./config` ➡️ `/config` (Home Assistant 핵심 설정 데이터)
    *   `./work` ➡️ `/home/ha/work` (격리 환경 기반의 사용자 작업 공간)
    *   `./media` ➡️ `/media` (카메라 녹화 및 미디어 대용량 파일 저장소)
    *   `./frigate/config` / `storage` (Frigate AI 설정 및 NVR 전용 저장소)
    *   `./mosquitto/config` (MQTT 브로커 설정 저장소)

---

## 🛠️ 2. 통합 인프라 설정 및 구동

### 1) 통합 `docker-compose.yml` (최신 호스트 네트워크 매핑 사양)
```yaml
services:
  homeassistant:
    container_name: homeassistant
    image: homeassistant/home-assistant:stable
    restart: unless-stopped
    privileged: true
    network_mode: host
    environment:
      - TZ=Asia/Seoul
    volumes:
      - ./config:/config
      - /etc/localtime:/etc/localtime:ro
      - ./work:/home/ha/work
      - /run/dbus:/run/dbus:ro
      - ./media:/media
    devices:
      - /dev/serial/by-id/usb-1a86_USB_Serial-if00-port0:/dev/ttyUSB0
    depends_on:
      - mosquitto

  mosquitto:
    container_name: mosquitto
    image: eclipse-mosquitto:latest
    restart: unless-stopped
    ports:
      - "1883:1883"
    volumes:
      - ./mosquitto/config:/mosquitto/config
      - ./mosquitto/data:/mosquitto/data
      - ./mosquitto/log:/mosquitto/log

  frigate:
    container_name: frigate
    privileged: true
    restart: unless-stopped
    image: ghcr.io/blakeblackshear/frigate:stable
    shm_size: "128mb"
    network_mode: host
    volumes:
      - /etc/localtime:/etc/localtime:ro
      - ./frigate/config:/config
      - ./frigate/storage:/media/frigate
    env_file:
      - .env
    environment:
      - TZ=Asia/Seoul
```

### 2) MQTT 연결 실패 해결을 위한 `mosquitto.conf` 설정
*   **경로:** `~/homeassistant/mosquitto/config/mosquitto.conf`
*   **파일 내용:**
    ```text
    listener 1883 0.0.0.0
    allow_anonymous true
    ```

---

## 🛠️ 3. 4단계 화면 최종 마감 가이드 및 트러블슈팅

### 🚨 Frigate 연동은 되었으나 센서가 "사용할 수 없음"으로 뜨는 에러
*   **원인:** Frigate AI 서버가 사람/사물 감지 실시간 패킷을 MQTT Broker로 던져야 하나, `config.yml` 내 `mqtt: host` 경로가 루프백(127.0.0.1) 격차로 차단되어 발생한 데이터 단절 현상.
*   **해결책:** Frigate 설정 내 `mqtt.host` 경로를 실제 우분투의 사설 고정망 IP 명세인 `192.168.100.209`로 강제 바인딩 처리하여 통신 선로를 완전 매칭함.

---

## ⚙️ 4. 핵심 장치 및 인프라 연동 내역

### 1) Zigbee 3.0 USB Dongle (ZG-808Z)
*   **칩셋 특징:** TI CC2652P1 + CH340C 기반, Z-Stack 코디네이터 펌웨어 내장 [Instruction Manual].
*   **고정 고유 ID 경로 수립:** 포트 무작위 변경을 방지하기 위해 `/dev/serial/by-id/usb-1a86_USB_Serial-if00-port0` 경로를 컨테이너 내부 `/dev/ttyUSB0`으로 패스스루 완료.
*   **통합 환경:** 내장 ZHA(Zigbee Home Automation) 엔진으로 직결 구동 확인 및 Tuya 기반 지그비 기기 정상 데이터 수신 검증 완료.

### 2) 노트북 내장 Bluetooth 연동
*   호스트 D-Bus 소켓 가상 볼륨 매핑(`- /run/dbus:/run/dbus:ro`)을 통해 Docker 분리벽을 해제하고 노트북 고유 블루투스를 HA Bluetooth 통합구성요소로 인식 완료.

### 3) Hikvision CCTV 및 Frigate AI 연동
*   하이크비전 규격에 부합하는 표준 초저지연 RTSP 스트리밍 채널 수립 (`/Streaming/channels/101` - 고화질, `102` - 저화질).
*   VLC 미디어 플레이어의 네트워크 캐싱 필터를 조정하여(1000ms ➡️ 0ms) HA 및 하드웨어 디코딩 엔진과의 실시간 통신 싱크(약 0.1초 미만 오차) 검증 확보.

---

## 🤖 5. 주요 자동화 및 스크립트 코드

### 1) 핑거봇(푸시 모드) 100회 정밀 반복 자동화
핑거봇이 켜기/끄기 명령 시 매번 물리 동작을 수행하는 '푸시(Toggle) 모드' 특성에 맞춰 박자가 꼬이지 않도록 커스텀 빌드된 코드입니다.
```yaml
alias: "핑거봇 푸시모드 100회 반복 루프"
sequence:
  - repeat:
      count: 100
      sequence:
        - action: switch.toggle
          target:
            entity_id: switch.fingerbot_entity_id
        - delay: "00:00:10"
        - action: switch.toggle
          target:
            entity_id: switch.fingerbot_entity_id
        - delay: "00:00:05"
```

### 2) 가상 도우미 기반 안전 중지 루프 자동화
메모리에 상주한 무한 루프가 시스템을 다운시키지 않도록, 대시보드의 가상 토글 스위치(`input_boolean`) 상태를 매 박자마다 감시하여 즉시 안전 탈출(Abort) 및 파괴(`mode: restart`)를 지시하는 진보된 자동화 스크립트입니다.
*   **사용 조건:** HA 도우미 메뉴에서 `input_boolean.pinggeobos_rupeu_seuwichi` 생성 후 연동. 스위치를 끄면 백그라운드 딜레이 프로세스가 즉시 소멸합니다.

### 3) 타임스탬프 카메라 즉시 녹화 스크립트
버튼을 터치한 시점의 실시간 날짜와 시각을 파일명으로 치환(`now().strftime('%Y-%m-%d_%H-%M-%S')`)하여 격리된 `/media` 디렉토리에 타임라인 형태로 비디오 파편을 누적하는 스크립트입니다.

---

## 🚀 6. 통합 쉘 관리 스크립트 (`ha`)

우분투 터미널 어디서나 단 3글자로 스마트홈 전체 컨테이너 및 로그를 정밀 제어할 수 있는 매니징 툴킷입니다. `~/.local/bin/ha` 경로에 바이너리로 컴파일(등록)되어 있습니다.

*   **위치:** `~/.local/bin/ha` (실행 권한 `chmod +x` 인가 완료)
*   **사용 가능 명령어 일람:**
    *   `ha up`: `docker compose up -d`를 수행하여 HA, MQTT, Frigate 엔진 순차 일괄 부팅.
    *   `ha down`: 실행 중인 인프라 안전 적재 중지 및 정리.
    *   `ha restart`: 컴포즈 및 환경 설정 수정 시 메모리 잔류 데이터 유실 없이 완벽히 청소 후 리부팅.
    *   `ha logs`: 전체 컨테이너의 스트리밍 통신 패킷 에러 실시간 추적 로그 모니터링 (`Ctrl + C` 종료).
    *   `ha status`: 현재 올라와 있는 인프라의 컨테이너 상태(Health) 및 업타임 스캔.
