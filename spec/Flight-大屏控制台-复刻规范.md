# Flight 大屏控制台复刻规范（2026-11-21 最终确认效果图）

- 版本：1.5
- 日期：2026-12-11
- 状态：按用户 2026-11-21 提供的 13 张「五大模块最终确认效果图」整体重建；旧的四页飞控诊断大屏与旧 Flight 配置页全部退役。
  2026-12-05（v1.1）在效果图基础上统一了全大屏的版式栅格与导航模型，见 2.1。
- 参考图目录：`Flight_五大模块_最终确认效果图_逐页独立/Flight_五大模块_最终确认效果图/`
- 实现目录：`src/FlightBigScreen/`

## 1. 目标

用新的全屏「大屏控制台」替换原有 Flight 配置/诊断界面，视觉与信息架构与 13 张最终确认效果图逐像素一致。
用户明确要求：先清除整个旧大屏，再按效果图复刻，因此旧页面（`FlightTelemetry.qml`、`FlightSensors.qml`、
`FlightRadio.qml`、`FlightModesPage.qml`、`FlightSafety.qml`、`FlightGimbal.qml`、`FlightStorage.qml`、
`FlightSummary.qml`、`FlightPlaceholder.qml`，以及 QGC 组件树侧栏与 56 px 配置顶栏）不再参与 Flight 机型 UI。

## 2. 画布与外壳

- 设计画布以 **1672 × 941** 为基准，**铺满整个窗口**（与 Fly 视图地图的可视面积一致）：
  - 画布始终使用 **统一缩放**（x / y 同一比例），任何档位都不拉伸内容；
  - 16:9 等比铺满；
  - 更高窗口（16:10 / 5:3 / 3:2）保持宽度铺满，把多出的高度交给页面区（画布高度随窗口增长，
    上限为设计高度 +25%），由各页按真实可用高度重排，圆形仪表与文字不变形；
  - 更宽窗口（21:9 超宽屏）或超出高度上限时，退回等比适配并以窗口背景承接留白；
  - 画布底部叠加效果图的霓虹波峰素材（`wave_strip_keyed.png`），页面底部留白不再是纯色空带。
  任何档位都不得把卡片裁出窗口。
- 外壳（`FlightBigScreen.qml`）职责：
  - 顶部状态栏：`0..60`
    - 常驻品牌徽标、Flight 字标、飞行模式、卫星定位、电池、连接状态和返回飞行视图入口。
    - 飞行准备与参数中心使用面包屑，飞行准备四个页签位于顶栏下方的模块表头。
  - 左侧导航（v1.1）：**所有页面常驻**，宽 232（x `0..232`，y `60..941`）。上半部分是
    「总览总控 / 飞行准备 / 参数中心」三个模块入口，下半部分是离开控制台的两个
    快捷入口（「航线规划」切到规划视图、「飞行视图」退出大屏）。
  - 飞行准备二级页签行：`y 60..114`，四个页签
  - 页面宿主：侧栏右侧的 **1440 px 宽**区域，所有页面同一原点 (232, ·)

| 模块 | 页面 | 内容区原点 | 页面尺寸 |
| --- | --- | --- | --- |
| 总览总控 | 总览总控 | (232, 60) | 1440 × 881 |
| 飞行准备 | 传感器校准（4 变体）/ 遥控器配置 / 飞行模式设置 / 安全设置 | (232, 114) | 1440 × 827 |
| 参数中心 | 参数列表 | (232, 60) | 1440 × 881 |

### 2.1 版式栅格（v1.1）

令牌在 `BigScreenTheme`：`pageWidth 1440`、`pageMargin 16`、`gutter 14`、
`maxExtraHeight designHeight * 0.25`、`cardBorder`。

- **统一边距**：每个页面的内容从 x=16 开始、到 x=1424 结束；卡片之间栏距 14。跨页切换时卡片
  左右边缘对齐。
- **页面收尾**：页面和侧栏底部使用纯色留白，操作入口与正文保持清晰。
- **卡片结构**：40 px 表头（图标 + 标题 + 右侧状态位）+ 渐变卡体 + 1 px `cardBorder` 描边，
  标题一律写在表头内，不再用负坐标把标题画到卡外。
- **无数据表达**：后端未提供的数值用短横线「—」+ 小字说明（「未上报 / 未提供 / 未连接」）表示，
  不再渲染成大块灰字，也不渲染成 0。姿态仪在遥测无效时改用中性灰并标注「未上报」。
- **状态色**：只表达真实状态。「已解锁」是风险状态，用琥珀色；「已锁定」保持中性，不用绿色。
- **传感器校准两行布局（v1.4）**：飞行准备子页统一为两行卡片。传感器页上排为
  「校准项目列表 + 紧凑主视觉 + 采样状态与操作」，下排为「校准结果 + 趋势 + 校准质量」；
  主视觉高度 190（不再铺满中栏），六面采集用紧凑六格，提示合并到状态卡底部。
  气压计读数随插画缩放，加速度计素材底部残影裁掉。页面高度与遥控配置页一致（1440×797）。
- **界面精简（2026-12-10）**：总览保留任务、规划与返航入口。移除暂停、紧急停机、遥控模板、
  单步采集、无数据的响应曲线、存储用量仪表，以及无固件配置接口的安全方案、限高限距与围栏示意。
  安全页使用三栏实读卡片及固件预检上报列表。可选设备和受有效位约束的实测读数按有效状态显示。
- **模块移除（2026-12-10）**：「设备与数据」及云台、板载存储大屏页面已移除。
- **代码清理（2026-12-11）**：大屏常驻三个模块入口，通过 Loader 加载当前页。链路新鲜度刷新限于大屏打开期间。固件刷写页由车辆设置入口访问。
- **导航**：侧栏常驻，任意页面都能直接切换模块；品牌徽标始终可见，点击回到总览。

总览页（`pages/OverviewPage.qml`）按三行组织：

| 行 | 位置（页面坐标） | 内容 |
| --- | --- | --- |
| A 关键指标 | y 16..112 | 七张等宽 KPI 卡：飞行状态 / 解锁状态 / 当前模式 / 电池电量 / 卫星定位 / 数传链路 / 系统健康 |
| B 主视图 | y 126..602（16:9，随窗口高度增长） | 飞行姿态（384）· 载具态势（560）· 任务航线（436） |
| C 辅助面板 | y 616..845（16:9，随窗口高度下移） | 飞行准备入口（428）· 系统健康（320）· 告警事件（632） |

- KPI 卡：色块图标 + 标签 + 主数值 + 右下角小字说明；说明放不下时自动隐藏，不与数值重叠；
  模式名等长文案逐级降字号。
- 任务航线：航线、起飞点、航点与载具位置都来自规划视图的任务控制器与载具坐标，按等距圆柱
  投影、北向上自适应取景；网格、参考环与比例尺按真实的像素 / 米比例绘制。没有任务时显示
  明确的空态与「去规划」入口，不再绘制示意航线。载具远离航线、落在图区外时不画标记。
- 飞行准备入口卡：四个页签各一行，带图标、内容摘要、可得的状态（校准完成度 / 遥控通道数 /
  当前模式）与悬停反馈，点击直达对应页签。
- 告警事件：空列表不等于「无告警」，遥测未接入时如实显示「事件遥测未上报」。
- 「执行任务」与「一键返航」沿用既有确认流程；「航点规划」进入规划视图。

## 3. 视觉令牌

见 `src/FlightBigScreen/BigScreenTheme.qml`：深青底、面板渐变、1 px 青色描边、状态色（绿 / 琥珀 / 红 / 青 / 蓝 / 紫）。
文本一律 `QGCLabel` + 语义 `typographyRole`，禁止 `font.pixelSize`、数字 `font.pointSize`、页面内字号乘系数。
图标使用 `resources/InstrumentValueIcons/*.svg` 经 `QGCColoredImage` 着色。
页面不得自带近似重复的局部色值：最亮文本用 `textBright`、强调面之上的文字/图标用 `textOnAccent`，
禁用控件、选中行、幽灵按钮与主操作按钮的底色/渐变分别用 `controlDisabled`、`rowActive`、
`ghostTop/Bottom`（悬停 `ghostHover*`）、`primaryTop/Bottom`。
可点击的列表行、页签与文本入口统一提供悬停反馈（行底色 `stateFill(accent, 0.08)`，文字提亮到
`accentBright`），同一类控件在各页保持同一种反馈语言。

### 3.1 美术素材（从效果图提取）

| 资源 | 用途 |
| --- | --- |
| `/qmlimages/BigScreen/brand_logo.png` | 顶栏品牌徽标 |
| `wave_strip_keyed.png` | 画布底部霓虹波峰，填充页面底部留白（v1.3 起启用） |
| `hero_drone.png` | 总览页无人机主视觉 |
| `sensor_hero_gyro/accel/mag/baro.png` | 四个传感器校准主视觉 |

效果图中的示例数值仅用于版式说明；数值、状态与图表必须绑定真实 Vehicle / Fact / FlightTelemetry 数据。

## 4. 数据与安全边界

- 只读真实来源：`QGroundControl.multiVehicleManager.activeVehicle`、`activeVehicle.flightTelemetry`
  （`FlightTelemetryFactGroup`）、Vehicle Facts、`rcMonitor`、`FlightSensorsComponent`、`FlightRadioComponent`、
  `FlightFirmwareInstaller`、参数 Fact System。
- 固件未上报的字段显示「未提供 / 未上报 / 未配置」，不得用 0、99% 等示意值冒充。
- 校准、遥控器校准保存、固件刷写、参数写入等真实动作只在存在后端时启用；没有后端时控件禁用并注明原因。
- 大屏不因遥测值授予 ARM、Permit、控制权或安全放行；紧急停机、返航、跳转航点等飞控动作若没有既有安全通道，
  保持禁用或只做本地提示。

## 5. 与固件项目（D:\STM32Project\Flight）打通

大屏的全部动态数据来自固件 `FCU_*` 遥测与标准 MAVLink 消息，联调方式如下。

### 5.1 协议对齐

- 线协议契约：固件 `spec/contracts/FCU.xml`（14 条 `FCU_*` 消息，ID 43000–43013）；
- 地面站方言：`src/MAVLink/flight.xml` 经 `mavlink-flight-dialect.patch` 注入 MAVLink all.xml；
- 2026-11-22 复核：两边消息 ID / 字段名 / 字段类型 / 字段顺序逐项一致（CRC 兼容），
  固件 `schema_major=28 / schema_minor=30` 通过 `FCU_BUILD_INFO` 上报，地面站只做同一启动周期内的
  快照一致性校验，不做版本硬门控。

### 5.2 固件 Host SIL

固件仓库当前的联调 SIL 在 `work/ground-sil-20261205/`（`work/` 为固件仓库未跟踪目录），
构建产物输出到 `work/ground-sil-20261205/telemetry-build/sil_flight.exe`：

```powershell
# 固件仓库根目录，WSL + mingw 交叉编译（工程既有做法）
bash -lc "cd /mnt/d/STM32Project/Flight && OUT_DIR=work/ground-sil-20261205/telemetry-build \
  CC=x86_64-w64-mingw32-gcc CXX=x86_64-w64-mingw32-g++ bash work/ground-sil-20261205/build.sh"

# 启动 Ground 场景，UDP 端口与地面站监听一致（示例 14676）
D:\STM32Project\Flight\work\ground-sil-20261205\telemetry-build\sil_flight.exe 0 0.62 Ground 350 14676
```

该工装只中继固件真实发布的 `FCU_*`（43000–43013）；标准 MAVLink（心跳/电池/GPS/姿态/任务/参数）
由 `ground_station.c` 从同一套固件运行快照合成，属于 SIL 仿真输入而非地面站编造。
`HOME_POSITION` 在 Ground 场景由工装锁存的首个有效导航位置生成，使未解锁联调也能显示
home 相对高度与距起飞点距离。

### 5.3 一键联调

```powershell
# 本仓库根目录：自动挑选固件仓库最新 sil_flight.exe，启动 SIL + 地面站并直接打开大屏
pwsh tools/flight/Start-FlightBigScreen.ps1
pwsh tools/flight/Start-FlightBigScreen.ps1 -UdpPort 14676 -Scenario Ground   # 指定端口/场景
pwsh tools/flight/Start-FlightBigScreen.ps1 -NoBigScreen                     # 只联机，不强制进大屏
pwsh tools/flight/Start-FlightBigScreen.ps1 -StopSil                         # 结束 SIL
```

大屏内按 `Esc` 返回飞行视图。日志在 `work/validation/current/bigscreen-live/`。

### 5.4 数据语义门控

- 链路：`FCU_LINK_STATUS.validity_mask` bit8 = RSSI、bit9 = 链路质量、bit10 = 丢包率；
  未置位表示固件没有提供该字段，大屏统一走 `FlightLinkSummary`（显示「未提供」），
  **严禁把无效字段渲染成 0% / 0 dBm**。RC 实例的 `link_state`/`age_us`、质量、RSSI 与丢包率来自
  固件 RC owner 的 CRSF 链路统计（`runtime_data.rc_link`），SIL/Host 构建没有原生 RC 链路证据时
  保持 UNKNOWN。遥控页只读 RC 实例，总览数传只读 GCS 实例。
- 存储：`FCU_STORAGE_STATUS.validity_mask` bit0 = SD、bit1 = NOR；`sd_state`/`nor_state`
  1 就绪 / 2 降级 / 3 不可用；bit2 = SD 卡剩余空间（日志文件系统实测），未置位或总容量/已用/
  写入速率/记录数无来源时显示「未提供」。
- 运行时资源：`FCU_RESOURCE_STATUS.validity_mask` bit2 = 通信任务栈余量、bit3 = 调度截止超时、
  bit4 = 系统堆空闲；WCET 与 CPU 负载未插桩，对应位保持清零。
- 安全保护组：`SAF_*` 参数（遥控丢失超时、恢复确认、导航进入确认、姿态/位置标准差门限、
  强制围栏）由固件在运行启动时叠加到 FMS 配置；与 `CTL_*` 一样保存在调参日志（tuning journal），
  修改后在下一次运行启动时生效。安全页「固件安全参数」卡只读展示。
- 传感器派生指标：`FCU_SENSOR_METRICS.validity_mask` 按位门控（`FlightTelemetryFactGroup` 已实现）；
  校准页的振动、零偏稳定性、姿态误差、磁场干扰与有符号气压漂移全部来自该消息。
  派生指标与传感器健康分别计算可用性和接收年龄，换启动周期时独立重置。
- 固件参数：`FlightTelemetry.firmwareParameters` 镜像固件对 GCS 暴露的 `RC_*` / `CAL_*` / `VEH_*` / `SAF_*`
  参数事实（`RC_MODE_CH` 模式开关通道、`RC_MODE_1..6` 六档模式、`RC_AUX_6..16` 辅助开关功能、
  `RC_REV_1..4` 通道反向、`RC_MIN/MAX/TRIM_1..4` 遥控行程、`CAL_*` 校准结果、`VEH_MASS` 整机质量）。
  大屏展示这些参数；`RC_MODE_CH` / `RC_MODE_1..6` 可在飞行模式设置页暂存后经 PARAM_SET 写入
  （未解锁且参数就绪时），校准类参数在 QGC 元数据中标记为只读。
- 参数目录：`FlightParameterFactMetaData.json` 与固件 `ground_parameters.json` 的 127 项参数
  一一对应（名称、分组、单位、范围、默认值与来源路径），`FlightVehicleModelCatalog.json` 的
  QUAD_X4 档案同步登记全部参数与域（CONTROL / FMS / INS / SIMULATION / VEHICLE_MODEL）。
- 参数中心仅列出当前机型已下载、元数据允许编辑的 `CTL_*` 核心调试参数，包括 MPC 权重、
  位置环回退、姿态角速度环和 SO3 姿态增益。分类、搜索、收藏和统计采用同一参数范围。
  参数目录仍供机型校验与各飞行准备页面使用，完整配置导出和现有写入门控沿用原有路径。
- 控制与执行机构：安全页「控制与执行机构」卡直接展示 `FCU_CONTROL_STATUS`（求解器状态、
  可控/降级自由度掩码、控制原因码）与 `FCU_ACTUATOR_STATUS`（可用掩码、输出策略、反馈能力），
  缺失字段显示「未提供」。
- 飞行模式映射：六档 PWM 阈值与固件 `task_rc.c` 的 `comm_rc_mapped_mode` 一致
  （1000/1231/1361/1491/1621/1750/2000 μs），档位含义 0 保持当前 / 1 角速度 / 2 姿态 /
  3 定高 / 4 定点；无 RC 参数或 `RC_MODE_CH=0` 时显示「未启用/未提供」。
- 任务：签名会话经标准 MAVLink 任务协议上传/下载（FMS 校验高度窗口、速度、围栏、原点与任务代次），计划数据来自 FlyView 的 `MissionController`（`FlightMissionSummary`），
  执行状态来自 `FCU_OPERATION_STATUS.mission_state`（0 未执行 / 1 已装订 / 2 执行中 / 3 已暂停 /
  4 已中止 / 5 已完成），两者均为只读展示。
- 高度/距起飞点：标准 `HOME_POSITION` + `GLOBAL_POSITION_INT`/`ALTITUDE`；SIL Ground 场景未解锁时
  工装会把首个有效导航位置锁存为 SIL 起飞点（模拟固件 home 捕获），H723 实机仍以 FMS 解锁捕获为准。
- `MainWindow` 通过 `FlightConsoleBridge` 单例把 `planController.missionController` 与主窗口暴露给
  大屏；大屏通过 `FlightConsoleBridge.appWindow.showFlyView()` 返回飞行视图。

### 5.5 本地视觉回归

构建后可用隐藏参数渲染全部页面（设计画布 1672 × 941）：

```powershell
# 启动固件 Host SIL + 地面站，渲染 9 张页面图（传感器页为 4 个变体）
pwsh tools/flight/Capture-FlightBigScreen.ps1 -UdpPort 14676 `
  -OutDir work/validation/current/bigscreen-live
```

该脚本启动 Flight SIL（默认 UDP 14676）与 `build-win-release/Release/QGroundControl.exe --bigscreen-capture <dir>`，
按 2× DPR 输出 PNG。需要检查其它视口时使用
`--bigscreen-capture-viewport <宽>x<高>`（整屏渲染，含等比缩放留白）。

`--bigscreen-capture`、`--bigscreen-capture-viewport`、`--bigscreen-show` 均为
`QGCCommandLineParser` 中登记的本地钩子（QML 侧读取原始参数），正常运行无副作用。

### 5.6 动态 SIL 飞行联调

- 静态台架用来读写参数、模拟传感器姿态和遥控器行程、下载仿真日志。动态试飞使用 FMT-SIM
  的 Ground/HIL 场景，通过回环端口将虚拟机体状态交给 Flight Host SIL，并由其回送执行器结果。
- 飞行闭环同时检查地面站加载与下发、Flight 命令及任务回执、航点到达、相对高度变化、接地与上锁。
  模拟机体的 IMU 样本经 Host 工装送入固件校准服务，板端采样链路沿用原有入口。
- SIL 自动任务在末项着陆后等待飞控确认接地，再发出普通上锁请求。若飞控因接地证据变化拒绝，
  工装在原任务时限内等待并重试，Flight 保留接地稳定时长与上锁许可的最终判定。
- 任务结束后，完成弹窗按固件能力显示任务移除入口，已完成的 Flight 任务不再提示续飞。
  遥控通道列表在卡片内滚动，16 路实时数据均可查看。
