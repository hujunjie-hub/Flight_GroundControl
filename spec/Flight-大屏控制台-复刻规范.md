# Flight 大屏控制台复刻规范（2026-11-21 最终确认效果图）

- 版本：1.6
- 日期：2026-12-12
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
    - 面包屑显示模块名，切换到配置子页时追加页名。校准模块四个页签位于顶栏下方的表头。
  - 左侧导航（v1.1）：**所有页面常驻**，宽 232（x `0..232`，y `60..941`）。上半部分是
    「传感器校准 / 参数中心」两个模块入口，下半部分是离开控制台的两个
    快捷入口（「航线规划」切到规划视图、「飞行视图」退出大屏）。
  - 校准模块二级页签行：`y 60..114`，四个页签
  - 页面宿主：侧栏右侧的 **1440 px 宽**区域，所有页面同一原点 (232, ·)

| 模块 | 页面 | 内容区原点 | 页面尺寸 |
| --- | --- | --- | --- |
| 传感器校准 | 传感器校准（4 变体）/ 遥控器配置 / 飞行模式设置 / 安全设置 | (232, 114) | 1440 × 827 |
| 参数中心 | 参数列表 | (232, 60) | 1440 × 881 |

### 2.1 版式栅格（v1.1）

令牌在 `BigScreenTheme`：`pageMargin 16`、`gutter 14`、
`maxExtraHeight designHeight * 0.25`、`cardBorder`。

- **统一边距**：每个页面的内容从 x=16 开始、到 x=1424 结束；卡片之间栏距 14。跨页切换时卡片
  左右边缘对齐。
- **页面收尾**：页面和侧栏底部使用纯色留白，操作入口与正文保持清晰。
- **卡片结构**：40 px 表头（图标 + 标题 + 右侧状态位）+ 渐变卡体 + 1 px `cardBorder` 描边，
  标题一律写在表头内，不再用负坐标把标题画到卡外。
- **无数据表达**：可选指标仅在收到有效数据时显示。同一卡片缺少整组数据时，用一条连接、
  等待或超时状态说明。表格中的个别缺项用「—」，有效的零值正常显示。
- **状态色**：只表达真实状态。「已解锁」用琥珀色，「已上锁」保持中性。
- **传感器校准两行布局**：四个项目共用同一份列表、校准说明和操作卡。切换项目时保持行距、
  状态胶囊和面板位置，只更新所选传感器的内容。下排依次显示校准结果、传感器采样诊断和校准状态。
  陀螺仪和加速度计使用 IMU 健康上报，磁罗盘和气压计各自使用对应实例的健康上报。
  仅在健康上报新鲜时显示隔离次数和拒绝样本数。派生指标由有效位决定是否显示。
  加速度计保留六面采样和姿态提示，气压计的基准压力、实时读数和漂移分别在结果、状态中展示。
  磁罗盘校准可独立启动，采样中止时在操作区显示固件回报的原因。水平姿态校准仍要求先完成加速度计校准。
- **其他页面**：遥控页展示实际接收的通道和链路数据，行程仅显示支持并已回读的通道参数。
  模式页区分实时 PWM、飞控已保存映射和本地编辑方案。安全页显示预检、解锁状态、失效保护以及有效的控制和执行机构回传。
- **界面精简（2026-12-10）**：移除遥控模板、
  单步采集、无数据的响应曲线、存储用量仪表，以及无固件配置接口的安全方案、限高限距与围栏示意。
  安全页使用三栏实读卡片及固件预检上报列表。可选设备和受有效位约束的实测读数按有效状态显示。
- **模块移除（2026-12-10）**：「设备与数据」及云台、板载存储大屏页面已移除。
- **代码清理（2026-12-11）**：使用 Loader 加载当前页。链路新鲜度刷新限于大屏打开期间。固件刷写页由车辆设置入口访问。
- **模块精简（2026-12-12）**：总览总控页面、独有资源及车辆设置中的对应诊断入口已移除。侧栏「飞行准备」改为「传感器校准」，大屏默认打开校准页，点击品牌徽标也返回此页。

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
| `sensor_hero_gyro/accel/mag/baro.png` | 四个传感器校准主视觉 |

效果图中的示例数值仅用于版式说明；数值、状态与图表必须绑定真实 Vehicle / Fact / FlightTelemetry 数据。

## 4. 数据与安全边界

- 只读真实来源：`QGroundControl.multiVehicleManager.activeVehicle`、`activeVehicle.flightTelemetry`
  （`FlightTelemetryFactGroup`）、Vehicle Facts、`rcMonitor`、`FlightSensorsComponent`、`FlightRadioComponent`、
  `FlightFirmwareInstaller`、参数 Fact System。
- 固件未上报的可选字段隐藏。关键状态保留明确的等待、连接或超时提示。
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
  保持 UNKNOWN。遥控页只读 RC 实例。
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
  参数目录仍供机型校验与校准模块各页使用，完整配置导出和现有写入门控沿用原有路径。
- 控制与执行机构：安全页「控制与执行机构」卡直接展示 `FCU_CONTROL_STATUS`（求解器状态、
  可控/降级自由度掩码、控制原因码）与 `FCU_ACTUATOR_STATUS`（可用掩码、输出策略、反馈能力），
  缺失字段显示「未提供」。
- 飞行模式映射：六档 PWM 阈值与固件 `task_rc.c` 的 `comm_rc_mapped_mode` 一致
  （1000/1231/1361/1491/1621/1750/2000 μs），档位含义 0 保持当前 / 1 角速度 / 2 姿态 /
  3 定高 / 4 定点；无 RC 参数或 `RC_MODE_CH=0` 时显示「未启用/未提供」。
- 任务：飞行与规划视图通过标准 MAVLink 任务协议上传和下载航线，签名会话由 FMS 校验高度窗口、速度、围栏、原点与任务代次。
- 高度/距起飞点：标准 `HOME_POSITION` + `GLOBAL_POSITION_INT`/`ALTITUDE`；SIL Ground 场景未解锁时
  工装会把首个有效导航位置锁存为 SIL 起飞点（模拟固件 home 捕获），H723 实机仍以 FMS 解锁捕获为准。
- `MainWindow` 通过 `FlightConsoleBridge` 暴露主窗口，大屏用它切换至飞行或规划视图。

### 5.5 本地视觉回归

构建后可用隐藏参数渲染全部页面（设计画布 1672 × 941）：

```powershell
# 启动固件 Host SIL + 地面站，渲染 8 张页面图（传感器页为 4 个变体）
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
