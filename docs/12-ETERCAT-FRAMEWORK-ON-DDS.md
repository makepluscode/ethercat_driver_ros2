# EtherCAT + RTI DDS Integration Strategy (ROS 2 탈피)

이 문서는 기존 `ethercat_driver_ros2` 스택을 기반으로, ROS 2 의존성을 제거하고 RTI Connext DDS와 직접 통신하는 제어 프레임워크 전략을 상세히 정리합니다. 목표는 다음과 같습니다:

- EtherCAT 실시간 제어 loop 유지 (`ethercat_interface` 재사용)
- Motor Control 애플리케이션과 Feedback Monitor 애플리케이션이 DDS Topics/Services를 통해 데이터 교환
- 하드 실시간 영역(필드버스)과 소프트 실시간/정보처리 영역(DDS) 간 명확한 경계 확보

## 1. High-Level Architecture

```mermaid
flowchart TD
    subgraph RT[Real-Time Core]
        ECApp[EtherCAT Core Process]
        Master[EcMaster Loop]
        Plugins[EcSlave Implementations]
    end
    subgraph DDS[RTI DDS Domain]
        MotorCtrl[Motor Control App]
        FeedbackMon[Feedback Monitor App]
        AdminTool[Commissioning & Diagnostics]
    end
    subgraph HW[EtherCAT Field Devices]
        Drives[Motor Drives]
        IOs[IO Modules / Sensors]
    end

    Master --> Drives
    Master --> IOs
    ECApp <-->|Zero-Copy Shared Memory| MotorCtrl
    ECApp -->|Telemetry QoS| FeedbackMon
    ECApp <-->|Admin Services| AdminTool
```

### 핵심 원칙
- **Isolation**: EtherCAT core는 별도 프로세스로 실행하여 하드 실시간 스케줄링을 전담. DDS 통신은 별도의 non-RT thread에서 수행.
- **DDS QoS Tuning**: RTPS transport를 공유 메모리(ICEoryx) 또는 UDPv4로 설정, Reliability와 latency budget을 모드별로 조정.
- **Topic Boundary**: EtherCAT PDO 데이터는 RT core에, DDS 영역에는 추상화된 `JointState`, `ActuatorCommand`, 상태 이벤트만 전달.

## 2. Component Breakdown

### 2.1 EtherCAT Core Process (`ec_cored`)
- 기존 `ethercat_interface` 라이브러리를 재사용하여 독립 실행 파일 구성.
- 주요 모듈
  - `EcMasterRunner`: real-time thread, `EcMaster::update()` 호출, `plugins::processData()` 수행.
  - `CommandRingBuffer`: Motor Control 앱 명령을 lock-free 구조로 수신.
  - `FeedbackPublisher`: EtherCAT 읽기 결과를 DDS `DataWriter`에 push.
  - `DiagnosticsServer`: DDS 요청에 응답하여 SDO access, 슬레이브 상태, 에러 로그를 제공.
- 스레드 구성
  - `RT Thread`: `SCHED_FIFO`, 우선 순위 49, `mlockall`. EtherCAT 사이클 담당.
  - `DDS TX Thread`: DDS `DataWriter::write()` 담당 (non-RT)
  - `DDS RX Thread`: Motor Control 명령 구독 / Pending command ring-buffer enqueue

### 2.2 Motor Control Application (`motor_ctrl_app`)
- RTI Connext DDS C++ Modern API 사용.
- 기능
  - `ActuatorCommand` 토픽 Publish (Position/Velocity/Current setpoints)
  - `ActuatorState` 토픽 Subscribe (각 joint 위치/속도/토크 feedback)
  - `CommandAck` 토픽 Subscribe (명령 적용 여부/에러 코드)
  - `SystemMode` 서비스 Client (Enable/Disable, Fault reset)
- 제어 루프
  - 고주기 모델 예: 1 kHz internal loop → DDS publish every control cycle with life cycle ID
  - QoS: `reliability=BEST_EFFORT`, `history=KEEP_LAST(2)`, `deadline=1ms`
- 실시간 요구가 높을 경우 RT core에 Shared Memory zero-copy DPDE (Distributed Data Parallelization & Execution) 활용 고려

### 2.3 Feedback Monitor Application (`feedback_monitor_app`)
- Operator dashboard, trend logging, alarm notification.
- DDS Topics:
  - `ActuatorState` Subscribe (low latency feed)
  - `DiagnosticsEvent` Subscribe (warnings, fault codes)
  - `SystemMode` Service Client (read-only query or override if permitted)
- QoS: `reliability=RELIABLE`, `history=KEEP_LAST(64)`, `latency_budget=50ms`
- 추가 기능: RTI Recording Service 연동, Historical Data Store 구축

### 2.4 Commissioning & Diagnostics Tool
- CLI/GUI로 SDO read/write, PDO mapping 검증 수행.
- DDS `DiagnosticsCommand` Request/Reply를 통해 `ec_cored`의 SDO API 호출.
- EtherCAT Master에서 제공하는 `configSlaveSdo` 재사용.

## 3. Data Model & DDS IDL

### 3.1 Topics
- `ActuatorCommand`
  ```idl
  struct ActuatorCommand {
    string actuator_id;
    uint32 command_seq;
    double position_setpoint;
    double velocity_setpoint;
    double torque_ff;
    double kp_scale;
    double kd_scale;
    builtin_interfaces::Time timestamp; // DDS builtin time
  };
  ```
- `ActuatorState`
  ```idl
  struct ActuatorState {
    string actuator_id;
    uint32 command_seq_applied;
    double position;
    double velocity;
    double torque;
    bool operational;
    uint32 fault_code;
    builtin_interfaces::Time sample_time;
  };
  ```
- `DiagnosticsEvent`
  ```idl
  struct DiagnosticsEvent {
    string source;
    uint32 severity; // 0=INFO,1=WARN,2=ERROR
    string message;
    builtin_interfaces::Time time;
  };
  ```

### 3.2 Services
- `SystemMode`
  ```idl
  struct SystemModeRequest {
    string requester;
    enum Mode { STARTUP, ENABLE, DISABLE, FAULT_RESET } target_mode;
  };

  struct SystemModeResponse {
    bool accepted;
    string reason;
  };
  ```
- `DiagnosticsCommand`
  ```idl
  struct DiagnosticsCommandRequest {
    string action; // e.g. "read_sdo","write_sdo","master_state"
    sequence<string> params;
  };

  struct DiagnosticsCommandResponse {
    bool success;
    string payload;
  };
  ```

### 3.3 QoS Profiles
- Define in `USER_qos_profiles.xml`:
  - `Profile::RT_Command`: best-effort, history depth 2, deadline 1000 µs, liveliness `MANUAL_BY_TOPIC`.
  - `Profile::Feedback`: reliable, history depth 16, deadline 5 ms, priority value (TransportPriority QoSPolicy).
  - `Profile::Diagnostics`: reliable, history depth 32, latency budget 50 ms.

## 4. EtherCAT ↔ DDS Bridge Details

### 4.1 Process Separation
- Launch `ec_cored` with `CAP_SYS_NICE`, `mlockall`, CPU affinity (isolated cores if available).
- DDS threads pinned to non-RT cores to avoid jitter.

### 4.2 Command Path
```mermaid
sequenceDiagram
    participant MotorCtrl
    participant DDS
    participant ECCore
    participant Master
    participant Drives

    MotorCtrl->>DDS: publish ActuatorCommand(seq=N)
    DDS->>ECCore: deliver sample (RT Command QoS)
    ECCore->>ECCore: enqueue to Lock-free CommandRingBuffer
    ECCore->>Master: apply command on next RT cycle
    Master->>Drives: write PDO outputs
    Master->>ECCore: confirm PDO write success
    ECCore->>DDS: publish CommandAck(seq=N)
    DDS->>MotorCtrl: deliver ack
```

#### Implementation Notes
- `CommandRingBuffer` sized for N cycles (e.g., 8). Overwrite policy: drop oldest, raise diagnostic event.
- Provide optional `shared memory` transport for local MotorCtrl deployment (RTI Connext SHMEM).
- Sequence number ensures MotorCtrl detects dropped updates.

### 4.3 Feedback Path
- `EcMaster::readData()` copies PDO inputs into plugin buffers.
- `FeedbackPublisher` aggregates data into `ActuatorState` structure per joint and writes to DDS.
- For deterministic latency, use `DataWriter::write()` from dedicated thread, reading from lock-free queue filled by RT thread via double-buffering.

### 4.4 Fault Handling
- EtherCAT `checkSlaveStates()` triggers `DiagnosticsEvent` when a slave leaves `OP` state.
- Motor Control App listens for `DiagnosticsEvent` severity `ERROR` to trigger fallback (e-stop).
- `SystemMode` service call with `FAULT_RESET` triggers `EcMaster::stop()`, reconfiguration, and re-activation.

## 5. Development Plan

1. **Refactor Build**
   - Extract `ethercat_interface` into standalone library target.
   - Create new `ec_cored` executable (CMake target) linking against RTI Connext libraries.
   - Provide stub main that loads URDF-less configuration (YAML for slaves, PDO map).

2. **DDS Infrastructure**
   - Define IDL files (`idl/` directory) and generate code via `rtiddsgen` as part of build.
   - Provide `USER_qos_profiles.xml` with tuned QoS.

3. **Command & Feedback Abstraction**
   - Implement `CommandRingBuffer` (lock-free single-writer/single-reader). Consider Moodycamel ConcurrentQueue if license-compatible.
   - Double-buffered `FeedbackCache` for deterministic read.

4. **Real-Time Threading**
   - Maintain `EcMaster::setThreadRealTime()` semantics.
   - Introduce signal-safe stop mechanism and diag event generation.

5. **Applications**
   - `motor_ctrl_app`: Provide SDK with C++ API wrappers around DDS Entities; integrate into robot control stack.
   - `feedback_monitor_app`: Implement using RTI C++/Qt for GUI metrics.

6. **Testing Strategy**
   - **Unit Tests**: Mock DDS interface (RTI Recording/Replay) to simulate command/feedback.
   - **HIL**: Connect to physical EtherCAT drives; measure jitter using oscilloscope + digital IO toggling each cycle.
   - **Latency Profiling**: Use RTI Admin Console and Wireshark for RTPS to ensure deadlines met.

7. **Deployment**
   - Provide systemd service for `ec_cored` (with real-time priorities via `LimitRTTIME` and `CPUAffinity`).
   - docker-compose profile for simulation with `felix` (RTI DDS container) and EtherCAT virtual master (e.g., SOEM dummy).

## 6. Risk & Mitigation

- **DDS Overhead on RT Thread**: Mitigate by segregating DDS writes to non-RT thread with lock-free handoff.
- **Command Drop**: Sequence numbers + ack channel, MotorCtl retries with latest setpoint.
- **EtherCAT Fault Propagation**: Diagnostics channel ensures quick detection; integrate with safety PLC if required.
- **Configuration Drift**: YAML configuration for slaves, validated on startup; use hash to confirm MotorCtrl schema compatibility.
- **Clock Synchronization**: Use DC clock from EtherCAT as reference; publish offset via `DDS TimeSync` struct if MotorCtrl requires alignment.

## 7. Migration Path from ROS 2 Stack

1. **Phase 0**: Maintain existing ROS 2 driver, add RTI DDS bridge node to experiment with data model.
2. **Phase 1**: Refactor `ethercat_driver` code to eliminate ROS 2 dependencies, compile `ec_cored` with DDS stub (no network).
3. **Phase 2**: Integrate RTI DDS, run dual publishing (ROS 2 + DDS) for coexistence testing.
4. **Phase 3**: Switch Motor Control/Feedback apps to DDS, deprecate ROS 2 interfaces.
5. **Phase 4**: Harden deployment (systemd, diagnostics), document ops playbook.

## 8. Deliverables Checklist
- [ ] IDL 및 QoS profile 정의
- [ ] `ec_cored` 실행 파일, YAML 기반 슬레이브 구성 로더
- [ ] Command/Feedback lock-free 큐, double buffering 구현
- [ ] Motor Control, Feedback Monitor 참조 애플리케이션
- [ ] Diagnostics CLI/GUI, SDO proxy 서비스
- [ ] 테스트 스위트 및 latency/jitter 리포트 템플릿
- [ ] 운영 문서 (서비스 데몬, 알람 대응 프로세스)

---

이 전략은 EtherCAT 실시간 특성과 DDS의 분산 통신 능력을 결합하여, 로봇 시스템 내 다양한 애플리케이션과 안정적으로 연동하도록 설계되었습니다. 추가 질문이나 세부 튜닝이 필요하면 알려주세요.

