# 단위 테스트 구현 완전 가이드

> **회귀(Regression) 방지**와 **코드 품질 보장**을 위한 체계적인 테스트 전략

## 📑 목차

1. [단위 테스트란?](#1-단위-테스트란)
2. [프로젝트의 테스트 구조](#2-프로젝트의-테스트-구조)
3. [테스트 환경 설정](#3-테스트-환경-설정)
4. [테스트 작성 패턴](#4-테스트-작성-패턴)
5. [회귀 방지 전략](#5-회귀-방지-전략)
6. [실전 예제](#6-실전-예제)
7. [CI/CD 통합](#7-cicd-통합)
8. [모범 사례](#8-모범-사례)
9. [문제 해결](#9-문제-해결)
10. [체크리스트](#10-체크리스트)

---

## 1. 단위 테스트란?

### 1.1 기본 개념

**단위 테스트(Unit Test)**는 소프트웨어의 가장 작은 단위(함수, 메서드, 클래스)를 독립적으로 검증하는 자동화된 테스트입니다.

```mermaid
graph TB
    subgraph "소프트웨어 테스트 피라미드"
        A[E2E 테스트<br/>느림, 비용 높음]
        B[통합 테스트<br/>중간 속도]
        C[단위 테스트<br/>빠름, 비용 낮음]
    end

    C --> B --> A

    style C fill:#afa,stroke:#333,stroke-width:3px
    style B fill:#fc9,stroke:#333
    style A fill:#fcc,stroke:#333
```

### 1.2 단위 테스트의 목적

```mermaid
mindmap
  root((단위 테스트))
    회귀 방지
      기존 기능 보호
      변경 영향 파악
      자동 검증
    문서화
      사용 예시
      API 계약
      의도 명확화
    설계 개선
      결합도 낮춤
      테스트 용이성
      리팩토링 지원
    신뢰성
      버그 조기 발견
      품질 보증
      안정성 향상
```

### 1.3 좋은 단위 테스트의 특징 (F.I.R.S.T)

```mermaid
graph LR
    A[Fast<br/>빠른 실행] --> B[Independent<br/>독립적]
    B --> C[Repeatable<br/>반복 가능]
    C --> D[Self-validating<br/>자가 검증]
    D --> E[Timely<br/>적시 작성]

    style A fill:#9cf,stroke:#333
    style B fill:#9fc,stroke:#333
    style C fill:#cf9,stroke:#333
    style D fill:#fc9,stroke:#333
    style E fill:#f9c,stroke:#333
```

| 원칙 | 설명 | 나쁜 예 | 좋은 예 |
|------|------|---------|---------|
| **Fast** | 밀리초 단위 실행 | 1초 이상 | < 10ms |
| **Independent** | 순서 무관 실행 | 테스트 간 의존성 | 격리된 환경 |
| **Repeatable** | 항상 동일 결과 | 랜덤 값, 시간 의존 | 결정적 입력 |
| **Self-validating** | 자동 통과/실패 | 수동 확인 필요 | ASSERT로 검증 |
| **Timely** | 코드 작성 전후 | 릴리스 직전 | TDD 또는 즉시 |

---

## 2. 프로젝트의 테스트 구조

### 2.1 전체 아키텍처

```mermaid
graph TB
    subgraph "ethercat_driver_ros2 프로젝트"
        subgraph "패키지별 테스트"
            A1[ethercat_interface/test]
            A2[ethercat_generic_slave/test]
            A3[ethercat_generic_cia402_drive/test]
        end

        subgraph "테스트 프레임워크"
            B1[Google Test]
            B2[Google Mock]
            B3[ament_cmake]
        end

        subgraph "CI/CD"
            C1[GitHub Actions]
            C2[colcon test]
            C3[Test Results]
        end
    end

    A1 --> B1
    A2 --> B1
    A3 --> B2

    B1 --> C2
    B2 --> C2
    B3 --> C2

    C2 --> C1
    C1 --> C3

    style B1 fill:#9cf,stroke:#333,stroke-width:2px
    style B2 fill:#9cf,stroke:#333,stroke-width:2px
    style C2 fill:#fc9,stroke:#333,stroke-width:2px
```

### 2.2 디렉토리 구조

```
ethercat_driver_ros2/
├── ethercat_interface/
│   ├── include/
│   │   └── ethercat_interface/
│   │       └── ec_pdo_channel_manager.hpp
│   ├── src/
│   │   └── ec_master.cpp
│   ├── test/                              # ← 테스트 디렉토리
│   │   └── test_ec_pdo_channel_manager.cpp
│   ├── CMakeLists.txt                     # ← 테스트 설정
│   └── package.xml                        # ← 테스트 의존성
│
├── ethercat_generic_plugins/
│   ├── ethercat_generic_cia402_drive/
│   │   ├── include/
│   │   ├── src/
│   │   ├── test/
│   │   │   ├── test_generic_ec_cia402_drive.hpp    # ← Test Fixture
│   │   │   ├── test_generic_ec_cia402_drive.cpp
│   │   │   └── test_load_ec_modules.cpp
│   │   └── CMakeLists.txt
│   └── ethercat_generic_slave/
│       └── test/
│
└── .github/
    └── workflows/
        └── ci.yml                         # ← CI 설정
```

### 2.3 테스트 타입별 분류

```mermaid
graph TB
    A[프로젝트 테스트]

    A --> B[단위 테스트]
    A --> C[통합 테스트]
    A --> D[품질 검사]

    B --> B1[데이터 변환<br/>test_ec_pdo_channel_manager.cpp]
    B --> B2[YAML 파싱<br/>test_generic_ec_cia402_drive.cpp]
    B --> B3[상태 머신<br/>CIA402 드라이브]

    C --> C1[플러그인 로딩<br/>test_load_ec_modules.cpp]
    C --> C2[인터페이스 매핑<br/>SetupInterfaceMapping]

    D --> D1[ament_lint_auto]
    D --> D2[clang-format]
    D --> D3[ament_cpplint]

    style B fill:#9cf,stroke:#333
    style C fill:#fc9,stroke:#333
    style D fill:#f9c,stroke:#333
```

---

## 3. 테스트 환경 설정

### 3.1 CMakeLists.txt 구성

```cmake
cmake_minimum_required(VERSION 3.8)
project(my_ethercat_module)

# 컴파일 옵션
if(CMAKE_COMPILER_IS_GNUCXX OR CMAKE_CXX_COMPILER_ID MATCHES "Clang")
  add_compile_options(-Wall -Wextra -Wpedantic)
endif()

# 의존성 찾기
find_package(ament_cmake REQUIRED)
find_package(ethercat_interface REQUIRED)
find_package(yaml_cpp_vendor REQUIRED)

# 프로덕션 라이브러리 빌드
add_library(my_ethercat_module SHARED
  src/my_module.cpp
)
target_include_directories(my_ethercat_module PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
  $<INSTALL_INTERFACE:include>
)
ament_target_dependencies(my_ethercat_module
  ethercat_interface
)

# 설치
install(
  TARGETS my_ethercat_module
  DESTINATION lib
)
install(
  DIRECTORY include/
  DESTINATION include
)

# ⭐ 테스트 섹션 시작
if(BUILD_TESTING)
  # 린트 도구
  find_package(ament_lint_auto REQUIRED)
  ament_lint_auto_find_test_dependencies()

  # 테스트 의존성
  find_package(ament_cmake_gmock REQUIRED)
  find_package(yaml_cpp_vendor REQUIRED)

  # 테스트 1: 기본 기능 테스트
  ament_add_gmock(
    test_my_module                        # 테스트 실행 파일 이름
    test/test_my_module.cpp               # 테스트 소스 파일
  )
  target_include_directories(test_my_module PRIVATE
    include                               # 프로젝트 헤더
  )
  target_link_libraries(test_my_module
    my_ethercat_module                    # 테스트할 라이브러리
  )
  ament_target_dependencies(test_my_module
    ethercat_interface
    yaml_cpp_vendor
  )

  # 테스트 2: 플러그인 로딩 테스트
  ament_add_gmock(
    test_load_plugin
    test/test_load_plugin.cpp
  )
  target_include_directories(test_load_plugin PRIVATE include)
  ament_target_dependencies(test_load_plugin
    pluginlib
    ethercat_interface
  )

endif()

ament_package()
```

**CMake 설정 흐름:**

```mermaid
flowchart TD
    A[CMakeLists.txt] --> B{BUILD_TESTING?}
    B -->|OFF| C[테스트 건너뛰기]
    B -->|ON| D[린트 도구 로드]

    D --> E[ament_lint_auto]
    D --> F[ament_add_gmock]

    F --> G[테스트 실행 파일 생성]
    G --> H[include 경로 설정]
    H --> I[라이브러리 링크]
    I --> J[의존성 설정]

    J --> K[colcon test로 실행 가능]

    style B fill:#fc9,stroke:#333
    style F fill:#9cf,stroke:#333,stroke-width:2px
    style K fill:#afa,stroke:#333
```

### 3.2 package.xml 의존성

```xml
<?xml version="1.0"?>
<package format="3">
  <name>my_ethercat_module</name>
  <version>1.0.0</version>
  <description>My EtherCAT module with tests</description>
  <maintainer email="you@example.com">Your Name</maintainer>
  <license>Apache-2.0</license>

  <!-- 빌드 도구 -->
  <buildtool_depend>ament_cmake</buildtool_depend>

  <!-- 프로덕션 의존성 -->
  <depend>ethercat_interface</depend>
  <depend>pluginlib</depend>
  <depend>yaml_cpp_vendor</depend>

  <!-- ⭐ 테스트 의존성 -->
  <test_depend>ament_lint_auto</test_depend>
  <test_depend>ament_lint_common</test_depend>
  <test_depend>ament_cmake_gmock</test_depend>

  <export>
    <build_type>ament_cmake</build_type>
  </export>
</package>
```

### 3.3 테스트 빌드 및 실행

```bash
# 1. 테스트와 함께 빌드
colcon build --cmake-args -DBUILD_TESTING=ON

# 2. 특정 패키지만 테스트 빌드
colcon build --packages-select my_ethercat_module --cmake-args -DBUILD_TESTING=ON

# 3. 테스트 실행
colcon test

# 4. 특정 패키지 테스트만 실행
colcon test --packages-select my_ethercat_module

# 5. 테스트 결과 확인
colcon test-result --verbose

# 6. 실패한 테스트만 재실행
colcon test --packages-select my_ethercat_module --retest-until-pass 3

# 7. 개별 테스트 실행 (디버깅용)
cd build/my_ethercat_module
./test_my_module --gtest_filter="TestSuite.TestCase"
```

**빌드 및 테스트 흐름:**

```mermaid
sequenceDiagram
    participant U as User
    participant C as colcon
    participant CM as CMake
    participant GT as GTest
    participant R as Report

    U->>C: colcon build
    C->>CM: BUILD_TESTING=ON
    CM->>CM: 프로덕션 라이브러리 빌드
    CM->>CM: 테스트 실행 파일 빌드
    CM-->>C: 빌드 완료

    U->>C: colcon test
    C->>GT: 테스트 실행
    GT->>GT: SetUp()
    GT->>GT: TEST() 실행
    GT->>GT: TearDown()
    GT-->>C: 결과 반환

    C->>R: XML 결과 생성
    R-->>U: colcon test-result
```

---

## 4. 테스트 작성 패턴

### 4.1 기본 테스트 구조

```cpp
#include <gtest/gtest.h>

// 테스트할 헤더
#include "my_module/my_class.hpp"

// ⭐ 패턴 1: 단순 테스트 (Test Fixture 없음)
TEST(TestSuiteName, TestCaseName)
{
  // Arrange (준비)
  MyClass object;
  int input = 42;

  // Act (실행)
  int result = object.calculate(input);

  // Assert (검증)
  ASSERT_EQ(result, 84);  // 42 * 2 = 84
}
```

**AAA 패턴 (Arrange-Act-Assert):**

```mermaid
graph LR
    A[Arrange<br/>준비] --> B[Act<br/>실행]
    B --> C[Assert<br/>검증]

    A1[테스트 데이터 생성<br/>객체 초기화<br/>상태 설정] -.-> A
    B1[함수 호출<br/>메서드 실행] -.-> B
    C1[결과 확인<br/>예외 확인<br/>상태 검증] -.-> C

    style A fill:#9cf,stroke:#333
    style B fill:#fc9,stroke:#333
    style C fill:#afa,stroke:#333
```

### 4.2 Test Fixture 패턴

**언제 사용하나?**
- 여러 테스트가 동일한 초기화 필요
- 복잡한 객체 생성
- 공통 리소스 관리

```cpp
#include <gtest/gtest.h>
#include <memory>
#include "my_module/my_class.hpp"

// ⭐ Test Fixture 클래스
class MyClassTest : public ::testing::Test
{
protected:
  // SetUp: 각 테스트 전에 실행
  void SetUp() override
  {
    object_ = std::make_unique<MyClass>();
    test_data_ = {1, 2, 3, 4, 5};
  }

  // TearDown: 각 테스트 후에 실행
  void TearDown() override
  {
    object_.reset();
  }

  // 공통 멤버 변수
  std::unique_ptr<MyClass> object_;
  std::vector<int> test_data_;
};

// Fixture를 사용하는 테스트
TEST_F(MyClassTest, CalculateSum)
{
  // Arrange: SetUp에서 이미 준비됨
  // Act
  int result = object_->sum(test_data_);
  // Assert
  ASSERT_EQ(result, 15);  // 1+2+3+4+5 = 15
}

TEST_F(MyClassTest, CalculateAverage)
{
  // Arrange: SetUp에서 이미 준비됨
  // Act
  double result = object_->average(test_data_);
  // Assert
  ASSERT_DOUBLE_EQ(result, 3.0);  // 15/5 = 3.0
}
```

**Fixture 생명주기:**

```mermaid
sequenceDiagram
    participant GT as GTest
    participant F as Test Fixture
    participant T as Test Case

    loop 각 TEST_F에 대해
        GT->>F: 생성자 호출
        F->>F: 멤버 변수 초기화

        GT->>F: SetUp() 호출
        F->>F: 테스트 준비

        GT->>T: TEST_F 실행
        T->>T: 테스트 로직

        GT->>F: TearDown() 호출
        F->>F: 리소스 정리

        GT->>F: 소멸자 호출
        F->>F: 객체 파괴
    end

    Note over GT,F: ⚠️ 각 테스트마다<br/>새로운 Fixture 생성
```

### 4.3 Private 멤버 테스트 (FRIEND_TEST)

```cpp
// my_class.hpp
#include <gtest/gtest_prod.h>  // FRIEND_TEST를 위해 필요

class MyClass
{
public:
  MyClass();
  int publicMethod(int x);

private:
  int privateHelper(int x);  // ← 이것을 테스트하고 싶음

  // ⭐ 특정 테스트에게만 접근 허용
  FRIEND_TEST(MyClassTest, PrivateHelperWorks);
  FRIEND_TEST(MyClassTest, PrivateHelperEdgeCases);
};

// test_my_class.cpp
#include <gtest/gtest.h>
#include "my_module/my_class.hpp"

TEST(MyClassTest, PrivateHelperWorks)
{
  MyClass obj;
  // ⭐ private 메서드를 직접 호출 가능!
  ASSERT_EQ(obj.privateHelper(5), 10);
}
```

**FRIEND_TEST 사용 패턴:**

```mermaid
graph TB
    A[프로덕션 클래스] --> B{테스트 필요한<br/>private 멤버?}

    B -->|Yes| C[FRIEND_TEST 선언]
    B -->|No| D[public 인터페이스만 테스트]

    C --> E[테스트 코드에서<br/>직접 접근 가능]

    D --> F[더 나은 캡슐화]

    style C fill:#fc9,stroke:#333
    style D fill:#afa,stroke:#333

    Note1[장점: 내부 로직 검증<br/>단점: 캡슐화 약화]
    Note2[장점: 캡슐화 유지<br/>단점: 일부 검증 어려움]

    C -.-> Note1
    D -.-> Note2
```

### 4.4 파라미터화 테스트

**같은 로직을 여러 입력으로 테스트**

```cpp
#include <gtest/gtest.h>
#include "my_module/calculator.hpp"

// ⭐ 파라미터 타입 정의
struct CalculatorTestParam
{
  int input;
  int expected;
};

// ⭐ 파라미터화 Fixture
class CalculatorTest : public ::testing::TestWithParam<CalculatorTestParam>
{
protected:
  Calculator calc_;
};

// ⭐ 파라미터화 테스트
TEST_P(CalculatorTest, DoubleValue)
{
  // GetParam()으로 현재 파라미터 가져오기
  auto param = GetParam();

  // Act
  int result = calc_.doubleValue(param.input);

  // Assert
  ASSERT_EQ(result, param.expected);
}

// ⭐ 테스트 인스턴스화 (여러 입력으로 실행)
INSTANTIATE_TEST_SUITE_P(
  VariousInputs,           // 인스턴스 이름
  CalculatorTest,          // Fixture 이름
  ::testing::Values(       // 테스트 파라미터들
    CalculatorTestParam{0, 0},
    CalculatorTestParam{1, 2},
    CalculatorTestParam{5, 10},
    CalculatorTestParam{-3, -6},
    CalculatorTestParam{100, 200}
  )
);
```

**실행 흐름:**

```mermaid
graph TB
    A[INSTANTIATE_TEST_SUITE_P] --> B[파라미터 목록]

    B --> C["{0, 0}"]
    B --> D["{1, 2}"]
    B --> E["{5, 10}"]
    B --> F["{-3, -6}"]
    B --> G["{100, 200}"]

    C --> H[TEST_P 실행 1]
    D --> I[TEST_P 실행 2]
    E --> J[TEST_P 실행 3]
    F --> K[TEST_P 실행 4]
    G --> L[TEST_P 실행 5]

    style A fill:#9cf,stroke:#333,stroke-width:2px
    style H fill:#afa,stroke:#333
    style I fill:#afa,stroke:#333
    style J fill:#afa,stroke:#333
    style K fill:#afa,stroke:#333
    style L fill:#afa,stroke:#333
```

---

## 5. 회귀 방지 전략

### 5.1 회귀(Regression)란?

```mermaid
graph LR
    A[기존 기능<br/>정상 동작] -->|새 코드 추가| B[기존 기능<br/>❌ 망가짐]

    C[회귀 발생!] -.-> B

    style A fill:#afa,stroke:#333
    style B fill:#faa,stroke:#333
    style C fill:#f00,stroke:#333,color:#fff
```

**회귀의 예:**

```cpp
// 원본 코드 (동작함)
double calculate(int x) {
  return x * 2.0;
}

// ❌ 수정 후 (회귀 발생)
double calculate(int x) {
  return x / 2.0;  // 잘못된 수정!
}

// ✅ 테스트가 있다면 즉시 발견!
TEST(CalculatorTest, DoubleValue) {
  ASSERT_DOUBLE_EQ(calculate(5), 10.0);  // FAIL!
}
```

### 5.2 회귀 방지 테스트 전략

```mermaid
mindmap
  root((회귀 방지))
    충분한 커버리지
      핵심 경로 100%
      경계 조건
      오류 처리
    자동화
      CI/CD 통합
      커밋 전 실행
      PR 검증
    빠른 피드백
      1분 이내 실행
      실패 즉시 알림
      명확한 오류 메시지
    변경 추적
      Git Blame
      코드 리뷰
      변경 이력
```

### 5.3 테스트 커버리지

**커버리지 타입:**

```mermaid
graph TB
    A[코드 커버리지]

    A --> B[라인 커버리지<br/>Line Coverage]
    A --> C[분기 커버리지<br/>Branch Coverage]
    A --> D[함수 커버리지<br/>Function Coverage]

    B --> B1[실행된 코드 라인 비율]
    C --> C1[if/else, switch 분기 비율]
    D --> D1[호출된 함수 비율]

    style A fill:#9cf,stroke:#333,stroke-width:2px
    style B fill:#fc9,stroke:#333
    style C fill:#fc9,stroke:#333
    style D fill:#fc9,stroke:#333
```

**gcov/lcov로 커버리지 측정:**

```bash
# 1. 커버리지 플래그로 빌드
colcon build --cmake-args \
  -DCMAKE_CXX_FLAGS="--coverage" \
  -DCMAKE_BUILD_TYPE=Debug

# 2. 테스트 실행
colcon test

# 3. 커버리지 데이터 수집
cd build/my_ethercat_module
lcov --capture --directory . --output-file coverage.info

# 4. HTML 리포트 생성
genhtml coverage.info --output-directory coverage_html

# 5. 브라우저로 확인
firefox coverage_html/index.html
```

**커버리지 목표:**

```mermaid
graph LR
    A[신규 코드] -->|목표| B[80% 이상]
    C[핵심 로직] -->|목표| D[100%]
    E[레거시 코드] -->|목표| F[점진적 개선]

    style B fill:#afa,stroke:#333
    style D fill:#afa,stroke:#333
    style F fill:#fc9,stroke:#333
```

### 5.4 회귀 테스트 작성 시나리오

#### 시나리오 1: 버그 수정

```mermaid
sequenceDiagram
    participant D as Developer
    participant B as Bug Report
    participant T as Test
    participant C as Code

    B->>D: 버그 발견
    D->>T: 1️⃣ 버그 재현 테스트 작성
    Note over T: 테스트 실패 확인

    D->>C: 2️⃣ 버그 수정
    D->>T: 3️⃣ 테스트 실행
    Note over T: 테스트 통과 확인

    D->>D: 4️⃣ 커밋 & PR
    Note over D: 이제 같은 버그는<br/>다시 발생하지 않음!
```

**예시 코드:**

```cpp
// 버그 리포트: "음수 입력 시 크래시"
// GitHub Issue #123

// ⭐ Step 1: 버그 재현 테스트 작성
TEST(CalculatorTest, RegressionIssue123_NegativeInput)
{
  Calculator calc;

  // 이 테스트는 버그 수정 전에는 FAIL (또는 크래시)
  ASSERT_NO_THROW(calc.sqrt(-1));  // 예외 처리 확인
  ASSERT_TRUE(std::isnan(calc.sqrt(-1)));  // NaN 반환 확인
}

// Step 2: 코드 수정
double Calculator::sqrt(double x)
{
  if (x < 0) {
    return std::numeric_limits<double>::quiet_NaN();  // ✅ 수정
  }
  return std::sqrt(x);
}

// Step 3: 테스트 실행 → PASS
// Step 4: 커밋 메시지 "Fix #123: Handle negative input in sqrt()"
```

#### 시나리오 2: 새 기능 추가

```mermaid
graph TB
    A[새 기능 요구사항] --> B[테스트 작성]
    B --> C[구현]
    C --> D[테스트 실행]

    D -->|FAIL| E[구현 수정]
    E --> D

    D -->|PASS| F[기존 테스트 실행]
    F -->|FAIL| G[❌ 회귀 발생!]
    F -->|PASS| H[✅ 안전!]

    G --> I[기존 기능 수정]
    I --> F

    H --> J[코드 리뷰 & 머지]

    style G fill:#faa,stroke:#333
    style H fill:#afa,stroke:#333
    style J fill:#9cf,stroke:#333
```

**TDD (Test-Driven Development) 방식:**

```cpp
// ⭐ Step 1: 테스트 먼저 작성 (RED)
TEST(CalculatorTest, NewFeature_PowerFunction)
{
  Calculator calc;
  ASSERT_DOUBLE_EQ(calc.power(2, 3), 8.0);   // 2^3 = 8
  ASSERT_DOUBLE_EQ(calc.power(5, 2), 25.0);  // 5^2 = 25
  ASSERT_DOUBLE_EQ(calc.power(10, 0), 1.0);  // 10^0 = 1
}

// Step 2: 최소한으로 구현 (GREEN)
double Calculator::power(double base, int exp)
{
  return std::pow(base, exp);
}

// Step 3: 리팩토링 (REFACTOR)
// - 코드 정리
// - 최적화
// - 테스트는 여전히 통과해야 함

// Step 4: 기존 테스트 모두 실행
// → 회귀 없음 확인
```

### 5.5 지속적 회귀 테스트

```mermaid
graph TB
    A[Git Push] --> B[GitHub Actions]
    B --> C[Checkout Code]
    C --> D[Build with Tests]
    D --> E[Run Tests]

    E -->|PASS| F[✅ 머지 허용]
    E -->|FAIL| G[❌ 머지 차단]

    G --> H[개발자에게 알림]
    H --> I[수정 후 재푸시]
    I --> A

    F --> J[자동 배포]

    style E fill:#fc9,stroke:#333
    style F fill:#afa,stroke:#333
    style G fill:#faa,stroke:#333
```

---

## 6. 실전 예제

### 6.1 PDO Channel Manager 테스트

**목표:** YAML 설정 로딩 및 데이터 변환 검증

```cpp
// test_ec_pdo_channel_manager.cpp
#include <gtest/gtest.h>
#include "ethercat_interface/ec_pdo_channel_manager.hpp"
#include "yaml-cpp/yaml.h"

// ⭐ 테스트 1: YAML 설정 로딩
TEST(TestEcPdoChannelManager, LoadFromConfig)
{
  // Arrange: YAML 설정 준비
  const char channel_config[] = R"(
    {
      index: 0x6071,
      sub_index: 0,
      type: int16,
      command_interface: effort,
      default: -5,
      factor: 2,
      offset: 10
    }
  )";
  YAML::Node config = YAML::Load(channel_config);

  ethercat_interface::EcPdoChannelManager pdo_manager;
  pdo_manager.pdo_type = ethercat_interface::PdoType::RPDO;

  // Act: 설정 로드
  pdo_manager.load_from_config(config);

  // Assert: 모든 필드가 올바르게 로드되었는지 확인
  ASSERT_EQ(pdo_manager.index, 0x6071);
  ASSERT_EQ(pdo_manager.sub_index, 0);
  ASSERT_EQ(pdo_manager.data_type, "int16");
  ASSERT_EQ(pdo_manager.interface_name, "effort");
  ASSERT_EQ(pdo_manager.default_value, -5);
  ASSERT_EQ(pdo_manager.factor, 2);
  ASSERT_EQ(pdo_manager.offset, 10);
}

// ⭐ 테스트 2: 데이터 읽기 및 변환
TEST(TestEcPdoChannelManager, EcReadS16WithFactorAndOffset)
{
  // Arrange
  const char channel_config[] = R"(
    {index: 0x6071, type: int16, factor: 2, offset: 10}
  )";
  YAML::Node config = YAML::Load(channel_config);

  ethercat_interface::EcPdoChannelManager pdo_manager;
  pdo_manager.pdo_type = ethercat_interface::TPDO;
  pdo_manager.load_from_config(config);

  // Act: EtherCAT 메모리 시뮬레이션
  uint8_t buffer[16];
  EC_WRITE_S16(buffer, 42);  // EtherCAT에서 42 읽음

  double result = pdo_manager.ec_read(buffer);

  // Assert: 변환 공식 적용 확인
  // result = factor * raw_value + offset
  //        = 2 * 42 + 10
  //        = 94
  ASSERT_EQ(result, 94);
}

// ⭐ 테스트 3: 비트 마스크 처리
TEST(TestEcPdoChannelManager, EcReadWriteBitMask)
{
  // Arrange: 2비트 데이터 (0-3 범위)
  const char channel_config[] = R"(
    {index: 0x6071, type: bit2, mask: 3}
  )";
  YAML::Node config = YAML::Load(channel_config);

  ethercat_interface::EcPdoChannelManager pdo_manager;
  pdo_manager.pdo_type = ethercat_interface::RPDO;
  pdo_manager.load_from_config(config);

  // Act & Assert: 읽기 테스트
  uint8_t buffer[1];

  EC_WRITE_U8(buffer, 0b00000000);
  ASSERT_EQ(pdo_manager.ec_read(buffer), 0);

  EC_WRITE_U8(buffer, 0b00000011);  // 비트 0-1 = 11
  ASSERT_EQ(pdo_manager.ec_read(buffer), 3);

  EC_WRITE_U8(buffer, 0b00000101);  // 비트 0-1 = 01
  ASSERT_EQ(pdo_manager.ec_read(buffer), 1);

  // Act & Assert: 쓰기 테스트
  pdo_manager.ec_write(buffer, 2);  // 10 쓰기
  ASSERT_EQ(EC_READ_U8(buffer), 2);

  pdo_manager.ec_write(buffer, 5);  // 101 쓰기 → 마스크로 01만
  ASSERT_EQ(EC_READ_U8(buffer), 1);
}
```

**테스트 전략:**

```mermaid
graph TB
    A[EcPdoChannelManager 테스트]

    A --> B[설정 로딩]
    A --> C[데이터 변환]
    A --> D[엣지 케이스]

    B --> B1[YAML 파싱]
    B --> B2[필드 검증]

    C --> C1[int16 읽기/쓰기]
    C --> C2[int32 읽기/쓰기]
    C --> C3[factor 적용]
    C --> C4[offset 적용]

    D --> D1[비트 마스크]
    D --> D2[bool 타입]
    D --> D3[경계값]

    style A fill:#9cf,stroke:#333,stroke-width:2px
    style B fill:#fc9,stroke:#333
    style C fill:#afa,stroke:#333
    style D fill:#f9c,stroke:#333
```

### 6.2 CiA 402 드라이브 테스트

**목표:** 플러그인 설정 및 PDO 처리 검증

```cpp
// test_generic_ec_cia402_drive.hpp
#ifndef TEST_GENERIC_EC_CIA402_DRIVE_HPP_
#define TEST_GENERIC_EC_CIA402_DRIVE_HPP_

#include <memory>
#include <gmock/gmock.h>
#include "ethercat_generic_plugins/generic_ec_cia402_drive.hpp"

// ⭐ Friend 클래스로 private 멤버 테스트
class FriendEcCiA402Drive : public ethercat_generic_plugins::EcCiA402Drive
{
  FRIEND_TEST(EcCiA402DriveTest, SlaveSetupDriveFromConfig);
  FRIEND_TEST(EcCiA402DriveTest, EcReadTPDOToStateInterface);
  FRIEND_TEST(EcCiA402DriveTest, EcWriteRPDOFromCommandInterface);
};

// ⭐ Test Fixture
class EcCiA402DriveTest : public ::testing::Test
{
public:
  void SetUp() override;
  void TearDown() override;

protected:
  std::unique_ptr<FriendEcCiA402Drive> plugin_;
};

#endif
```

```cpp
// test_generic_ec_cia402_drive.cpp
#include "test_generic_ec_cia402_drive.hpp"

// Fixture 구현
void EcCiA402DriveTest::SetUp()
{
  plugin_ = std::make_unique<FriendEcCiA402Drive>();
}

void EcCiA402DriveTest::TearDown()
{
  plugin_.reset(nullptr);
}

// ⭐ 테스트 1: YAML 설정 로드
TEST_F(EcCiA402DriveTest, SlaveSetupDriveFromConfig)
{
  // Arrange: 테스트 설정
  const char config[] = R"(
    vendor_id: 0x00000011
    product_id: 0x07030924
    assign_activate: 0x0321
    auto_fault_reset: false
    rpdo:
      - index: 0x1607
        channels:
          - {index: 0x607a, type: int32, command_interface: position}
    tpdo:
      - index: 0x1a07
        channels:
          - {index: 0x6064, type: int32, state_interface: position}
  )";

  // Act
  ASSERT_TRUE(plugin_->setup_from_config(YAML::Load(config)));

  // Assert: private 멤버 접근 (FRIEND_TEST 덕분에 가능)
  ASSERT_EQ(plugin_->vendor_id_, 0x00000011);
  ASSERT_EQ(plugin_->product_id_, 0x07030924);
  ASSERT_EQ(plugin_->assign_activate_, 0x0321);
  ASSERT_EQ(plugin_->auto_fault_reset_, false);

  ASSERT_EQ(plugin_->rpdos_.size(), 1);
  ASSERT_EQ(plugin_->rpdos_[0].index, 0x1607);

  ASSERT_EQ(plugin_->tpdos_.size(), 1);
  ASSERT_EQ(plugin_->tpdos_[0].index, 0x1a07);
}

// ⭐ 테스트 2: TPDO → State Interface (모터 → ROS)
TEST_F(EcCiA402DriveTest, EcReadTPDOToStateInterface)
{
  // Arrange
  std::vector<double> state_interface = {0.0, 0.0};  // [position, effort]
  plugin_->state_interface_ptr_ = &state_interface;

  std::unordered_map<std::string, std::string> params;
  params["state_interface/effort"] = "1";  // effort는 인덱스 1
  plugin_->paramters_ = params;

  plugin_->setup_from_config(YAML::Load(test_drive_config));
  plugin_->setup_interface_mapping();

  // EtherCAT 메모리 시뮬레이션
  uint8_t domain_address[2];
  EC_WRITE_S16(domain_address, 42);  // 모터가 42 Nm 보고

  // Act: PDO 처리
  plugin_->processData(8, domain_address);  // 채널 8 = effort

  // Assert: ROS state_interface에 값 전달됨
  ASSERT_EQ(state_interface[1], 42);
}

// ⭐ 테스트 3: Command Interface → RPDO (ROS → 모터)
TEST_F(EcCiA402DriveTest, EcWriteRPDOFromCommandInterface)
{
  // Arrange
  std::vector<double> command_interface = {0.0, 42.0};  // [position, effort]
  plugin_->command_interface_ptr_ = &command_interface;

  std::unordered_map<std::string, std::string> params;
  params["command_interface/effort"] = "1";
  plugin_->paramters_ = params;

  plugin_->setup_from_config(YAML::Load(test_drive_config));
  plugin_->setup_interface_mapping();
  plugin_->mode_of_operation_display_ = 10;  // 토크 모드

  uint8_t domain_address[2];

  // Act
  plugin_->processData(2, domain_address);  // 채널 2 = effort 명령

  // Assert
  ASSERT_EQ(plugin_->pdo_channels_info_[2].last_value, 42);
  ASSERT_EQ(EC_READ_S16(domain_address), 42);
}

// ⭐ 테스트 4: 기본값 처리
TEST_F(EcCiA402DriveTest, EcWriteRPDODefaultValue)
{
  // Arrange: command_interface 설정 안 함
  plugin_->setup_from_config(YAML::Load(test_drive_config));
  plugin_->setup_interface_mapping();
  plugin_->mode_of_operation_display_ = 10;

  uint8_t domain_address[2];

  // Act: 명령 없이 processData
  plugin_->processData(2, domain_address);

  // Assert: YAML의 default: -5 사용됨
  ASSERT_EQ(plugin_->pdo_channels_info_[2].last_value, -5);
  ASSERT_EQ(EC_READ_S16(domain_address), -5);
}
```

### 6.3 플러그인 로딩 테스트

**목표:** Pluginlib 통합 검증

```cpp
// test_load_ec_modules.cpp
#include <gtest/gtest.h>
#include <pluginlib/class_loader.hpp>
#include "ethercat_interface/ec_slave.hpp"

// ⭐ 플러그인 로딩 테스트
TEST(TestLoadGenericEcSlave, LoadEcSlavePlugin)
{
  // Arrange: 플러그인 로더 생성
  pluginlib::ClassLoader<ethercat_interface::EcSlave> ec_loader{
    "ethercat_interface",              // 기본 패키지
    "ethercat_interface::EcSlave"      // 기본 클래스
  };

  // Act & Assert: 플러그인 로드 (예외 없이 성공해야 함)
  ASSERT_NO_THROW({
    auto plugin = ec_loader.createSharedInstance(
      "ethercat_generic_plugins/GenericEcSlave"
    );
    ASSERT_NE(plugin, nullptr);
  });
}

TEST(TestLoadCiA402Drive, LoadCiA402DrivePlugin)
{
  pluginlib::ClassLoader<ethercat_interface::EcSlave> ec_loader{
    "ethercat_interface",
    "ethercat_interface::EcSlave"
  };

  // CiA 402 드라이브 플러그인 로드
  ASSERT_NO_THROW({
    auto plugin = ec_loader.createSharedInstance(
      "ethercat_generic_plugins/EcCiA402Drive"
    );
    ASSERT_NE(plugin, nullptr);
  });
}
```

---

## 7. CI/CD 통합

### 7.1 GitHub Actions 설정

```yaml
# .github/workflows/ci.yml
name: CI

on:
  push:
    branches: [ main ]
  pull_request:
    branches: [ main ]

jobs:
  test:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout code
        uses: actions/checkout@v4
        with:
          path: src/ethercat_driver_ros2

      - name: Build Docker image
        uses: docker/build-push-action@v5
        with:
          tags: ethercat_driver_ros2:humble
          file: .docker/Dockerfile
          push: false

      - name: Build and Test
        uses: addnab/docker-run-action@v3
        with:
          image: ethercat_driver_ros2:humble
          options: -v ${{github.workspace}}/:/ros/
          run: |
            cd /ros
            source /opt/ros/humble/setup.sh
            rosdep install --ignore-src --from-paths . -y -r
            colcon build --cmake-args -DCMAKE_BUILD_TYPE=Release
            colcon test
            colcon test-result --verbose

      - name: Upload test results
        uses: actions/upload-artifact@v4
        if: always()
        with:
          name: test-results
          path: build/*/test_results/*/*.xml

      - name: Publish test report
        uses: EnricoMi/publish-unit-test-result-action@v2
        if: always()
        with:
          files: build/*/test_results/*/*.xml
```

**CI 흐름:**

```mermaid
graph TB
    A[Git Push/PR] --> B[GitHub Actions]
    B --> C[Docker 이미지 빌드]
    C --> D[ROS 환경 설정]
    D --> E[의존성 설치]
    E --> F[colcon build]

    F -->|성공| G[colcon test]
    F -->|실패| H[❌ 빌드 실패 알림]

    G -->|성공| I[테스트 결과 업로드]
    G -->|실패| J[❌ 테스트 실패 알림]

    I --> K[✅ 머지 허용]
    J --> L[수정 필요]

    style F fill:#fc9,stroke:#333
    style G fill:#9cf,stroke:#333
    style K fill:#afa,stroke:#333
    style H fill:#faa,stroke:#333
    style J fill:#faa,stroke:#333
```

### 7.2 로컬 Pre-commit 훅

```bash
# .git/hooks/pre-commit
#!/bin/bash

echo "🧪 Running tests before commit..."

# ROS 환경 설정
source /opt/ros/humble/setup.bash
source install/setup.bash

# 빠른 테스트만 실행
colcon test --packages-select ethercat_interface ethercat_generic_cia402_drive

# 테스트 결과 확인
if colcon test-result | grep -q "failures: 0"; then
  echo "✅ All tests passed!"
  exit 0
else
  echo "❌ Tests failed! Please fix before committing."
  colcon test-result --verbose
  exit 1
fi
```

```bash
# 설치
chmod +x .git/hooks/pre-commit
```

---

## 8. 모범 사례

### 8.1 테스트 이름 작성 규칙

```cpp
// ✅ 좋은 예: 명확하고 설명적
TEST(CalculatorTest, AddTwoPositiveNumbers_ReturnsSum)
TEST(CalculatorTest, DivideByZero_ThrowsException)
TEST(CalculatorTest, RegressionIssue42_NegativeInputHandling)

// ❌ 나쁜 예: 모호함
TEST(CalculatorTest, Test1)
TEST(CalculatorTest, CheckAdd)
TEST(CalculatorTest, EdgeCase)
```

**네이밍 패턴:**

```
TEST([클래스]Test, [메서드]_[시나리오]_[예상결과])

예시:
- MethodName_StateUnderTest_ExpectedBehavior
- MethodName_InvalidInput_ThrowsException
- RegressionIssue[번호]_[증상]_[수정내용]
```

### 8.2 Assertion 선택 가이드

```cpp
// ⭐ 동등성 비교
ASSERT_EQ(actual, expected);     // ==
ASSERT_NE(actual, expected);     // !=
ASSERT_LT(actual, expected);     // <
ASSERT_LE(actual, expected);     // <=
ASSERT_GT(actual, expected);     // >
ASSERT_GE(actual, expected);     // >=

// ⭐ 부동소수점 비교 (오차 허용)
ASSERT_DOUBLE_EQ(actual, expected);           // 기본 오차
ASSERT_NEAR(actual, expected, tolerance);     // 명시적 오차

// ⭐ 불린 비교
ASSERT_TRUE(condition);
ASSERT_FALSE(condition);

// ⭐ 포인터 비교
ASSERT_EQ(ptr, nullptr);
ASSERT_NE(ptr, nullptr);

// ⭐ 예외 테스트
ASSERT_THROW(statement, exception_type);
ASSERT_NO_THROW(statement);
ASSERT_ANY_THROW(statement);

// ⭐ 문자열 비교
ASSERT_STREQ(str1, str2);        // C 문자열
ASSERT_EQ(str1, str2);           // std::string
```

**ASSERT vs EXPECT:**

```mermaid
graph LR
    A[실패 시 동작] --> B{중단 여부}

    B -->|Yes| C[ASSERT_*<br/>즉시 종료]
    B -->|No| D[EXPECT_*<br/>계속 진행]

    C --> E[치명적 오류<br/>더 진행 불가능]
    D --> F[여러 검증<br/>모두 확인]

    style C fill:#fcc,stroke:#333
    style D fill:#cfc,stroke:#333
```

```cpp
TEST(MyTest, MultipleChecks)
{
  // ASSERT: 이후 검증 의미 없음
  MyObject* obj = createObject();
  ASSERT_NE(obj, nullptr);  // nullptr이면 즉시 종료

  // EXPECT: 모든 검증 실행
  EXPECT_EQ(obj->getValue(), 42);
  EXPECT_STREQ(obj->getName(), "test");
  EXPECT_TRUE(obj->isValid());
  // 위 3개 모두 실패해도 모두 보고됨
}
```

### 8.3 테스트 격리

```cpp
// ❌ 나쁜 예: 전역 상태 공유
static int global_counter = 0;

TEST(BadTest, IncrementCounter1) {
  global_counter++;
  ASSERT_EQ(global_counter, 1);  // 순서 의존적!
}

TEST(BadTest, IncrementCounter2) {
  global_counter++;
  ASSERT_EQ(global_counter, 2);  // 순서 바뀌면 실패!
}

// ✅ 좋은 예: Fixture로 격리
class CounterTest : public ::testing::Test {
protected:
  void SetUp() override {
    counter_ = 0;  // 각 테스트마다 초기화
  }

  int counter_;
};

TEST_F(CounterTest, IncrementCounter1) {
  counter_++;
  ASSERT_EQ(counter_, 1);  // 독립적!
}

TEST_F(CounterTest, IncrementCounter2) {
  counter_++;
  ASSERT_EQ(counter_, 1);  // 독립적!
}
```

### 8.4 테스트 데이터 관리

```cpp
// ✅ 상수로 관리
namespace TestData {
  constexpr int32_t VALID_POSITION = 12345;
  constexpr double VALID_VELOCITY = 3.14;
  constexpr int16_t VALID_TORQUE = 42;

  const char* VALID_YAML_CONFIG = R"(
    vendor_id: 0x000000fb
    product_id: 0x63500000
  )";
}

TEST(MyTest, UseTestData) {
  ASSERT_EQ(calculate(TestData::VALID_POSITION), expected);
}

// ✅ 파일로 관리
TEST(MyTest, LoadConfigFromFile) {
  std::string config_path = "test/fixtures/valid_config.yaml";
  YAML::Node config = YAML::LoadFile(config_path);
  // ...
}
```

---

## 9. 문제 해결

### 9.1 일반적인 오류

#### 문제 1: 테스트가 빌드되지 않음

```bash
# 오류 메시지
CMake Error: Cannot find ament_add_gmock
```

**해결:**

```xml
<!-- package.xml에 추가 -->
<test_depend>ament_cmake_gmock</test_depend>
```

```cmake
# CMakeLists.txt에서 확인
if(BUILD_TESTING)
  find_package(ament_cmake_gmock REQUIRED)
  # ...
endif()
```

#### 문제 2: 테스트 실행 안 됨

```bash
# colcon test 후 결과 없음
```

**진단:**

```mermaid
graph TD
    A[colcon test 결과 없음] --> B{BUILD_TESTING?}
    B -->|OFF| C[빌드 시 -DBUILD_TESTING=ON]
    B -->|ON| D{ament_add_gmock?}
    D -->|없음| E[CMakeLists.txt 확인]
    D -->|있음| F{실행 파일 존재?}
    F -->|없음| G[빌드 오류 확인]
    F -->|있음| H[수동 실행 시도]

    style C fill:#faa,stroke:#333
    style E fill:#faa,stroke:#333
```

**해결:**

```bash
# 1. 테스트 빌드 확인
colcon build --cmake-args -DBUILD_TESTING=ON

# 2. 테스트 실행 파일 확인
ls build/my_package/test_*

# 3. 수동 실행
./build/my_package/test_my_module

# 4. 자세한 출력
colcon test --event-handlers console_direct+
```

#### 문제 3: 랜덤 실패 (Flaky Test)

```cpp
// ❌ 나쁜 예: 시간 의존적
TEST(FlakyTest, WaitForCallback) {
  startAsyncOperation();
  std::this_thread::sleep_for(std::chrono::milliseconds(100));
  ASSERT_TRUE(isComplete());  // 가끔 실패!
}

// ✅ 좋은 예: 명시적 대기
TEST(StableTest, WaitForCallback) {
  startAsyncOperation();

  auto start = std::chrono::steady_clock::now();
  auto timeout = std::chrono::seconds(5);

  while (!isComplete()) {
    if (std::chrono::steady_clock::now() - start > timeout) {
      FAIL() << "Timeout waiting for completion";
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(10));
  }

  ASSERT_TRUE(isComplete());
}
```

### 9.2 디버깅 팁

```bash
# 1. 특정 테스트만 실행
./build/my_package/test_my_module --gtest_filter="MyTest.SpecificCase"

# 2. 실패한 테스트 반복 실행
./build/my_package/test_my_module --gtest_filter="MyTest.FlakyTest" --gtest_repeat=100

# 3. 테스트 목록 보기
./build/my_package/test_my_module --gtest_list_tests

# 4. GDB로 디버깅
gdb --args ./build/my_package/test_my_module --gtest_filter="MyTest.SpecificCase"
(gdb) break MyTest_SpecificCase_Test::TestBody
(gdb) run

# 5. Valgrind로 메모리 검사
valgrind --leak-check=full ./build/my_package/test_my_module
```

---

## 10. 체크리스트

### ✅ 테스트 작성 전

- [ ] 요구사항 명확히 이해
- [ ] 테스트 전략 수립 (단위/통합)
- [ ] 엣지 케이스 식별
- [ ] 기존 테스트 확인

### ✅ 테스트 작성 중

- [ ] F.I.R.S.T 원칙 준수
- [ ] AAA 패턴 사용
- [ ] 명확한 테스트 이름
- [ ] 적절한 Assertion 선택
- [ ] 테스트 격리 보장

### ✅ 테스트 작성 후

- [ ] 로컬에서 테스트 통과
- [ ] 커버리지 확인 (80% 이상)
- [ ] 기존 테스트 모두 통과
- [ ] CI에서 테스트 통과
- [ ] 코드 리뷰 요청

### ✅ 회귀 방지

- [ ] 버그 수정 시 재현 테스트 추가
- [ ] 새 기능에 테스트 포함
- [ ] 리팩토링 후 테스트 실행
- [ ] CI/CD 통합 확인

---

## 📚 추가 학습 자료

### 공식 문서
- [Google Test Documentation](https://google.github.io/googletest/)
- [ament_cmake_test Documentation](https://docs.ros.org/en/humble/Guides/Ament-CMake-Documentation.html)
- [colcon Testing Guide](https://colcon.readthedocs.io/en/released/user/how-to.html#test-packages)

### 권장 도서
- "Test Driven Development" by Kent Beck
- "Working Effectively with Legacy Code" by Michael Feathers
- "The Art of Unit Testing" by Roy Osherove

---

## 🎯 마치며

```mermaid
mindmap
  root((단위 테스트 마스터))
    작성
      패턴 이해
      도구 활용
      빠른 피드백
    회귀 방지
      자동화
      CI 통합
      지속적 검증
    품질
      커버리지
      리팩토링
      유지보수성
    문화
      TDD 실천
      코드 리뷰
      지식 공유
```

**핵심 원칙:**

1. **테스트는 문서다** - 코드 사용법을 명확히 보여줌
2. **빠른 피드백** - 문제를 조기에 발견
3. **안전한 리팩토링** - 변경에 대한 자신감
4. **회귀 방지** - 같은 버그 반복 방지

**다음 단계:**

```bash
# 1. 작은 테스트부터 시작
cd ethercat_driver_ros2
./docker.sh

# 2. 기존 테스트 실행 및 분석
colcon test
colcon test-result --verbose

# 3. 간단한 테스트 작성 연습
# 4. 점진적으로 복잡한 테스트로 확장
# 5. CI/CD 통합
# 6. 팀과 모범 사례 공유
```

**Happy Testing! 🧪**

---

*문서 버전: 1.0*
*최종 수정: 2025-10-28*
*작성자: Claude Code Assistant*
