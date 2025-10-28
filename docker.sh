#!/bin/bash
# Docker 컨테이너 실행 스크립트
# EtherCAT Driver ROS2 개발 환경에 쉽게 접속하기 위한 유틸리티

set -euo pipefail  # 에러/정의되지 않은 변수/파이프 실패 시 스크립트 중단

# 색상 정의 (가독성 향상)
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

usage() {
    cat <<EOF
사용법: ./docker.sh [옵션]

옵션:
  --build          Docker 이미지를 강제로 다시 빌드합니다.
  --cmd "<명령>"  컨테이너 시작 시 실행할 명령을 지정합니다.
  -h, --help       도움말을 표시하고 종료합니다.

명령이 지정되지 않으면 컨테이너에서 인터랙티브 Bash 셸이 시작됩니다.
EOF
}

if ! command -v docker >/dev/null 2>&1; then
    echo -e "${RED}docker 명령어를 찾을 수 없습니다. 설치를 확인하세요.${NC}"
    exit 1
fi

FORCE_BUILD=false
CUSTOM_COMMAND=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --build)
            FORCE_BUILD=true
            ;;
        --cmd)
            shift
            if [[ $# -eq 0 ]]; then
                echo -e "${RED}--cmd 옵션에는 실행할 명령을 지정해야 합니다.${NC}"
                exit 1
            fi
            CUSTOM_COMMAND="$1"
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo -e "${RED}알 수 없는 옵션: $1${NC}"
            usage
            exit 1
            ;;
    esac
    shift
done

# Docker 이미지 이름
IMAGE_NAME="ethercat_driver_ros2:humble"

# Docker 이미지 존재 확인
if $FORCE_BUILD || ! docker images | grep -q "ethercat_driver_ros2.*humble"; then
    if ! $FORCE_BUILD; then
        echo -e "${YELLOW}Docker 이미지를 찾을 수 없습니다.${NC}"
        echo -e "${YELLOW}이미지를 빌드하시겠습니까? (y/n)${NC}"
        read -r response
        if [[ ! "$response" =~ ^[Yy]$ ]]; then
            echo -e "${RED}이미지가 필요합니다. 종료합니다.${NC}"
            exit 1
        fi
    fi

    echo -e "${GREEN}Docker 이미지 빌드 중...${NC}"
    docker build --tag "${IMAGE_NAME}" --file .docker/Dockerfile .
fi

# 현재 디렉토리 경로
WORKSPACE_DIR=$(pwd)

echo -e "${GREEN}==================================================${NC}"
echo -e "${GREEN}  EtherCAT Driver ROS2 개발 컨테이너 시작${NC}"
echo -e "${GREEN}==================================================${NC}"
echo -e "워크스페이스: ${YELLOW}/ros${NC}"
echo -e "마운트 경로: ${YELLOW}${WORKSPACE_DIR}${NC}"
echo -e ""
echo -e "사용 가능한 명령어:"
echo -e "  ${YELLOW}colcon build${NC}               - 프로젝트 빌드"
echo -e "  ${YELLOW}colcon test${NC}                - 테스트 실행"
echo -e "  ${YELLOW}colcon test-result --verbose${NC} - 테스트 결과 확인"
echo -e "  ${YELLOW}. install/setup.bash${NC}       - 빌드된 패키지 환경 설정"
echo -e "${GREEN}==================================================${NC}"
echo -e ""

# Docker 컨테이너 실행
# --rm: 컨테이너 종료 시 자동 삭제
# -it: 인터랙티브 터미널 모드
# --name: 컨테이너 이름 지정
# -v: 볼륨 마운트 (현재 디렉토리 -> /ros)
# -w: 작업 디렉토리 설정
# --network=host: 호스트 네트워크 사용 (ROS 통신에 유용)
docker run --rm -it \
    --name ethercat_dev \
    -v "${WORKSPACE_DIR}":/ros \
    -w /ros \
    --network=host \
    ${IMAGE_NAME} \
    /bin/bash -c "
        # ROS 2 환경 자동 설정
        source /opt/ros/humble/setup.bash

        # 의존성 자동 설치 (빌드가 없거나 첫 실행 시)
        if [ ! -d /ros/install ] || [ ! -f /ros/.deps_installed ]; then
            echo -e '${YELLOW}ROS 2 의존성을 확인하고 설치합니다...${NC}'
            rosdep install --ignore-src --from-paths . -y -r
            touch /ros/.deps_installed
            echo -e '${GREEN}의존성 설치가 완료되었습니다.${NC}'
        fi

        # install 디렉토리가 있으면 자동으로 소스
        if [ -f /ros/install/setup.bash ]; then
            echo -e '${GREEN}빌드된 워크스페이스 환경을 로드했습니다.${NC}'
            source /ros/install/setup.bash
        fi

        # 사용자에게 환경 정보 표시
        echo -e '${GREEN}ROS 2 Humble 환경이 활성화되었습니다.${NC}'
        echo -e 'ROS_DISTRO: ${YELLOW}'\$ROS_DISTRO'${NC}'
        echo -e 'PWD: ${YELLOW}'\$(pwd)'${NC}'
        echo -e ''

        if [ -n '${CUSTOM_COMMAND}' ]; then
            echo -e '${GREEN}사용자 명령을 실행합니다:${NC} ${YELLOW}${CUSTOM_COMMAND}${NC}'
            bash -lc '${CUSTOM_COMMAND}'
        fi

        # Bash 셸 시작
        exec /bin/bash
    "

echo -e "${GREEN}컨테이너를 종료했습니다.${NC}"
