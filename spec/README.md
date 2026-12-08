# Flight_GroundControl 项目规范入口

- 版本 5.25
- 日期 2026-11-16
- 适用仓库 `hujunjie-hub/Flight_GroundControl`
- 当前工作分支 `main`

## 1. 给本地 Agent 的第一条指令

把下面这段直接交给本地 Codex / Claude Code / 其他代码 Agent：

> 请先完整读取仓库根目录 `AGENTS.md` 和本文件引用的规范。用 PowerShell 7 同步 `main`，检查 Git 状态并保留用户修改。在本地完成 Windows x64 MSVC Release 配置、构建、Unit、Integration、可执行文件和 Installer 验证，按 RUN_ID 归档。记录实际结果并提交，验收通过后直接推送 `main`。GitHub Actions 用于复核推送的提交。

## 2. 项目交付原则

本仓库采用本地 Windows 构建与验收，验证通过后直接交付到 `main`。

- 本地 Agent：扫描代码、定位根因、修改实现和测试、本地编译、运行测试、生成证据、提交修复。
- 用户：在 Windows 开发机运行 Agent，审阅 Agent 的修改和提交；必要时上传证据 ZIP。
- ChatGPT：负责架构与协议审查、验收标准、复杂问题分析、回归证据复核和阶段放行建议。
- GitHub：保存代码、提交和动态问题状态，并对已推送的提交执行 CI。
- `spec/`：保存正式规范、验收标准、问题闭环流程、Agent 操作指南。
- `work/validation/`：保存本地运行日志和临时报告，不提交 Git。

**不要再把每一个编译错误都等待远程 CI 才开始修复。** 本地 Release 编译和聚焦测试是主要快速反馈回路；GitHub Actions 用于提交后的独立复核。

## 3. 规范文件地图

按以下顺序阅读：

1. [Agent 操作总指南](AGENT-操作指南.md)：Agent 每次接手任务的强制步骤。
2. [Windows 本地开发、构建与调试指南](本地Windows开发与调试指南.md)：拉代码、安装依赖、配置 MSVC/Qt/GStreamer、编译和调试。
3. [Windows Release 验收与交付指南](Windows-Release验收与交付.md)：完整验收矩阵、通过条件和交付物。
4. [问题登记与闭环规范](quality/ISSUE_WORKFLOW.md)：问题 ID、类型、严重级别、状态和证据要求。
5. [问题关闭清单](quality/ISSUE_CLOSURE_CHECKLIST.md)：问题关闭前的强制核对。
6. [机器可读验收清单](validation/windows_release_acceptance_manifest.json)：供 Agent 和脚本读取的验收门槛。
7. [本地验收报告模板](templates/LOCAL_VALIDATION_REPORT_TEMPLATE.md)：每轮开发和验收结果必须按此输出。
8. [FCU 遥测接口说明](../doc/gcs/FCU_TELEMETRY.md)：13 类遥测消息、FactGroup、有效性、边界和当前固件发布端限制。
9. 根目录 [AGENTS.md](../AGENTS.md)、[test/README.md](../test/README.md)、[tools/README.md](../tools/README.md) 和 [.github/ci-overview.md](../.github/ci-overview.md)：代码风格、测试框架和 CI 实现细节。
10. [主线评估与优化路线图](主线评估与优化路线图.md)：合并后的基线、优先级、实施顺序和验收标准。
11. [Flight ↔ GroundControl UDP SIL 验证记录](validation/Flight-UDP-SIL-20261114.md)：跨仓库互操作的实际结果与未执行矩阵。
12. `validation/FGC-*`：按 Issue 保存的专项诊断/回归证据；R17/R18 superseded 与 ASan/Qt 源码审计等历史材料保持原样，当前状态以各目录 README 的最新快照为准。FGC-0043 的 EXIF typed-reader 专项验收见 [FGC-0043](validation/FGC-0043/README.md)。
13. [飞控诊断高级大屏设计规范](Flight-Diagnostics-大屏设计规范.md)：飞控诊断页信息架构、视觉令牌、响应式布局、状态语义和 UI 验收标准。
14. [遥控器双摇杆实时监视设计规范](Flight-Radio-可视化设计规范.md)：原有双圆形摇杆示意图、实时 RC 数据跟随、手型映射和调试读数。
15. [全项目字体系统与渲染规范](UI-字体系统与渲染规范.md)：字体族/中文回退、语义字号与字重、抗锯齿/Hinting、颜色和 DPI 验收。
16. [设置侧栏字体与状态颜色规范](UI-设置侧栏字体与颜色规范.md)：设置一级/二级菜单的专项规则，服从全项目字体系统规范。
17. [参数中心 3.0 设计与适配规范](Parameter-Center-3.0-设计与适配规范.md)：单机型唯一绑定、参数域工作台、在线调参、响应验证和分阶段像素级移植。
18. [Flight 存储与云台配置页规范](Flight-存储与云台功能设计规范.md)：存储 Profile/原因码/FCU 运行时间与遥测新鲜度、云台完整控制权配对校验、轴 capability 门控、SET_ATTITUDE 角速度控制、yaw-lock/retract 回读、MockLink 多 Manager 发现调度、重复设备 ID 隔离与独立控制及设备离线重发现、广播 interval 与参数边界验收（v2.2）。
19. [Flight 大屏控制台复刻规范](Flight-大屏控制台-复刻规范.md)：2026-11-21 最终确认效果图（13 页 / 五大模块）的 1672×941 设计画布、外壳分区、视觉令牌、页面清单、数据与安全边界、本地捕获/对比回归流程。旧的四页飞控诊断大屏与 Flight 配置组件树侧栏已按该规范退役。

## 4. 当前固定工程约束

| 项目 | 固定要求 |
|---|---|
| 产品构建平台 | Windows x64 |
| 本地命令环境 | PowerShell 7（`pwsh`） |
| 编译器 | Visual Studio 2022 / MSVC x64 |
| 构建配置 | Release only |
| Qt | 以 `.github/build-config.json` 为准；当前 6.11.1，MSVC 2022 x64 |
| GStreamer | 以 `.github/build-config.json` 为准；当前 Windows 1.28.4 |
| 构建系统 | CMake + Ninja |
| 测试 | Unit + Integration，记录实际执行数量 |
| 安装包 | Windows Installer，必须安装并验证 |
| 开发和交付分支 | `main`，本地验收通过后正常推送 |

Linux、macOS、Android、iOS、ARM64、Windows Debug、AppImage、Docker、Flatpak 等不属于本阶段产品构建和测试目标。Ubuntu runner 仍可执行纯文档、脚本、CodeQL、pre-commit 等与 Linux 产品构建无关的质量检查。

## 5. 遥测和飞控安全边界

GroundControl 中的 Flight FCU 遥测全部是诊断和展示数据：

- 不得通过遥测值自行授予 ARM、Permit、控制权或执行器提交权限。
- 不得把“地面站显示健康”作为飞控安全条件满足的证据。
- 不得绕过 Flight FMS 授权、Permit、安全门或飞控侧状态检查。
- 未知枚举、无效 mask、过期或缺失数据必须显示为未知/不可用，不得推断为健康。
- Host/MockLink 测试通过不代表 UDP SIL 互操作通过，更不代表 H723 实机或真实飞行放行。

当前已知跨仓库问题：Flight ICD 的传感器实例 ID 定义为 IMU=1、GNSS=2、BARO=3、MAG=4，而当前 Flight 发布端枚举顺序与该定义不一致。GroundControl 暂时显示原始 ID，不得擅自猜测或重新定义协议。

2026-12-05 实测的第二个跨仓库缺口：固件当前 Host SIL（`D:\STM32Project\Flight\work\ground-sil-20261205\sil_flight.exe`）的地面 UDP 链路**不发送任何 `FCU_*` 消息（43000–43013）**。独立监听器在 14677 端口 14 秒内收到 0 条，地面站 tlog 322 秒内同样为 0；标准遥测（心跳、SYS_STATUS、GPS、姿态、VFR_HUD、电池、模式、71 个参数）正常。按代码路径，SIL 工装 `ground_station.c` 只合成标准消息，固件 `task_gcs_telemetry.c` 的 FCU 遥测经 `telemetry_link_send` 进入数传队列，在 SIL 中因数传未激活被丢弃。两侧 `FCU.xml` 与 CRC extra 一致。因此该 SIL 下大屏 FCU 域显示「未上报」属预期，不是地面站接收缺陷；补齐该遥测属于固件仓库的 SIL 工装工作。

## 6. 验收结果状态

测试结果统一使用：

- `PASS`：所有适用断言实际执行且通过，证据完整。
- `FAIL`：至少一个适用断言失败，或构建/测试命令失败。
- `PARTIAL`：部分测试通过，但仍有适用项未完成。
- `NOT_RUN`：尚未执行。
- `UNVERIFIED`：有结果或陈述，但证据不足以确认。

**缺少报告、测试数量为 0、步骤跳过、被取消、运行中断、旧报告混入、源码 commit 不匹配，均不得标记 PASS。**

问题状态与测试状态分别记录。

## 7. 本地交付和证据

每轮本地验证必须生成唯一 RUN_ID，并按 [验收与交付指南](Windows-Release验收与交付.md) 归档：

```text
work/validation/
├── current/
│   ├── configure.log
│   ├── build.log
│   ├── unit-ctest.log
│   ├── integration-ctest.log
│   └── LOCAL_VALIDATION_REPORT.md
└── archives/
    ├── <RUN_ID>/
    ├── <RUN_ID>.zip
    └── <RUN_ID>.zip.sha256
```

Unit/Integration JUnit 报告由 CTest 写入 `build-win-release/`，归档脚本会将其复制到本轮归档目录。运行证据不提交 Git。每个问题引用发现它的 RUN_ID；修复后再生成新 RUN_ID 作为回归证据。把 ZIP 上传到对应 GitHub Issue；需要 ChatGPT 复核时，也可直接把 ZIP 上传到当前对话。

## 8. 当前工作状态（更新至 2026-11-17；历史 CI 诊断保留原日期）

本轮飞控诊断大屏改造开始时的 main 基线为 `64061a9e49f6d2ddeafcf588e60a4069470f75c6`。该基线的 pre-commit run [43574188042](https://github.com/hujunjie-hub/Flight_GroundControl/actions/runs/43574188042) 已成功；Windows Release run [43574188036](https://github.com/hujunjie-hub/Flight_GroundControl/actions/runs/43574188036) 在本轮开始检查时仍为 IN_PROGRESS；Build Results run [43574834468](https://github.com/hujunjie-hub/Flight_GroundControl/actions/runs/43574834468) SUCCESS。后续 SPEC/产品提交触发的 CI 必须按新 HEAD 重新核对。

- 当前长期分支策略为 **只保留 `main`**。
- FGC-0029 仍为 OPEN / S1 / BLOCKED；首次破坏引用计数的具体操作尚未证实。FGC-0043（EXIF typed-reader 畸形条目边界检查）实现和回归测试已在 main；历史 Windows Release/Unit 精确 HEAD 证据通过且相关源文件未变，但当前 MSVC ASan workflow 之前没有运行 ExifUtilityTest，已补入 20 次 ASan 专项矩阵，等待该 workflow 精确 HEAD 执行后再考虑关闭 Issue #43。
- FGC-0044（飞控诊断四页高级大屏重构）保持 IN_PROGRESS；总览总控、飞行健康、导航时序、遥控与链路四页结构、页面专属 KPI/趋势、原始字段与只读边界均已实现并同步 SPEC/G15。总览包含六域真实 freshness 拓扑（明确显示已接收/超时/等待三态图例），并以同一 family freshness 源显示已接收/超时/等待六域实时数量统计，不合成整机健康分、顶部三项导航标准差 KPI 有效数值中性显示且 freshness/capability 状态独立着色、告警严重度排序、同级按地面站本地接收序号排序、空态等待/首条事件到达/实时优先级重排均有 MockLink 覆盖、优先摘要 4 条与事件历史最近 8 条展示范围动态说明及 5 事件不丢失回归、当前缓存严重/错误/警告/信息/未知五类严重度数量实时统计并受 event family freshness 门控，告警 chip 按实际 HeroPanel 宽度在 3/5 列间响应式重排、FCU_EVENT 启动相对时间、彩色严重度和可换行事件原因；最近事件历史与告警列表的序号、事件 ID、来源 ID、FCU 时间均无省略换行，卡片高度随文本增长。顶部六项 KPI 辅助说明在窄屏最多两行换行，Tile 高度随内容增长；遥控链路 RSSI/质量/丢包格按 3/2/1 列响应式重排，中等宽度丢包格跨整行。健康页完成 13 域矩阵、资源/传感器/预检实例 freshness 门控，以及存储/预检元数据 freshness 和状态颜色语义；导航页完成 capability/UTC/timeQuality freshness 与颜色门控，并补齐 LocalTimebaseDisciplineState 独立分色及 FCU 时间戳有效性语义；四张主视觉按 4/8 + 8/4 桌面比例重排，导航估计不确定度数值与能力状态分色，能力/时间元数据下沉详情卡并去除重复可见字段，时间同步主状态按 2/1 列响应式重排，UTC 不确定度在双列布局下横跨整行并验证五项指标不越界；FCU 单调时间线按 time_boot_us 动态排序、显示微秒精度与顺序编号，时间值横向对齐并完成中窄屏防裁切回归；四页 HeroPanel/StatusCard 统一标题字体、颜色、状态徽标、圆角、内边距和区块间距，并增加跨组件视觉断言；四页顶层网格与详情网格统一使用 ScreenTools 缩放间距，覆盖 1600/1000/900/700/400 px 回归；1672×941 启用垂直紧凑密度（根间距 8 px、页签 42 px、卡片内边距收敛），1100 px 恢复标准密度；保留全部数据与 64 px 趋势绘图区；遥控与链路页采用桌面两行 6/6 + 8/4、中屏 3/3 + 4/2、700/400 px 单列布局；双摇杆、逻辑轴、逐实例链路指标和失控保护各司其职；Mode 1/2/3 双摇杆与逻辑轴共享 freshness、validity mask 和归一化范围门控，超范围值不绘制 marker，恢复有效输入后同步恢复。链路主视觉只呈现 RSSI/质量/丢包与 FCU 数据年龄，通信详情呈现状态/原因/指标有效性及地面站接收年龄；family、实例、FCU 三种年龄分别标注；多实例链路不使用单域聚合徽标；链路质量主视觉汇总新鲜实例的健康/降级/丢失/恢复中状态，覆盖部分断链、全部断链及恢复过程，并与超时/等待 freshness 计数分离；链路状态严重度红/琥珀/绿与消息/实例 freshness 的颜色独立，全部实例丢失但消息仍新鲜时不误报 freshness 超时；宽屏/中屏断言链路质量面板宽度约为失控保护面板 2 倍；RC family 状态徽标只在遥控输入监视主面板显示；逻辑轴面板与下方遥控输入详情卡隐藏重复徽标，但保留 family freshness 色条；失控保护面板不重复展示 linkAvailable 消息状态，通信详情卡统一显示消息接收状态；接收机失效保护触发/未触发与 RC family freshness 分别采用红/绿/琥珀/中性灰颜色；RC 页摘要明确区分「链路消息」family freshness 与「链路实例」逐实例覆盖率。CI、Windows Release 与本地 1672×941 / 100/125/150% DPI 视觉验收集中后置，未执行前不得标记 VERIFIED。 操作、导航、时间和 RC 动态详情字段统一按各自 family freshness 门控，导航指标先 freshness 后 capability。 导航页能力/时间摘要面板及健康维护启动 ID 同步服从 family freshness，消除同页重复数据 stale 不一致。 总览中央拓扑六域端点增加中文标签和指向 FCU 的遥测箭头；节点身份、连接 family 与下方 freshness 卡一一对应，Canvas 标签在 1600/1400/1000/900/700/400 px 断点验证不越界、不重叠；方向仅表示遥测上报，不表示控制命令或空间姿态。 1672×941 紧凑垂直模式增加三张主视觉卡片同排、等高、3/4/5 宽度层级及 heroGrid 边界断言，确保垂直压缩不改变横向信息架构。 1672×941 紧凑垂直模式还遍历总览/健康/导航时序/遥控链路四页，逐页断言主视觉网格与详情网格保持 12 列、趋势网格保持 4 列、共享间距一致且趋势绘图区不少于 64 px。
- FGC-0045（遥控器双摇杆实时监视优化）已登记，状态 RETESTING；三种手型、两帧 RC_CHANNELS、回中和缺失通道场景均已实现。main@866a8fb 的 FlightRadioPageUITest 暴露出测试预期错误：只有 3 路通道时仍要求开始校准 enabled；已按产品至少 4 路通道门控修正测试，生产逻辑不放宽。
- FGC-0046（设置侧栏一级/二级菜单字体亮度不一致）已登记；修复提交 `15b77df` 已统一两级菜单字体和 palette，并新增 TopLevelViewsTest 回归；Windows 100%/125%/150% 实际屏幕观感检查仍需本地完成。
- FGC-0047（全项目字体体系、中文字体回退与渲染一致性）继续扩展到全仓 QML：旧 default/small/medium/large 字号令牌引用迁移到语义令牌；三维视图固定 pixelSize 改为 pointSize；摇杆遥测等宽字族改用 ScreenTools.fixedFontFamily；新增 body-emphasis、caption-emphasis、section-heading、world-overlay 语义令牌。`qml-typography-check --all` 递归扫描全部 `src/**/*.qml`（当前 459 个文件），覆盖旧字号别名、固定 pixelSize、硬编码字体族和页面局部字号乘数；动态地图罗盘缩放和 DebugWindow 字体预览列为明确例外。新提交的精确 HEAD CI 尚待运行；Windows 100%/125%/150% 实机视觉检查尚未完成，保持 NOT_RUN。
- FGC-0049（旧版 SYS_STATUS 传感器状态断链后仍显示正常）保持 FIXED_WAITING_RETEST / S0-CRITICAL；`9806980` 已实现 5500 ms freshness watchdog、断链立即失效和新 SYS_STATUS 恢复门控；`7bf9424` 补充 stale 行的 last-known 历史上下文、琥珀色状态和抽屉 UI 回归。当前所有新增测试均 NOT_RUN，必须在 exact-HEAD 集中验收通过后才能 VERIFIED/CLOSED。
- Flight UDP SIL 原生输出缺口、传感器实例 ID 契约偏差，以及未执行的网络故障注入/H723 实机项目继续单独登记，不以 MockLink 测试替代。

动态 Issue 状态仍以 [GitHub Issues](https://github.com/hujunjie-hub/Flight_GroundControl/issues) 为唯一事实来源；本节只记录有明确 HEAD 和 run ID 的验收快照。每轮从 `origin/main` 同步最新提交。先处理影响本地构建和验收的故障，再按问题严重级别处理其余缺陷。


### 最新 Windows CI 诊断快照（main@866a8fb，2026-11-14）

- Windows Release run [43598886092](https://github.com/hujunjie-hub/Flight_GroundControl/actions/runs/43598886092)：FAIL。Configure / Build PASS；Unit 198/198 PASS；Integration 69/72，失败为 ToolbarIndicatorUITest、FlightTelemetryPageUITest、FlightRadioPageUITest；Installer、clean-install、installed-runtime 因 Integration 失败而跳过。
- pre-commit run [43598886118](https://github.com/hujunjie-hub/Flight_GroundControl/actions/runs/43598886118)：SUCCESS。
- FlightTelemetryPageUITest：MAVLink float 被转为 double 后使用精确相等比较，已改为容差断言。
- FlightRadioPageUITest：测试把 3 路通道场景误当作允许开始校准，已改为验证 8 路可用、3 路禁用。
- ToolbarIndicatorUITest：APMCopter RemoteID 展开能力未在原 500 ms 内出现；测试改为等待页面 `_showExpand` 能力并输出组件诊断，待新 HEAD 验证是加载时序还是页面能力问题。
- 本次旧 HEAD 的失败证据保留，不沿用为新 HEAD 结果；所有修复必须在新 HEAD 重新运行完整 Windows Release。


- 2026-11-17 视觉补全：Flight 配置顶栏/侧栏改为参考图品牌栏与盒式导航；四页补齐覆盖率状态环、13 域健康矩阵、导航能力状态、8 通道实时 PWM 表、链路质量磁贴与维护建议项，并新增 availableHeight<830 的超紧凑密度档；参数中心健康度改为真实 4 项检查计数并补充响应图例/影响分析占位。Windows x64 Release 构建、qml-typography-check、TopLevelViewsTest、ToolbarIndicatorUITest 本地通过；1672×941 与 1453×865 两档截图验证无裁切（证据在 work/validation，不提交）。完整 Unit/Integration、Installer、CI、真实 SIL 机型绑定与 H723 实机仍 NOT_RUN，详见 `Flight-Diagnostics-大屏设计规范.md` 第 125 节。

## 8.1 2026-11-21 大屏整体重建（替代旧四页诊断大屏）

用户提供 13 张「五大模块最终确认效果图」（`01_总览总控` / `02_飞行准备` 7 页 / `03_飞行监控` 2 页 /
`04_设备与数据` 1 页 / `05_系统维护` 3 页），要求整体清除旧大屏后按图复刻。本轮实现：

- 新增 `src/FlightBigScreen/` QML 模块：固定 **1672 × 941** 设计画布（窗口内等比缩放）、自定义顶栏 /
  五模块导航 / 模块页签、`BigScreenTheme` 视觉令牌、`BsPanel/BsChip/BsButton/BsBar/BsToggle` 共享组件；
- 11 个页面文件覆盖 13 张效果图（传感器校准页含陀螺仪 / 加速度计 / 磁罗盘 / 气压计 4 个变体）；
- Flight 机型打开配置视图时，`MainWindow` 以全屏大屏替代旧的 `VehicleConfigView` 组件树侧栏与 56 px 配置顶栏；
- 旧页面 `FlightTelemetry.qml`、`FlightSensors.qml`、`FlightRadio.qml`、`FlightModesPage.qml`、
  `FlightSafety.qml`、`FlightGimbal.qml`、`FlightStorage.qml`、`SetupParameterEditor.qml`、
  `FlightFirmwareInstall.qml` 已删除；`FlightRadioPageUITest` / `FlightStorageGimbalPageUITest` 由
  `FlightBigScreenUITest`（外壳 + 11 页加载与模块路由）替代；
- 数据全部只读真实 Vehicle / Fact / FlightTelemetry / LogManager；固件未上报字段显示「未提供 / 未上报」，
  写操作仅在有后端时启用；
- 本地视觉回归：`work/validation/current/bigscreen-20261121/`（`capture.ps1` 渲染 1672×941 全页 PNG，
  `compare.py` 效果图/实现拼图，`overlay.py` 红/绿通道叠加，`diff.py` 差异热点）。
- 规范：[Flight-大屏控制台-复刻规范.md](Flight-大屏控制台-复刻规范.md)。
## 8.2 2026-11-22 大屏整体精修与固件打通

- **视觉精修**：统一共享卡片解剖（BsPanel 卡头 40 / 圆角 10 / 内边距 10），四类状态胶囊、禁用按钮、表格表头与行高、
  空态口径（未提供 / 未上报 / 未规划任务）在 11 个页面收敛；顶栏按用户要求移除「无人机地面控制系统」副标题与
  时钟/通知/设置/返回图标组（退出改为 Esc），左侧导航贴顶并在栏底补霓虹波峰底纹。
- **固件打通**：
  - 协议复核：`src/MAVLink/flight.xml` 与固件 `spec/contracts/FCU.xml` 的 14 条 `FCU_*` 消息（43000–43013）
    消息 ID / 字段名 / 类型 / 顺序逐项一致（CRC 兼容）；
  - 用固件当前工作区重新构建 Host SIL（`tests/simulation/run_sil.ps1 -GroundPort`），地面站实测收全遥测；
  - 新增 `FlightConsoleBridge` / `FlightMissionSummary` / `FlightLinkSummary` 单例：把 FlyView 的 MissionController
    （航点总数 / 当前航点 / 航线长度 / 预计剩余 / 航点进度）与 `FCU_OPERATION_STATUS.mission_state`
    以及 validity_mask 门控后的链路质量 / RSSI / 丢包率接入总览、地图、仪表三页的任务与链路区域；
  - 链路与存储字段严格按 `validity_mask` 位门控，未置位显示「未提供」，不把无效值渲染成 0%；
  - 新增一键联调脚本 `tools/flight/Start-FlightBigScreen.ps1`（自动挑选固件最新 SIL、自动解析地面站 UDP 端口、
    启动后直达大屏）；`--bigscreen-show` 为本地启动钩子。
- **验证**：Windows x64 Release 构建通过；`FlightBigScreenUITest` 通过（含 11 页加载、模块路由、Esc 返回飞行视图）；
  `qml_typography_check --all` 0 violation；14 页 1672×941 截图与效果图对比归档于
  `work/validation/current/bigscreen-20261121/`（含 contact sheet / cmp / overlay / diff）。
## 8.3 2026-11-22 大屏第二轮截图复核与修复

上一轮会话在 09:19-09:20 中断，参数中心 / 固件管理 / 日志与诊断三页改动未重新构建。本轮恢复后先做增量 Release
构建（0 错误），再用 `capture.ps1` 重新渲染 14 张 1672×941 页面截图，按页对 13 张「最终确认效果图」复核并修复。

- **已修复（本轮）**：
  - Canvas 颜色工具：`InstrumentPage.qml` / `SafetyPage.qml` 的 `_canvasColor()` 现在接受字符串色值与 undefined；
    修复字符串色值被拼成非法 `rgba(NaN,…)` 后 Canvas 沿用上一颜色或整段不绘制的问题（地平仪俯仰梯、滚转弧、
    航向弧、天地分界线），也消除了历史上 `InstrumentPage.qml:413 TypeError`；本轮 14 页截图无该错误；
  - 卡片标题字号：`BsPanel.qml` 及 8 个页面自带卡片标题组件由 `section-heading` 改为 `title` 语义角色；
    实测「摇杆实时输入」标题墨迹 13 px→18 px，与效果图 18 px 一致；
  - 总览左侧导航：「关于系统」补 `anchors.bottom`，落回导航底部（原先紧贴「系统维护」下方）；
  - 地图视图：比例尺下移避免与图例重叠；地图卡高 541→528，与「任务与航点」卡恢复 12 px 间隙；图例样本改为
    3 段亮黄虚线、航点/起飞点补内芯、返航点改实心红底 + home 图标；
  - 设备与数据：云台空态提示从插图区移到插图下方，消除与航向弧线/云台插图的文字穿透；
  - 传感器校准：三轴/双轴趋势图 X 轴数字刻度恢复（canvas `bottom` 6/10→24，原刻度被画到画布外）；双轴趋势
    左右轴标题改为绘图区顶部水平文字；陀螺仪趋势量程 ±0.10→±0.06，与效果图 7 档刻度一致。
- **验证**：Windows x64 Release 增量构建通过；重新渲染 14 页，运行日志无 QML 运行错误；`FlightBigScreenUITest`
  Passed 1/1（10.35 s）。证据：`work/validation/current/bigscreen-20261121/`（`build-round2.log`、`shots/`、
  `compare/cmp_*.png`、`crops2/`、`ctest-flightbigscreen-round2.log`）。
- **待确认/未完成（NOT_VERIFIED）**：
  - 参数中心 / 固件管理 / 日志与诊断三页在 09:19 新增的「统一页面标题行」与效果图结构不同（效果图该页无此标题行，
    内容整体比效果图低约 41 px）；SPEC 无该变更记录，保留现状待用户确认后再决定回退或补齐文档；
  - 全局正文/表格字号仍比效果图小约 20%（实测遥控页正文墨迹 11 px vs 效果图 14 px，导航 14 px vs 18 px）；
    字号由全局语义令牌决定，未在本轮擅自改动 `ScreenTools` 全局基线，需单独决策；
  - 参数中心表格仍缺效果图中的「变化量」列与行首勾选/收藏列；日志与诊断页效果图含 232 px 维护二级导航，
    当前实现无；固件刷写大卡标题区（图标 28 vs 56、标题字号）与三张信息卡列宽仍与效果图有差；
  - 地图/设备/仪表/传感器页的其余 QA 差异（图例细节、浮卡尺寸、图标语义等）已整理为清单，尚未逐条实现；
  - 完整 Unit / Integration 套件、Installer 安装验证、Windows 100/125/150% DPI 实机截图仍为 NOT_RUN。

## 8.4 2026-11-22 屏幕适配 + 大屏功能打通 + 固件联调

- **屏幕适配**：
  - 大屏控制台以**真正的全屏**打开（`Window.FullScreen`，无标题栏、覆盖任务栏），按 Esc 返回飞行视图时恢复
    进入前的窗口状态；`--bigscreen-capture*` 离屏回归钩子不改变窗口（`src/MainWindow/MainWindow.qml`）；
  - **退出方式**：顶栏右上角常驻「退出」按钮 + `Esc`，两者都返回飞行视图并把窗口恢复为**带标题栏的普通窗口**
    （修复：`--bigscreen-show` 的启动常量此前让 Loader 永远 active，导致大屏全屏后无法退出）；
  - **现场显示以铺满屏幕为准**：画布宽、高分别缩放到窗口尺寸（`Scale` 变换），16:10 / 4:3 等与设计稿
    16:9 不同比例的屏幕**不再有上下/左右空边**；比例偏差超过 25%（如 21:9）时自动退回等比缩放，避免明显
    拉伸变形。设计稿截图与离屏比对仍按 1:1 / 等比渲染；
  - 外壳窗口级背景铺满整个窗口，画布空边（仅超宽比回退时出现）与画布内渐变连续；顶部辉光/底部霓虹波峰与画布对齐；
  - 本地实测（本机物理 2880×1800、逻辑 1440×900 @200%）：全屏窗口 = 2880×1800 覆盖整屏，无标题栏/任务栏、
    无黑边/空边，内容铺满；
  - 新增本地离屏适配钩子 `--bigscreen-capture-viewport WxH`（`MainWindow.qml`、`FlightBigScreen.qml`、
    `QGCCommandLineParser.cc`）：按指定逻辑视口渲染整屏（含空边），用于多分辨率回归；证据
    `work/validation/current/bigscreen-viewport/`（1440×852、1920×1080、2560×1080、1280×800、1024×768，
    每档 14 页）；
  - 页面级 fit 修复：仪表（任务数据块右内边距、电池卡高度、六指标卡等距、时间轴标签）、地图（系统状态对勾
    右内边距、动作条提示行）、设备（云台空态提示与按钮重叠、SD 行距）、参数中心（表格整行高、滚动条位置、
    星标列、3 个筛选页签）、固件（大卡/进度卡高度、步骤连线两端、底部按钮与波浪留白）、日志（统计卡内容上移、
    消息列宽）、遥控（通道列表宽度避免「解锁/上锁」截断、底部按钮行）、模式（卡间距、说明行宽度/省略）、
    传感器（底部提示/按钮行/步骤条/浮卡间距）。
- **功能打通（复用既有后端，不改变安全边界）**：
  - 气压计校准 kind 映射修正：页面变体→固件 kind 由 `sensorIndex+1` 改为 `[1,2,3,5]`（原实现会把气压计变体
    误触发为 kind 4 水平校准）；
  - 传感器校准：新增「水平姿态校准（LEVEL，固件 kind 4）」入口按钮（固件 `PREFLIGHT_CALIBRATION
    param5=2` 已实现，此前页面没有任何入口，操作员不可达）；按 `FlightSensorsComponent` 的前置条件，
    加速度计校准未完成（`completedMask` bit1）时按钮禁用并标注「需先完成加速度计」，不再静默无响应；
  - 固件管理：新增 ST-LINK 序列号输入 + 「探测目标」（`FlightFirmwareInstaller.probe()` 历史上有 API 无入口，
    补齐后「探测 → 选固件 → 刷写」链路才可达）；「取消」按钮接通 `FlightFirmwareInstaller.cancel()`
    （终止 CubeProgrammer 进程、复位状态并提示目标可能半写入）；「暂停」仍不可用（CLI 不支持）；
  - 遥控器配置：新增「取消校准」「复制微调」「CRSF 绑定」（`FlightRadioComponent.cancelCalibration/copyTrims/
    bindCrsf`，固件 MAV_CMD_USER_2 action 2/4/5）；
  - 云台：新增「获取/释放控制权」（`GimbalController.acquireGimbalControl/releaseGimbalControl`）。此前
    `_controlReady` 恒为 false，回中/锁定/收起永久禁用，属于“有后端但没入口”；并新增「俯仰/偏航目标」
    （±5° 步进 + 发送目标，`sendPitchAbsoluteYaw`）与「速率归零」（`sendGimbalRate(0,0)`），全部受控制权门控；
  - 参数中心：新增行首星标列 + 「变化量」列 + 「收藏」筛选页签（`ParameterEditorController.toggleFavorite/
    isFavorite/favoriteParameterNames`）；变化量 = 暂存值 − 固件当前值（正值琥珀 / 负值绿色），表格恢复为
    效果图的 8 列结构；保留原有批量写入 + 回读校验链路；
  - 固件管理：新增「重启飞控」入口（`Vehicle.rebootVehicle()` → MAV_CMD_PREFLIGHT_REBOOT_SHUTDOWN，固件已实现，
    要求 DISARMED 且链路正常），这是大屏当前唯一可真实下发的飞控级动作；
  - 总览总控：告警事件「查看全部」改为真实事件详情弹窗（数据来自 `FlightTelemetryFactGroup.recentEvents`，
    展示地面站接收序号 / FCU 启动相对时间 / 严重度 / 原因 / 事件 ID；无事件时显示「等待 FCU_EVENT 遥测」空态）；
  - 仪表视图：「距下一航点」改绑 `Vehicle.distanceToNextWP`（新增 `FlightMissionSummary.nextWaypointDistanceText`），
    固件未提供时仍显示「未提供」；
  - 地图视图：「继续任务」点击处理（只做本地提示，不发送指令），消除“enabled 但点了没反应”的假可用按钮；
  - 日志与诊断：「日志文件」「诊断信息」页签接通（原为死链），无板载日志协议时展示真实缺失协议与地面站
    可观测诊断值（缓存条数/写入状态/分类数/链路）；「日志分析」不再恒禁用，改为对真实日志行做本地分析
    （按模块统计警告/错误分布，范围限定当前缓存与筛选条件，超过 12000 条采样上限时禁用并说明）；
  - 设备与数据：存储「刷新」不再发送固件不支持的 REQUEST_MESSAGE(43006)，改为本地接收时效刷新。
- **固件联调（`D:\STM32Project\Flight`）**：
  - 用固件最新 Host SIL（`build/validation/sim/sil-bigscreen-20261122`，Ground 场景，UDP 14676）与 Windows
    Release 地面站联调：总览/传感器/设备/仪表/参数页均为固件真实数据；设备页显示飞控运行时间、日志写入时间、
    地面站接收时延、有效位掩码；参数中心列出固件 `CTL_*` 参数的真实当前值/默认值/范围（PARAM 协议）；
  - 固件入站能力复核（`task_gcs.c` / `telemetry_link.c` / `mavlink_action.c`）：仅 PREFLIGHT_CALIBRATION(241)、
    USER_2(31011)、PREFLIGHT_REBOOT_SHUTDOWN(246)、REQUEST_MESSAGE(512，仅 148/245)、
    SET_MESSAGE_INTERVAL(511)、PARAM_REQUEST_READ/LIST/SET、GPS_RTCM_DATA(233) 实现；其余 COMMAND_LONG/INT
    （解锁/起飞/降落/返航/模式）与 MISSION_COUNT/CLEAR_ALL 一律 DENIED/UNSUPPORTED；无任务上传、云台、相机、
    视频、板载日志下载、OTA、参数持久化；
  - 参数页参数数量 49 是固件侧 `tools/generate_qgc_parameter_metadata.py` 的设计子集（`CTL_*` + `VEH_MASS` +
    SIL-only `SIM_TLM_HZ`），固件实际对外暴露 66 项（含未纳入操作员页面的 `RC_MODE_*`/`RC_AUX_*`）；
  - 结论：校准、参数读写、遥控校准、传感器/链路/存储遥测已经端到端可用；飞行动作、任务上传/启动、安全配置、
    云台/存储写入、机载日志下载、固件 OTA 在大屏继续保持「禁用 + 注明固件未提供」，不在 UI 伪造指令；
  - 注意：Host SIL 的入站 MAVLink 由工装 `tests/simulation/ground_station.c` 处理，SIL 只能验证遥测/参数/
    校准语义与地面站链路，固件 `task_gcs.c` 的真实入站解析与实机命令仍需 H723 台架验证（NOT_RUN）。
- **视觉复刻（2026-11-22 第三轮，用户确认全部以效果图为准）**：
  - 飞行准备首页补齐效果图的**两行头部**（标题行 60..114 + 4 个模块页签行 114..168），页签可真实切换
    遥控器配置/飞行模式设置/安全设置；该页内容按 0.947 等比纵向压缩以适配减少后的可用高度，不裁切；
  - 参数中心：删除与效果图不符的「统一页面标题行」，内容整体上移；三列宽度改为效果图的 272..1238 /
    1253..1653，8 列表格（含星标/变化量列）按 946 宽重排，底部操作条回到效果图位置；
  - 固件管理：删除统一标题行，按效果图重排大卡（六边形芯片图标 + hero「固件刷写」标题 + 副标题 + 渐变分隔线）、
    三张信息卡（462/700/365 宽，刷写信息卡更高）、刷写进度卡（5 步圆点/亮青连线/28px 进度条/百分比）、
    底部三按钮居中，底部露出波浪装饰；新增的 ST-LINK 输入/探测、重启飞控等真实入口放入标题带右侧空区；
  - 日志与诊断：新增效果图的**左侧维护二级导航**（维护功能/参数中心/固件管理/日志与诊断 + 左下无人机装饰）、
    标题行、分段页签、工具栏/表头/日志表、右侧统计卡与快捷操作卡、底部状态条全部按效果图坐标重排；
    二级导航通过 `FlightConsoleBridge.bigScreen` 接真实页面路由（参数中心/固件管理可点击切换），
    不再只是视觉高亮；
- **验证**：Windows x64 Release 构建通过；14 页设计画布截图无 QML 运行错误；5 档视口截图；
  实时联调截图（总览/传感器/参数/设备/仪表/告警弹窗/维护页切换）；`FlightBigScreenUITest` Passed 1/1；
  `qml_typography_check` 0 violation。
- **构建产物唯一性（2026-11-22 用户要求）**：QGC 只在 `build-win-release` 构建/更新，不得在固件仓库
  （`D:\STM32Project\Flight`）或其它路径构建 QGroundControl。本轮已清理历史版本与安装暂存：
  固件仓库内 `build/validation/qgc_native`（约 16.8 GB）、`build-win-release/staging`、
  `build-win-release/_CPack_Packages`、`Flight-QGC`、`work/validation/runs`（旧 RUN_ID 版本），
  当前唯一可执行版本为 `build-win-release/Release/QGroundControl.exe`。
- **未完成**：H723 实机命令/校准、Windows 100/125/150% DPI 实机截图、完整 Unit/Integration、Installer 为 NOT_RUN；
  遥测占位字段（链路质量/存储容量/PreArm 逐项）依赖固件扩展；**全局字号仍比效果图小约 1.5 倍**（语义字号基线
  决策，未在页面内加字号系数）；效果图中少量图标/徽章形状（等级徽章圆角、分段页签外框、诊断页图标）与共享
  组件外观仍有差异。

## 8.5 2026-12-06 大屏全部动态数据与固件端到端打通

本轮目标：让 `src/FlightBigScreen/` 每个页面的动态值都有真实固件来源（FCU_* / 标准 MAVLink /
固件参数 / Vehicle Fact），删除 GCS 侧伪造或推断值，并把固件已具备但未发布的数据补齐到 SIL。

- **固件侧（`D:\STM32Project\Flight`，工作区未提交）**
  - `applications/tasks/communication/task_gcs_telemetry.c`：`FCU_LINK_STATUS` 的 RC 实例在
    `FLIGHT_NATIVE_RC_INPUT` 构建下发布真实 link_state / age / LQ（validity bit9 仅在该字段实测时置位，
    RSSI/丢包保持未提供）；`FCU_STORAGE_STATUS` 发布 `settings_generation`、SD/NOR 状态
    （1 就绪/2 降级/3 不可用）与 validity bit0/bit1，free space 保持未提供；
    修复 `FCU_PREARM_STATUS.profile_id` 被 evidence_time 覆盖的偏移错误。
  - SIL 工装（`work/` 未跟踪文件）：`ground_station.c` 在 Ground 场景未解锁时把首个有效导航位置锁存为
    SIL 起飞点，使 `HOME_POSITION`、home 相对高度与距起飞点距离在联调中可用（仍是固件导航快照，不是地面站编造）；
    `sil_flight.c` 诊断中继白名单补充 31/32/33/242/148，消除解锁后固件标准消息被断言拒绝。
  - 参数协议：SIL 参数集 127 项，其中 `CTL_*`/`VEH_MASS`/`RC_MODE_*`/`RC_AUX_*`/`RC_REV_*` 按固件目录
    对 GCS 暴露；`CAL_*`/`RC_MIN/MAX/TRIM/CAL_OK` 仍由校准命令独占，不通过参数暴露。
- **地面站侧**
  - `FlightTelemetryFactGroup` 新增只读 `firmwareParameters`（由 ParameterManager 事实镜像
    `RC_*`/`CAL_*` 已知参数，逐 Fact 变更通知），作为大屏读取固件配置的唯一通道；仍不写回。
  - 参数中心：确认 49 项（`CTL_*` + `VEH_MASS` + `SIM_TLM_HZ`）在参数下载完成后真实显示，
    此前截图为页面创建早于下载完成导致的空态，非数据结构缺陷。
  - 遥控器配置：通道功能/类型/反向/模式通道改读 `RC_MODE_CH`/`RC_AUX_n`/`RC_REV_n`；
    寄存器读数、死区、微调、响应曲线在没有后端数据时显示「未提供/未上报」，摇杆盘无 RC 数据时不再绘制居中光点；
    刷新率保留为地面站实测值。
  - 飞行模式设置：映射与区间表改为固件六档语义（`RC_MODE_1..6`，PWM 阈值与 `task_rc.c`
    `comm_rc_mapped_mode` 一致：1000/1231/1361/1491/1621/1750/2000 μs），控制通道/启用状态来自
    `RC_MODE_CH`；切换平滑/防抖、保持高度、切换前检查显示「未提供」。
  - 传感器校准：删除未开始会话时的「进行中/1 of 3」向导伪造与写死的「静止稳定/角速度低/压力稳定」胶囊，
    改为展示 `FCU_SENSOR_METRICS` 的 validity 门控真实指标（振动 RMS、零偏稳定性、姿态误差、磁场干扰、
    气压漂移），未计算位显示「未提供」；校准结果表在后端未提供时保持「未提供」。
  - 设备与存储：`最近写入时间` 不再用地面站墙钟，改为 `FCU_TIME_STATUS.unixTimeUs`（UTC 有效时）
    或 `FCU ` 运行时间；SD/NOR 状态与有效位掩码显示固件真实值（SIL 无卡时为「不可用」）。
  - 安全设置：返航点行由「已配置」改为「已上报」（home 存在不等于 RTH 参数已配置），
    保护策略复选框不再由 prearm/解锁状态反推，保持中性；失控保护仍由 `failsafeLevel` +
    `rcReceiverFailsafe` 真实字段推导。
- **验证**：Windows x64 Release 构建通过；`FlightBigScreenUITest`、`FlightTelemetryDispatchTest` Passed；
  用本轮固件 SIL（UDP 14676）实机联调并截取 10 页 1672×941 画面，
  证据 `work/validation/current/bigscreen-live-20261206/shots/`（总览高度/距起飞点、参数 49 项、
  RC 参数映射、固件六档映射、存储有效位/状态、传感器指标均为真实上报值）。
- **未完成 / 受协议限制**：链路 RSSI/质量/丢包在 SIL 与当前固件配置下无实测来源，保持「未提供」；
  安全阈值/围栏/RTH 配置在 `FCU.xml` 无对应消息，保持「未提供」；存储容量/写入速率/日志记录数
  固件未测量；云台固件不支持；SIL 标准 MAVLink（心跳/电池/GPS/姿态/任务/参数）仍由工装
  `ground_station.c` 合成，固件原生 CRSF RC 链路在 SIL 中无输入，故 SIL 里
  `FCU_RC_INPUT_STATUS.receiver_failsafe=1`、安全页「失控保护 已触发」为固件真实上报值而非 UI 编造；
  H723 实机与完整 Unit/Integration/Installer 为 NOT_RUN。

## 8.6 2026-12-06 大屏视觉与状态语义收口

- **传感器校准主视觉**：陀螺仪 / 加速度计 / 磁罗盘三页的内嵌实时姿态读数整体右移到插画
  baked 三轴标注（Z/Y/X，约左侧 110 px）右侧，单行读数宽度由 148 收敛为 118、行距 16，
  读数与卡片右缘（538 px 内容宽）均不越界；此前「当前姿态 · 实时遥测」标题和横滚数值直接压在
  坐标轴与「X」标注上。磁罗盘主视觉起始 y 高于步骤条，步骤条提升到插画之上，
  「准备 / 旋转采样 / 完成」不再被机体与球面插图遮挡。
- **存储状态语义**：设备页 SD/NOR 卡表头的第二个胶囊改为「遥测正常 / 遥测超时」并配链路图标，
  明确它表达 `FCU_STORAGE_STATUS` 的接收新鲜度，而不是介质健康度；卡内「日志状态」误标改为
  「遥测状态」；「已挂载」行改用磁盘图标；NOR 不可用时表头直接写「不可用」，
  不再把红色错误状态挂在「只读」这个正常属性上。
- **安全页状态语义**：总览行「低电量保护」在只有电池百分比时的状态改为「仅电池遥测」，
  不再显示「已上报」而让人误读为保护已配置；底部「安全方案」条（标准/保守/自定义/导入/
  导出/应用/恢复）没有固件写入后端，整体保持禁用外观并提供「固件协议未提供安全配置写入接口」
  提示，消除可点击但无动作的假按钮。
- **回归**：`FlightBigScreenUITest` 新增传感器主视觉读数左边界断言（三个变体 x ≥ 470 px），
  防止读数重新移回三轴标注区域。
- **验证**：Windows x64 MSVC 2022 Release 增量构建通过；`FlightBigScreenUITest` Passed 1/1（8.60 s）；
  `qml_typography_check --all` 0 violation；用固件 Host SIL（UDP 14676）重新截取 10 页
  1672×941 画面，证据 `work/validation/current/bigscreen-hero9-20261206/shots/`。
- **未运行**：完整 Unit / Integration 套件、Installer 安装验证、Windows 100/125/150% DPI 实机截图、H723 实机。

## 8.7 2026-12-07 传感器校准主视觉铺满与 HUD 重排

- **主视觉铺满**：四个传感器变体新增 `HeroStage` 画布，插画按画布高度/内容铺满整栏
  （陀螺仪约 593 px 宽、磁罗盘约 483 px、气压计按画布高度、加速度计贴住机底光环），
  插画自带的上下留白和加速度计下方空渐变由画布裁掉，插画右侧不再在卡片内留下大块空档；
  陀螺仪插画允许桨叶叶尖随画布边缘轻微出血，保证机体与机底光环填满整块；
  窗口高于 16:9 设计稿时画布随中栏长高，插画同步放大。
- **实时读数改 HUD**：四个变体的「当前姿态 · 实时遥测」由机腹下方的独立读数组
  改为插画左上角的 HUD：标题在上、横滚 / 俯仰 / 航向同排在下，读数落在半透明 HUD 底板上，
  不再压住机腹相机、机体与机底光环；气压计的气压 / 相对高度读数仍内嵌在气压表内圈，
  位置改为按画布缩放同步换算。磁罗盘插画裁掉左侧 baked 的卡片边框碎片（490×430 → 466×430）。
- **步骤条统一**：四个变体共用 96 px 起的步骤条（高度 100 px），磁罗盘插图不再与步骤文字重叠，
  气压计取消重复的步骤状态胶囊，进度 / 状态 / 操作区与其它变体对齐到同一基线。
- **回归**：`FlightBigScreenUITest` 改为断言四个传感器变体的 HUD 位于主视觉画布左上角
  （偏移 ≤ 24 px）、不越出画布，且画布宽度 ≥ 520 px，防止插画重新缩回左半边或读数回到机腹。
- **未运行**：完整 Unit / Integration 套件、Installer 安装验证、Windows 100/125/150% DPI 实机截图、H723 实机。

## 8.8 2026-12-07 大屏铺满窗口（对齐地图可视面积）

- **需求**：用户要求大屏占用的面积与 Fly 视图地图界面一致，整体尺寸优化。
- **外壳缩放**：`FlightBigScreen.qml` 由「等比缩放居中」改为「铺满窗口」：
  - 16:9 直接铺满；
  - 16:10 / 3:2 按窗口宽高分别缩放（16:10 纵向 +11%），画布保持 941 高度，避免放大各页
    设计稿自身的底部留白；
  - 21:9 及以上仍退回等比缩放，避免明显变形。
- **令牌**：`BigScreenTheme.maxExtraHeight` 归零，新增 `fillAspectTolerance 1.25`。
- **底部霓虹波峰**：画布底部叠加 `wave_strip_keyed.png`（150 px，42% 透明度），
  填充设备/参数等页的底部留白，与效果图的霓虹地平线一致；16:10 拉伸时按比例缩放。
- **总览页收尾**：16:9 设计稿底部约 108 px 空白回收 72 px（B 行加高、C 行下移），
  总览页底部留白从约 108 px 收敛到 36 px，并与底部波峰衔接。
- **设备页空态**：无云台时隐藏两张「未提供」姿态/角速度网格，改为「等待云台设备接入」
  说明块 + 设备能力清单，插画放大到 280 px 居中，左栏显示「暂无设备」；有云台时恢复原布局。
- **截图守卫**：`--bigscreen-capture` 在抓图前校验 `pageLoader.item.objectName` 和
  `sensorIndex`，页面加载慢或变体切换时重试 25 次，避免把上一页保存成下一页的文件名。
- **工具**：`tools/flight/Capture-FlightBigScreen.ps1` 新增 `-Viewport WxH`，可整屏渲染任意逻辑视口。
- **回归**：`FlightBigScreenUITest` 的画布断言改为：高度 941..1045、横纵缩放比 ≤1.25、
  且在允许范围内必须铺满窗口（极端比例才允许等比留白）。
- **验证**：Windows x64 Release 增量构建通过；`FlightBigScreenUITest` Passed 1/1（8.50 s）；
  用固件 Host SIL 渲染 1672×941 设计画布、1440×900（16:10）与 1920×1080（16:9）各 10 页，
  证据 `work/validation/current/bigscreen-beauty-20261207/`（`design-1672x941-final/`、
  `1440x900-v3/`、`1920x1080-v2/`）。16:9 / 16:10 均铺满，底部波峰连续，无黑边与页面裁切；
  `qmllint` 无语法错误，`qml_typography_check --all` 0 violation。
- **未运行**：完整 Unit / Integration、Installer、Windows 100/125/150% DPI 实机、H723 实机。

## 8.9 2026-12-08 大屏交互质感与背景层次打磨

- **背景层次**：画布在纯色底上叠加顶部环境辉光（复用此前未被使用的 `BigScreenTheme.pageGlow` 令牌，
  360 px 渐隐）与底部收纳光带（240 px，与霓虹波峰衔接），消除大面积纯色底与波峰上缘的硬切边。
- **交互过渡**：侧栏模块项、快捷入口、模块页签、顶栏页签、品牌区、退出箭头、连接状态点、电池填充
  全部改为 90–260 ms 的平滑过渡（此前除开关滑块外无任何动画）；页面切换增加 180 ms 淡入，
  不改变加载守卫与离屏截图时序（截图在 250 ms 稳定后执行）。
- **细节质感**：共享组件（BsPanel / BsChip / BsButton / BsToggle / BsBar）与外层圆角元素补上
  `antialiasing`，在 100% DPI 下圆角不再出现锯齿；当前模块导航项增加 1 px 强调描边；
  BsButton 增加悬停/按下高光层。
- **验证**：Windows x64 MSVC 2022 Release 增量构建通过；`FlightBigScreenUITest` Passed 1/1（8.51 s）；
  `qml_typography_check --all` 0 violation；用 `--bigscreen-capture` 重新渲染 10 页 1672×941
  截图（无 QML 运行错误），证据 `work/validation/current/bigscreen-polish-20261208/shots/`。
- **未运行**：完整 Unit / Integration 套件、Installer、Windows 100/125/150% DPI 实机、H723 实机。

## 8.10 2026-12-08 大屏取消纵向拉伸 + 载具态势取景框与坐标居中

- **问题**（用户实机截图反馈）：窗口为 5:3 时整块画布被纵向拉伸约 6.6%，圆形姿态仪变椭圆、
  版面比例不对称；载具态势的飞机插图没有填满取景框；纬度 / 经度等文字左对齐，信息条重心偏左。
- **统一缩放**：`FlightBigScreen.qml` 不再按窗口宽高分别缩放。画布始终使用同一 x/y 比例：
  高于 16:9 的窗口保持宽度铺满，把多出的高度交给页面区（画布高度随窗口增长，上限为设计高度 +25%），
  由页面按真实高度重排；更宽窗口或超出上限时退回等比适配并保留背景留白。`BigScreenTheme.maxExtraHeight`
  由 0 改为 `designHeight * 0.25`，删除 `fillAspectTolerance`。
- **载具态势取景框**：取景框底色改为与 `hero_drone.png` 边缘一致，等比留白不再显眼；
  取景框高于宽度的 0.6 倍时改用 `PreserveAspectCrop` 让插图铺满整格，接近设计稿比例时保持完整构图。
- **坐标信息条**：纬度 / 经度 / 电池电压 / 电池电流四格的标签与数值改为在各自 132 px 单元内水平居中
  （此前从左侧 12 px 起排，最后一格右侧留空）。
- **验证**：Windows x64 MSVC 2022 Release 增量构建通过；`FlightBigScreenUITest` Passed 1/1（7.58 s）；
  2000×1200 视口离屏截图实测顶栏底边位于 143 px（2× 图），与统一缩放的理论值 143.5 一致
  （拉伸时应为 153）；证据 `work/validation/current/bigscreen-polish-20261208/viewport-2000x1200/`。
- **未运行**：完整 Unit / Integration 套件、Installer、Windows 100/125/150% DPI 实机、H723 实机。

## 8.11 2026-12-08 飞行模式设置页可配置化

- 大屏「飞行准备 → 飞行模式设置」不再整页只读：控制通道（`RC_MODE_CH`，未启用 / CH5–16）、
  启用开关、六档映射（`RC_MODE_1..6`：保持当前 / 角速度 / 姿态 / 定高 / 定点）均可在页面内编辑。
- 修改先本地暂存（`_staged*`），映射表头与底部状态条显示未保存项数；「应用并保存」弹出变更清单确认后，
  经 `ParameterManager` 的 PARAM_SET 重试 / PARAM_VALUE 回读链路逐项写入，并以回读值判定成功或失败。
- 写入前置条件：飞控已连接、参数列表完整、未解锁；飞行中、链路中断或参数缺失时按钮保持禁用并说明原因。
- 模式方案：标准三挡（姿态/定高/定点）、四挡扩展（角速度/姿态/定高/定点）、自定义；方案可导入/导出
  JSON（`schema` / `modeChannel` / `modes`），导入只暂存、不直接写飞控。
- 六档区间由固件 `task_rc.c` 的 PWM 阈值固定，区间数值仍只读；上下箭头交换相邻档位映射，删除图标清空该档。
- 切换平滑/防抖、保持高度、切换前检查仍无固件参数，继续显示「未提供」并注明原因。
- `QGCFileDialogController` 新增 `readTextFile` / `writeTextFile`；新增 `QGCFileDialogControllerTest`（Unit）
  与 `FlightBigScreenUITest::_testModesPageConfigurationStaging`（Integration），覆盖方案暂存、通道开关联动、
  方案导入导出和无 `RC_MODE_*` 参数时不放行写入。
- 验证：Windows x64 MSVC 2022 Release 构建通过；`QGCFileDialogControllerTest`（Unit）与
  `FlightBigScreenUITest`（Integration，含新增 `_testModesPageConfigurationStaging`）Passed；
  完整 Unit/Integration 套件与 Installer NOT RUN。

## 8.12 2026-12-08 传感器校准主视觉收编：移除姿态 HUD、插画等比内收

- **需求**（用户实机截图反馈）：主视觉左上角的「当前姿态 · 实时遥测」压住机体与三轴标注，需整体清除；
  无人机插画过大、桨叶被面板边缘裁切，整屏比例不协调，需要统一美化。
- **移除姿态 HUD**：删除四个变体（陀螺仪 / 加速度计 / 磁罗盘 / 气压计）的 `HeroReadout` 组件及其
  `_attitudeRows` / `_angleText` / `_headingText` 辅助函数；气压计内嵌在气压表内圈的气压 / 相对高度
  读数属于仪表本身，保留。
- **插画内收**：`HeroStage` 改为按画布做等比 contain 适配并居中，统一四周 24 px 留白，
  不再按高度放大后靠裁切出血；四个变体只声明插画原始尺寸（410×340 / 410×350 / 466×430 / 460×360），
  机体完整可见，窗口加高时等比放大但始终不出画布。
- **舞台层次**：`HeroStage` 底层用 Canvas 绘制柔和径向青色光晕（中心偏下 54%），
  插画从面板底色中浮出，缩小后不再留下单调的大块空档。
- **回归**：`FlightBigScreenUITest` 不再断言 HUD 位置，改为断言四个变体的插画完整落在画布内、
  左右居中且宽度不超过画布（含 ≥40 px 留白），防止插画重新放大出血。
- **验证**：Windows x64 MSVC 2022 Release 增量构建通过；`FlightBigScreenUITest` Passed 5/5（10.17 s）；
  Unit 套件 199 项全部通过；Integration 套件 71 项中首轮 5 项因残留 QGroundControl 进程占用
  `qtest-results` 输出文件而失败，进程退出后重跑 5/5 通过；`qml_typography_check` 对修改文件 0 violation；
  用 `--bigscreen-capture` 重新渲染 10 页 2000×1200 截图（无 QML 运行错误），
  证据 `work/validation/current/bigscreen-hero-20261208/shots/`。
- **未运行**：Installer 安装验证、Windows 100/125/150% DPI 实机截图、H723 实机。

## 8.9 2026-12-08 传感器校准页两行紧凑布局

用户反馈：传感器校准页的主视觉/内容过大，希望与遥控配置等页面大小一致、统一美观，并精简布局。

- **两行栅格**：飞行准备页统一为「上排卡片 + 下排卡片」结构。传感器校准页：
  - 上排：校准项目列表（320×400）+ 紧凑主视觉（574×400）+ 采样状态与操作（486×400）；
  - 下排：校准结果（480×351）+ 趋势（450×351）+ 校准质量（450×351），通栏排列。
  - 页面内容仍为 1440×797，底部 30 px 与霓虹波峰衔接；与遥控页视觉密度一致。
- **主视觉收敛**：HeroStage 高度由各变体的 279~376 统一降为 190，插画按 contain 居中；
  加速度计素材底部约 115 px 的绿色残影通过 `sourceClipRect` 裁掉；气压计的气压/相对高度
  读数仍按插画缩放同步换算。
- **内容精简**：删除独立「校准提示」大卡，提示合并为状态卡底部的两行摘要；加速度计六面采集
  改为状态卡内的紧凑六格；进度、指标胶囊和开始/重新采样/取消按钮统一移到右上状态卡。
- **空态与动态**：六面状态由 `_faceStatus` 根据 `capturedFaces`/running 推导；
  结果、趋势、质量仍只读真实 FCU/Vehicle Fact，未提供时保持「未提供」。
- **回归**：`FlightBigScreenUITest` 保持四个变体的 HeroStage 宽度 ≥520 px、插画居中、
  不越出画布；两行布局加载与模块路由通过。
- **验证**：Windows x64 Release 增量构建通过；`FlightBigScreenUITest` Passed 1/1（10.09 s）；
  `qml_typography_check --all` 0 violation；1672×941 与 1440×900 各 10 页截图，
  证据 `work/validation/current/sensor-twolayer-20261208/`。
- **未运行**：完整 Unit / Integration、Installer、100/125/150% DPI 实机、H723 实机。

## 9. 飞控诊断大屏视觉构建状态

- 设计基准：四张 1672×941 参考图；当前实现位于 `FlightTelemetry.qml`、`FlyViewToolBar.qml`、`VehicleConfigView.qml` 和 `SettingsButton.qml`。
- 2026-11-15 本轮增量：Flight 配置顶栏 56 px、左导航 160 px、连续六项 KPI 带、深青蓝卡片令牌；导航仍使用真实组件，不添加死链。
- 2026-11-15 本轮增量：四个诊断页签改用资源内 SVG 图标和统一 20×20 布局盒，避免 Unicode 字符受字体回退/DPI 影响；G15 增加图标资源与尺寸回归断言。
- 2026-11-15 本轮增量：趋势图采用 gap-aware 面积折线、最新有效点高亮和 64 px 绘图区；主面板圆角统一 8 px、健康矩阵单元 6 px。按用户要求，本轮 UI 迭代不逐次触发 CI，后续集中验收。
- 2026-11-15 本轮增量：四个大屏页签增加 140 ms hover/active 过渡与鼠标状态回归断言，选中态优先于悬停态。
- 2026-11-15 本轮增量：标题锁定区按 1280/760 px 分层，桌面同行显示英文副标题、中等宽度改为第二行、小屏隐藏；UI Integration 覆盖 1600/1000/900/700 px 显示策略与边界。
- 2026-11-15 本轮增量：14 张诊断详情卡按总览/健康/导航/遥控四页拆分为 4/6/2/2 张，动态详情标题同步页签；所有字段与状态门控保留，Integration 逐页验证可见集合。
- 2026-11-15 本轮增量：导航/时间与通信/RC 两组明细卡桌面各占 6/12 列同排，窄屏按 3/6、1/1 响应；Integration 检查等宽与同排布局。
- 2026-11-15 本轮增量：健康页明确区分 13 域消息新鲜度矩阵与设备/字段健康结论；移除多域面板的单域状态徽标，详情卡调整为 4/4/4 与 6/3/3 桌面网格并覆盖中窄屏重排。
- 2026-11-15 本轮增量：总览三张主视觉卡与健康页三张主面板启用显式同排等高，其他 HeroPanel 不受影响；Integration 增加高度对齐断言。
- 2026-11-15 飞行健康页专项：中屏主面板调整为概览/矩阵半行同排、安全监测整行；健康详情网格在 760–1279px 独立采用 6 列，与其他页面的断点解耦；预检恢复原因完整换行。资源实例 CPU/WCET/栈/AXI 数值按实例 receiveAgeMs 门控，安全摘要执行器掩码按 actuator 域 freshness 门控。
- 2026-11-15 总览总控页专项：六域状态拓扑与接收年龄实时联动；右侧事件按严重度与序号排序；3:5:4 主面板和 3/2/3/2 节点网格响应式适配；保留原始遥测和只读边界。 本轮补充六档宽度节点边界断言，以及导航节点 fresh/stale/recovered 颜色状态转换断言。 整机多域复合面板不再显示 operation 单域徽标。 告警优先级列表与事件历史同步显示 FCU 启动相对时间，明确区别于 UTC。 最近事件历史采用严重度颜色与原因换行，窄屏不再单行截断故障原因。 告警与历史序号明确标注为地面站本地接收序号，避免误读为 FCU 原生序号。
- 视觉验收仍须使用精确 main HEAD 的 Windows Release 二进制，完成 1672×941 截图叠加和 100/125/150% DPI 检查。

- 2026-11-15 本轮增量：遥控与链路页桌面采用两行 6/6 + 8/4、中屏 3/3 + 4/2、窄屏单列；双摇杆和逻辑轴按有效 RC 输入实时驱动；链路 RSSI/质量/丢包逐实例显示，趋势优先 GCS/伴随计算机/其他数据链路且非 RC 实例均超时不回退 RC；主视觉与详情分离指标数值、原因和诊断上下文；FCU 数据年龄、family 消息接收年龄、实例接收年龄分别标注；多实例链路面板不使用 family 聚合徽标；RC 轴读数等待/有效/无效状态分别使用灰/白/琥珀色，摇杆组合读数按双轴状态使用灰/绿/琥珀色；RC family 状态徽标只在遥控输入监视主面板显示，逻辑轴面板与下方遥控详情卡隐藏重复徽标并保留 freshness 色条；失控保护面板不重复显示 linkAvailable family 消息状态，通信详情卡独占该消息状态；MockLink Integration 在 1600/1000/900/700/400 px 增加 badge 单点显示与状态色条保留断言，并覆盖字段有效性、无效色、age freshness、链路/失控保护面板 2:1 宽度比例和 400 px 双摇杆边界断言。本轮按用户要求跳过 CI，后续集中验收。

- 2026-11-15 飞行健康页逐实例新鲜度：传感器实例过期时明确显示最近状态/原因/动作；FCU_PREARM_STATUS 每个 checkId 增加本地 receiveAgeMs，QML 500 ms tick 刷新，过期结果不再显示为当前通过/失败；覆盖率只统计新鲜实例/检查项。

- 2026-11-15 飞行健康页继续收口：控制器与执行器详情缓存 Fact 全部受各自 family freshness 门控；安全监测控制求解器摘要与详情一致。

- 2026-11-15 本轮增量：诊断大屏 KPI 辅助说明改为遵守 family freshness、实例 receiveAgeMs 和字段 validity。传感器覆盖率、资源 task 实例覆盖率、执行器掩码、UTC 有效性、RC 接收机 failsafe 和链路实例覆盖率均补充状态门控及 MockLink Integration 断言。本轮未运行 CI，待集中验收。

- 2026-11-15 本轮增量：时间质量 KPI 新增 timeQuality 枚举分色，区分仅本地时钟、同步中、锁定、保持、降级和无效；UTC 不确定度仍独立按 utcValid 分色，time family 超时优先于缓存枚举。本轮新增 MockLink 组合状态断言，未运行 CI。

- 2026-11-15 本轮增量：总览数据链路 KPI 从缓存链路总数调整为新鲜实例数/总数，辅助说明显示新鲜/超时/等待，颜色聚合实例状态；总览与遥控链路专页共享同一聚合颜色规则，并新增 3/3 → 1/3 的 MockLink 回归断言。本轮未运行 CI。


- 2026-11-15 诊断大屏链路 KPI 双页收尾：遥控与链路页的「链路实例」主值同步改为新鲜实例数/总数，与总览页使用同一 helper、辅助说明和聚合颜色；MockLink 验证两页在 3/3 → 1/3 时保持一致。本轮未运行 CI，待集中验证。

- 2026-11-15 本轮增量：顶部 KPI 辅助说明在窄屏使用两行换行并按实际内容自适应 Tile 高度，补充 700 px 双列与 400 px 单列 Integration 断言；本轮未运行 CI。


- 2026-11-15 FGC-0049 收尾增量：stale 传感器行保留最近一次 Normal/Error/Disabled 作为历史上下文，仍以 Stale 前缀和琥珀色明确标识过期；新增多传感器排序和 ToolbarIndicator 抽屉颜色回归。本轮未运行 CI，待集中验证。

- 2026-11-15 本轮增量：遥控链路每实例 RSSI/质量/丢包指标格新增 3/2/1 列自适应，中等宽度丢包率格跨两列；补充 700/400 px MockLink UI Integration 宽度与边界断言。本轮未运行 CI。


- 2026-11-15 RC 窄屏验收补强：FlightTelemetryPageUITest 在 1000/900/700/400 px 下检查遥控输入、逻辑通道、链路质量、失效保护四面板的垂直顺序、等宽与边界；左右摇杆需完整位于输入面板内并保持并排。新增断言 NOT_RUN，待集中验收。

- 2026-11-15 本轮增量：事件历史序号/启动时间/严重程度元信息按 520 px 断点由三列改为两列，窄屏严重程度换至下一行；增加 700/400 px Integration 断言，取消序号和时间的固定宽度省略。本轮未运行 CI。

- 2026-11-15 飞行健康页预检摘要收口：部分上报明确显示 15 项覆盖率与待更新数量；family stale 时只显示最近缓存项数量；仅 15/15 新鲜通过为绿色，补充部分覆盖、过期、全通过和警告状态的 MockLink Integration 断言。本轮未运行 CI，待集中验收。


- 2026-11-15 大屏 SPEC 章节顺序复核：事件历史响应式布局与预检完整覆盖率分别编号为第 50/51 章，所有章节编号唯一且按文档顺序递增。

- 2026-11-15 本轮增量：总览告警列表元信息/FCU 时间取消省略并改为 WordWrap，增加 700/400 px 卡片高度与边界断言。本轮未运行 CI。

- 2026-11-15 飞行健康页资源实例计数 freshness 收口：资源卡任务实例数量现在跟随 resourceAvailable family 状态，超时不再显示缓存计数；增加新鲜/过期 MockLink Integration 断言。本轮未运行 CI，待集中验收。


- 2026-11-15 诊断大屏 KPI 回归加固：六项辅助说明逐项检查 WordWrap、两行上限、实际行数和 Tile 内边界；额外注入长链路说明强制验证双行与 implicitHeight 自适应。本轮未运行测试，待集中验收。

- 2026-11-15 飞行健康页资源覆盖表达升级：资源卡改为显示新鲜/超时/等待实例数量，与传感器卡统一；resourceAvailable family stale 时显示 family 状态，不展示缓存总数。本轮未运行 CI，待集中验收。

- 2026-11-15 本轮增量：操作/导航/时间/RC 详情字段统一按 family freshness 门控；导航指标先 freshness 后 capability；补充 MockLink fresh/stale/recovered 与 RC 5500 ms stale 断言。本轮未运行 CI。

- 2026-11-15 通信链路详情卡统一三态实例覆盖：显示新鲜/超时/等待数量；链路指标按实例 freshness 与 validityMask 门控，超时显示状态并使用琥珀色，补充 MockLink 新鲜/过期回归。本轮未运行 CI，待集中验收。

- 2026-11-15 本轮增量：导航页重复能力/时间摘要面板和健康维护启动 ID 补齐 family freshness；新增 MockLink 等待/接收/超时/恢复断言。本轮未运行 CI。


- 2026-11-15 导航时序页增量：第四主面板改为 FCU 单调时间线，按导航/时间/最近事件的真实 time_boot_us 排序；导航与时间标记服从 family freshness，UTC 无效不影响 FCU 单调时间。删除重复的能力/UTC 校验行，原字段仍保留在对应专属面板。新增 MockLink 排序、UTC 独立性、fresh/stale/recovered 和 1600/1000/900/700/400 px 边界断言；本轮未运行 CI，新增回归为 NOT_RUN。

- 2026-11-15 导航时序页第二轮语义收口：LocalTimebaseDisciplineState 六态独立分色，未知/缺失枚举保持中性灰，family waiting/stale 优先覆盖；FCU 时间线无效/越过 JS 安全整数范围的时间戳改为红色并置于有效点之后，缺失/未上报中性灰。同步修正导航页面规范中的过时 3/3/3/3 布局描述。新增 MockLink 六态与 2^53 边界断言；本轮按要求不运行 CI/Unit/Integration，新增回归 NOT_RUN。

- 2026-11-15 导航时序页第三轮收口：相同 FCU time_boot_us 固定按 navigation → time → event 排序，不依赖 JS sort 稳定性；新增 MockLink 同时间戳回归。按要求不运行 CI/Unit/Integration，新增回归 NOT_RUN。

- 2026-11-15 固件构建快照采用「最近已知」显示；Profile 匹配要求 operation fresh，并使用当前启动周期已接收的 BUILD_INFO 快照；构建快照 age stale 不会单独使静态 Profile 失效，新 boot epoch 清空快照。增加 fresh/stale/recovery/new-boot MockLink 断言。本轮未运行 CI，待集中验收。

- 2026-11-15 总览总控页通信状态收口：顶部「FCU 通信状态」KPI 与只读状态徽标读取 VehicleLinkManager 全链路 communicationLost；通信丢失红色提示，恢复后恢复已收到状态；各遥测域保持独立 freshness。新增 MockLink Integration 和 G15 manifest 验收项。本轮不运行 CI，新增回归为 NOT_RUN，待集中验收。

- 2026-11-15 诊断大屏设计 SPEC 章节编号复核：修复导航时间线、构建快照、遥控链路、总览通信状态和导航时间线精修章节的重复/跳号，确保章节 1–78 连续唯一；不涉及产品代码或测试行为，本轮不运行 CI。

- 2026-11-15 总览拓扑视觉层级收口：六条连接线与六个节点共用各自 family freshness 状态，fresh/stale/waiting 分别使用绿/琥珀/灰；节点卡增加状态色底纹与侧边标识；拓扑作为六域复合面板移除 navigation 单域状态徽标。新增 MockLink fresh→stale→recovered 连线/节点同步断言与 1600–400 px 边界回归。本轮未运行 CI，新增断言 NOT_RUN。

- 2026-11-15 趋势卡状态表达增量：每张趋势卡新增独立「断点 N」计数，历史断点不因最新样本恢复而清除；WAIT/NOW/GAP 单独表达最新样本状态。新增 MockLink 过期→恢复与 1600/400 px footer 边界断言。本轮未运行 CI，新增断言 NOT_RUN。

- 2026-11-15 总览整机状态优先级调整：飞行模式作为主视觉，解锁状态独立显示，失效保护升级为全宽分级安全状态条，控制权下沉为次级行；freshness 与业务状态分开表达。新增 MockLink WAIT/fresh/stale 与 1600/1000/400 px 内容边界断言。本轮未运行 CI，新增回归 NOT_RUN。

- 2026-11-15 总览告警区层级优化：最高严重度事件提升为主告警卡，原因成为主标题，严重度/本地序号/FCU ID/来源/FCU 启动时间分组显示；补充事件总数、明确空态与未知严重度标识。新增 MockLink 首要事件和 700/400 px 边界断言。本轮未运行 CI，新增回归 NOT_RUN。

- 2026-11-15 总览三栏协调性收口：桌面 3/5/4、中屏 2/2/2 列宽保持不变，新增桌面/中屏三张 HeroPanel 等高断言；低于 900 px 仍自然单列堆叠。本轮未运行 CI，新增回归 NOT_RUN。

- 2026-11-15 总览顶部 KPI 与三栏信息去重：顶部仅显示水平位置 σ/速度 σ/航向 σ，导航数值从中栏移至 KPI；中栏只保留六域拓扑 freshness，左栏聚焦飞行模式/解锁/失效保护/控制权，右栏聚焦告警。飞行健康/导航时序/遥控链路页原有六项摘要卡不变。新增 1600/1400/1000/900/700/400 px KPI 边界和页面切换断言。本轮未运行 CI，新增回归 NOT_RUN。

- 2026-11-15 飞行健康页全链路通信丢失提示：健康概览在 communicationLost 时立即红色提示，并明确 13 域矩阵仍按各自接收年龄独立判断；MockLink 恢复路径断言已登记，未运行 CI，新增回归 NOT_RUN。

- 2026-11-15 飞行健康页预检覆盖与资源快照分层：维护横条仅显示预检覆盖数，安全监测独立显示通过/警告/失败/未知结论；新增 CPU/WCET/系统栈/存储快照及字段有效性/响应式边界回归，未运行 CI，新增回归 NOT_RUN。

- 2026-11-15 导航时序页响应式断点补强：新增 1280/1279/760/759 px 精确边界断言，验证 4/8 + 8/4 桌面布局、6 列中屏和单列窄屏切换；本轮不运行 CI/Unit/Integration，新增回归 NOT_RUN。

- 2026-11-15 飞行健康页视觉层级收口：传感器实例卡片化、预检元信息双列分组与逐项检查卡片化、任务资源 CPU/WCET/栈/截止期/AXI 分格；新增 validity 与响应式边界回归，未运行 CI，新增回归 NOT_RUN。

- 2026-11-15 导航/趋势会话边界补强：新 FCU boot epoch 首包允许来自导航等非操作域；operationAvailable/opBootIdHex 被 FactGroup 清空后，趋势采样器在下一次 1 Hz 采样时清除旧会话样本并保持 GAP，直至新操作状态建立会话 ID。新增 MockLink NAV-first 回归和导航/时间/事件旧时间戳门控断言；本轮不运行 CI/Unit/Integration，新增回归 NOT_RUN。

- 2026-11-15 Phase 2.53 飞行健康页高 DPI 与窄屏细节优化：传感器实例头部按 760 px 响应式重排，资源指标卡片抽取为 ScreenTools 缩放组件，预检卡片间距/字号随字体度量；增加1600/1000/900/760/759/700/400 px 内容边界回归，未运行 CI，新增回归 NOT_RUN。

- 2026-11-15 Phase 2.56 FCU 连续重启隔离补强：退役 Boot ID 缓存由 8 提升为有界 64；新增 12 个连续 NAV-first Boot Epoch 回归，验证所有 11 个退役 ID 即使携带更大 FCU 时间戳也被拒绝，并确认当前会话继续更新。事件域与 BUILD_INFO 域首包切换沿用既有专项测试；本轮不运行 CI/Unit/Integration，集中验收。

- 2026-11-15 飞行健康页详情卡片内容高度收口：传感器实例、逐项预检、任务资源卡片均按 ScreenTools 缩放内边距 + 内容 implicitHeight 计算外层高度；MockLink UI Integration 增加内容容器实际高度/上下内边距断言，覆盖 1600/1000/900/760/759/700/400 px。未运行 CI，新增回归 NOT_RUN。


- 2026-11-15 遥控与链路页继续适配：双摇杆卡新增实时横向/纵向 CH 映射标签，随 FlightRadio Mode 1/2/3 同步；摇杆卡高度按新增行自适应。链路质量指标新增严格 freshness/validity/0–1000 permille 门控的比例条，70% 实值显示 70% 填充，超范围/null/空值显示无效/琥珀且隐藏填充，趋势卡值与采样同步使用同一范围门控，恢复有效值后同步恢复。MockLink UI Integration 增加三种手型标签、质量条和趋势值比例/无效/恢复断言。本轮未运行 CI，新增回归 NOT_RUN。


- 2026-11-15 Phase 2.59 导航时序页高 DPI 收口：FCU 单调时间线行高/行距/编号/轨道/时间值列宽改由 ScreenTools 字体度量驱动；补充 1672×941 紧凑模式及 1600/1000/900/700/400 px 的行几何、时间戳完整性和面板边界回归。未运行 CI/Unit/Integration/Windows Release，新增回归 NOT_RUN，待集中验收。


- 2026-11-15 总览拓扑文字高 DPI 统一：Canvas 中心 FCU 与六域端点标签改为 `ScreenTools.normalFontFamily` + `microFontPointSize`（point），移除硬编码 sans-serif/px；MockLink UI Integration 使用相同字体族和点字号计算 QFontMetricsF，覆盖 1600/1400/1000/900/700/400 px 越界与重叠检查。新增静态字体契约；按要求未运行 CI/Unit/Integration，新增回归 NOT_RUN。


- 2026-11-15 飞行健康页 Phase 2.61：健康矩阵单元与维护横条改用 ScreenTools 缩放内边距和内容驱动高度；补充长中文异常摘要换行、维护三/二/一列边界，以及 1672×941/1100 垂直密度切换的 MockLink UI Integration 验收。本轮未运行 CI/Unit/Integration/Windows Release，新增回归 NOT_RUN。


- 2026-11-15 导航时序页 UTC 时间戳全宽适配：FCU UTC 时间独立成堆叠全宽行，固定宽度字体、深色底框、自然换行，保留六位微秒和 UTC 标识；双列布局下横跨两列，UTC 不确定度与 UTC 有效性并排。新增 1672×941 紧凑大屏四卡比例/等高/边界与 1600/1000/900/700/400 px 内容边界回归，未运行 CI/Unit/Integration，新增回归 NOT_RUN。


- 2026-11-15 导航时序页辅助网格高 DPI 收口：能力、时间同步、导航/时间域状态子网格间距统一由 ScreenTools 字体像素宽高驱动，MetricReadout 内部间距随 UI Scale 缩放，标签/状态文本支持窄宽度换行；MockLink UI Integration 新增 1280/1279/760/759 px spacing 与换行断言。本轮未运行 CI/Unit/Integration/Windows Release，新增回归 NOT_RUN，待集中验收。


- 2026-11-15 总览拓扑矢量几何与节点卡片高 DPI 适配：Canvas 中心、四旋翼线框、六域节点、箭头和标签偏移统一使用 ScreenTools 密度比例；画布高度随字体像素高度增长。六域节点卡片的网格间距、内边距、指示点、内容行距和内容驱动高度统一使用 ScreenTools 字体像素度量；MockLink UI Integration 扩展六断点父子边界和几何缩放断言。按要求未运行 CI，新增回归 NOT_RUN。


- 2026-11-15 导航指标层级收口：三项导航估计标准差继续以中性数值为主，状态改用 FamilyStatusBadge；四项导航能力状态由大号文字改为紧凑状态徽标，颜色/文案复用原 capability 与 freshness 门控。新增 1280/1279/760/759 px 及 1600/1672×941 徽标完整边界回归，未运行 CI/Unit/Integration，新增回归 NOT_RUN。


- 2026-11-15 Phase 2.65 左侧整机状态概览高 DPI 适配：飞行模式/解锁布局间距、解锁胶囊、失效保护状态条和控制权只读行改用 ScreenTools 字体像素度量；两条状态行按内容隐式高度加双侧内边距自适应，说明文字自然换行。MockLink UI Integration 扩展六档宽度父子边界与内容高度断言。按要求未运行 CI，新增回归 NOT_RUN。


- 2026-11-15 飞行健康页 Phase 2.66：通过 AppSettings.uiScalePercent 实际切换 150%/200% UI Scale，覆盖 1672×941 与 1280×720 物理视口折算后的双列/单列布局、13 域健康矩阵内容边界、维护横条动态高度和长中文摘要换行；测试恢复原始缩放设置。本轮未运行 CI/Build/Unit/Integration/Windows Release，新增回归 NOT_RUN。


- 2026-11-15 遥控与链路页高 DPI 收口：手型切换按钮、双摇杆舞台/标记/通道映射、逻辑轴刻度条和多链路 RSSI/质量/丢包卡片统一使用 ScreenTools 缩放 token；摇杆和链路指标卡片改为内容驱动高度，避免高 DPI/窄屏裁切。MockLink UI Integration 新增 1000/900/760/759/700/400 px spacing 与父子内容边界断言。按要求未运行 CI，新增回归 NOT_RUN。


- 2026-11-15 飞行健康页 Phase 2.67：150%/200% UI Scale 回归扩展到传感器实例、预检、任务资源详情卡和 CPU/WCET/栈/存储资源指标，逐项检查父子边界与内容高度；测试恢复原始 UI Scale。本轮未运行 CI/Build/Unit/Integration/Windows Release，新增回归 NOT_RUN。


- 2026-11-16 Phase 2.68 总览右侧告警高 DPI 适配：事件计数/优先级提示、五类严重度 chip、无事件空态、首要/后续告警卡与事件历史的间距、内边距、徽标、色条和内容高度统一改为 ScreenTools 字体像素度量；MockLink UI Integration 覆盖 1600/1400/1000/900/700/400 px 六档宽度及告警/历史父子边界。按要求未运行 CI，新增回归 NOT_RUN。


- 2026-11-15 飞控配置外壳高 DPI 收口：Flight 配置顶栏高度与 FlyViewToolBar 内容高度同步按 ScreenTools 字体高度缩放，默认仍为 56 px；左侧导航宽度默认 160 px、随 UI Scale 扩展并限制最大 240 px，内边距/导航项间距/按钮 padding 同步缩放。MockLink UI Integration 新增 100%/150%/200% 真实 UI Scale 回归，验证顶栏/侧栏/按钮尺寸并恢复原始设置。本轮未运行 CI，新增验收 NOT_RUN。


- 2026-11-16 导航时间同步分层：时钟纪律与 UTC 参考分组呈现，UTC 有效性/时间质量/时钟纪律使用状态徽标；有效 UTC 不确定度和时间戳使用中性数值色；导航与时间 family 在 FCU 单调时序中独立显示状态。新增默认 840 px、随 ScreenTools 字体宽度放大的分组重排及 1600/1672×941、1000/900/840/839/760/759/700/400 px UI Integration 回归；真实 uiScalePercent 100/150/200% 检查分组阈值、最小宽度、状态徽标和 FCU 单调时间线行高，未运行 CI，新增回归 NOT_RUN。


- 2026-11-16 飞行健康页 Phase 2.71：13 域矩阵和六个重点域状态单元改用独立 ScreenTools 缩放密度 token，收紧非必要内边距/间距；保留全部文字与接收年龄，验证单元内容边界和桌面 3:6:3 主视觉比例。本轮未运行 CI/Build/Unit/Integration/Windows Release，新增回归 NOT_RUN。


- 2026-11-16 Phase 2.72 FCU 单调时序颜色一致性：导航、时间、事件三行的时间点标记、序号、时间值统一由同一状态颜色驱动；新增 MockLink QColor 一致性回归，既有排序/精度/UTC 独立性与多视口检查保持不变。按要求未运行 CI/Build/Unit/Integration/Windows Release，新增回归 NOT_RUN。


- 2026-11-16 飞行健康页 Phase 2.73：维护与可靠性下半区拆分为启动身份、最近异常、预检/资源三张独立卡片；卡片内边距/间距按 ScreenTools 缩放，保留事件颜色、接收年龄、预检覆盖和资源值。新增卡片边界与 1280/760 px 响应式回归，未运行 CI，新增验收 NOT_RUN。


- 2026-11-16 飞行健康页 Phase 2.74：维护资源快照中的 CPU/WCET/系统栈/存储四项数值改为统一 ScreenTools 缩放指标 tile；原文案、单位、精度、对象名、freshness 和状态色保持不变。新增四项 tile 的父子边界/implicitHeight/多视口回归，未运行 CI，新增验收 NOT_RUN。

- 2026-11-16 Phase 2.75 总览页标题区、只读监控徽标、四页页签与共享 HeroPanel/StatusCard 外框完成 ScreenTools 高 DPI 密度适配；100% 基准尺寸保持不变，FlightTelemetryPageUITest 新增 100%/150%/200% 实际 UI Scale 的总览切换、徽标防重叠和父子边界断言，G15 manifest/Windows Release 指南同步。按要求未运行 CI/Build/Unit/Integration/Windows Release，新增回归 NOT_RUN，待集中验收。

- 2026-11-16 导航时序页 Phase 2.76：在既有真实 100%/150%/200% UI Scale 覆盖上，补齐导航 12/6/1 列主网格与四面板边界、FCU 时间线标签/序号/标记/值防重叠、行序号与 rowPitch 一致性，以及 UTC 全宽时间戳值区 implicitHeight 检查。本轮未运行 CI/Build/Unit/Integration/Windows Release，新增回归 NOT_RUN。

- 2026-11-16 导航时序页 Phase 2.77：FCU 单调时间线三条值列的 preferredWidth/minimumWidth 改为不小于文本 implicitWidth，较长有效启动时间按实际内容扩展，避免高 DPI 裁切；同时验证每条时间线行直接位于时间线容器内。本轮未运行 CI/Build/Unit/Integration/Windows Release，新增回归 NOT_RUN。

- 2026-11-16 Phase 2.78 总览趋势卡片、Canvas 与顶部三项导航 KPI 完成 ScreenTools 高 DPI 适配：趋势网格/卡片间距/内边距/最小高度缩放，Canvas 绘图区保持 64 px 基准并在 150%/200% 放大到 96/128 px，绘图内缩/网格线/曲线/标记/glow 同步缩放；MockLink UI Integration 扩展 KPI MetricReadout spacing、overviewKpisFit、100%/150%/200% 父子边界和 footer 检查，G15 manifest/Windows Release 指南同步。按要求未运行 CI/Build/Unit/Integration/Windows Release，新增回归 NOT_RUN。


- 2026-11-16 飞行健康页 Phase 2.79：健康矩阵单元、维护外框/三卡/资源 tile 的圆角、边框与 freshness/强调色条几何改为 ScreenTools 高 DPI 缩放，100% 基准不变；新增真实 100%/150%/200% UI Scale、健康矩阵全部状态色条和维护三卡强调色条边界，以及 3:6:3 / 3:3:6 / 单列主视觉边界回归。按要求未运行 CI/Build/Unit/Integration/Windows Release，新增回归 NOT_RUN。
