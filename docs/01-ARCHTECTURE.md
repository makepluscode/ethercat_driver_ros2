# ARCHTECTURE

이 문서는 `ethercat_driver_ros2` 스택의 핵심 구조를 한눈에 보여줍니다. 설명은 주로 English로 진행하지만, 한국어 코멘트를 추가하여 빠르게 이해할 수 있도록 했습니다.

## High-Level Overview
- `ethercat_interface`: IgH EtherCAT Master C API와 직접 통신하는 core layer. 도메인, PDO/SDO 관리, thread priority 등을 관리합니다.
- `ethercat_driver`: `ros2_control` HW interface 구현. URDF parameters를 파싱하고 pluginlib 기반 EtherCAT 슬레이브 인스턴스를 연결합니다.
- `ethercat_generic_plugins`: 재사용 가능한 슬레이브 구현 세트. `EcSlave` 인터페이스를 확장하며, 공통 IO와 CiA402 drive 동작을 제공합니다.
- `ethercat_manager`: 고급 master lifecycle, async IO, SDO service 노드. ros2 service interface를 통해 diagnostics를 노출합니다.
- `ethercat_msgs`: SDO 요청/응답을 위한 custom ROS 2 service definitions.

## Architecture Flow
실시간 제어 loop은 ROS 2 controller manager에서 시작되어 EtherCAT fieldbus까지 이어집니다.

```mermaid
flowchart TD
    subgraph ROS2[ros2_control Layer]
        CM[Controller Manager]
        ED[EthercatDriver<br/>(SystemInterface)]
    end
    subgraph Master[ethercat_interface]
        EM[EcMaster]
        IO[EcMasterAsync / AsyncIo]
    end
    subgraph Plugins[ethercat_generic_plugins]
        GS[Generic Slave]
        C402[CiA402 Drive]
    end
    subgraph Fieldbus[IgH EtherCAT + Devices]
        PDO[PDO Domains]
        Slaves[Physical EtherCAT Slaves]
    end

    CM -- lifecycle API --> ED
    ED -- config & pluginlib load --> Plugins
    ED -- register slaves --> EM
    EM -- async update --> IO
    IO -- PDO read/write --> PDO
    PDO -- process data --> Slaves
    Slaves -- feedback --> ED
```

## Lifecycle Sequence
1. `on_init()`: URDF를 파싱하여 `ec_module` 파라미터 세트를 준비하고 pluginlib으로 슬레이브를 로드합니다.
2. `on_configure()`: ROS 2 린 lifecycle 요구에 맞춰 초기 상태 설정. (현재 minimal setup, custom checks 추가 가능)
3. `on_activate()`: `EcMaster`에 all declared slaves를 등록하고, SDO configuration을 다운로드한 뒤 bus operational 상태를 polling 합니다.
4. `read()/write()`: `std::mutex` 기반 non-blocking lock을 사용하여 실시간 loop에서 EtherCAT PDO 데이터를 업데이트합니다.
5. `on_deactivate()`: Master를 clean stop하여 fieldbus를 안전하게 종료합니다.

## Plugin Strategy
- Each `EcSlave` derivative exposes `setupSlave()`, `read()`, `write()`, `processData()` hooks.
- Parameter names follow `ec_module.param[@name]` descriptors in URDF. 예: `alias`, `position`, `vendor_id`.
- Pluginlib exports are declared in `ethercat_driver_plugin.xml`와 각 plugin package의 `<export>` 섹션.
- 확장 팁: 새 디바이스 추가 시 `ethercat_generic_plugins` 패키지 구조를 복제하고 plugin XML에 등록합니다.

## Real-Time & Deployment Notes
- `control_frequency` 파라미터는 Hz 단위로 `on_activate()`에서 읽으며, `EcMaster::setCtrlFrequency()`로 전달됩니다.
- IgH EtherCAT Master는 PREEMPT_RT 커널에서 best latency를 제공. 커널 업데이트 후 `make modules_install` 필수.
- Field network 설정은 `/etc/sysconfig/ethercat`에서 MAC address 지정. (문서 `INSTALL.md` 참고)
- Diagnostics: `ethercat_manager` 패키지의 서비스/토픽을 사용하여 실시간 상태를 조회하거나 SDO 커맨드를 실행합니다.

## Observatory Checklist (빠른 점검)
- URDF `ros2_control` block에 모든 `ec_module`이 제대로 선언되었는지 확인
- Controller manager와 EthercatDriver를 동일한 executor에서 실행하여 deterministic scheduling 확보
- EtherCAT slaves는 OP 상태(`ethercat slaves`)인지 수시로 확인
- Pre-commit hooks로 formatting/linting을 유지해 CI 안정성 확보

