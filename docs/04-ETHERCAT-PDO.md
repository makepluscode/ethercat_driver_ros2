# EtherCAT PDO 완전 가이드

> **Process Data Object (PDO)** - EtherCAT 실시간 데이터 교환의 핵심 메커니즘

## 📑 목차

1. [PDO 기본 개념](#1-pdo-기본-개념)
2. [PDO 타입: RPDO vs TPDO](#2-pdo-타입-rpdo-vs-tpdo)
3. [프로젝트 아키텍처](#3-프로젝트-아키텍처)
4. [YAML 설정 파일 이해](#4-yaml-설정-파일-이해)
5. [데이터 흐름 상세 분석](#5-데이터-흐름-상세-분석)
6. [코드 구현 분석](#6-코드-구현-분석)
7. [테스트 코드로 배우기](#7-테스트-코드로-배우기)
8. [실전 예제](#8-실전-예제)
9. [디버깅 가이드](#9-디버깅-가이드)
10. [FAQ](#10-faq)

---

## 1. PDO 기본 개념

### 1.1 PDO란 무엇인가?

**PDO (Process Data Object)**는 EtherCAT에서 **실시간 데이터 교환**을 위한 메커니즘입니다.

```mermaid
graph LR
    A[ROS 2 Controller] -->|명령| B[PDO]
    B -->|실시간 전송| C[EtherCAT 슬레이브]
    C -->|상태 피드백| B
    B -->|상태| A

    style B fill:#f9f,stroke:#333,stroke-width:4px
```

### 1.2 실생활 비유

PDO를 이해하기 위한 간단한 비유:

```mermaid
graph TB
    subgraph "우편 시스템 (SDO - 느림)"
        A1[보낸이] -->|주소 작성| A2[우편물]
        A2 -->|우체국 경유| A3[배달 확인]
        A3 -->|배달| A4[받는이]
    end

    subgraph "게시판 시스템 (PDO - 빠름)"
        B1[작성자] -->|정해진 위치에 게시| B2[게시판]
        B2 -->|실시간 확인| B3[독자]
    end

    style A2 fill:#faa,stroke:#333
    style B2 fill:#afa,stroke:#333
```

**핵심 차이점:**

| 구분 | SDO (Service Data Object) | PDO (Process Data Object) |
|------|---------------------------|---------------------------|
| **목적** | 설정 및 파라미터 읽기/쓰기 | 실시간 데이터 교환 |
| **속도** | 느림 (수십 ms) | 매우 빠름 (< 1 ms) |
| **사용 시점** | 초기화, 설정 변경 | 제어 루프 실행 중 |
| **신뢰성** | 높음 (확인 응답) | 중간 (주기적 전송) |
| **예시** | 모터 최대 속도 설정 | 실시간 위치 명령 |

### 1.3 PDO의 핵심 특징

```mermaid
mindmap
  root((PDO))
    실시간성
      1ms 이하 주기
      결정적 지연시간
      동기화 가능
    효율성
      고정 메모리 맵
      오버헤드 최소화
      배치 전송
    구조화
      YAML 설정
      타입 안전성
      자동 매핑
```

---

## 2. PDO 타입: RPDO vs TPDO

### 2.1 방향성 이해

```mermaid
sequenceDiagram
    participant ROS2 as ROS 2 Controller
    participant Driver as EtherCAT Driver
    participant Master as EtherCAT Master
    participant Slave as 모터 드라이브

    Note over ROS2,Slave: RPDO (Receive PDO) - 명령 전달
    ROS2->>Driver: command_interface 설정
    Driver->>Master: RPDO 데이터 준비
    Master->>Slave: 명령 전송 (RPDO)

    Note over ROS2,Slave: TPDO (Transmit PDO) - 상태 수신
    Slave->>Master: 상태 전송 (TPDO)
    Master->>Driver: TPDO 데이터 수신
    Driver->>ROS2: state_interface 업데이트
```

### 2.2 RPDO (Receive PDO)

**관점: EtherCAT 슬레이브(모터) 기준**

```mermaid
graph LR
    A[ROS 2 Controller] -->|명령 생성| B[command_interface]
    B -->|write()| C[EthercatDriver]
    C -->|RPDO 처리| D[EtherCAT Master]
    D -->|네트워크 전송| E[슬레이브가 수신]

    style E fill:#f96,stroke:#333,stroke-width:2px
```

**RPDO 데이터 예시:**
- **0x607A**: Target Position (목표 위치)
- **0x60FF**: Target Velocity (목표 속도)
- **0x6071**: Target Torque (목표 토크)
- **0x6040**: Control Word (제어 명령)

### 2.3 TPDO (Transmit PDO)

**관점: EtherCAT 슬레이브(모터) 기준**

```mermaid
graph LR
    A[슬레이브가 송신] -->|네트워크 전송| B[EtherCAT Master]
    B -->|TPDO 처리| C[EthercatDriver]
    C -->|read()| D[state_interface]
    D -->|상태 피드백| E[ROS 2 Controller]

    style A fill:#9f6,stroke:#333,stroke-width:2px
```

**TPDO 데이터 예시:**
- **0x6064**: Position Actual Value (현재 위치)
- **0x606C**: Velocity Actual Value (현재 속도)
- **0x6077**: Torque Actual Value (현재 토크)
- **0x6041**: Status Word (상태 정보)

### 2.4 메모리 관점에서 이해하기

```mermaid
graph TB
    subgraph "EtherCAT Domain Memory (공유 메모리)"
        subgraph "RPDO 영역 (마스터 → 슬레이브)"
            R1[Byte 0-3: Target Position]
            R2[Byte 4-7: Target Velocity]
            R3[Byte 8-9: Target Torque]
            R4[Byte 10-11: Control Word]
        end

        subgraph "TPDO 영역 (슬레이브 → 마스터)"
            T1[Byte 12-15: Actual Position]
            T2[Byte 16-19: Actual Velocity]
            T3[Byte 20-21: Actual Torque]
            T4[Byte 22-23: Status Word]
        end
    end

    ROS2[ROS 2] -->|write| R1
    ROS2 -->|write| R2
    T1 -->|read| ROS2
    T2 -->|read| ROS2

    style R1 fill:#fcc,stroke:#333
    style R2 fill:#fcc,stroke:#333
    style T1 fill:#cfc,stroke:#333
    style T2 fill:#cfc,stroke:#333
```

**핵심 개념:**
- **Domain Memory**: EtherCAT 마스터와 슬레이브가 공유하는 메모리 공간
- **Write (RPDO)**: ROS 2가 이 메모리에 명령을 쓰고, 마스터가 슬레이브로 전송
- **Read (TPDO)**: 슬레이브가 상태를 전송하면, 마스터가 메모리에 쓰고 ROS 2가 읽음

---

## 3. 프로젝트 아키텍처

### 3.1 전체 시스템 구조

```mermaid
graph TB
    subgraph "ROS 2 Control Layer"
        A[JointTrajectoryController]
        B[Controller Manager]
    end

    subgraph "Hardware Interface Layer"
        C[EthercatDriver]
        D[command_interface]
        E[state_interface]
    end

    subgraph "EtherCAT Interface Layer"
        F[EcMaster]
        G[EcSlave Plugin]
        H[EcPdoChannelManager]
    end

    subgraph "IgH EtherCAT Master"
        I[ecrt_master]
        J[Domain Memory]
    end

    subgraph "Physical Layer"
        K[Network Adapter]
        L[EtherCAT Cable]
        M[Motor Drive]
    end

    A -->|목표 궤적| B
    B -->|명령| D
    B <-->|상태| E
    D --> C
    E --> C
    C <-->|read/write| F
    F <--> G
    G <--> H
    F <--> I
    I <--> J
    J <--> K
    K <--> L
    L <--> M

    style C fill:#ff9,stroke:#333,stroke-width:3px
    style F fill:#9ff,stroke:#333,stroke-width:3px
    style H fill:#f9f,stroke:#333,stroke-width:3px
```

### 3.2 패키지 구조

```mermaid
graph TB
    subgraph "ethercat_driver_ros2 프로젝트"
        subgraph "ethercat_interface"
            A1[EcMaster]
            A2[EcSlave]
            A3[EcPdoChannelManager]
            A4[EcSdoManager]
        end

        subgraph "ethercat_driver"
            B1[EthercatDriver]
            B2[hardware_interface 구현]
        end

        subgraph "ethercat_generic_plugins"
            C1[GenericEcSlave]
            C2[EcCiA402Drive]
        end

        subgraph "ethercat_msgs"
            D1[ROS 2 메시지 정의]
        end
    end

    B1 --> A1
    B1 --> A2
    C1 --> A2
    C1 --> A3
    C2 --> C1

    style A3 fill:#f9f,stroke:#333,stroke-width:2px
    style B1 fill:#ff9,stroke:#333,stroke-width:2px
```

### 3.3 클래스 관계도

```mermaid
classDiagram
    class EthercatDriver {
        +on_init()
        +on_configure()
        +on_activate()
        +read()
        +write()
        -EcMaster master_
        -vector~EcSlave~ ec_modules_
    }

    class EcMaster {
        +activate()
        +readData()
        +writeData()
        +addSlave()
        -ec_master_t* master_
        -DomainInfo* domain_info_
    }

    class EcSlave {
        <<interface>>
        +setupSlave()
        +processData()
        +initialized()
    }

    class GenericEcSlave {
        +setupSlave()
        +processData()
        +setup_from_config()
        #vector~EcPdoChannelManager~ pdo_channels_info_
    }

    class EcCiA402Drive {
        +processData()
        +initialized()
        -uint16_t control_word_
        -uint16_t status_word_
        -DeviceState state_
    }

    class EcPdoChannelManager {
        +ec_read()
        +ec_write()
        +ec_update()
        +load_from_config()
        -PdoType pdo_type
        -uint16_t index
        -string data_type
        -double factor
    }

    EthercatDriver --> EcMaster
    EthercatDriver --> EcSlave
    EcSlave <|-- GenericEcSlave
    GenericEcSlave <|-- EcCiA402Drive
    GenericEcSlave --> EcPdoChannelManager

    note for EcPdoChannelManager "PDO 데이터 변환의\n핵심 클래스"
```

---

## 4. YAML 설정 파일 이해

### 4.1 설정 파일 구조

```mermaid
graph TB
    A[YAML 설정 파일]
    A --> B[기본 정보]
    A --> C[SDO 설정]
    A --> D[RPDO 정의]
    A --> E[TPDO 정의]

    B --> B1[vendor_id]
    B --> B2[product_id]
    B --> B3[assign_activate]

    C --> C1[초기화 파라미터]
    C --> C2[작동 모드 설정]

    D --> D1[명령 채널 매핑]
    D --> D2[기본값 설정]

    E --> E1[상태 채널 매핑]
    E --> E2[단위 변환 계수]

    style D fill:#fcc,stroke:#333
    style E fill:#cfc,stroke:#333
```

### 4.2 실제 YAML 예시 분석

```yaml
# 기본 디바이스 정보
vendor_id: 0x000000fb        # 제조사 ID (Maxon)
product_id: 0x63500000       # 제품 코드 (EPOS4 50/5)
assign_activate: 0x0300      # DC 동기화 레지스터
auto_fault_reset: true       # 자동 오류 복구

# SDO: 초기화 시 한 번 설정하는 파라미터
sdo:
  - { index: 0x60C2, sub_index: 1, type: int8, value: 10 }  # 보간 시간 10ms
  - { index: 0x60C2, sub_index: 2, type: int8, value: -3 }  # 시간 단위: 10^-3s

# RPDO: 마스터 → 슬레이브 (명령)
rpdo:
  - index: 0x1603              # RPDO 그룹 번호
    channels:
      - index: 0x607a          # 객체 사전 주소
        sub_index: 0           # 서브 인덱스
        type: int32            # 데이터 타입
        command_interface: position    # ROS 2 인터페이스 이름
        factor: 8769.23        # 단위 변환 계수
        default: .nan          # 기본값 (NaN = 값 없음)

      - index: 0x60ff
        type: int32
        command_interface: velocity
        factor: 263076.92
        default: 0

# TPDO: 슬레이브 → 마스터 (상태)
tpdo:
  - index: 0x1a03              # TPDO 그룹 번호
    channels:
      - index: 0x6064          # 현재 위치
        type: int32
        state_interface: position
        factor: 0.114e-6       # 역변환 계수

      - index: 0x606c          # 현재 속도
        type: int32
        state_interface: velocity
        factor: 3.801e-6
```

### 4.3 단위 변환 이해하기

```mermaid
graph LR
    subgraph "RPDO: ROS 2 → EtherCAT"
        A1[1.5 rad] -->|"× 8769.23"| A2[13153 counts]
    end

    subgraph "TPDO: EtherCAT → ROS 2"
        B1[13150 counts] -->|"× 0.114e-6"| B2[1.4991 rad]
    end

    style A1 fill:#fcc,stroke:#333
    style A2 fill:#faa,stroke:#333
    style B1 fill:#cfc,stroke:#333
    style B2 fill:#afa,stroke:#333
```

**왜 factor가 필요한가?**

```mermaid
graph TB
    A[ROS 2 표준 단위] --> B{변환 필요}
    B -->|position| C[라디안 rad]
    B -->|velocity| D[라디안/초 rad/s]
    B -->|effort| E[뉴턴미터 Nm]

    F[모터 드라이브 단위] --> G{변환 필요}
    G -->|position| H[엔코더 카운트]
    G -->|velocity| I[카운트/초]
    G -->|effort| J[퍼밀 ‰]

    C -.->|factor| H
    D -.->|factor| I
    E -.->|factor| J

    style A fill:#ccf,stroke:#333
    style F fill:#fcc,stroke:#333
```

**계산 예시:**

```
# RPDO (명령): ROS 2 → EtherCAT
ROS 2 position = 1.5 rad
factor = 8769.23 (counts/rad)
EtherCAT value = 1.5 × 8769.23 = 13153.845 ≈ 13154 counts (int32)

# TPDO (상태): EtherCAT → ROS 2
EtherCAT value = 13150 counts
factor = 0.114e-6 (rad/count) = 1.14 × 10^-7
ROS 2 position = 13150 × 0.114e-6 = 0.0014991 ≈ 1.4991 rad
```

### 4.4 PDO 인덱스 이해하기

```mermaid
graph TB
    subgraph "CiA 402 표준 객체 사전"
        A[0x6000~0x6FFF: Profile Objects]
        A --> B[0x6040: Control Word]
        A --> C[0x6041: Status Word]
        A --> D[0x607A: Target Position]
        A --> E[0x6064: Position Actual]
        A --> F[0x60FF: Target Velocity]
        A --> G[0x606C: Velocity Actual]
    end

    subgraph "PDO 매핑 객체"
        H[0x1600~0x17FF: RPDO 매핑]
        I[0x1A00~0x1BFF: TPDO 매핑]
    end

    H -.->|참조| B
    H -.->|참조| D
    I -.->|참조| C
    I -.->|참조| E

    style A fill:#ff9,stroke:#333
    style H fill:#fcc,stroke:#333
    style I fill:#cfc,stroke:#333
```

---

## 5. 데이터 흐름 상세 분석

### 5.1 전체 제어 루프

```mermaid
sequenceDiagram
    participant CTL as Controller
    participant CM as ControllerManager
    participant HW as EthercatDriver
    participant M as EcMaster
    participant S as EcSlave
    participant NET as Network
    participant DRV as Motor Drive

    Note over CTL,DRV: 1ms 제어 주기 시작

    CTL->>CM: update() 호출
    CM->>CTL: 현재 상태 요청
    CTL->>CTL: PID 계산, 궤적 계획
    CTL->>CM: 명령 값 설정

    Note over CM,HW: Write Phase (명령 전달)
    CM->>HW: write(time, period)
    HW->>M: writeData()
    M->>S: processData(RPDO)
    S->>S: ec_write() 변환
    M->>NET: ecrt_master_send()
    NET->>DRV: EtherCAT 프레임 전송

    Note over CM,HW: Read Phase (상태 수신)
    CM->>HW: read(time, period)
    HW->>M: readData()
    M->>NET: ecrt_master_receive()
    NET->>M: EtherCAT 프레임 수신
    M->>S: processData(TPDO)
    S->>S: ec_read() 변환
    M->>HW: 상태 업데이트
    HW->>CM: 상태 반환

    Note over CTL,DRV: 다음 주기 대기 (999μs)
```

### 5.2 Write 흐름 상세

```mermaid
flowchart TD
    A[ROS 2 Controller] -->|1. 명령 생성| B[command_interface 설정]
    B -->|"position = 1.5 rad"| C{EthercatDriver::write}

    C -->|2. Mutex 획득| D{activated_ == true?}
    D -->|No| E[건너뛰기]
    D -->|Yes| F[master_.writeData 호출]

    F --> G[모든 슬레이브 순회]
    G --> H[slave->processData 호출]

    H --> I{PDO 타입 확인}
    I -->|RPDO| J[ec_update 호출]

    J --> K{command_interface 확인}
    K -->|값 있음| L[factor 적용]
    K -->|값 없음| M[default 값 사용]

    L --> N[단위 변환]
    N -->|"1.5 × 8769.23"| O[13154 counts]

    O --> P{데이터 타입 변환}
    P -->|int32| Q[EC_WRITE_S32]
    P -->|int16| R[EC_WRITE_S16]
    P -->|uint16| S[EC_WRITE_U16]

    Q --> T[Domain Memory에 쓰기]
    R --> T
    S --> T

    T --> U[ecrt_domain_queue]
    U --> V[ecrt_master_send]
    V --> W[네트워크로 전송]

    W --> X[모터 드라이브 수신]

    style C fill:#ff9,stroke:#333,stroke-width:2px
    style J fill:#f9f,stroke:#333,stroke-width:2px
    style T fill:#fcc,stroke:#333,stroke-width:2px
```

### 5.3 Read 흐름 상세

```mermaid
flowchart TD
    A[모터 드라이브] -->|상태 송신| B[네트워크 전송]
    B --> C[ecrt_master_receive]

    C --> D{EthercatDriver::read}
    D -->|Mutex 획득| E{activated_ == true?}
    E -->|No| F[건너뛰기]
    E -->|Yes| G[master_.readData 호출]

    G --> H[ecrt_domain_process]
    H --> I[모든 슬레이브 순회]
    I --> J[slave->processData 호출]

    J --> K{PDO 타입 확인}
    K -->|TPDO| L[ec_update 호출]

    L --> M[ec_read 호출]
    M --> N{데이터 타입 확인}

    N -->|int32| O[EC_READ_S32]
    N -->|int16| P[EC_READ_S16]
    N -->|uint16| Q[EC_READ_U16]

    O --> R[Domain Memory에서 읽기]
    P --> R
    Q --> R

    R -->|"13150 counts"| S[단위 변환]
    S -->|"× 0.114e-6"| T[1.4991 rad]

    T --> U{interface_index 확인}
    U -->|유효함| V[state_interface 업데이트]
    U -->|무효함| W[건너뛰기]

    V --> X[ROS 2 Controller]
    X --> Y[피드백 제어에 사용]

    style D fill:#ff9,stroke:#333,stroke-width:2px
    style L fill:#f9f,stroke:#333,stroke-width:2px
    style R fill:#cfc,stroke:#333,stroke-width:2px
```

### 5.4 메모리 맵 시각화

```mermaid
graph TB
    subgraph "ROS 2 Controller"
        A1[command_interface<br/>vector double]
        A2[state_interface<br/>vector double]
    end

    subgraph "EtherCAT Domain Memory"
        subgraph "RPDO Region"
            B1["offset[0]: 4 bytes<br/>Target Position"]
            B2["offset[1]: 4 bytes<br/>Target Velocity"]
            B3["offset[2]: 2 bytes<br/>Target Torque"]
        end

        subgraph "TPDO Region"
            C1["offset[3]: 4 bytes<br/>Actual Position"]
            C2["offset[4]: 4 bytes<br/>Actual Velocity"]
            C3["offset[5]: 2 bytes<br/>Actual Torque"]
        end
    end

    subgraph "Motor Drive Registers"
        D1[0x607A: Target Position]
        D2[0x6064: Actual Position]
    end

    A1 -->|write + factor| B1
    B1 -->|ecrt_master_send| D1

    D2 -->|ecrt_master_receive| C1
    C1 -->|read + factor| A2

    style B1 fill:#fcc,stroke:#333
    style B2 fill:#fcc,stroke:#333
    style B3 fill:#fcc,stroke:#333
    style C1 fill:#cfc,stroke:#333
    style C2 fill:#cfc,stroke:#333
    style C3 fill:#cfc,stroke:#333
```

---

## 6. 코드 구현 분석

### 6.1 EcPdoChannelManager 핵심 메서드

#### ec_update() - PDO 처리의 진입점

```cpp
void ec_update(uint8_t * domain_address)
{
  // TPDO: 슬레이브 → 마스터 (상태 읽기)
  if (pdo_type == TPDO) {
    ec_read(domain_address);          // 1. EtherCAT에서 원시 데이터 읽기
    if (interface_index >= 0) {
      state_interface_ptr_->at(interface_index) = last_value;  // 2. ROS 2로 복사
    }
  }

  // RPDO: 마스터 → 슬레이브 (명령 쓰기)
  else if (pdo_type == RPDO && allow_ec_write) {
    if (interface_index >= 0 &&
        !std::isnan(command_interface_ptr_->at(interface_index)) &&
        !override_command)
    {
      // 1. ROS 2에서 명령 읽기
      // 2. 단위 변환 적용
      // 3. EtherCAT으로 쓰기
      ec_write(domain_address,
               factor * command_interface_ptr_->at(interface_index) + offset);
    } else {
      // 명령이 없으면 기본값 사용
      if (!std::isnan(default_value)) {
        ec_write(domain_address, default_value);
      }
    }
  }
}
```

**흐름도:**

```mermaid
flowchart TD
    A[ec_update 호출] --> B{pdo_type?}

    B -->|TPDO| C[ec_read 호출]
    C --> D[원시 데이터 읽기]
    D --> E[타입 변환]
    E --> F["factor 적용:<br/>value = raw × factor + offset"]
    F --> G{interface_index >= 0?}
    G -->|Yes| H[state_interface 업데이트]
    G -->|No| I[건너뛰기]

    B -->|RPDO| J{allow_ec_write?}
    J -->|No| I
    J -->|Yes| K{interface_index >= 0?}
    K -->|No| L{default_value 존재?}
    K -->|Yes| M{command 값 유효?}

    M -->|Yes| N["단위 변환:<br/>ec_value = cmd × factor + offset"]
    M -->|No| L

    N --> O[ec_write 호출]
    L -->|Yes| O
    L -->|No| I

    O --> P[타입별 쓰기 함수]
    P --> Q[Domain Memory 업데이트]

    style C fill:#cfc,stroke:#333
    style O fill:#fcc,stroke:#333
```

#### ec_read() - 타입별 읽기

```cpp
double ec_read(uint8_t * domain_address)
{
  // 데이터 타입에 따라 읽기 방식 선택
  if (data_type == "uint8") {
    last_value = static_cast<double>(EC_READ_U8(domain_address));
  } else if (data_type == "int8") {
    last_value = static_cast<double>(EC_READ_S8(domain_address));
  } else if (data_type == "uint16") {
    last_value = static_cast<double>(EC_READ_U16(domain_address));
  } else if (data_type == "int16") {
    last_value = static_cast<double>(EC_READ_S16(domain_address));
  } else if (data_type == "uint32") {
    last_value = static_cast<double>(EC_READ_U32(domain_address));
  } else if (data_type == "int32") {
    last_value = static_cast<double>(EC_READ_S32(domain_address));
  }

  // 단위 변환 적용
  last_value = factor * last_value + offset;
  return last_value;
}
```

**매크로 확장:**

```mermaid
graph LR
    A["EC_READ_S32(addr)"] -->|매크로 확장| B["(*int32_t*)addr"]
    B --> C[메모리 주소에서 4바이트 읽기]
    C --> D[부호 있는 32비트 정수로 해석]
    D --> E[double로 캐스팅]

    style A fill:#9cf,stroke:#333
    style E fill:#fc9,stroke:#333
```

#### ec_write() - 타입별 쓰기

```cpp
void ec_write(uint8_t * domain_address, double value)
{
  if (data_type == "uint8") {
    EC_WRITE_U8(domain_address, static_cast<uint8_t>(value));
  } else if (data_type == "int8") {
    EC_WRITE_S8(domain_address, static_cast<int8_t>(value));
  } else if (data_type == "uint16") {
    EC_WRITE_U16(domain_address, static_cast<uint16_t>(value));
  } else if (data_type == "int16") {
    EC_WRITE_S16(domain_address, static_cast<int16_t>(value));
  } else if (data_type == "uint32") {
    EC_WRITE_U32(domain_address, static_cast<uint32_t>(value));
  } else if (data_type == "int32") {
    EC_WRITE_S32(domain_address, static_cast<int32_t>(value));
  }

  last_value = value;  // 마지막 값 기록
}
```

### 6.2 EcMaster의 PDO 처리

#### readData() - 네트워크에서 읽기

```cpp
void EcMaster::readData(uint32_t domain)
{
  // 1. 네트워크에서 EtherCAT 프레임 수신
  ecrt_master_receive(master_);

  // 2. 도메인 데이터 처리 (DMA → 메모리)
  ecrt_domain_process(domain_info->domain);

  // 3. 상태 확인 (선택적)
  checkDomainState(domain);
  checkMasterState();
  checkSlaveStates();

  // 4. 모든 슬레이브의 PDO 처리
  for (DomainInfo::Entry & entry : domain_info->entries) {
    for (int i = 0; i < entry.num_pdos; ++i) {
      // 각 PDO 채널에 대해 processData 호출
      (entry.slave)->processData(i, domain_info->domain_pd + entry.offset[i]);
    }
  }

  ++update_counter_;
}
```

**처리 순서:**

```mermaid
sequenceDiagram
    participant NET as Network
    participant M as EcMaster
    participant DOM as Domain Memory
    participant S as EcSlave
    participant PDO as EcPdoChannelManager

    NET->>M: EtherCAT 프레임 도착
    M->>M: ecrt_master_receive()
    M->>DOM: ecrt_domain_process()
    DOM->>DOM: DMA 전송 완료

    loop 각 슬레이브
        M->>S: processData(index, address)
        loop 각 PDO 채널
            S->>PDO: ec_update(address)
            PDO->>PDO: ec_read()
            PDO->>PDO: 단위 변환
            PDO->>S: state_interface 업데이트
        end
    end

    M->>M: 상태 확인
```

#### writeData() - 네트워크로 쓰기

```cpp
void EcMaster::writeData(uint32_t domain)
{
  // 1. 모든 슬레이브의 PDO 처리
  for (DomainInfo::Entry & entry : domain_info->entries) {
    for (int i = 0; i < entry.num_pdos; ++i) {
      // 각 PDO 채널에 대해 processData 호출
      (entry.slave)->processData(i, domain_info->domain_pd + entry.offset[i]);
    }
  }

  // 2. 시간 동기화
  struct timespec t;
  clock_gettime(CLOCK_REALTIME, &t);
  ecrt_master_application_time(master_, EC_NEWTIMEVAL2NANO(t));
  ecrt_master_sync_reference_clock(master_);
  ecrt_master_sync_slave_clocks(master_);

  // 3. 도메인 큐잉 및 전송
  ecrt_domain_queue(domain_info->domain);  // 메모리 → DMA
  ecrt_master_send(master_);               // DMA → 네트워크
}
```

**처리 순서:**

```mermaid
sequenceDiagram
    participant ROS2 as ROS 2
    participant M as EcMaster
    participant S as EcSlave
    participant PDO as EcPdoChannelManager
    participant DOM as Domain Memory
    participant NET as Network

    ROS2->>M: writeData() 호출

    loop 각 슬레이브
        M->>S: processData(index, address)
        loop 각 PDO 채널
            S->>PDO: ec_update(address)
            PDO->>PDO: command 읽기
            PDO->>PDO: 단위 변환
            PDO->>PDO: ec_write()
            PDO->>DOM: Domain Memory 업데이트
        end
    end

    M->>M: 시간 동기화
    M->>DOM: ecrt_domain_queue()
    DOM->>DOM: 메모리 → DMA
    M->>NET: ecrt_master_send()
    NET->>NET: EtherCAT 프레임 전송
```

### 6.3 EthercatDriver의 라이프사이클

```mermaid
stateDiagram-v2
    [*] --> Unconfigured: 생성

    Unconfigured --> Inactive: on_init()
    note right of Inactive
        - URDF 파싱
        - 플러그인 로드
        - 인터페이스 생성
    end note

    Inactive --> Inactive: on_configure()
    note right of Inactive
        - 설정 적용
    end note

    Inactive --> Active: on_activate()
    note right of Active
        - EtherCAT 마스터 활성화
        - PDO 매핑 완료
        - activated_ = true
    end note

    Active --> Active: read()/write()
    note left of Active
        매 제어 주기마다:
        1. write(): 명령 전송
        2. read(): 상태 수신
    end note

    Active --> Inactive: on_deactivate()
    note left of Inactive
        - activated_ = false
        - EtherCAT 통신 중지
    end note

    Inactive --> [*]: on_cleanup()
```

**중요: activated_ 플래그**

```cpp
hardware_interface::return_type EthercatDriver::read(...)
{
  const std::unique_lock<std::mutex> lock(ec_mutex_, std::try_to_lock);
  if (lock.owns_lock() && activated_) {  // ⚠️ 반드시 activated 확인!
    master_.readData();
  }
  return hardware_interface::return_type::OK;
}

hardware_interface::return_type EthercatDriver::write(...)
{
  const std::unique_lock<std::mutex> lock(ec_mutex_, std::try_to_lock);
  if (lock.owns_lock() && activated_) {  // ⚠️ 반드시 activated 확인!
    master_.writeData();
  }
  return hardware_interface::return_type::OK;
}
```

**왜 activated_ 체크가 중요한가?**

```mermaid
graph TD
    A[read/write 호출] --> B{activated_?}
    B -->|false| C[⚠️ EtherCAT 마스터<br/>초기화 안 됨]
    C --> D[💥 세그멘테이션 폴트<br/>크래시!]

    B -->|true| E[✅ 안전하게<br/>데이터 처리]
    E --> F[정상 동작]

    style C fill:#faa,stroke:#333
    style D fill:#f00,stroke:#333,color:#fff
    style E fill:#afa,stroke:#333
```

---

## 7. 테스트 코드로 배우기

### 7.1 테스트 환경 구조

```mermaid
graph TB
    subgraph "실제 시스템"
        A1[ROS 2 Controller]
        A2[EthercatDriver]
        A3[EtherCAT Master]
        A4[Network]
        A5[Motor Drive]

        A1 --> A2 --> A3 --> A4 --> A5
    end

    subgraph "테스트 환경"
        B1[Test Fixture]
        B2[EcCiA402Drive Plugin]
        B3[Mock Memory Buffer]
        B4[Assertions]

        B1 --> B2
        B2 --> B3
        B3 --> B4
    end

    style A4 fill:#faa,stroke:#333
    style A5 fill:#faa,stroke:#333
    style B3 fill:#afa,stroke:#333

    note1[실제 네트워크와<br/>하드웨어 필요]
    note2[메모리만으로<br/>테스트 가능]

    A4 -.-> note1
    B3 -.-> note2
```

### 7.2 테스트 케이스 1: TPDO 읽기

**목적:** 모터의 상태 데이터를 ROS 2로 올바르게 전달하는지 검증

```cpp
TEST_F(EcCiA402DriveTest, EcReadTPDOToStateInterface)
{
  // 🔧 준비 단계
  std::vector<double> state_interface = {0, 0};  // [위치, 토크]
  plugin_->state_interface_ptr_ = &state_interface;

  std::unordered_map<std::string, std::string> slave_paramters;
  slave_paramters["state_interface/effort"] = "1";  // 토크를 인덱스 1에 매핑
  plugin_->paramters_ = slave_paramters;

  plugin_->setup_from_config(YAML::Load(test_drive_config));
  plugin_->setup_interface_mapping();

  // ✅ 검증: 매핑이 올바르게 되었는지 확인
  ASSERT_EQ(plugin_->pdo_channels_info_[8].interface_index, 1);

  // 🎬 실행 단계: 모의 EtherCAT 데이터
  uint8_t domain_address[2];
  EC_WRITE_S16(domain_address, 42);  // 모터가 42 Nm 토크를 보고한다고 가정

  // PDO 처리 (채널 8번은 토크 상태)
  plugin_->processData(8, domain_address);

  // ✅ 검증: ROS 2 상태 인터페이스에 값이 전달되었는가?
  ASSERT_EQ(plugin_->state_interface_ptr_->at(1), 42);
}
```

**흐름도:**

```mermaid
sequenceDiagram
    participant T as Test Code
    participant P as Plugin
    participant PDO as PDO Channel[8]
    participant MEM as Memory Buffer
    participant SI as state_interface

    T->>P: setup_from_config()
    T->>P: setup_interface_mapping()
    Note over P: effort → index 1 매핑

    T->>MEM: EC_WRITE_S16(addr, 42)
    Note over MEM: [42] 저장

    T->>P: processData(8, addr)
    P->>PDO: ec_update(addr)
    PDO->>MEM: ec_read(addr)
    MEM-->>PDO: 42 반환
    PDO->>PDO: factor 적용 (1.0)
    PDO->>SI: state[1] = 42

    T->>SI: ASSERT state[1] == 42
    Note over T: ✅ 테스트 통과
```

### 7.3 테스트 케이스 2: RPDO 쓰기

**목적:** ROS 2 명령을 EtherCAT 형식으로 올바르게 변환하는지 검증

```cpp
TEST_F(EcCiA402DriveTest, EcWriteRPDOFromCommandInterface)
{
  // 🔧 준비 단계
  std::vector<double> command_interface = {0, 42};  // [위치, 토크 명령]
  plugin_->command_interface_ptr_ = &command_interface;

  std::unordered_map<std::string, std::string> slave_paramters;
  slave_paramters["command_interface/effort"] = "1";  // 토크를 인덱스 1에 매핑
  plugin_->paramters_ = slave_paramters;

  plugin_->setup_from_config(YAML::Load(test_drive_config));
  plugin_->setup_interface_mapping();

  // ✅ 검증: 매핑이 올바르게 되었는지 확인
  ASSERT_EQ(plugin_->pdo_channels_info_[2].interface_index, 1);

  plugin_->mode_of_operation_display_ = 10;  // 토크 제어 모드

  // 🎬 실행 단계
  uint8_t domain_address[2];
  plugin_->processData(2, domain_address);  // 채널 2번은 토크 명령

  // ✅ 검증
  ASSERT_EQ(plugin_->pdo_channels_info_[2].last_value, 42);  // 내부 값
  ASSERT_EQ(EC_READ_S16(domain_address), 42);  // EtherCAT 메모리 값
}
```

**흐름도:**

```mermaid
sequenceDiagram
    participant T as Test Code
    participant CI as command_interface
    participant P as Plugin
    participant PDO as PDO Channel[2]
    participant MEM as Memory Buffer

    T->>CI: command[1] = 42
    Note over CI: 토크 명령 42 Nm

    T->>P: setup_from_config()
    T->>P: setup_interface_mapping()
    Note over P: effort → index 1 매핑

    T->>P: processData(2, addr)
    P->>PDO: ec_update(addr)
    PDO->>CI: command[1] 읽기
    CI-->>PDO: 42 반환
    PDO->>PDO: factor 적용 (1.0)
    PDO->>MEM: ec_write(addr, 42)
    Note over MEM: [42] 저장

    T->>MEM: EC_READ_S16(addr)
    MEM-->>T: 42 반환
    Note over T: ✅ 테스트 통과
```

### 7.4 테스트 케이스 3: 기본값 처리

**목적:** 명령이 없을 때 기본값을 올바르게 사용하는지 검증

```cpp
TEST_F(EcCiA402DriveTest, EcWriteRPDODefaultValue)
{
  // 🔧 준비 단계 (command_interface 설정 안 함)
  plugin_->setup_from_config(YAML::Load(test_drive_config));
  plugin_->setup_interface_mapping();
  plugin_->mode_of_operation_display_ = 10;

  uint8_t domain_address[2];

  // 🎬 실행 단계: 명령 없이 processData 호출
  plugin_->processData(2, domain_address);

  // ✅ 검증: YAML의 default: -5가 사용됨
  ASSERT_EQ(plugin_->pdo_channels_info_[2].last_value, -5);
  ASSERT_EQ(EC_READ_S16(domain_address), -5);
}
```

**결정 트리:**

```mermaid
graph TD
    A[processData 호출] --> B{interface_index >= 0?}
    B -->|No| C[기본값 사용]
    B -->|Yes| D{command 값 유효?}
    D -->|No, NaN| C
    D -->|Yes| E[command 값 사용]

    C --> F{default 존재?}
    F -->|Yes| G["ec_write(default)"]
    F -->|No| H[쓰지 않음]

    E --> I["ec_write(command × factor)"]

    style C fill:#fc9,stroke:#333
    style E fill:#9cf,stroke:#333
```

### 7.5 테스트 케이스 4: 단위 변환

**실제 모터 설정에서의 단위 변환 테스트**

```cpp
TEST_F(EcCiA402DriveTest, FactorConversion)
{
  // 실제 EPOS4 모터 설정
  const double POSITION_FACTOR = 8769.23;  // counts/rad
  const double POSITION_FACTOR_INV = 0.114e-6;  // rad/count

  // RPDO: ROS 2 → EtherCAT
  double ros_position = 1.5;  // rad
  int32_t ethercat_position = static_cast<int32_t>(ros_position * POSITION_FACTOR);
  ASSERT_NEAR(ethercat_position, 13154, 1);  // 허용 오차 ±1

  // TPDO: EtherCAT → ROS 2
  int32_t ethercat_feedback = 13150;  // counts
  double ros_feedback = ethercat_feedback * POSITION_FACTOR_INV;
  ASSERT_NEAR(ros_feedback, 0.001499, 0.000001);  // 1.499 mrad ≈ 0.086°
}
```

**변환 체인:**

```mermaid
graph LR
    subgraph "RPDO (명령)"
        A1[1.5 rad] -->|"× 8769.23"| A2[13153.845]
        A2 -->|"int32"| A3[13154 counts]
    end

    subgraph "네트워크 전송"
        A3 -.->|EtherCAT| B1
    end

    subgraph "TPDO (상태)"
        B1[13150 counts] -->|"× 0.114e-6"| B2[0.001499 rad]
        B2 -->|"double"| B3[1.499 mrad]
    end

    style A1 fill:#ccf,stroke:#333
    style A3 fill:#fcc,stroke:#333
    style B1 fill:#cfc,stroke:#333
    style B3 fill:#ccf,stroke:#333
```

### 7.6 도커에서 테스트 실행하기

```bash
# 1. 도커 컨테이너 시작
./docker.sh

# 2. 프로젝트 빌드
colcon build --cmake-args -DCMAKE_BUILD_TYPE=Release

# 3. 모든 테스트 실행
colcon test

# 4. 테스트 결과 확인
colcon test-result --verbose

# 5. 특정 패키지만 테스트
colcon test --packages-select ethercat_generic_cia402_drive

# 6. 특정 테스트만 실행
cd build/ethercat_generic_cia402_drive
ctest -R "EcReadTPDOToStateInterface" -V

# 7. 테스트 실패 시 자세한 출력
ctest --rerun-failed --output-on-failure
```

**테스트 실행 흐름:**

```mermaid
graph TB
    A[colcon test] --> B[CMake 테스트 검색]
    B --> C{테스트 발견}

    C -->|각 테스트에 대해| D[Test Fixture 생성]
    D --> E[SetUp 실행]
    E --> F[테스트 케이스 실행]
    F --> G{Assertion 통과?}

    G -->|Yes| H[TearDown 실행]
    G -->|No| I[실패 기록]

    H --> J{더 있나?}
    I --> J

    J -->|Yes| D
    J -->|No| K[결과 리포트 생성]

    K --> L[colcon test-result]

    style G fill:#fc9,stroke:#333
    style K fill:#9cf,stroke:#333
```

---

## 8. 실전 예제

### 8.1 새로운 PDO 채널 추가하기

**시나리오:** 아날로그 입력 센서를 TPDO에 추가

```yaml
# 기존 TPDO에 추가
tpdo:
  - index: 0x1a03
    channels:
      # ... 기존 채널들 ...

      # 🆕 새로운 아날로그 입력 채널
      - index: 0x2205          # 아날로그 입력 객체
        sub_index: 1           # 첫 번째 입력
        type: int16            # 16비트 부호 있는 정수
        state_interface: analog_input_1
        factor: 0.001          # mV → V 변환
        offset: 0
```

**ROS 2에서 읽기:**

```cpp
// Controller에서 사용
double sensor_voltage = state_interfaces_[3].get_value();  // analog_input_1
std::cout << "Sensor: " << sensor_voltage << " V" << std::endl;
```

**데이터 흐름:**

```mermaid
sequenceDiagram
    participant S as Sensor
    participant D as Motor Drive
    participant M as EtherCAT Master
    participant P as Plugin
    participant R as ROS 2

    S->>D: 3300 mV (아날로그 신호)
    D->>D: ADC 변환: 3300 (int16)
    D->>M: TPDO 전송
    M->>P: processData()
    P->>P: 3300 × 0.001 = 3.3 V
    P->>R: state_interface[3] = 3.3
    R->>R: 센서 값 활용
```

### 8.2 위치 제어 루프 구현

```cpp
class MyPositionController : public controller_interface::ControllerInterface
{
public:
  controller_interface::return_type update(
    const rclcpp::Time & time,
    const rclcpp::Duration & period) override
  {
    // 1. 현재 위치 읽기 (TPDO)
    double current_position = state_interfaces_[0].get_value();

    // 2. 목표 위치 계산
    double target_position = calculateTrajectory(time);

    // 3. PID 제어
    double error = target_position - current_position;
    double control_output = pid_.compute(error, period);

    // 4. 명령 전송 (RPDO)
    command_interfaces_[0].set_value(control_output);

    return controller_interface::return_type::OK;
  }
};
```

**제어 루프 시각화:**

```mermaid
graph TB
    subgraph "Controller Update (1 kHz)"
        A[목표 궤적 생성] --> B[현재 위치 읽기]
        B --> C[오차 계산]
        C --> D[PID 제어]
        D --> E[명령 생성]
    end

    E -->|command_interface| F[EthercatDriver::write]
    F -->|RPDO| G[모터 드라이브]

    G -->|물리적 동작| H[실제 위치 변화]
    H -->|TPDO| I[EthercatDriver::read]
    I -->|state_interface| B

    style C fill:#fc9,stroke:#333
    style D fill:#9cf,stroke:#333
```

### 8.3 다중 모터 동기화

```yaml
# URDF에서 여러 모터 정의
<ros2_control name="multi_motor_system" type="system">
  <hardware>
    <plugin>ethercat_driver/EthercatDriver</plugin>
  </hardware>

  <joint name="joint1">
    <command_interface name="position"/>
    <state_interface name="position"/>
    <param name="slave_config">config/motor1.yaml</param>
  </joint>

  <joint name="joint2">
    <command_interface name="position"/>
    <state_interface name="position"/>
    <param name="slave_config">config/motor2.yaml</param>
  </joint>
</ros2_control>
```

**동기화 메커니즘:**

```mermaid
sequenceDiagram
    participant CM as ControllerManager
    participant HW as EthercatDriver
    participant M as EcMaster
    participant S1 as Motor 1
    participant S2 as Motor 2

    Note over CM,S2: 동기화된 1 kHz 주기

    CM->>HW: write()
    HW->>M: writeData()

    par 병렬 PDO 처리
        M->>S1: processData(motor1)
        M->>S2: processData(motor2)
    end

    M->>M: ecrt_master_send()
    Note over M: 모든 명령을 단일 프레임으로 전송

    M->>M: ecrt_master_receive()
    Note over M: 모든 상태를 단일 프레임으로 수신

    par 병렬 PDO 처리
        M->>S1: processData(motor1)
        M->>S2: processData(motor2)
    end

    HW->>CM: 상태 반환

    Note over CM,S2: 정확히 1 ms 후 반복
```

### 8.4 오류 처리 및 폴트 복구

```cpp
class SafeMotorController : public controller_interface::ControllerInterface
{
public:
  controller_interface::return_type update(...) override
  {
    // 1. 상태 워드 확인 (CiA 402)
    uint16_t status_word = static_cast<uint16_t>(
      state_interfaces_[STATUS_WORD_INDEX].get_value()
    );

    // 2. 폴트 상태 검사
    if (status_word & 0x0008) {  // Fault bit
      RCLCPP_ERROR(get_node()->get_logger(), "Motor fault detected!");

      // 3. 폴트 리셋 시도
      if (auto_fault_reset_) {
        command_interfaces_[RESET_FAULT_INDEX].set_value(1.0);
        return controller_interface::return_type::OK;
      }

      // 4. 안전 정지
      command_interfaces_[VELOCITY_INDEX].set_value(0.0);
      return controller_interface::return_type::ERROR;
    }

    // 5. 정상 제어 계속
    // ...
  }
};
```

**상태 머신:**

```mermaid
stateDiagram-v2
    [*] --> NotReadyToSwitchOn

    NotReadyToSwitchOn --> SwitchOnDisabled: automatic
    SwitchOnDisabled --> ReadyToSwitchOn: shutdown
    ReadyToSwitchOn --> SwitchedOn: switch_on
    SwitchedOn --> OperationEnabled: enable_operation

    OperationEnabled --> OperationEnabled: 정상 제어

    OperationEnabled --> Fault: 오류 발생
    SwitchedOn --> Fault: 오류 발생
    ReadyToSwitchOn --> Fault: 오류 발생

    Fault --> SwitchOnDisabled: fault_reset

    note right of Fault
        Status Word bit 3 = 1
        폴트 복구 필요
    end note

    note right of OperationEnabled
        PDO 통신 활성
        실시간 제어 가능
    end note
```

---

## 9. 디버깅 가이드

### 9.1 일반적인 문제들

#### 문제 1: PDO 데이터가 전달되지 않음

**증상:**
```bash
# ROS 2 상태가 업데이트되지 않음
ros2 topic echo /joint_states
# 값이 0으로 고정되어 있음
```

**진단 흐름:**

```mermaid
graph TD
    A[PDO 데이터 없음] --> B{activated_ 플래그?}
    B -->|false| C[on_activate 호출 안 됨]
    C --> D[Controller Manager 확인]

    B -->|true| E{EtherCAT 통신?}
    E -->|No| F[ethercat slaves 확인]
    F --> G{슬레이브 OP 상태?}
    G -->|No| H[네트워크/케이블 문제]
    G -->|Yes| I[PDO 매핑 확인]

    E -->|Yes| J{YAML 설정?}
    J --> K[interface 이름 확인]
    J --> L[factor 값 확인]
    J --> M[PDO 인덱스 확인]

    style C fill:#faa,stroke:#333
    style H fill:#faa,stroke:#333
```

**해결 방법:**

```bash
# 1. EtherCAT 마스터 상태 확인
ethercat master

# 2. 슬레이브 상태 확인
ethercat slaves
# 출력: 모두 OP (Operational) 상태여야 함

# 3. ROS 2 로그 확인
ros2 run controller_manager spawner my_controller --ros-args --log-level debug

# 4. PDO 도메인 확인
ethercat pdos
```

#### 문제 2: 값이 이상하게 나옴

**증상:**
```
# 위치가 1.5 rad여야 하는데 1315385.0이 나옴
```

**원인: factor 설정 오류**

```mermaid
graph LR
    A["ROS: 1.5 rad"] -->|"잘못된 factor"| B["× 877692 (10배 큰 값)"]
    B --> C["1316538"]

    A2["ROS: 1.5 rad"] -->|"올바른 factor"| B2["× 8769.23"]
    B2 --> C2["13154"]

    style A fill:#fcc,stroke:#333
    style A2 fill:#cfc,stroke:#333
```

**해결:**

```yaml
# YAML 수정
rpdo:
  - index: 0x1603
    channels:
      - index: 0x607a
        type: int32
        command_interface: position
        factor: 8769.23  # ✅ 올바른 값
        # factor: 877692  # ❌ 잘못된 값 (10배)
```

#### 문제 3: 주기적으로 통신이 끊김

**증상:**
```
[ERROR] [ethercat_driver]: Master state: LINK_DOWN
[ERROR] [ethercat_driver]: Slave 0: State INIT, Error
```

**원인 분석:**

```mermaid
graph TD
    A[통신 끊김] --> B{주기적?}
    B -->|예| C[CPU 과부하]
    C --> D[실시간 우선순위 설정]
    C --> E[PREEMPT_RT 커널]

    B -->|불규칙| F[하드웨어 문제]
    F --> G[케이블 확인]
    F --> H[전원 공급 확인]
    F --> I[EMI/간섭 확인]

    style C fill:#fc9,stroke:#333
    style F fill:#faa,stroke:#333
```

**해결:**

```cpp
// 실시간 우선순위 설정
master_.setThreadRealTime(99);  // 최고 우선순위
```

```bash
# PREEMPT_RT 커널 설치 (권장)
sudo apt install linux-image-rt-amd64
```

### 9.2 디버깅 도구

#### ROS 2 디버깅

```bash
# 1. 인터페이스 확인
ros2 control list_hardware_interfaces

# 출력 예시:
# command interfaces:
#   joint1/position [available] [claimed]
#   joint1/velocity [available] [claimed]
# state interfaces:
#   joint1/position [available]
#   joint1/velocity [available]

# 2. 컨트롤러 상태
ros2 control list_controllers

# 3. 실시간 인터페이스 값 모니터링
ros2 topic echo /dynamic_joint_states
```

#### EtherCAT 디버깅

```bash
# 1. 마스터 정보
ethercat master
# Domain: 0, LogBaseAddr 0x..., Size 64

# 2. 슬레이브 상세 정보
ethercat slaves -v
# Slave 0, "EPOS4"
#   State: OP
#   Delay: 0 ns

# 3. PDO 매핑 확인
ethercat pdos -p 0
# SM2: PhysAddr 0x1100, DefaultSize 8, ControlRegister 0x24, Enable 1
#   RxPdo 0x1603 "..."
#     Pdo entry 0x607a:00, 32 bit, "Target position"

# 4. SDO 읽기
ethercat upload -p 0 -t int32 0x6064 0
# 13154  (현재 위치 읽기)
```

#### 코드 레벨 디버깅

```cpp
// 1. 로깅 추가
#include <rclcpp/rclcpp.hpp>

void EcPdoChannelManager::ec_update(uint8_t * domain_address)
{
  if (pdo_type == TPDO) {
    double value = ec_read(domain_address);
    RCLCPP_DEBUG(
      rclcpp::get_logger("PDO"),
      "TPDO[%s]: raw=%f, converted=%f, index=%d",
      interface_name.c_str(),
      value / factor,  // 원시 값
      value,           // 변환된 값
      interface_index
    );
  }
}

// 2. GDB 디버깅
# gdb로 실행
gdb --args ros2 run controller_manager ros2_control_node

# 브레이크포인트 설정
(gdb) break EcPdoChannelManager::ec_update
(gdb) run

# 변수 확인
(gdb) print domain_address[0]
(gdb) print last_value
(gdb) print interface_index
```

### 9.3 성능 분석

```bash
# 1. 제어 루프 주기 측정
ros2 topic hz /joint_states
# average rate: 1000.123
#   min: 0.999ms max: 1.001ms

# 2. CPU 사용률
top -H -p $(pgrep -f ros2_control_node)

# 3. 실시간 지연시간 측정
cyclictest -p 99 -m -n -i 1000 -l 100000
# T: 0 ( 1234) P:99 I:1000 C: 100000 Min: 5 Act: 8 Avg: 7 Max: 42
```

**성능 시각화:**

```mermaid
gantt
    title 1ms 제어 주기 타이밍 분석
    dateFormat X
    axisFormat %L ms

    section Read
    ecrt_master_receive :0, 50
    Domain process :50, 100
    PDO processing :100, 200

    section Controller
    State read :200, 220
    Control compute :220, 400
    Command write :400, 420

    section Write
    PDO processing :420, 520
    ecrt_master_send :520, 600

    section Idle
    Sleep :600, 1000
```

---

## 10. FAQ

### Q1: PDO와 SDO의 차이가 무엇인가요?

```mermaid
graph TB
    subgraph "PDO (Process Data Object)"
        A1[실시간 데이터]
        A2[빠름 1ms]
        A3[주기적]
        A4[고정 크기]
        A5[예: 위치, 속도]
    end

    subgraph "SDO (Service Data Object)"
        B1[설정 데이터]
        B2[느림 수십ms]
        B3[요청/응답]
        B4[가변 크기]
        B5[예: 파라미터]
    end

    style A2 fill:#afa,stroke:#333
    style B2 fill:#fc9,stroke:#333
```

**사용 시점:**
- **PDO**: 제어 루프 실행 중 (`read()`/`write()` 내부)
- **SDO**: 초기화 시 또는 드물게 변경되는 설정

### Q2: factor를 어떻게 계산하나요?

```
# RPDO (명령): ROS 2 → EtherCAT
factor = 모터_단위_per_ROS2_단위

예시: 엔코더 4096 counts/revolution, 감속비 10:1
factor = (4096 counts/rev) × (10) / (2π rad/rev)
      = 40960 / 6.28318
      ≈ 6519.23 counts/rad

# TPDO (상태): EtherCAT → ROS 2
factor_inv = 1 / factor
          = 1 / 6519.23
          ≈ 0.1534e-3 rad/count
```

### Q3: 하드웨어 없이 개발할 수 있나요?

**예, 가능합니다!**

```mermaid
graph TB
    A[개발 단계] --> B{하드웨어 필요?}

    B -->|불필요| C1[단위 테스트]
    B -->|불필요| C2[YAML 설정]
    B -->|불필요| C3[플러그인 개발]
    B -->|불필요| C4[컨트롤러 로직]

    B -->|필요| D1[실제 통신]
    B -->|필요| D2[타이밍 검증]
    B -->|필요| D3[성능 최적화]

    C1 --> E[도커 환경]
    C2 --> E
    C3 --> E
    C4 --> E

    style E fill:#afa,stroke:#333
    style D1 fill:#fcc,stroke:#333
```

### Q4: 여러 슬레이브를 어떻게 관리하나요?

```mermaid
graph TB
    A[EcMaster] --> B[Domain 0]

    B --> C[Slave 0: Motor 1]
    B --> D[Slave 1: Motor 2]
    B --> E[Slave 2: I/O Module]

    C --> C1[PDO Channels]
    D --> D1[PDO Channels]
    E --> E1[PDO Channels]

    C1 --> F[통합 Domain Memory]
    D1 --> F
    E1 --> F

    F --> G[단일 EtherCAT 프레임]

    style A fill:#9cf,stroke:#333
    style F fill:#fc9,stroke:#333
    style G fill:#f9f,stroke:#333
```

**모든 슬레이브는:**
- 동일한 주기로 동기화됨
- 단일 네트워크 프레임으로 통신
- 독립적인 PDO 채널 보유

### Q5: 실시간 성능을 보장하려면?

```mermaid
graph TD
    A[실시간 성능] --> B[PREEMPT_RT 커널]
    A --> C[스레드 우선순위]
    A --> D[CPU 격리]
    A --> E[메모리 잠금]

    B --> F[패치된 리눅스 커널]
    C --> G[우선순위 99]
    D --> H[isolcpus 부트 옵션]
    E --> I[mlockall]

    F --> J{지연시간}
    G --> J
    H --> J
    I --> J

    J -->|< 100 μs| K[✅ 우수]
    J -->|100-500 μs| L[⚠️ 보통]
    J -->|> 500 μs| M[❌ 불량]

    style K fill:#afa,stroke:#333
    style L fill:#fc9,stroke:#333
    style M fill:#faa,stroke:#333
```

**권장 설정:**

```bash
# 1. PREEMPT_RT 커널
uname -r
# 6.1.0-rt

# 2. CPU 격리
# /etc/default/grub
GRUB_CMDLINE_LINUX="isolcpus=2,3 nohz_full=2,3 rcu_nocbs=2,3"

# 3. 코드에서
#include <sys/mlock.h>
mlockall(MCL_CURRENT | MCL_FUTURE);  // 메모리 스왑 방지

#include <sched.h>
struct sched_param param;
param.sched_priority = 99;
sched_setscheduler(0, SCHED_FIFO, &param);  // 실시간 스케줄링
```

---

## 📚 추가 학습 자료

### 공식 문서
- [IgH EtherCAT Master](https://etherlab.org/en/ethercat/)
- [CiA 402 Drive Profile](https://www.can-cia.org/can-knowledge/canopen/cia402/)
- [ros2_control Documentation](https://control.ros.org/)

### 프로젝트 문서
- [ethercat_driver_ros2 Online Docs](https://ICube-Robotics.github.io/ethercat_driver_ros2/)
- [GitHub Repository](https://github.com/ICube-Robotics/ethercat_driver_ros2)

### 관련 개념
- **CiA 402**: 모터 드라이브 표준 프로파일
- **DC Synchronization**: 분산 클럭 동기화
- **CoE**: CANopen over EtherCAT 프로토콜

---

## 🎯 학습 체크리스트

완료한 항목에 체크하세요:

- [ ] PDO와 SDO의 차이를 설명할 수 있다
- [ ] RPDO와 TPDO의 방향성을 이해한다
- [ ] YAML 설정 파일을 작성할 수 있다
- [ ] factor 값의 의미와 계산 방법을 안다
- [ ] `ec_update()` 함수의 동작을 설명할 수 있다
- [ ] 테스트 코드를 작성하고 실행할 수 있다
- [ ] 데이터 흐름을 추적할 수 있다
- [ ] 일반적인 문제를 디버깅할 수 있다
- [ ] 새로운 PDO 채널을 추가할 수 있다
- [ ] 도커 환경에서 개발할 수 있다

---

## 📝 마치며

이 문서를 통해 EtherCAT PDO의 개념부터 실제 구현까지 완전히 이해하셨기를 바랍니다.

**핵심 요점:**

```mermaid
mindmap
  root((PDO 마스터))
    개념
      실시간 데이터
      공유 메모리
      RPDO vs TPDO
    구현
      EcPdoChannelManager
      YAML 설정
      단위 변환
    테스트
      메모리 버퍼
      단위 테스트
      도커 환경
    실전
      다중 슬레이브
      오류 처리
      성능 최적화
```

궁금한 점이 있거나 더 깊이 알고 싶은 내용이 있다면:
- GitHub Issues에 질문 올리기
- 프로젝트 문서 참고하기
- 커뮤니티 포럼에서 토론하기

**Happy EtherCAT Development! 🚀**

---

*문서 버전: 1.0*
*최종 수정: 2025-10-28*
*작성자: Claude Code Assistant*
