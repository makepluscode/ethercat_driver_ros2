# EtherCAT CoE Study

이 문서는 EtherCAT CoE(CANopen over EtherCAT)의 핵심 개념과 이 프로젝트 내 구현 방식을 정리합니다. CoE 계층이 제공하는 SDO/PDO/EMCY 기능과 프로젝트 코드 구조를 연결하여 이해를 돕습니다.

## 1. CoE Overview
- **SDO (Service Data Object)**: Configuration/parameter channel. 낮은 주기, 비주기적.
- **PDO (Process Data Object)**: 실시간 cyclic 데이터 채널. 고주기, deterministic.
- **EMCY (Emergency)**: Fault/alert 이벤트 전달 (현재 프로젝트에서는 로그/diagnostics로 수집).
- CoE는 EtherCAT Slave의 object dictionary를 통해 모든 파라미터를 표준화된 방식으로 접근.

```mermaid
flowchart LR
    Master[EcMaster] -- PDO cyclic --> Slaves
    Master -- SDO request/response --> Slaves
    Slaves -- EMCY --> Master
```

## 2. SDO Handling in Project

### 2.1 Configuration Download

```startLine:endLine:ethercat_driver/src/ethercat_driver.cpp
// ... existing code ...
  // configure SDO
  for (auto i = 0ul; i < ec_modules_.size(); i++) {
    for (auto & sdo : ec_modules_[i]->sdo_config) {
      uint32_t abort_code;
      int ret = master_.configSlaveSdo(
        std::stod(ec_module_parameters_[i]["position"]),
        sdo,
        &abort_code
      );
      if (ret) {
        RCLCPP_INFO(
          rclcpp::get_logger("EthercatDriver"),
          "Failed to download config SDO for module at position %s with Error: %d",
          ec_module_parameters_[i]["position"].c_str(),
          abort_code
        );
      }
    }
  }
// ... existing code ...
```

- `ec_modules_`의 각 슬레이브가 정의한 `sdo_config` 벡터를 순회하며 마스터가 SDO 다운로드를 수행.
- 실패 시 `abort_code`를 로깅하여 CoE 에러 원인 추적.

### 2.2 SDO Abstraction (`SdoConfigEntry`)

```startLine:endLine:ethercat_interface/include/ethercat_interface/ec_sdo_manager.hpp
// ... existing code ...
  bool load_from_config(YAML::Node sdo_config)
  {
    // index
    if (sdo_config["index"]) {
      index = sdo_config["index"].as<uint16_t>();
    } else {
      std::cerr << "missing sdo index info" << std::endl;
      return false;
    }
    // sub_index
    if (sdo_config["sub_index"]) {
      sub_index = sdo_config["sub_index"].as<uint8_t>();
    } else {
      std::cerr << "sdo " << index << ": missing sdo info" << std::endl;
      return false;
    }
    // data type
    if (sdo_config["type"]) {
      data_type = sdo_config["type"].as<std::string>();
    } else {
      std::cerr << "sdo " << index << ": missing sdo data type info" << std::endl;
      return false;
    }
    // value
    if (sdo_config["value"]) {
      data = sdo_config["value"].as<int>();
    } else {
      std::cerr << "sdo " << index << ": missing sdo value" << std::endl;
      return false;
    }

    return true;
  }
// ... existing code ...
```

- YAML 설정을 통해 인덱스/서브인덱스/자료형/값을 읽어온 후, `buffer_write()`가 적절한 `EC_WRITE_*` 매크로로 직렬화.
- 타입별 바이트 수(`type2bytes`)를 기반으로 `configSlaveSdo`에서 전송 크기를 결정.

### 2.3 Async SDO via Manager

```startLine:endLine:ethercat_manager/include/ethercat_manager/ec_master_async.hpp
// ... existing code ...
    if (ioctl(fd_, EC_IOCTL_SLAVE_SDO_DOWNLOAD, data) < 0) {
      if (abort_code_map_.find(data->abort_code) != abort_code_map_.end()) {
        err << "SDO transfer aborted: " << abort_code_map_.find(data->abort_code)->second;
      }
      throw std::runtime_error(err.str());
    }
// ... existing code ...
    if (ioctl(fd_, EC_IOCTL_SLAVE_SDO_UPLOAD, data) < 0) {
      if (abort_code_map_.find(data->abort_code) != abort_code_map_.end()) {
        err << "SDO transfer aborted: " << abort_code_map_.find(data->abort_code)->second;
      }
      throw std::runtime_error(err.str());
    }
// ... existing code ...
```

- `EcMasterAsync`는 커널 드라이버 ioctl을 통해 비동기 SDO 업/다운로드를 지원, 서버(`ethercat_sdo_srv_server.cpp`)에서 ROS 서비스 형태로 노출.
- `abort_code_map_`을 사용하여 CoE 표준 오류 코드를 사람이 읽을 수 있는 메시지로 변환.

## 3. PDO Mapping Mechanics

```startLine:endLine:ethercat_interface/src/ec_master.cpp
// ... existing code ...
  int pdos_status = ecrt_slave_config_pdos(slave_info.config, num_syncs, syncs);
  if (pdos_status) {
    printWarning("Add slave. Failed to configure PDOs");
    return;
  }
// ... existing code ...
  ecrt_master_receive(master_);

  DomainInfo * domain_info = domain_info_.at(domain);
  if (domain_info == NULL) {
    throw std::runtime_error("Null domain info: " + std::to_string(domain));
  }

  ecrt_domain_process(domain_info->domain);

  // check process data state (optional)
  checkDomainState(domain);

  // read and write process data
  for (DomainInfo::Entry & entry : domain_info->entries) {
    for (int i = 0; i < entry.num_pdos; ++i) {
      (entry.slave)->processData(i, domain_info->domain_pd + entry.offset[i]);
    }
  }
// ... existing code ...
```

- 각 슬레이브가 노출한 PDO 정보를 `ecrt_slave_config_pdos`로 등록.
- `DomainInfo` 구조체 내 `offset/bit_position` 포인터를 통해 실제 프로세스 데이터를 슬레이브 구현으로 전달.

### 3.1 PDO Life Cycle Diagram

```mermaid
sequenceDiagram
    participant URDF/YAML as Config
    participant EcSlave
    participant EcMaster
    participant MasterLoop as Real-Time Loop
    participant SlaveHW as EtherCAT Slave

    Config->>EcSlave: define syncs + PDO entries
    EcSlave->>EcMaster: register domains/channel indices
    EcMaster->>EcMaster: ecrt_slave_config_pdos()
    EcMaster->>EcMaster: registerPDOInDomain()
    MasterLoop->>SlaveHW: ecrt_master_send()
    SlaveHW-->>MasterLoop: process data (PDO)
    MasterLoop->>EcSlave: processData(offset)
```

## 4. EMCY & Diagnostics
- 현재 코드에는 EMCY 프레임을 직접 구독하는 로직은 없지만,
  - `checkSlaveStates()`가 AL 상태 변화를 감지하여 로그화.
  - 확장 전략: `ecrt_slave_config_emerg()` 사용 또는 `abort_code` 기반 자체 알람 매핑.
- Diagnostics 채널은 ROS 2/향후 DDS integration에서 `DiagnosticsEvent`로 위임.

## 5. Practical Tips
- **Abort Codes**: CoE 표준 (CiA 301) 참조. `0x05040000` (protocol timeout) 등 미리 매핑.
- **SDO Queueing**: 실시간 loop와 분리된 비동기 스레드에서 실행하여 주기성에 영향 주지 않도록 설계.
- **PDO Alignment**: `EC_WRITE_*`, `EC_READ_*` 매크로 사용 시 엔디언 및 bit alignment 주의.
- **Configuration Source**: URDF `<ec_module>` 또는 YAML 파일로 SDO/PDO 정의를 통합 관리.

## 6. Further Study Roadmap
1. EMCY/AL Status 모니터링 강화 → `DiagnosticsEvent` 연동
2. CoE Object Dictionary 자동 문서화 툴 제작 (YAML → HTML)
3. SDO 블록 전송(Block Transfer) 지원 검토
4. CoE State Machine Test Harness 구축 (PREOP → SAFEOP → OP 전이 자동화)

---

CoE 연계 구조를 이해하면 EtherCAT 슬레이브별 커스터마이징, 안전한 실행 모드 전환, 고장 진단 기능을 체계적으로 확장할 수 있습니다.

