# CI/CD Pipeline Overview

이 문서는 `ethercat_driver_ros2` 리포지터리에서 사용 중인 CI/CD 자동화 구성을 정리합니다. 대부분 English로 설명하며, GitHub Actions 기반의 workflow와 보조 도구를 요약했습니다.

## Workflow Inventory
- `CI`: Dockerized build, unit tests, and artifact publication for pushes/PRs targeting `main`.
- `Format`: Pre-commit driven lint/format validation during pull requests or manual dispatch.
- `Documentation`: Sphinx + Doxygen publishing to `gh-pages` on every push to `main`.
- `Dependabot`: Weekly GitHub Actions dependency update proposals.

```mermaid
flowchart LR
    Dev[Developer Push / PR]
    Main[main branch]
    Dev -->|push/pr| CI
    Dev -->|pr| Format
    Main -->|push| Docs
    subgraph GitHub Actions
      CI[Workflow: CI]
      Format[Workflow: Format]
      Docs[Workflow: Documentation]
    end
    CI --> Artifacts[Test Reports]
    Docs --> GHPages[gh-pages branch]
    Dependabot --> Dev
```

## CI Workflow (`.github/workflows/ci.yml`)
- **Trigger**: `push`, `pull_request`, `workflow_dispatch` on `main` branch.
- **Build Strategy**: Local Docker image (`.docker/Dockerfile`) tagged `ethercat_driver_ros2:humble` to guarantee ROS 2 Humble parity.
- **Primary Steps**:
  - `addnab/docker-run-action` mounts the workspace and runs `rosdep install` + `colcon build`.
  - Reuses same container image to execute `colcon test` and `colcon test-result`.
  - Uploads XML test reports as artifacts; publishes summaries via `EnricoMi/publish-unit-test-result-action` for inline PR feedback.
- **Permissions**: Grants write access to checks/pull-requests enabling status updates and annotations.

## Format Workflow (`.github/workflows/ci-format.yml`)
- **Purpose**: Run repository pre-commit hooks to enforce formatting and static checks before merge.
- **Tooling**: Installs `clang-format-14` and `cppcheck`, then executes `pre-commit` with `--all-files --hook-stage manual` to mirror local lint.
- **Scope**: Triggered on every pull request and manual dispatch; fails fast when style drift appears.

## Documentation Workflow (`.github/workflows/documentation.yml`)
- **Trigger**: Pushes to `main` (plus manual runs).
- **Build Steps**:
  - Installs Sphinx, Doxygen, Graphviz, PlantUML, and Python dependencies from `ethercat_driver_ros2/requirements.txt`.
  - Generates API docs via `doxygen` and HTML docs via `make html` under `sphinx/`.
  - Clones the `gh-pages` branch, refreshes `/docs` and `/api`, and commits updates with `GitHub Action` identity.
  - Pushes to `gh-pages` using `ad-m/github-push-action`, powering https://ICube-Robotics.github.io/ethercat_driver_ros2/.

## Dependency Automation
- `.github/dependabot.yml` schedules weekly checks on GitHub Actions workflow dependencies.
- Proposed PRs keep action versions current, mitigating security advisories.

## Operational Notes
- **Docker Cache**: Local tagging (no registry push) means each CI run rebuilds from scratch unless GitHub caches intermediate layers; consider `cache-from` for speed-ups.
- **ROS Humble Sync**: Container uses `/opt/ros/humble/setup.sh`, guaranteeing consistent environment with production hardware tests.
- **Artifacts Retention**: Test result uploads enable post-mortem analysis even when builds fail (`if: always()`).
- **Docs Publishing**: Workflow commits may no-op (`|| true`) to avoid failure when no changes detected.

