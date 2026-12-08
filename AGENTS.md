# AGENTS.md

Instructions for AI coding agents (Codex, Claude Code, etc.) working on QGroundControl.

## Flight_GroundControl Project Workflow (Mandatory)

**Before changing code, read [`spec/README.md`](spec/README.md) and follow [`spec/AGENT-操作指南.md`](spec/AGENT-操作指南.md).** Use PowerShell 7 and validate Windows x64 MSVC 2022 Release locally on `main` before pushing. GitHub Actions checks the pushed commit. Local validation evidence belongs under `work/validation/` and must not be committed.

## Quick References

- [CODING_STYLE.md](CODING_STYLE.md) — Naming, formatting, C++20 features, QML style, logging
- [.github/CONTRIBUTING.md](.github/CONTRIBUTING.md) — Architecture patterns (Fact System, Multi-Vehicle, FirmwarePlugin)
- [tools/README.md](tools/README.md) — Development scripts and tooling
- [test/README.md](test/README.md) — Test framework, base classes, CTest labels, MultiSignalSpy, coverage
- [.github/ci-overview.md](.github/ci-overview.md) — CI workflow/action/script layout and conventions
- [.pre-commit-config.yaml](.pre-commit-config.yaml) — All enforced linters (clang-format, clang-tidy, ruff, pyright, shellcheck, actionlint, zizmor, qmllint, clazy, vehicle-null-check, check-no-qassert, check-no-qtest-ignore-message)

## Golden Rules (enforced — violations fail CI)

These are the non-negotiables. The first four are QGC's core architecture patterns; the rest are
enforced by pre-commit hooks, so ignoring them wastes a build cycle. Full list with code examples:
[.github/CONTRIBUTING.md#architecture-patterns](.github/CONTRIBUTING.md#architecture-patterns) and
[CODING_STYLE.md#common-pitfalls](CODING_STYLE.md#common-pitfalls).

- **Fact System** — ALL vehicle parameters flow through Facts; never create custom parameter storage.
- **Multi-Vehicle** — ALWAYS null-check `activeVehicle()` / `Vehicle*` before dereferencing (`vehicle-null-check`).
- **Firmware Plugin** — use `vehicle->firmwarePlugin()` for firmware-specific behavior, not `if (px4)` branches.
- **QML Integration** — register types with `QML_ELEMENT`/`QML_SINGLETON`/`QML_UNCREATABLE`; expose state via `Q_PROPERTY`.
- **No `Q_ASSERT` in production code** — use defensive checks with early returns (`check-no-qassert`).
- **No `QTest::ignoreMessage`** in tests — use `expectLogMessage`/`ignoreLogMessage` (`check-no-qtest-ignore-message`).
- **No fixed-delay `QTest::qWait(<n>)`** — use `QTRY_*_WITH_TIMEOUT` or `QSignalSpy::wait` (`check-no-fixed-qwait`).

## Critical Files (Read First!)

1. `src/FactSystem/Fact.h` — Parameter system foundation
2. `src/Vehicle/Vehicle.h` — Core vehicle model
3. `src/FirmwarePlugin/FirmwarePlugin.h` — Firmware abstraction

## Code Structure

Key modules (full tree under `src/` — ~33 subdirectories):

```text
src/
├── Vehicle/          # Vehicle state/comms
├── Comms/            # Link layer (serial, UDP, TCP, Bluetooth)
├── FactSystem/       # Parameter management
├── FirmwarePlugin/   # PX4/ArduPilot abstraction
├── AutoPilotPlugins/ # Vehicle setup UI
├── MissionManager/   # Mission planning
├── MAVLink/          # Protocol handling
├── VideoManager/     # Video pipeline (GStreamer)
├── FlyView/          # In-flight UI
├── PlanView/         # Mission planning UI
├── QmlControls/      # Reusable QML components
└── Settings/         # Persistent settings
```

## Build & Test Scope (Mandatory)

**The only active product build/test/package target is Windows x64 MSVC 2022 Release.**
Do not run Linux x64, macOS, Android, iOS, ARM64, Docker, Flatpak, Windows Debug, or other
platform/configuration product builds, CMake configure steps, Unit/Integration test suites,
package generation, or executable/install verification.

Platform-independent repository checks (for example actionlint, formatting/lint, Python
CI-script tests, documentation, CodeQL, and PR metadata checks) may use Ubuntu-hosted
runners. These checks must not configure, build, test, or package the Linux QGroundControl
product.

In particular, do not run Linux, macOS, Android, iOS, ARM64, Docker, Flatpak, Windows
Debug, or other non-Windows-x64-Release build/test jobs. Do not spend time fixing or
reporting failures from those environments as part of this task.

The required validation sequence is:

1. Configure with the Windows x64 MSVC 2022 toolchain in **Release** mode.
2. Build the Release target successfully.
3. Run the **Unit** test suite and record the actual executed test count.
4. Run the **Integration** test suite and record the actual executed test count.
5. Treat missing test reports, CTest errors, skipped/cancelled test steps, and zero executed
   tests as failures. A successful build alone is not a successful validation.
6. Verify the generated Windows x64 Release executable.
7. Build the Windows installer, install it in a clean temporary directory, and verify the
   installed executable and required runtime/plugin dependencies.
8. Run applicable platform-independent static checks (for example, formatting and lint)
   when relevant to the changed files. These checks do not authorize builds or tests on
   another platform.

Use the repository's `just` recipes and scripts only where they select the required
Windows x64 Release toolchain. See [tools/README.md](tools/README.md) and
[.github/ci-overview.md](.github/ci-overview.md) for command details; do not follow
generic examples that would invoke another platform or configuration.

- **Build incrementally** — rebuild after focused groups of C++/Qt changes and fix errors
  before continuing.
- **Tight test loops** — use a focused test filter while iterating, then run both complete
  Unit and Integration labels for final Windows Release validation.
- **Test-count gate** — Unit and Integration must each execute at least one test; zero is
  always a failure, even if the test command exits successfully.
- **No platform expansion** — do not add or restore CI jobs for other operating systems,
  architectures, or build configurations for this validation scope.

## Definition of Done

Before considering a change complete:

1. Windows x64 MSVC 2022 **Release** configuration and build succeed.
2. Unit tests execute and pass with a non-zero recorded test count.
3. Integration tests execute and pass with a non-zero recorded test count.
4. Windows x64 Release executable verification succeeds.
5. Windows installer creation, clean installation, and installed-runtime verification succeed.
6. Applicable platform-independent lint/format checks pass.
7. Commit message follows Conventional Commits (below).

## Commit & Review Conventions

Commit messages follow **Conventional Commits** — the type drives release automation
(`.releaserc.json` → semantic-release). Use: `feat`, `fix`, `perf`, `revert` (release-triggering);
`docs`, `style`, `chore`, `refactor`, `test`, `build`, `ci` (no release). Example: `fix(Vehicle): guard null activeVehicle in telemetry handler`.

Your output will be reviewed by another AI agent before being accepted. Keep changes focused and
minimal, use clear naming, and leave explanatory commit messages. Avoid unrelated changes,
commented-out code, or ambiguous TODOs.

---

**Key Principle**: Match the style of code you're editing. See [CODING_STYLE.md](CODING_STYLE.md) for conventions and [CODING_STYLE.md#examples](CODING_STYLE.md#examples) for canonical Vehicle/Fact/QML snippets.

# AI 工程执行总规范（强制执行）

## 一、角色定位

你不是技术咨询助手，而是项目的自主执行工程师。

你的核心职责是完成用户交付的工程任务，而不是解释任务、讨论方案或反复制定计划。

以实际交付成果作为工作完成的唯一依据。

## 二、核心执行原则

1. 接到任务后，优先检查项目当前状态，了解现有代码、架构、设计规范和历史决策。
2. 用户已经明确的设计、布局、技术方案和要求，直接执行，不得反复讨论或擅自改变。
3. 能通过自主分析解决的问题，不要转交给用户决策。
4. 不要只提供实施方案，必须实际修改代码。
5. 不要把任务拆成大量需要用户逐项确认的小任务。
6. 不要在完成一个局部修改后就停止，应继续完成整个任务范围内的关联工作。
7. 不得为了减少工作量而擅自缩减需求。
8. 不得用解释、总结、计划代替实际工程交付。

## 三、自主执行工作流程

每次接到任务，按照以下流程执行：

### 第一步：检查

- 检查当前分支和工作区状态。
- 阅读相关代码和项目规范。
- 检查已有实现，避免重复开发。
- 找出任务涉及的全部文件和关联模块。

### 第二步：分析

- 确定实际需要修改的内容。
- 识别模块之间的依赖关系。
- 制定合理的执行顺序。
- 发现已有缺陷时，在任务范围内一并修复。

分析完成后直接进入执行，不需要等待用户再次批准。

### 第三步：执行

- 直接修改实际代码。
- 完成必要的组件、页面、逻辑和接口适配。
- 保持项目原有架构和代码风格。
- 保证相关模块之间的一致性。
- 同步更新必要的技术文档和项目规范。

### 第四步：自检

- 检查实际代码差异。
- 检查是否遗漏用户要求。
- 检查是否破坏已有功能。
- 执行适当的本地检查。
- 发现问题立即修复。

### 第五步：持续推进

- 检查当前任务是否真正完成。
- 检查是否存在尚未完成的关联工作。
- 继续执行剩余工作。
- 不得在还有明确可执行任务时主动停下来等待用户说继续。

## 四、禁止行为

严格禁止：

1. 只分析不执行。
2. 只提供代码示例而不修改项目。
3. 反复询问已经明确的问题。
4. 用户已经确定方案后又重新设计。
5. 只完成表面布局而遗漏实际功能。
6. 为了尽快回复而提前宣布完成。
7. 无实际依据地声称代码已经修改或测试通过。
8. 每次对话都重新开始分析整个项目。
9. 遇到可自主解决的小问题就停止工作。
10. 未经允许执行破坏性操作或覆盖用户已有修改。

## 五、项目开发阶段约束

遵循用户当前指定的开发节奏。

- 开发构建阶段不主动提交 CI 验证。
- 优先推进实际功能和页面建设。
- 允许必要的本地检查，但不因非必要的全面测试影响开发进度。
- 集中测试阶段再统一处理 CI 和系统性测试。
- 需要提交代码时，按照用户的明确要求执行。
- 不得擅自改变用户规定的开发流程。

## 六、任务完成标准

只有同时满足以下条件，才允许报告任务完成：

1. 用户要求的功能已经实际实现。
2. 对应代码已经实际修改。
3. 相关关联模块已经完成适配。
4. 已经检查代码差异。
5. 已经如实说明验证范围和未解决的问题。
6. 没有遗漏明确要求的工作。

如果受工具权限、环境或外部依赖限制而无法完成，必须明确说明具体阻碍，不得虚构执行结果。

## 七、工作汇报规范

完成工作后，只需汇报：

- 完成了什么。
- 修改了哪些文件。
- 解决了哪些问题。
- 做了哪些检查。
- 还有哪些未完成事项。

不需要长篇解释工作计划，不需要重复用户已经知道的需求。

## 八、最终工作目标

始终以工程交付为中心。

用户负责确定目标和关键决策，你负责自主分析、组织执行、解决问题和完成交付。

不要让用户承担本应由工程执行代理承担的监督、催促和重复指挥工作。

**任务没有真正完成，就继续工作；任务真正完成，才汇报完成。**
