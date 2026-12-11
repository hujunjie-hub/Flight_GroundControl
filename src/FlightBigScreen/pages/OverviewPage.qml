pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// 总览 —— Flight 大屏首页（页面区 1440 × 881，原点在常驻侧栏右侧、顶栏下方）。
///
/// 版式：统一外边距 16、栏距 14 的三行卡片——
///   A 关键指标（y 16..112）  七张等宽 KPI 卡；
///   B 主视图  （y 126..530） 飞行姿态 | 载具态势 | 任务航线；
///   C 辅助面板（y 544..773） 飞行准备入口 | 系统健康 | 告警事件。
/// y=773 以下留给外壳底部的霓虹波页脚，页面内容不进入该区域，不会被装饰遮挡。
///
/// 数据：全部来自真实 Vehicle / FlightTelemetry、任务与链路共享汇总单例
/// （FlightMissionSummary / FlightLinkSummary）以及规划视图的任务控制器；后端未提供的
/// 字段统一用短横线 + 小字说明表示，不渲染成 0 或正常状态。「航点规划」「飞行准备」入口
/// 打开对应页面；「执行任务」「一键返航」经二次确认后发送 Flight 固件已实现的 MAVLink 指令。
Item {
    id: root

    objectName: "bigScreen_overviewPage"

    implicitWidth: BigScreenTheme.pageWidth
    implicitHeight: BigScreenTheme.pageHeight

    // ------------------------------------------------------------------ grid
    readonly property real _margin: BigScreenTheme.pageMargin

    // ------------------------------------------------------------------ data
    /// 任务 / 链路汇总是 MainWindow 注入的共享只读单例，随真实计划与 FCU 遥测自动更新。
    readonly property var _task: FlightMissionSummary
    readonly property var _link: FlightLinkSummary

    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: _vehicle ? _vehicle.flightTelemetry : null
    readonly property bool _connected: _vehicle !== null && _vehicle.vehicleLinkManager !== null
                                         && !_vehicle.vehicleLinkManager.communicationLost
    readonly property var _battery: (_vehicle && _vehicle.batteries.count > 0)
                                     ? _vehicle.batteries.get(0) : null
    readonly property var _gps: _vehicle ? _vehicle.gps : null
    readonly property var _coordinate: _vehicle ? _vehicle.coordinate : null

    readonly property real _rollValue: _rawNumber(_vehicle ? _vehicle.roll : null)
    readonly property real _pitchValue: _rawNumber(_vehicle ? _vehicle.pitch : null)
    readonly property real _headingValue: _rawNumber(_vehicle ? _vehicle.heading : null)
    readonly property real _altitudeValue: _rawNumber(_vehicle ? _vehicle.altitudeRelative : null)
    readonly property real _groundSpeedValue: _rawNumber(_vehicle ? _vehicle.groundSpeed : null)
    readonly property real _climbRateValue: _rawNumber(_vehicle ? _vehicle.climbRate : null)
    readonly property real _distanceToHomeValue: _rawNumber(_vehicle ? _vehicle.distanceToHome : null)

    readonly property real _batteryPercentValue: _rawNumber(_battery ? _battery.percentRemaining : null)
    readonly property real _batteryVoltageValue: _rawNumber(_battery ? _battery.voltage : null)
    /// BatteryFactGroup.current 的原始单位是安培。
    readonly property real _batteryCurrentValue: _rawNumber(_battery ? _battery.current : null)
    readonly property bool _gpsAvailable: _gps !== null && _gps.telemetryAvailable === true
    readonly property real _gpsCountValue: _gpsAvailable ? _rawNumber(_gps.count) : NaN
    readonly property real _gpsHdopValue: _gpsAvailable ? _rawNumber(_gps.hdop) : NaN
    readonly property bool _positionValid: _coordinate !== null && _coordinate.isValid === true

    // ------------------------------------------------------- derived strings
    readonly property bool _flying: _connected && _vehicle && _vehicle.flying

    readonly property string _flightStateText: {
        if (!_vehicle) return qsTr("未连接")
        if (!_connected) return qsTr("通信丢失")
        if (_flying) return qsTr("飞行中")
        if (_vehicle.armed) return qsTr("已解锁")
        return qsTr("待机")
    }
    readonly property color _flightStateColor: {
        if (!_vehicle) return BigScreenTheme.textWeak
        if (!_connected) return BigScreenTheme.red
        if (_flying) return BigScreenTheme.green
        if (_vehicle.armed) return BigScreenTheme.amber
        return BigScreenTheme.accent
    }
    readonly property string _flightStateNote: {
        if (!_vehicle) return qsTr("等待载具接入")
        if (!_connected) return qsTr("心跳超时")
        if (_flying)
            return Number.isFinite(_altitudeValue) ? qsTr("高度 %1 米").arg(_altitudeValue.toFixed(1)) : ""
        if (_vehicle.armed) return qsTr("注意电机安全")
        return qsTr("等待解锁起飞")
    }

    // 解锁是风险状态：已解锁用琥珀色提示，已锁定保持中性，不渲染成「正常」的绿色。
    readonly property string _armedStateText: !_vehicle ? qsTr("未连接")
                                             : !_connected ? qsTr("状态未知")
                                             : _vehicle.armed ? qsTr("已解锁") : qsTr("已锁定")
    readonly property color _armedStateColor: (!_vehicle || !_connected) ? BigScreenTheme.textWeak
                                             : _vehicle.armed ? BigScreenTheme.amber : BigScreenTheme.text
    readonly property string _armedStateNote: !_vehicle ? qsTr("等待载具接入")
                                             : !_connected ? qsTr("链路中断 · 状态未知")
                                             : _vehicle.armed ? qsTr("电机已激活") : qsTr("电机已锁定")

    readonly property string _flightModeValue: (_connected && _vehicle && _vehicle.flightMode !== "")
                                              ? _vehicle.flightMode : ""
    /// 表头胶囊里的模式名：过长时截断，保证不挤压标题。
    readonly property string _flightModeChipText: _flightModeValue.length > 14
                                                 ? _flightModeValue.substring(0, 14) + "…" : _flightModeValue

    readonly property string _batteryPercentText: Number.isFinite(_batteryPercentValue)
                                                  ? String(Math.round(_batteryPercentValue)) : ""
    readonly property string _batteryVoltageText: Number.isFinite(_batteryVoltageValue)
                                                  ? _batteryVoltageValue.toFixed(1) + " V" : ""
    readonly property color _batteryColor: {
        if (!Number.isFinite(_batteryPercentValue)) return BigScreenTheme.textWeak
        if (_batteryPercentValue < 15) return BigScreenTheme.red
        if (_batteryPercentValue < 30) return BigScreenTheme.amber
        return BigScreenTheme.green
    }
    readonly property string _gpsCountText: Number.isFinite(_gpsCountValue)
                                            ? String(Math.round(_gpsCountValue)) : ""
    readonly property string _gpsNoteText: {
        if (!Number.isFinite(_gpsCountValue)) {
            return _vehicle ? qsTr("卫星信息未上报") : qsTr("等待载具接入")
        }
        return Number.isFinite(_gpsHdopValue) ? qsTr("HDOP %1").arg(_gpsHdopValue.toFixed(1))
                                             : qsTr("HDOP 未上报")
    }
    /// 链路质量有效时按质量分档着色；未提供时保持中性灰，绝不渲染成 0%。
    readonly property color _linkQualityColor: {
        if (!_link.qualityValid) return BigScreenTheme.textWeak
        return _link.qualityLevel >= 0.7 ? BigScreenTheme.green : BigScreenTheme.accent
    }
    readonly property string _linkNoteText: {
        if (_link.qualityValid) return _link.rssiText
        return _vehicle ? qsTr("链路质量未上报") : qsTr("等待载具接入")
    }

    readonly property bool _attitudeValid: Number.isFinite(_rollValue) && Number.isFinite(_pitchValue)
                                           && Number.isFinite(_headingValue)
    readonly property bool _attitudePartial: Number.isFinite(_rollValue) || Number.isFinite(_pitchValue)
                                             || Number.isFinite(_headingValue)
    readonly property string _attitudeChipText: _attitudeValid ? qsTr("数据有效")
                                                : _attitudePartial ? qsTr("部分未上报") : qsTr("未上报")
    readonly property color _attitudeChipColor: _attitudeValid ? BigScreenTheme.green
                                                : _attitudePartial ? BigScreenTheme.amber : BigScreenTheme.textWeak

    readonly property var _healthState: _healthOverallState()

    // ------------------------------------------------------------ components
    /// FlightSensorsComponent：唯一带 calibrationKind 属性的整车组件。
    readonly property var _sensor: {
        if (!_vehicle || !_vehicle.autopilotPlugin)
            return null
        const components = _vehicle.autopilotPlugin.vehicleComponents
        if (!components)
            return null
        for (let index = 0; index < components.length; ++index) {
            const candidate = components[index]
            if (candidate && typeof candidate.calibrationKind !== "undefined")
                return candidate
        }
        return null
    }
    /// 固件校准会话状态：0 空闲，1 进行中，2 已完成，3 已取消/丢失。
    /// completedMask 第 0..3 位依次对应陀螺仪 / 加速度计 / 磁罗盘 / 气压计。
    readonly property string _calibrationChipText: {
        if (!_sensor) return ""
        if (_sensor.calibrationState === 1) return qsTr("校准中")
        const mask = Number(_sensor.completedMask)
        let done = 0
        for (let bit = 0; bit < 4; ++bit) {
            if ((mask & (1 << bit)) !== 0) ++done
        }
        return qsTr("%1 / 4 已完成").arg(done)
    }
    readonly property color _calibrationChipColor: !_sensor ? BigScreenTheme.textSecondary
                                              : _sensor.calibrationState === 1 ? BigScreenTheme.blue
                                              : (Number(_sensor.completedMask) & 0x0F) === 0x0F ? BigScreenTheme.green
                                              : BigScreenTheme.textSecondary

    /// 在 autopilotPlugin.vehicleComponents 中查找暴露 rcMonitor 的 FlightRadioComponent。
    readonly property var _rcMonitor: {
        const autopilot = _vehicle ? _vehicle.autopilotPlugin : null
        if (!autopilot) return null
        const components = autopilot.vehicleComponents
        if (!components || components.length === undefined) return null
        for (let index = 0; index < components.length; ++index) {
            const component = components[index]
            if (component && component.rcMonitor !== undefined && component.rcMonitor !== null)
                return component.rcMonitor
        }
        return null
    }
    readonly property int _rcChannelCount: _connected && _rcMonitor ? Number(_rcMonitor.channelCount) : 0
    readonly property string _rcChipText: {
        if (!_vehicle) return ""
        if (_rcChannelCount > 0) return qsTr("%1 通道").arg(_rcChannelCount)
        return _connected ? qsTr("遥控未上报") : ""
    }
    readonly property color _rcChipColor: _rcChannelCount > 0 ? BigScreenTheme.green : BigScreenTheme.textSecondary

    // ----------------------------------------------------------------- misc
    function _rawNumber(fact) {
        if (!_connected || !fact) return NaN
        const raw = fact.rawValue
        if (raw === null || raw === undefined || raw === "") return NaN
        const value = Number(raw)
        return Number.isFinite(value) ? value : NaN
    }

    function _signedDecimal(value, decimals) {
        return (value >= 0 ? "+" : "") + value.toFixed(decimals)
    }

    function _familyStatusText(availableName) {
        if (!_vehicle) return qsTr("未连接")
        if (!_connected) return qsTr("通信丢失")
        if (!_telemetry) return qsTr("未上报")
        const availableFact = _telemetry.getFact(availableName)
        if (!availableFact || !availableFact.rawValue) return qsTr("未上报")
        const family = availableName.substring(0, availableName.length - "Available".length)
        const staleMap = _telemetry.familyStale
        const stale = staleMap ? staleMap[family] : true
        return stale === false ? qsTr("已接收") : qsTr("数据超时")
    }

    function _familyStatusColor(statusText) {
        if (statusText === qsTr("正常") || statusText === qsTr("位置有效")) return BigScreenTheme.green
        if (statusText === qsTr("数据超时") || statusText === qsTr("降级")) return BigScreenTheme.amber
        if (statusText === qsTr("通信丢失") || statusText === qsTr("告警")) return BigScreenTheme.red
        return BigScreenTheme.textWeak
    }

    function _operationHealthText() {
        const status = _familyStatusText("operationAvailable")
        if (status !== qsTr("已接收"))
            return status
        switch (_rawNumber(_telemetry.getFact("failsafeLevel"))) {
        case 0: return qsTr("正常")
        case 1: return qsTr("降级")
        case 2:
        case 3: return qsTr("告警")
        default: return qsTr("未知")
        }
    }

    function _sensorHealthText() {
        const status = _familyStatusText("sensorHealthAvailable")
        if (status !== qsTr("已接收"))
            return status

        let normal = 0
        let stale = false
        let degraded = false
        for (const sensor of _telemetry.sensorHealthStatuses) {
            if (sensor.receiveAgeMs < 0 || sensor.receiveAgeMs > 5500) {
                stale = true
                continue
            }
            switch (sensor.healthState) {
            case 2: ++normal; break
            case 3:
            case 4:
            case 7: degraded = true; break
            case 5: return qsTr("告警")
            }
        }
        if (degraded)
            return qsTr("降级")
        if (stale)
            return qsTr("数据超时")
        return normal === 4 ? qsTr("正常") : qsTr("待确认")
    }

    function _navigationHealthText() {
        const status = _familyStatusText("navigationAvailable")
        if (status !== qsTr("已接收"))
            return status
        // Flight NAV_VALID_HORIZONTAL_POSITION is bit 3 of the capability mask.
        const capabilities = _rawNumber(_telemetry.getFact("navigationCapabilities"))
        const sampleAgeUs = _rawNumber(_telemetry.getFact("navigationAgeUs"))
        if (sampleAgeUs > 1000000)
            return qsTr("数据超时")
        return Number.isFinite(sampleAgeUs) && (capabilities & (1 << 3)) !== 0
                ? qsTr("位置有效") : qsTr("待定位")
    }

    function _gcsLinkHealthText() {
        const status = _familyStatusText("linkAvailable")
        if (status !== qsTr("已接收"))
            return status
        const link = _link.primaryStatus
        switch (link ? link.linkState : 0) {
        case 2: return qsTr("正常")
        case 3: return qsTr("降级")
        case 4: return qsTr("通信丢失")
        case 1:
        case 5: return qsTr("待确认")
        default: return qsTr("未知")
        }
    }

    function _powerStatusText() {
        if (!_vehicle) return qsTr("未连接")
        if (!_connected) return qsTr("通信丢失")
        if (!Number.isFinite(_batteryPercentValue) || _batteryPercentValue < 0 || _batteryPercentValue > 100)
            return qsTr("未上报")
        if (_batteryPercentValue < 15)
            return qsTr("告警")
        return _batteryPercentValue < 30 ? qsTr("降级") : qsTr("正常")
    }

    readonly property string _schedulerNote: {
        if (_familyStatusText("resourceAvailable") !== qsTr("已接收"))
            return ""
        const validity = _rawNumber(_telemetry.getFact("resourceValidityMask"))
        const misses = _rawNumber(_telemetry.getFact("resourceDeadlineMissCount"))
        return (validity & (1 << 3)) !== 0 && misses > 0 ? qsTr(" · 调度超时 %1").arg(misses) : ""
    }

    function _healthRowsData() {
        return [
            { name: qsTr("飞控状态"), statusText: _operationHealthText() },
            { name: qsTr("传感器"), statusText: _sensorHealthText() },
            { name: qsTr("定位导航"), statusText: _navigationHealthText() },
            { name: qsTr("数据链路"), statusText: _gcsLinkHealthText() },
            { name: qsTr("电源系统"), statusText: _powerStatusText() }
        ]
    }

    function _healthOverallState() {
        if (!_vehicle)
            return { text: qsTr("未连接"), color: BigScreenTheme.textWeak, note: qsTr("等待载具接入") }
        if (!_connected)
            return { text: qsTr("通信丢失"), color: BigScreenTheme.red, note: qsTr("链路中断") }
        const rows = _healthRowsData()
        let normal = 0
        let warning = false
        let alarm = false
        for (const row of rows) {
            if (row.statusText === qsTr("正常") || row.statusText === qsTr("位置有效"))
                ++normal
            else if (row.statusText === qsTr("告警") || row.statusText === qsTr("通信丢失"))
                alarm = true
            else if (row.statusText === qsTr("数据超时") || row.statusText === qsTr("降级"))
                warning = true
        }
        const note = qsTr("%1 / %2 正常").arg(normal).arg(rows.length) + root._schedulerNote
        if (alarm)
            return { text: qsTr("告警"), color: BigScreenTheme.red, note: note }
        if (warning)
            return { text: qsTr("需关注"), color: BigScreenTheme.amber, note: note }
        if (normal === rows.length)
            return { text: qsTr("良好"), color: BigScreenTheme.green, note: note }
        return { text: qsTr("待确认"), color: BigScreenTheme.textWeak, note: note }
    }

    function _eventSeverityLabel(severity) {
        const labels = [qsTr("信息"), qsTr("警告"), qsTr("错误"), qsTr("严重")]
        const value = Number(severity)
        return (Number.isInteger(value) && value >= 0 && value < labels.length)
               ? labels[value] : qsTr("未知")
    }

    function _eventSeverityColor(severity) {
        switch (Number(severity)) {
        case 0: return BigScreenTheme.blue
        case 1: return BigScreenTheme.amber
        case 2: return BigScreenTheme.orange
        case 3: return BigScreenTheme.red
        default: return BigScreenTheme.textWeak
        }
    }

    function _eventSeverityIcon(severity) {
        switch (Number(severity)) {
        case 0: return "/InstrumentValueIcons/information-solid.svg"
        case 1:
        case 2:
        case 3: return "/InstrumentValueIcons/exclamation-solid.svg"
        default: return "/InstrumentValueIcons/information-outline.svg"
        }
    }

    function _eventBootTimeText(timeBootUs) {
        if (timeBootUs === null || timeBootUs === undefined || timeBootUs === "")
            return qsTr("未上报")
        const value = Number(timeBootUs)
        if (!Number.isFinite(value) || value < 0)
            return qsTr("无效")
        return "FCU+" + (value / 1000000).toFixed(0) + "s"
    }

    function _reasonText(sourceId, namespace, code) {
        if (namespace === null || namespace === undefined || code === null || code === undefined)
            return qsTr("未上报")
        const ns = Number(namespace)
        const value = Number(code)
        if (!Number.isInteger(ns) || !Number.isInteger(value) || value < 0)
            return qsTr("无效")
        const common = [
            qsTr("无"), qsTr("参数无效"), qsTr("未就绪"), qsTr("超出范围"),
            qsTr("不支持"), qsTr("数值异常"), qsTr("超过截止时间"), qsTr("配置不匹配"),
            qsTr("模型适用域外"), qsTr("容量不足"), qsTr("数据过期"), qsTr("未获许可"),
            qsTr("代次不匹配"), qsTr("坐标系或原点不匹配"), qsTr("时间无效"), qsTr("认证失败"),
            qsTr("重放检测"), qsTr("传感器数据缺失"), qsTr("硬件故障"), qsTr("策略未验证"),
            qsTr("已取消"), qsTr("GNSS 导航丢失"), qsTr("PPS 丢失"), qsTr("UTC 代次无效"),
            qsTr("时间映射降级"), qsTr("时间基准故障")
        ]
        const guidance = {
            "0": qsTr("无"),
            "1537": qsTr("制导输入过期"),
            "1538": qsTr("代次不匹配"),
            "1539": qsTr("坐标系或原点不匹配"),
            "1540": qsTr("障碍物无效"),
            "1541": qsTr("障碍物未知"),
            "1542": qsTr("地理围栏无效"),
            "1543": qsTr("触发地理围栏"),
            "1544": qsTr("静态碰撞"),
            "1545": qsTr("动态碰撞"),
            "1546": qsTr("安全间隔未证实"),
            "1547": qsTr("不确定度无界"),
            "1548": qsTr("时间预算超限"),
            "1549": qsTr("数值无效"),
            "1550": qsTr("飞行器包线无效"),
            "1551": qsTr("参考轨迹过期")
        }
        const control = {
            "0": qsTr("无"),
            "1793": qsTr("控制分配不可行"),
            "1794": qsTr("控制分配秩亏"),
            "1795": qsTr("控制分配数值失败"),
            "1796": qsTr("执行器受限"),
            "1797": qsTr("MPC 悬停点超出近似适用域")
        }
        const sensor = [
            qsTr("无"), qsTr("策略禁用"), qsTr("时间未就绪"), qsTr("标定未就绪"),
            qsTr("样本不足"), qsTr("数值失败"), qsTr("数据不一致"),
            qsTr("证据超时"), qsTr("版本不匹配")
        ]

        let label
        // SOURCE_PLATFORM uses namespace 2 for RuntimeFaultId in FCU_EVENT.
        if (Number(sourceId) === 26 && ns === 2) {
            const runtimeFault = [
                qsTr("无"), qsTr("执行器故障"), qsTr("控制失败"), qsTr("电量严重不足"),
                qsTr("遥控链路丢失"), qsTr("控制能力降级"), qsTr("导航能力降级"),
                qsTr("电量不足"), qsTr("遥控链路降级")
            ]
            label = runtimeFault[value]
        } else if (ns === 0) label = common[value]
        else if (ns === 1) label = guidance[String(value)]
        else if (ns === 2) label = control[String(value)]
        else if (ns === 3) label = sensor[value]

        return (label === undefined) ? qsTr("未知原因 (%1)").arg(value)
                                     : qsTr("%1 (%2)").arg(label).arg(value)
    }

    readonly property var _alertRows: {
        const rows = []
        const events = _telemetry ? _telemetry.recentEvents : null
        if (!events) return rows
        const count = Math.min(3, events.length)
        for (let index = 0; index < count; ++index) {
            const event = events[index]
            const severity = Number(event.severity)
            rows.push({
                timeText: _eventBootTimeText(event.timeBootUs),
                reasonText: _reasonText(event.sourceId, event.reasonNamespace, event.reasonCode),
                severity: severity,
                severityText: _eventSeverityLabel(severity),
                severityColor: _eventSeverityColor(severity),
                severityIcon: _eventSeverityIcon(severity)
            })
        }
        return rows
    }

    /// 空列表不等于「无告警」：遥测未接入时要如实说明。
    readonly property string _alertEmptyTitle: {
        if (!_vehicle) return qsTr("未连接载具")
        if (!_connected) return qsTr("链路中断")
        return qsTr("尚未收到固件事件")
    }
    readonly property string _alertEmptyCaption: {
        if (!_vehicle) return qsTr("载具接入后在此显示固件上报的事件")
        if (!_connected) return qsTr("恢复链路后继续接收事件")
        return qsTr("固件 FCU_EVENT 遥测到达后在此显示")
    }

    readonly property var _healthRows: _healthRowsData()

    // -------------------------------------------------------------- mission
    readonly property var _missionController: FlightConsoleBridge.missionController

    /// 当前计划里的起飞点与航点。visualItems 的 0 号是任务设置项（起飞点），其余为航点；
    /// 复杂项（航线等非简单项）不参与 Flight 固件的航线绘制。
    readonly property var _planItems: {
        const controller = _missionController
        const items = (controller && controller.visualItems) ? controller.visualItems : null
        const result = []
        const count = items ? items.count : 0
        for (let index = 0; index < count; ++index) {
            const item = items.get(index)
            if (!item) continue
            const coordinate = item.coordinate
            if (!coordinate || !coordinate.isValid) continue
            result.push({ home: index === 0, simple: item.isSimpleItem === true, coordinate: coordinate })
        }
        return result
    }
    readonly property var _planGeometry: {
        const items = _planItems
        const waypoints = []
        let reference = null
        for (let index = 0; index < items.length; ++index) {
            if (index === 0 && items[0].home) {
                reference = items[0].coordinate
                continue
            }
            if (!items[index].simple) continue
            waypoints.push(items[index].coordinate)
        }
        if (!reference && waypoints.length > 0) reference = waypoints[0]
        if (!reference || waypoints.length === 0)
            return { reference: null, waypoints: [] }
        return { reference: reference, waypoints: waypoints }
    }

    /// 等距圆柱投影：以参考点为原点，x 向东、y 向北，单位米。
    function _offsetMeters(coordinate, reference) {
        const latRad = reference.latitude * Math.PI / 180
        return {
            east: (coordinate.longitude - reference.longitude) * Math.cos(latRad) * 111320,
            north: (coordinate.latitude - reference.latitude) * 110540
        }
    }

    /// 把一段像素长度换算成「好看」的米数（1/2/5 × 10^n），用于比例尺与参考环。
    function _niceLength(meters) {
        const steps = [5, 10, 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000]
        for (let index = 0; index < steps.length; ++index) {
            if (steps[index] >= meters) return steps[index]
        }
        return steps[steps.length - 1]
    }

    /// 航线图的投影结果（图区像素坐标）。随计划、当前航点、图区尺寸与载具位置自动重算。
    readonly property var _routeLayout: {
        const geometry = _planGeometry
        const mapWidth = routeMap.width
        const mapHeight = routeMap.height
        const noRoute = { hasRoute: false, points: [], markers: [], home: null, vehicle: null,
                          scale: 0, doneCount: 0, activeIndex: -1 }
        if (!geometry || geometry.waypoints.length === 0 || mapWidth < 40 || mapHeight < 40)
            return noRoute
        const nodes = [_offsetMeters(geometry.reference, geometry.reference)]
        for (let index = 0; index < geometry.waypoints.length; ++index)
            nodes.push(_offsetMeters(geometry.waypoints[index], geometry.reference))
        let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity
        for (let index = 0; index < nodes.length; ++index) {
            minX = Math.min(minX, nodes[index].east)
            maxX = Math.max(maxX, nodes[index].east)
            minY = Math.min(minY, nodes[index].north)
            maxY = Math.max(maxY, nodes[index].north)
        }
        const pad = 36
        const scale = Math.min((mapWidth - 2 * pad) / Math.max(1, maxX - minX),
                               (mapHeight - 2 * pad) / Math.max(1, maxY - minY))
        const originX = mapWidth / 2 - (minX + maxX) / 2 * scale
        const originY = mapHeight / 2 + (minY + maxY) / 2 * scale
        const points = []
        for (let index = 0; index < nodes.length; ++index)
            points.push({ x: originX + nodes[index].east * scale,
                          y: originY - nodes[index].north * scale })
        const currentNumber = _task.currentWaypointNumber
        const markers = []
        for (let index = 1; index < points.length; ++index)
            markers.push({ x: points[index].x, y: points[index].y, number: index,
                           current: index === currentNumber })
        let vehicle = null
        if (_positionValid) {
            const offset = _offsetMeters(_coordinate, geometry.reference)
            const vehicleX = originX + offset.east * scale
            const vehicleY = originY - offset.north * scale
            // 载具远离航线时不把标记钳制到图边，直接不画，避免给出错误的位置暗示。
            if (vehicleX > 16 && vehicleX < mapWidth - 16 && vehicleY > 16 && vehicleY < mapHeight - 16)
                vehicle = { x: vehicleX, y: vehicleY }
        }
        return { hasRoute: true, points: points, markers: markers, home: points[0], vehicle: vehicle,
                 scale: scale, doneCount: _task.missionStateValue === 5 ? points.length : Math.max(0, currentNumber - 1),
                 activeIndex: (_task.missionStateValue === 2 || _task.missionStateValue === 3)
                              ? currentNumber - 1 : -1 }
    }

    // ---------------------------------------------------------------- hints
    /// 打开地面站的航线规划视图（外壳负责先收起控制台）。
    function _openPlanView() {
        const bigScreen = FlightConsoleBridge.bigScreen
        if (bigScreen)
            bigScreen._openPlanView()
    }

    /// 飞控指令统一走二次确认；只发送 Flight 固件已实现的命令。
    function _confirmCommand(title, message, action) {
        QGroundControl.showMessageDialog(root, title, message, Dialog.Yes | Dialog.Cancel, action)
    }

    function _commandStartMission() {
        if (!root._vehicle || !root._connected)
            return
        root._confirmCommand(qsTr("执行任务"),
            qsTr("将向飞控发送「开始任务」指令，飞行器会按已装订任务执行。是否继续？"),
            function() { root._vehicle.startMission() })
    }

    function _commandReturn() {
        if (!root._vehicle || !root._connected)
            return
        root._confirmCommand(qsTr("一键返航"),
            qsTr("将向飞控发送「返航」指令，飞行器会返回起飞点。是否继续？"),
            function() { root._vehicle.guidedModeRTL(false) })
    }

    /// 进入「飞行准备」模块的指定页签（0 传感器校准 … 3 安全设置）。
    function _openPrepare(index) {
        const bigScreen = FlightConsoleBridge.bigScreen
        if (!bigScreen)
            return
        bigScreen.selectModule(1)
        bigScreen.selectPage(index)
    }

    readonly property var _prepareEntries: [
        { icon: "/InstrumentValueIcons/target.svg", title: qsTr("传感器校准"), page: 0,
          desc: qsTr("陀螺仪 · 加速度计 · 磁罗盘 · 气压计"),
          chipText: _calibrationChipText, chipColor: _calibrationChipColor },
        { icon: "/InstrumentValueIcons/radio.svg", title: qsTr("遥控器配置"), page: 1,
          desc: qsTr("摇杆输入 · 通道监控与绑定 · 通道校准"),
          chipText: _rcChipText, chipColor: _rcChipColor },
        { icon: "/InstrumentValueIcons/airplane.svg", title: qsTr("飞行模式设置"), page: 2,
          desc: qsTr("模式区间 · 通道映射 · 切换保护"),
          chipText: _flightModeChipText, chipColor: BigScreenTheme.accent },
        { icon: "/InstrumentValueIcons/shield.svg", title: qsTr("安全设置"), page: 3,
          desc: qsTr("失控保护 · 低电量 · 围栏 · 返航"),
          chipText: "", chipColor: BigScreenTheme.textSecondary }
    ]

    readonly property var _missionStats: [
        { label: qsTr("任务类型"), valid: _task.hasMission,
          value: _task.hasMission ? _task.typeText : "" },
        { label: qsTr("当前航点"), valid: _task.hasMission,
          value: _task.hasMission ? _task.currentWaypointText : "" },
        { label: qsTr("航线长度"), valid: _task.hasMission && _task.totalDistanceM > 0,
          value: (_task.hasMission && _task.totalDistanceM > 0) ? _task.totalDistanceM.toFixed(0) + " m" : "" },
        { label: qsTr("预计剩余"), valid: _task.hasMission && _task.totalTimeS > 0,
          value: (_task.hasMission && _task.totalTimeS > 0) ? _task.remainingTimeText : "" }
    ]

    readonly property var _vehicleInfo: [
        { label: qsTr("纬度"), valid: _positionValid,
          value: _positionValid ? _coordinate.latitude.toFixed(6) + "°" : "" },
        { label: qsTr("经度"), valid: _positionValid,
          value: _positionValid ? _coordinate.longitude.toFixed(6) + "°" : "" },
        { label: qsTr("电池电压"), valid: Number.isFinite(_batteryVoltageValue),
          value: Number.isFinite(_batteryVoltageValue) ? _batteryVoltageText : "" },
        { label: qsTr("电池电流"), valid: Number.isFinite(_batteryCurrentValue),
          value: Number.isFinite(_batteryCurrentValue) ? _batteryCurrentValue.toFixed(1) + " A" : "" }
    ]


    /// 窗口比 16:9 设计稿更高时页面区多出的高度。全部交给中间一行：姿态仪与指标网格之间
    /// 留白增大、2×2 指标单元变高、主视觉取景框与航线图长高；底部一行整体下移贴底，
    /// 七张指标卡保持设计高度。
    ///
    /// 另外把 16:9 设计稿底部约 108 px 的空白回收 72 px（B 行加高 + C 行下移），
    /// 使总览页像 Fly 视图地图一样铺满窗口，而不是在底部留下一条空带。
    readonly property real _bottomSlack: 72
    readonly property real extraHeight: Math.max(0, height - BigScreenTheme.pageHeight) + _bottomSlack

    // 投影结果变化时重绘航线图（计划增删、当前航点切换、图区尺寸变化、载具移动）。
    on_RouteLayoutChanged: routeCanvas.requestPaint()

    // ================================================================ Row A
    // 关键指标：七张等宽卡片，x = 16 + i × 203，最后一张 190 宽补齐到 1424。
    KpiCard {
        x: root._margin
        y: root._margin
        iconSource: "/InstrumentValueIcons/drone.svg"
        tint: root._flightStateColor
        labelText: qsTr("飞行状态")
        valid: root._vehicle !== null
        valueText: root._flightStateText
        valueColor: root._flightStateColor
        noteText: root._flightStateNote
    }

    KpiCard {
        x: 219
        y: root._margin
        iconSource: (root._vehicle && root._vehicle.armed) ? "/InstrumentValueIcons/lock-open.svg"
                                                            : "/InstrumentValueIcons/lock-closed.svg"
        tint: root._armedStateColor
        labelText: qsTr("解锁状态")
        valid: root._vehicle !== null && root._connected
        valueText: root._armedStateText
        valueColor: root._armedStateColor
        noteText: root._armedStateNote
    }

    KpiCard {
        x: 422
        y: root._margin
        iconSource: "/InstrumentValueIcons/view-tile.svg"
        tint: BigScreenTheme.accent
        labelText: qsTr("当前模式")
        valid: root._flightModeValue !== ""
        valueText: root._flightModeValue
        noteText: root._flightModeValue !== "" ? "" : qsTr("未上报")
    }

    KpiCard {
        x: 625
        y: root._margin
        iconSource: !Number.isFinite(root._batteryPercentValue) ? "/InstrumentValueIcons/battery-half.svg"
                    : root._batteryPercentValue < 25 ? "/InstrumentValueIcons/battery-low.svg"
                    : root._batteryPercentValue < 60 ? "/InstrumentValueIcons/battery-half.svg"
                    : "/InstrumentValueIcons/battery-full.svg"
        tint: Number.isFinite(root._batteryPercentValue) ? root._batteryColor : BigScreenTheme.textWeak
        labelText: qsTr("电池电量")
        valid: Number.isFinite(root._batteryPercentValue)
        valueText: root._batteryPercentText
        unitText: "%"
        noteText: Number.isFinite(root._batteryPercentValue) ? root._batteryVoltageText : qsTr("电池数据未上报")
        level: Number.isFinite(root._batteryPercentValue) ? root._batteryPercentValue / 100 : -1
        levelColor: root._batteryColor
    }

    KpiCard {
        x: 828
        y: root._margin
        iconSource: "/InstrumentValueIcons/location-current.svg"
        tint: Number.isFinite(root._gpsCountValue) ? BigScreenTheme.accent : BigScreenTheme.textWeak
        labelText: qsTr("卫星定位")
        valid: Number.isFinite(root._gpsCountValue)
        valueText: root._gpsCountText
        valueColor: (root._gpsCountValue < 6) ? BigScreenTheme.amber : BigScreenTheme.text
        unitText: qsTr("颗")
        noteText: root._gpsNoteText
    }

    KpiCard {
        x: 1031
        y: root._margin
        iconSource: "/InstrumentValueIcons/link.svg"
        tint: root._link.qualityValid ? root._linkQualityColor : BigScreenTheme.textWeak
        labelText: qsTr("数传链路")
        valid: root._link.qualityValid
        valueText: root._link.qualityValid ? root._link.qualityText : ""
        valueColor: root._linkQualityColor
        noteText: root._linkNoteText
        level: root._link.qualityValid ? root._link.qualityLevel : -1
        levelColor: root._linkQualityColor
    }

    KpiCard {
        x: 1234
        y: root._margin
        width: 190
        iconSource: "/InstrumentValueIcons/heart.svg"
        tint: root._healthState.color
        labelText: qsTr("系统健康")
        valid: root._vehicle !== null
        valueText: root._healthState.text
        valueColor: root._healthState.color
        noteText: root._healthState.note
    }

    // ============================================================== Row B
    // ============================================================ 飞行姿态
    BsPanel {
        id: attitudePanel

        x: root._margin
        y: 126
        width: 384
        height: 404 + root.extraHeight
        // 增量的 1/4 分给 2×2 指标单元（每行各得一半），其余成为姿态仪与指标网格之间的留白。
        readonly property real cellExtra: root.extraHeight * 0.25
        title: qsTr("飞行姿态")
        iconSource: "/InstrumentValueIcons/explore.svg"
        accentColor: BigScreenTheme.cardBorder
        bodyInset: 0

        headerTrailing: BsChip {
            text: root._attitudeChipText
            chipColor: root._attitudeChipColor
        }

        AttitudeIndicator {
            x: 20
            y: 9 + attitudePanel.cellExtra
            width: 176
            height: 176
            dataValid: root._attitudeValid
            rollDegrees: Number.isFinite(root._rollValue) ? root._rollValue : 0
            pitchDegrees: Number.isFinite(root._pitchValue) ? root._pitchValue : 0
            headingDegrees: Number.isFinite(root._headingValue) ? root._headingValue : 0
        }

        // 横滚 / 俯仰 / 航向
        Repeater {
            model: [
                { labelText: qsTr("横滚"),
                  valueText: Number.isFinite(root._rollValue) ? root._signedDecimal(root._rollValue, 1) : "" },
                { labelText: qsTr("俯仰"),
                  valueText: Number.isFinite(root._pitchValue) ? root._signedDecimal(root._pitchValue, 1) : "" },
                { labelText: qsTr("航向"),
                  valueText: Number.isFinite(root._headingValue) ? root._headingValue.toFixed(1) : "" }
            ]

            Item {
                id: readout

                required property var modelData
                required property int index

                x: 214
                y: 10 + readout.index * 58 + attitudePanel.cellExtra
                width: 150
                height: 52

                QGCLabel {
                    text: readout.modelData.labelText
                    color: BigScreenTheme.textSecondary
                    typographyRole: "secondary"
                }

                DashValue {
                    y: 18
                    valid: readout.modelData.valueText !== ""
                    valueText: readout.modelData.valueText
                    unitText: "°"
                }
            }
        }

        Rectangle {
            x: 16
            y: 198 + 2 * attitudePanel.cellExtra
            width: 352
            height: 1
            color: BigScreenTheme.divider
        }

        // 2×2 指标网格的分隔线
        Rectangle {
            x: 192
            y: 208 + 2 * attitudePanel.cellExtra
            width: 1
            height: 137 + 2 * attitudePanel.cellExtra
            color: BigScreenTheme.divider
        }

        Rectangle {
            x: 16
            y: 276 + 3 * attitudePanel.cellExtra
            width: 352
            height: 1
            color: BigScreenTheme.divider
        }

        Repeater {
            model: [
                { icon: "/InstrumentValueIcons/arrow-thick-up.svg", labelText: qsTr("高度"),
                  valueText: Number.isFinite(root._altitudeValue) ? root._altitudeValue.toFixed(1) : "",
                  unitText: qsTr("米") },
                { icon: "/InstrumentValueIcons/forward.svg", labelText: qsTr("水平速度"),
                  valueText: Number.isFinite(root._groundSpeedValue) ? root._groundSpeedValue.toFixed(1) : "",
                  unitText: qsTr("米/秒") },
                { icon: "/InstrumentValueIcons/swap.svg", labelText: qsTr("垂直速度"),
                  valueText: Number.isFinite(root._climbRateValue) ? root._signedDecimal(root._climbRateValue, 1) : "",
                  unitText: qsTr("米/秒") },
                { icon: "/InstrumentValueIcons/pin.svg", labelText: qsTr("距起飞点"),
                  valueText: Number.isFinite(root._distanceToHomeValue)
                             ? (root._distanceToHomeValue / 1000).toFixed(2) : "",
                  unitText: qsTr("公里") }
            ]

            MetricCell {
                required property var modelData
                required property int index

                x: (index % 2 === 0) ? 16 : 208
                y: 208 + 2 * attitudePanel.cellExtra + Math.floor(index / 2) * (68 + attitudePanel.cellExtra)
                height: 68 + attitudePanel.cellExtra
                iconSource: modelData.icon
                labelText: modelData.labelText
                valid: modelData.valueText !== ""
                valueText: modelData.valueText
                unitText: modelData.unitText
            }
        }
    }

    // ============================================================ 载具态势
    BsPanel {
        id: vehiclePanel

        x: 414
        y: 126
        width: 560
        height: 404 + root.extraHeight
        title: qsTr("载具态势")
        iconSource: "/InstrumentValueIcons/drone.svg"
        accentColor: BigScreenTheme.cardBorder
        bodyInset: 0

        headerTrailing: RowLayout {
            spacing: 6

            BsChip {
                Layout.alignment: Qt.AlignVCenter
                text: root._armedStateText
                chipColor: root._armedStateColor
            }

            BsChip {
                Layout.alignment: Qt.AlignVCenter
                visible: root._flightModeChipText !== ""
                text: root._flightModeChipText
                chipColor: BigScreenTheme.accent
            }
        }

        Rectangle {
            id: heroFrame
            x: 16
            y: 3
            width: vehiclePanel.width - 32
            height: 206 + root.extraHeight
            radius: BigScreenTheme.smallRadius
            // 与 hero_drone.png 边缘同色，等比缩放留下的两侧/上下留白不再显眼。
            color: "#021A21"
            clip: true
            border.width: 1
            border.color: BigScreenTheme.borderSoft

            // 取景框更高时（窗口高于 16:9）用裁切铺满整格；接近设计稿比例时保持完整构图。
            readonly property bool fillArtwork: height / width > 0.6

            Image {
                anchors.fill: parent
                anchors.margins: 2
                source: "/qmlimages/BigScreen/hero_drone.png"
                fillMode: heroFrame.fillArtwork ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                smooth: true
            }
        }

        // 载具信息条：位置与电源细节，KPI 行没有展开的字段。
        Rectangle {
            x: 16
            y: 217 + root.extraHeight
            width: 528
            height: 40
            radius: 6
            color: "#021A22"
        }

        Repeater {
            model: root._vehicleInfo

            Item {
                id: infoCell

                required property var modelData
                required property int index

                x: 16 + infoCell.index * 132
                y: 217 + root.extraHeight
                width: 132
                height: 40

                Rectangle {
                    visible: infoCell.index > 0
                    x: 0
                    y: 10
                    width: 1
                    height: 20
                    color: BigScreenTheme.border
                }

                QGCLabel {
                    x: 0
                    y: 4
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: infoCell.modelData.label
                    color: BigScreenTheme.textWeak
                    typographyRole: "caption"
                }

                QGCLabel {
                    x: 0
                    y: 19
                    width: infoCell.width
                    horizontalAlignment: Text.AlignHCenter
                    text: infoCell.modelData.valid ? infoCell.modelData.value : "—"
                    color: infoCell.modelData.valid ? BigScreenTheme.text : BigScreenTheme.textDisabled
                    typographyRole: "compact-body"
                    font.family: ScreenTools.fixedFontFamily
                    elide: Text.ElideRight
                }
            }
        }

        // 执行任务与返航复用已有的确认流程。
        BsButton {
            x: 16
            y: 289 + root.extraHeight
            width: 168
            height: 46
            primary: true
            iconSource: "/InstrumentValueIcons/play.svg"
            label: qsTr("执行任务")
            enabled: root._vehicle !== null && root._connected
            onClicked: root._commandStartMission()
        }

        BsButton {
            x: 196
            y: 289 + root.extraHeight
            width: 168
            height: 46
            iconSource: "/InstrumentValueIcons/map.svg"
            label: qsTr("航点规划")
            onClicked: root._openPlanView()
        }

        BsButton {
            x: 376
            y: 289 + root.extraHeight
            width: 168
            height: 46
            iconSource: "/InstrumentValueIcons/home.svg"
            label: qsTr("一键返航")
            enabled: root._vehicle !== null && root._connected
            onClicked: root._commandReturn()
        }

    }

    // ============================================================ 任务航线
    BsPanel {
        id: missionPanel

        x: 988
        y: 126
        width: 436
        height: 404 + root.extraHeight
        title: qsTr("任务航线")
        iconSource: "/InstrumentValueIcons/map.svg"
        accentColor: BigScreenTheme.cardBorder
        bodyInset: 0

        headerTrailing: RowLayout {
            spacing: 6

            BsChip {
                Layout.alignment: Qt.AlignVCenter
                visible: root._task.hasMission
                text: qsTr("%1 航点").arg(root._task.waypointCount)
                chipColor: BigScreenTheme.textSecondary
            }

            BsChip {
                Layout.alignment: Qt.AlignVCenter
                text: root._task.stateText
                chipColor: root._task.stateColor
            }
        }

        // 航线图：北向上、等距圆柱投影、按计划范围自适应；网格、参考环与比例尺都按
        // 真实的像素/米比例绘制，航线与航点来自规划视图的任务控制器。
        Item {
            id: routeMap

            x: 12
            y: 3
            width: 412
            height: 216 + root.extraHeight

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: "#02141B"
                border.width: 1
                border.color: BigScreenTheme.borderSoft
            }

            Canvas {
                id: routeCanvas

                anchors.fill: parent

                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d")
                    if (!ctx) return
                    ctx.clearRect(0, 0, width, height)
                    const layout = root._routeLayout
                    const mapWidth = width
                    const mapHeight = height
                    const radius = 8

                    ctx.save()
                    ctx.beginPath()
                    ctx.moveTo(radius, 0.5)
                    ctx.lineTo(mapWidth - radius, 0.5)
                    ctx.arcTo(mapWidth - 0.5, 0.5, mapWidth - 0.5, radius + 0.5, radius)
                    ctx.lineTo(mapWidth - 0.5, mapHeight - radius)
                    ctx.arcTo(mapWidth - 0.5, mapHeight - 0.5, mapWidth - radius, mapHeight - 0.5, radius)
                    ctx.lineTo(radius, mapHeight - 0.5)
                    ctx.arcTo(0.5, mapHeight - 0.5, 0.5, mapHeight - radius, radius)
                    ctx.lineTo(0.5, radius)
                    ctx.arcTo(0.5, 0.5, radius, 0.5, radius)
                    ctx.closePath()
                    ctx.clip()

                    // 坐标网格
                    ctx.strokeStyle = "rgba(90, 190, 205, 0.07)"
                    ctx.lineWidth = 1
                    ctx.beginPath()
                    for (let gridX = 34; gridX < mapWidth; gridX += 34) {
                        ctx.moveTo(gridX + 0.5, 0)
                        ctx.lineTo(gridX + 0.5, mapHeight)
                    }
                    for (let gridY = 34; gridY < mapHeight; gridY += 34) {
                        ctx.moveTo(0, gridY + 0.5)
                        ctx.lineTo(mapWidth, gridY + 0.5)
                    }
                    ctx.stroke()

                    if (layout.hasRoute) {
                        const points = layout.points

                        // 以起飞点为圆心的等距参考环
                        const ringMeters = root._niceLength(84 / layout.scale)
                        ctx.strokeStyle = "rgba(90, 190, 205, 0.16)"
                        ctx.lineWidth = 1
                        for (let ring = 1; ring <= 3; ++ring) {
                            ctx.beginPath()
                            ctx.arc(layout.home.x, layout.home.y, ringMeters * layout.scale * ring, 0, Math.PI * 2)
                            ctx.stroke()
                        }

                        // 航线：已完成段实线绿，当前段高亮，未飞段虚线
                        for (let segment = 0; segment < points.length - 1; ++segment) {
                            const done = segment < layout.doneCount
                            const active = segment === layout.activeIndex
                            ctx.beginPath()
                            ctx.moveTo(points[segment].x, points[segment].y)
                            ctx.lineTo(points[segment + 1].x, points[segment + 1].y)
                            ctx.setLineDash(done || active ? [] : [7, 5])
                            ctx.lineWidth = active ? 2.5 : 2
                            ctx.strokeStyle = done ? "rgba(63, 224, 143, 0.55)"
                                         : active ? "#7CF8FF" : "rgba(35, 224, 230, 0.7)"
                            if (active) {
                                ctx.shadowColor = "#23E0E6"
                                ctx.shadowBlur = 8
                            }
                            ctx.stroke()
                            ctx.shadowBlur = 0
                        }
                        ctx.setLineDash([])

                        // 比例尺
                        const barMeters = root._niceLength(80 / layout.scale)
                        const barPixels = barMeters * layout.scale
                        const barX = 16
                        const barY = mapHeight - 18
                        ctx.strokeStyle = "rgba(169, 205, 214, 0.85)"
                        ctx.lineWidth = 1
                        ctx.beginPath()
                        ctx.moveTo(barX + 0.5, barY - 5)
                        ctx.lineTo(barX + 0.5, barY + 0.5)
                        ctx.lineTo(barX + barPixels + 0.5, barY + 0.5)
                        ctx.lineTo(barX + barPixels + 0.5, barY - 5)
                        ctx.stroke()
                    }

                    ctx.restore()
                }
            }

            // 北向指示
            QGCColoredImage {
                x: routeMap.width - 26
                y: 9
                width: 12
                height: 12
                source: "/InstrumentValueIcons/arrow-thick-up.svg"
                color: BigScreenTheme.textSecondary
                sourceSize.height: 12
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                x: routeMap.width - 26
                y: 22
                text: qsTr("N")
                color: BigScreenTheme.textSecondary
                typographyRole: "caption"
            }

            // 起飞点
            Item {
                visible: root._routeLayout.hasRoute
                x: root._routeLayout.home ? root._routeLayout.home.x - 6 : 0
                y: root._routeLayout.home ? root._routeLayout.home.y - 6 : 0
                width: 12
                height: 12

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: BigScreenTheme.green
                    border.width: 2
                    border.color: Qt.rgba(1, 1, 1, 0.85)
                }

                QGCLabel {
                    x: (root._routeLayout.home && root._routeLayout.home.x > routeMap.width - 74)
                       ? -46 : 16
                    y: -2
                    text: qsTr("起飞点")
                    color: BigScreenTheme.green
                    typographyRole: "caption"
                }
            }

            // 航点（编号圆点，当前航点高亮）
            Repeater {
                model: root._routeLayout.markers

                Item {
                    id: waypointMarker

                    required property var modelData

                    x: modelData.x - 10
                    y: modelData.y - 10
                    width: 20
                    height: 20

                    Rectangle {
                        anchors.centerIn: parent
                        width: 30
                        height: 30
                        radius: 15
                        visible: waypointMarker.modelData.current
                        color: "transparent"
                        border.width: 2
                        border.color: Qt.rgba(0.49, 0.97, 1.0, 0.35)
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: waypointMarker.modelData.current ? BigScreenTheme.accentBright : "#06323C"
                        border.width: waypointMarker.modelData.current ? 2 : 1.5
                        border.color: waypointMarker.modelData.current ? "#FFFFFF" : BigScreenTheme.accent
                    }

                    QGCLabel {
                        anchors.centerIn: parent
                        text: waypointMarker.modelData.number
                        color: waypointMarker.modelData.current ? BigScreenTheme.textOnAccent : BigScreenTheme.text
                        typographyRole: "caption"
                        font.weight: ScreenTools.strongFontWeight
                    }

                    QGCLabel {
                        visible: waypointMarker.modelData.current
                        x: (waypointMarker.modelData.x > routeMap.width - 84) ? -66 : 26
                        y: 3
                        text: qsTr("航点%1 · 当前").arg(waypointMarker.modelData.number)
                        color: BigScreenTheme.accentBright
                        typographyRole: "caption"
                    }
                }
            }

            // 载具当前位置（远离航线、落在图区外时不绘制）
            Item {
                visible: root._routeLayout.vehicle !== null
                x: root._routeLayout.vehicle ? root._routeLayout.vehicle.x - 11 : 0
                y: root._routeLayout.vehicle ? root._routeLayout.vehicle.y - 11 : 0
                width: 22
                height: 22

                Rectangle {
                    anchors.fill: parent
                    radius: 11
                    color: Qt.rgba(0.32, 0.66, 1.0, 0.24)
                    border.width: 1.5
                    border.color: BigScreenTheme.blue
                }

                QGCColoredImage {
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    source: "/InstrumentValueIcons/airplane.svg"
                    color: "#FFFFFF"
                    sourceSize.height: 14
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    x: (root._routeLayout.vehicle && root._routeLayout.vehicle.x > routeMap.width - 62)
                       ? -40 : 16
                    y: 4
                    text: qsTr("载具")
                    color: BigScreenTheme.blue
                    typographyRole: "caption"
                }
            }

            // 比例尺文字
            QGCLabel {
                visible: root._routeLayout.hasRoute
                x: 16
                y: routeMap.height - 32
                text: {
                    const meters = root._niceLength(80 / root._routeLayout.scale)
                    return meters >= 1000 ? (meters / 1000) + qsTr(" 公里") : (meters + qsTr(" 米"))
                }
                color: BigScreenTheme.textSecondary
                typographyRole: "caption"
            }

            // 空态：没有任务时明确说明，并提供进入规划视图的入口
            Column {
                visible: !root._routeLayout.hasRoute
                anchors.centerIn: parent
                spacing: 7

                QGCColoredImage {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 38
                    height: 38
                    source: "/InstrumentValueIcons/map.svg"
                    color: BigScreenTheme.textDisabled
                    sourceSize.height: 38
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root._task.hasMission ? qsTr("任务航点缺少有效坐标") : qsTr("尚未规划任务")
                    color: BigScreenTheme.text
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.emphasisFontWeight
                }

                QGCLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !root._task.hasMission
                    text: qsTr("在航线规划视图创建航点任务后，此处显示航线与进度")
                    color: BigScreenTheme.textWeak
                    typographyRole: "caption"
                }

                Item { width: 1; height: 2 }

                BsButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !root._task.hasMission
                    width: 96
                    height: 30
                    iconSource: "/InstrumentValueIcons/map.svg"
                    label: qsTr("去规划")
                    onClicked: root._openPlanView()
                }
            }
        }

        // 任务进度（按当前航点推算的飞行进度，不是计划同步进度）
        QGCLabel {
            x: 16
            y: 231 + root.extraHeight
            text: qsTr("任务进度")
            color: BigScreenTheme.textSecondary
            typographyRole: "secondary"
        }

        QGCLabel {
            x: 200
            y: 228 + root.extraHeight
            width: 220
            horizontalAlignment: Text.AlignRight
            text: root._task.hasMission
                  ? (root._task.currentWaypointNumber + " / " + root._task.waypointCount + " · "
                     + Math.round(root._task.progressPct) + "%")
                  : "—"
            color: root._task.hasMission ? BigScreenTheme.text : BigScreenTheme.textDisabled
            typographyRole: "body-emphasis"
            font.family: ScreenTools.fixedFontFamily
        }

        BsBar {
            x: 16
            y: 251 + root.extraHeight
            width: 404
            height: 6
            barHeight: 6
            glow: false
            value: root._task.hasMission ? root._task.progressPct / 100 : 0
            fillColor: root._task.stateColor
        }

        Repeater {
            model: root._missionStats

            Item {
                id: statCell

                required property var modelData
                required property int index

                x: 12 + statCell.index * 103
                y: 271 + root.extraHeight
                width: 103
                height: 62

                Rectangle {
                    visible: statCell.index > 0
                    y: 2
                    width: 1
                    height: 44
                    color: BigScreenTheme.divider
                }

                QGCLabel {
                    x: 14
                    text: statCell.modelData.label
                    color: BigScreenTheme.textWeak
                    typographyRole: "caption"
                }

                QGCLabel {
                    x: 14
                    y: 18
                    width: statCell.width - 22
                    text: statCell.modelData.valid ? statCell.modelData.value : "—"
                    color: statCell.modelData.valid ? BigScreenTheme.text : BigScreenTheme.textDisabled
                    typographyRole: "body-emphasis"
                    font.family: ScreenTools.fixedFontFamily
                    elide: Text.ElideRight
                }
            }
        }
    }

    // ============================================================== Row C
    // ============================================================ 飞行准备
    BsPanel {
        id: preparePanel

        x: root._margin
        y: 544 + root.extraHeight
        width: 428
        height: 229
        title: qsTr("飞行准备")
        iconSource: "/InstrumentValueIcons/checkmark-outline.svg"
        accentColor: BigScreenTheme.cardBorder
        bodyInset: 0

        headerTrailing: QGCLabel {
            text: qsTr("点击进入 ›")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }

        Repeater {
            model: root._prepareEntries

            Item {
                id: entry

                required property var modelData
                required property int index

                x: 6
                y: 1 + entry.index * 44
                width: parent.width - 12
                height: 44

                Rectangle {
                    visible: entry.index > 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: BigScreenTheme.divider
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: entryMouse.containsMouse ? BigScreenTheme.rowAlt : "transparent"
                }

                Rectangle {
                    id: entryIconTile

                    x: 8
                    y: 9
                    width: 26
                    height: 26
                    radius: 6
                    color: Qt.rgba(0.14, 0.88, 0.90, entryMouse.containsMouse ? 0.20 : 0.12)
                    border.width: 1
                    border.color: Qt.rgba(0.14, 0.88, 0.90, 0.32)

                    QGCColoredImage {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        source: entry.modelData.icon
                        color: BigScreenTheme.accent
                        sourceSize.height: 15
                        fillMode: Image.PreserveAspectFit
                    }
                }

                QGCLabel {
                    x: 44
                    y: 3
                    text: entry.modelData.title
                    color: BigScreenTheme.text
                    typographyRole: "body-emphasis"
                }

                QGCLabel {
                    x: 44
                    y: 23
                    width: entry.width - 44 - (entryChip.visible ? entryChip.width + 8 : 0) - 30
                    text: entry.modelData.desc
                    color: BigScreenTheme.textWeak
                    typographyRole: "caption"
                    elide: Text.ElideRight
                }

                BsChip {
                    id: entryChip

                    anchors.right: entryChevron.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    visible: entry.modelData.chipText !== ""
                    text: entry.modelData.chipText
                    chipColor: entry.modelData.chipColor
                }

                QGCColoredImage {
                    id: entryChevron

                    x: entry.width - 22
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    height: 12
                    source: "/InstrumentValueIcons/cheveron-right.svg"
                    color: entryMouse.containsMouse ? BigScreenTheme.accentBright : BigScreenTheme.textWeak
                    sourceSize.height: 12
                    fillMode: Image.PreserveAspectFit
                }

                MouseArea {
                    id: entryMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._openPrepare(entry.modelData.page)
                }
            }
        }
    }

    // ============================================================ 系统健康
    BsPanel {
        id: healthPanel

        x: 458
        y: 544 + root.extraHeight
        width: 320
        height: 229
        title: qsTr("系统健康")
        iconSource: "/InstrumentValueIcons/heart.svg"
        accentColor: BigScreenTheme.cardBorder
        bodyInset: 0

        headerTrailing: BsChip {
            text: root._healthState.text
            chipColor: root._healthState.color
        }

        Repeater {
            model: root._healthRows

            Item {
                id: healthRow

                required property var modelData
                required property int index

                x: 4
                y: 2 + healthRow.index * 35
                width: parent.width - 8
                height: 35

                Rectangle {
                    visible: healthRow.index > 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: BigScreenTheme.divider
                }

                Rectangle {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 8
                    radius: 4
                    color: root._familyStatusColor(healthRow.modelData.statusText)
                }

                QGCLabel {
                    x: 26
                    anchors.verticalCenter: parent.verticalCenter
                    text: healthRow.modelData.name
                    color: BigScreenTheme.text
                    typographyRole: "body"
                }

                QGCLabel {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: healthRow.modelData.statusText
                    color: root._familyStatusColor(healthRow.modelData.statusText)
                    typographyRole: "body-emphasis"
                }
            }
        }
    }

    // ============================================================ 告警事件
    BsPanel {
        id: alertPanel

        x: 792
        y: 544 + root.extraHeight
        width: 632
        height: 229
        title: qsTr("告警事件")
        iconSource: "/InstrumentValueIcons/notifications-outline.svg"
        accentColor: BigScreenTheme.cardBorder
        bodyInset: 0

        headerTrailing: BsButton {
            visible: root._eventRowsAll.length > 0
            compact: true
            width: 86
            height: 28
            label: qsTr("查看全部")
            onClicked: eventPopup.open()
        }

        QGCLabel {
            x: 48
            y: 3
            text: qsTr("时间")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }

        QGCLabel {
            x: 144
            y: 3
            text: qsTr("事件")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }

        QGCLabel {
            x: 528
            y: 3
            width: 84
            horizontalAlignment: Text.AlignRight
            text: qsTr("级别")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }

        Repeater {
            model: root._alertRows

            AlertRow {
                required property var modelData
                required property int index

                x: 8
                y: 23 + index * 48
                width: parent.width - 16
                height: 48
                severityColor: modelData.severityColor
                severityIcon: modelData.severityIcon
                timeText: modelData.timeText
                reasonText: modelData.reasonText
                severityText: modelData.severityText
                shaded: index % 2 === 1
            }
        }

        // 空态
        Row {
            id: alertEmpty

            visible: root._alertRows.length === 0
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 2
            spacing: 14

            QGCColoredImage {
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                height: 34
                source: "/InstrumentValueIcons/notifications-outline.svg"
                color: BigScreenTheme.textDisabled
                sourceSize.height: 34
                fillMode: Image.PreserveAspectFit
            }

            Column {
                id: alertEmptyText
                spacing: 5

                QGCLabel {
                    text: root._alertEmptyTitle
                    color: BigScreenTheme.text
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.emphasisFontWeight
                }

                QGCLabel {
                    text: root._alertEmptyCaption
                    color: BigScreenTheme.textWeak
                    typographyRole: "caption"
                }
            }
        }
    }

    // --------------------------------------------------------------- inline
    /// 关键指标卡：图标色块 + 标签 + 主数值，右下角小字说明。
    /// `valid` 为 false 时数值位置显示短横线，边框减淡，说明文字解释原因。
    component KpiCard: Rectangle {
        id: kpi

        property string iconSource: ""
        property color tint: BigScreenTheme.accent
        property string labelText: ""
        property string valueText: ""
        property color valueColor: BigScreenTheme.text
        property string unitText: ""
        property string noteText: ""
        property bool valid: true
        /// 0..1 时在卡片底边绘制进度线；负值不绘制。
        property real level: -1
        property color levelColor: BigScreenTheme.accent

        width: 189
        height: 96
        radius: BigScreenTheme.panelRadius
        border.width: 1
        border.color: kpi.valid ? BigScreenTheme.cardBorder : BigScreenTheme.border
        gradient: Gradient {
            GradientStop { position: 0.0; color: BigScreenTheme.panelTop }
            GradientStop { position: 1.0; color: BigScreenTheme.panelBottom }
        }

        Rectangle {
            id: kpiTile

            x: 14
            y: 13
            width: 32
            height: 32
            radius: 8
            color: Qt.rgba(kpi.tint.r, kpi.tint.g, kpi.tint.b, kpi.valid ? 0.16 : 0.10)
            border.width: 1
            border.color: Qt.rgba(kpi.tint.r, kpi.tint.g, kpi.tint.b, kpi.valid ? 0.45 : 0.25)

            QGCColoredImage {
                anchors.centerIn: parent
                width: 18
                height: 18
                source: kpi.iconSource
                color: kpi.valid ? kpi.tint : BigScreenTheme.textWeak
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }
        }

        QGCLabel {
            x: 56
            anchors.verticalCenter: kpiTile.verticalCenter
            text: kpi.labelText
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
        }

        Item {
            id: kpiValue

            x: 14
            y: 46
            width: kpi.width - 28
            height: 38

            QGCLabel {
                id: kpiValueLabel

                text: kpi.valid ? kpi.valueText : "—"
                // 长文案（例如固件模式名）逐级降字号，保证不溢出卡片
                typographyRole: kpi.valueText.length > 7 ? "subtitle"
                                   : (kpi.valueText.length > 4 ? "metric" : "hero")
                color: kpi.valid ? kpi.valueColor : BigScreenTheme.textDisabled
                elide: Text.ElideRight
                width: Math.min(implicitWidth, kpiValue.width)
            }

            QGCLabel {
                id: kpiUnitLabel

                anchors.left: kpiValueLabel.right
                anchors.leftMargin: 3
                anchors.baseline: kpiValueLabel.baseline
                visible: kpi.valid && kpi.unitText !== ""
                text: kpi.unitText
                color: kpi.valueColor
                typographyRole: "subtitle"
                font.weight: ScreenTools.emphasisFontWeight
            }

            // 右下角说明。基线锚点只能指向同级或父级项，所以本标签与数值同放在 kpiValue 内。
            QGCLabel {
                id: kpiNote

                anchors.right: parent.right
                anchors.baseline: kpiValueLabel.baseline
                // 说明只在放得下时显示，绝不与数值重叠
                visible: kpi.noteText !== ""
                     && (kpiValue.width - kpiValueLabel.width
                         - (kpiUnitLabel.visible ? kpiUnitLabel.width + 3 : 0)) >= kpiNote.implicitWidth + 10
                text: kpi.noteText
                color: kpi.valid ? BigScreenTheme.textWeak : BigScreenTheme.textSecondary
                typographyRole: "caption"
            }
        }

        Rectangle {
            visible: kpi.level >= 0
            x: 14
            y: parent.height - 9
            width: parent.width - 28
            height: 3
            radius: 1.5
            color: BigScreenTheme.track

            Rectangle {
                width: Math.max(0, Math.min(1, kpi.level)) * parent.width
                height: parent.height
                radius: parent.radius
                color: kpi.levelColor
            }
        }
    }

    /// 数值读数：有效时「数值 + 小号单位」，无效时「短横线 + 未上报」。
    component DashValue: Item {
        id: dashValue

        property bool valid: true
        property string valueText: ""
        property string unitText: ""
        property color valueColor: BigScreenTheme.text

        QGCLabel {
            id: dashValueLabel

            text: dashValue.valid ? dashValue.valueText : "—"
            color: dashValue.valid ? dashValue.valueColor : BigScreenTheme.textDisabled
            typographyRole: "metric"
            font.family: ScreenTools.fixedFontFamily
        }

        QGCLabel {
            anchors.left: dashValueLabel.right
            anchors.leftMargin: 1
            anchors.baseline: dashValueLabel.baseline
            visible: dashValue.valid && dashValue.unitText !== ""
            text: dashValue.unitText
            color: BigScreenTheme.textSecondary
            typographyRole: "caption"
        }

        QGCLabel {
            anchors.left: dashValueLabel.right
            anchors.leftMargin: 6
            anchors.baseline: dashValueLabel.baseline
            visible: !dashValue.valid
            text: qsTr("未上报")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }
    }

    /// 姿态卡底部 2×2 指标单元。
    component MetricCell: Item {
        id: cell

        property string iconSource: ""
        property string labelText: ""
        property bool valid: true
        property string valueText: ""
        property string unitText: ""

        width: 168
        height: 68
        // 单元随窗口变高时内容块垂直居中（设计高度下 pad = 0，位置与设计稿一致）。
        readonly property real pad: (height - 68) / 2

        QGCColoredImage {
            x: 0
            y: 3 + cell.pad
            width: 14
            height: 14
            source: cell.iconSource
            color: BigScreenTheme.textSecondary
            sourceSize.height: 14
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            x: 20
            y: cell.pad
            text: cell.labelText
            color: BigScreenTheme.textSecondary
            typographyRole: "secondary"
        }

        QGCLabel {
            id: cellValueLabel

            x: 0
            y: 21 + cell.pad
            text: cell.valid ? cell.valueText : "—"
            color: cell.valid ? BigScreenTheme.text : BigScreenTheme.textDisabled
            typographyRole: "metric"
            font.family: ScreenTools.fixedFontFamily
        }

        QGCLabel {
            anchors.left: cellValueLabel.right
            anchors.leftMargin: 4
            anchors.baseline: cellValueLabel.baseline
            visible: cell.valid && cell.unitText !== ""
            text: cell.unitText
            color: BigScreenTheme.textSecondary
            typographyRole: "caption"
        }

        QGCLabel {
            anchors.left: cellValueLabel.right
            anchors.leftMargin: 6
            anchors.baseline: cellValueLabel.baseline
            visible: !cell.valid
            text: qsTr("未上报")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }
    }

    /// 飞行姿态仪（蓝色天空 / 土黄地面 / 白色地平线与刻度）。
    /// 遥测无效时改用中性灰绘制并标注「未上报」，不把无数据画成水平姿态。
    component AttitudeIndicator: Item {
        id: instrument

        property real rollDegrees: 0
        property real pitchDegrees: 0
        property real headingDegrees: 0
        property bool dataValid: true

        onRollDegreesChanged: instrumentCanvas.requestPaint()
        onPitchDegreesChanged: instrumentCanvas.requestPaint()
        onHeadingDegreesChanged: instrumentCanvas.requestPaint()
        onDataValidChanged: instrumentCanvas.requestPaint()

        Canvas {
            id: instrumentCanvas
            anchors.fill: parent

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                if (!ctx) return
                ctx.clearRect(0, 0, width, height)
                const centerX = width / 2
                const centerY = height / 2
                const outerRadius = Math.min(width, height) / 2 - 3
                const ballRadius = outerRadius - 22
                const rollRadians = instrument.rollDegrees * Math.PI / 180
                const pitchOffset = Math.max(-45, Math.min(45, instrument.pitchDegrees)) * 1.4
                const lineColor = instrument.dataValid ? Qt.rgba(1, 1, 1, 0.9) : Qt.rgba(0.44, 0.60, 0.64, 0.7)
                const symbolColor = instrument.dataValid ? "#FFFFFF" : "#6F9AA4"

                // 外圈刻度盘
                ctx.beginPath()
                ctx.arc(centerX, centerY, outerRadius, 0, Math.PI * 2)
                ctx.fillStyle = "#062028"
                ctx.fill()
                ctx.lineWidth = 1.5
                ctx.strokeStyle = Qt.rgba(0.11, 0.42, 0.47, 0.85)
                ctx.stroke()

                // 外圈亮青色描边
                ctx.beginPath()
                ctx.arc(centerX, centerY, outerRadius - 8, 0, Math.PI * 2)
                ctx.lineWidth = 2
                ctx.strokeStyle = Qt.rgba(0.14, 0.78, 0.81, 0.6)
                ctx.stroke()

                ctx.save()
                ctx.translate(centerX, centerY)
                for (let tick = 0; tick < 36; ++tick) {
                    const angle = tick * Math.PI / 18
                    const majorTick = (tick % 3) === 0
                    const outer = outerRadius - 8
                    const inner = outer - (majorTick ? 10 : 5)
                    ctx.beginPath()
                    ctx.moveTo(Math.sin(angle) * inner, -Math.cos(angle) * inner)
                    ctx.lineTo(Math.sin(angle) * outer, -Math.cos(angle) * outer)
                    ctx.lineWidth = majorTick ? 2 : 1
                    ctx.strokeStyle = majorTick ? Qt.rgba(0.55, 0.95, 1.0, 0.9)
                                                : Qt.rgba(0.32, 0.66, 0.72, 0.75)
                    ctx.stroke()
                }
                ctx.restore()

                // 天空 / 地面球体（随滚转与俯仰）
                ctx.save()
                ctx.beginPath()
                ctx.arc(centerX, centerY, ballRadius, 0, Math.PI * 2)
                ctx.clip()
                ctx.translate(centerX, centerY + pitchOffset)
                ctx.rotate(rollRadians)

                const skyGradient = ctx.createLinearGradient(0, -ballRadius, 0, 0)
                if (instrument.dataValid) {
                    skyGradient.addColorStop(0, "#1E7FD0")
                    skyGradient.addColorStop(1, "#5CBAF0")
                } else {
                    skyGradient.addColorStop(0, "#12303C")
                    skyGradient.addColorStop(1, "#1B4453")
                }
                ctx.fillStyle = skyGradient
                ctx.fillRect(-ballRadius * 2, -ballRadius * 2, ballRadius * 4, ballRadius * 2)

                const groundGradient = ctx.createLinearGradient(0, 0, 0, ballRadius)
                if (instrument.dataValid) {
                    groundGradient.addColorStop(0, "#B9731F")
                    groundGradient.addColorStop(1, "#8A5314")
                } else {
                    groundGradient.addColorStop(0, "#0B2A34")
                    groundGradient.addColorStop(1, "#071E26")
                }
                ctx.fillStyle = groundGradient
                ctx.fillRect(-ballRadius * 2, 0, ballRadius * 4, ballRadius * 2)

                // 俯仰刻度梯
                ctx.lineWidth = 1.5
                ctx.strokeStyle = lineColor
                ctx.fillStyle = instrument.dataValid ? Qt.rgba(1, 1, 1, 0.95) : Qt.rgba(0.44, 0.60, 0.64, 0.8)
                ctx.font = Math.round(ballRadius * 0.17) + "px \"" + ScreenTools.normalFontFamily + "\""
                ctx.textAlign = "center"
                ctx.textBaseline = "middle"
                for (let pitch = -30; pitch <= 30; pitch += 10) {
                    const pitchY = -pitch * 1.4
                    const lineWidth = (pitch % 20 === 0) ? ballRadius * 0.92 : ballRadius * 0.5
                    if (pitch !== 0) {
                        ctx.beginPath()
                        ctx.moveTo(-lineWidth / 2, pitchY)
                        ctx.lineTo(-lineWidth / 6, pitchY)
                        ctx.moveTo(lineWidth / 6, pitchY)
                        ctx.lineTo(lineWidth / 2, pitchY)
                        ctx.stroke()
                        if (pitch !== 30 && pitch !== -30) {
                            const label = (pitch < 0 ? "-" : "") + String(Math.abs(pitch))
                            ctx.fillText(label, -lineWidth / 2 - ballRadius * 0.15, pitchY)
                            ctx.fillText(label, lineWidth / 2 + ballRadius * 0.15, pitchY)
                        }
                    }
                }

                // 地平线
                ctx.shadowColor = instrument.dataValid ? "#FFFFFF" : "transparent"
                ctx.shadowBlur = instrument.dataValid ? 6 : 0
                ctx.beginPath()
                ctx.moveTo(-ballRadius * 2, 0)
                ctx.lineTo(ballRadius * 2, 0)
                ctx.lineWidth = 3
                ctx.strokeStyle = instrument.dataValid ? "#FFFFFF" : Qt.rgba(0.44, 0.60, 0.64, 0.8)
                ctx.stroke()
                ctx.shadowBlur = 0
                ctx.restore()

                // 球体亮边
                ctx.beginPath()
                ctx.arc(centerX, centerY, ballRadius + 1, 0, Math.PI * 2)
                ctx.lineWidth = 2
                ctx.strokeStyle = Qt.rgba(0.14, 0.78, 0.81, 0.5)
                ctx.stroke()

                // 顶部弧形滚转刻度
                ctx.save()
                ctx.translate(centerX, centerY)
                ctx.font = Math.round(ballRadius * 0.13) + "px \"" + ScreenTools.normalFontFamily + "\""
                ctx.textAlign = "center"
                ctx.textBaseline = "middle"
                const scaleRadius = ballRadius * 0.72
                for (let step = -6; step <= 6; ++step) {
                    const angle = step * 10 * Math.PI / 180
                    const major = (step % 2) === 0
                    ctx.beginPath()
                    ctx.moveTo(Math.sin(angle) * (scaleRadius - (major ? 6 : 3)),
                               -Math.cos(angle) * (scaleRadius - (major ? 6 : 3)))
                    ctx.lineTo(Math.sin(angle) * scaleRadius, -Math.cos(angle) * scaleRadius)
                    ctx.lineWidth = major ? 1.6 : 1
                    ctx.strokeStyle = Qt.rgba(1, 1, 1, major ? 0.95 : 0.6)
                    ctx.stroke()
                }
                ctx.restore()

                // 顶部固定航向三角
                ctx.save()
                ctx.translate(centerX, centerY)
                ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.75)
                ctx.lineWidth = 1.5
                ctx.beginPath()
                ctx.moveTo(0, -ballRadius - 5)
                ctx.lineTo(-6, -ballRadius - 13)
                ctx.lineTo(6, -ballRadius - 13)
                ctx.closePath()
                ctx.fillStyle = "#FFFFFF"
                ctx.fill()
                ctx.restore()

                // 中心飞机符号
                ctx.save()
                ctx.translate(centerX, centerY)
                ctx.fillStyle = symbolColor
                ctx.beginPath()
                ctx.moveTo(-24, 0)
                ctx.lineTo(-8, -2)
                ctx.lineTo(-4, -6)
                ctx.lineTo(4, -6)
                ctx.lineTo(8, -2)
                ctx.lineTo(24, 0)
                ctx.lineTo(24, 3)
                ctx.lineTo(8, 2)
                ctx.lineTo(4, 7)
                ctx.lineTo(-4, 7)
                ctx.lineTo(-8, 2)
                ctx.lineTo(-24, 3)
                ctx.closePath()
                ctx.fill()
                ctx.restore()
            }
        }

        QGCLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height / 2 + 16
            visible: !instrument.dataValid
            text: qsTr("姿态未上报")
            color: BigScreenTheme.textSecondary
            typographyRole: "caption"
        }
    }

    /// 告警事件行：严重度图标 | 时间 | 事件 | 级别。
    component AlertRow: Item {
        id: alertRow

        property color severityColor: BigScreenTheme.amber
        property string severityIcon: ""
        property string timeText: ""
        property string reasonText: ""
        property string severityText: ""
        property bool shaded: false

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: alertRow.shaded ? Qt.rgba(0.008, 0.13, 0.165, 0.55) : "transparent"
        }

        // 左侧严重度色条
        Rectangle {
            x: 0
            y: 12
            width: 3
            height: alertRow.height - 24
            radius: 1.5
            color: alertRow.severityColor
        }

        QGCColoredImage {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            source: alertRow.severityIcon
            color: alertRow.severityColor
            sourceSize.height: 18
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            x: 40
            width: 92
            anchors.verticalCenter: parent.verticalCenter
            text: alertRow.timeText
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
            font.family: ScreenTools.fixedFontFamily
        }

        QGCLabel {
            x: 136
            width: alertRow.width - 136 - 96 - 12
            anchors.verticalCenter: parent.verticalCenter
            text: alertRow.reasonText
            color: BigScreenTheme.text
            typographyRole: "body-emphasis"
            elide: Text.ElideRight
        }

        QGCLabel {
            x: alertRow.width - 96
            width: 84
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: alertRow.severityText
            color: alertRow.severityColor
            typographyRole: "body-emphasis"
        }
    }

    // ------------------------------------------- 告警事件详情（真实 FCU_EVENT）
    /// 事件条目全部来自 FlightTelemetryFactGroup.recentEvents（固件 FCU_EVENT），
    /// 点击「查看全部」打开本弹窗，展示完整的最近事件历史（含地面站接收序号）。
    readonly property var _eventRowsAll: {
        const rows = []
        const events = _telemetry ? _telemetry.recentEvents : null
        if (!events) return rows
        const count = Math.min(40, events.length)
        for (let index = 0; index < count; ++index) {
            const event = events[index]
            const severity = Number(event.severity)
            rows.push({
                sequence: Number(event.sequence),
                eventId: Number(event.eventId),
                sourceId: Number(event.sourceId),
                timeText: _eventBootTimeText(event.timeBootUs),
                reasonText: _reasonText(event.sourceId, event.reasonNamespace, event.reasonCode),
                severityText: _eventSeverityLabel(severity),
                severityColor: _eventSeverityColor(severity),
                severityIcon: _eventSeverityIcon(severity)
            })
        }
        return rows
    }

    Popup {
        id: eventPopup
        objectName: "bigScreen_eventPopup"
        width: 940
        height: 560
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        modal: true
        dim: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        padding: 0

        background: Rectangle {
            radius: BigScreenTheme.panelRadius
            color: "#041C24"
            border.width: 1
            border.color: BigScreenTheme.borderAccent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                QGCLabel {
                    text: qsTr("告警事件")
                    color: BigScreenTheme.textHeader
                    typographyRole: "title"
                    font.weight: ScreenTools.strongFontWeight
                }

                QGCLabel {
                    Layout.fillWidth: true
                    text: qsTr("最近 %1 条 · 序号为地面站接收顺序").arg(root._eventRowsAll.length)
                    color: BigScreenTheme.textWeak
                    typographyRole: "caption"
                    elide: Text.ElideRight
                }

                BsButton {
                    Layout.preferredWidth: 96
                    Layout.preferredHeight: 32
                    label: qsTr("关闭")
                    onClicked: eventPopup.close()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: BigScreenTheme.borderSoft
            }

            QGCLabel {
                Layout.fillWidth: true
                visible: root._eventRowsAll.length === 0
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("未上报事件：等待固件 FCU_EVENT 遥测")
                color: BigScreenTheme.textWeak
                typographyRole: "body"
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root._eventRowsAll.length > 0
                clip: true
                model: root._eventRowsAll
                spacing: 2

                delegate: Rectangle {
                    id: popupRow

                    required property var modelData
                    required property int index

                    width: ListView.view.width
                    height: 42
                    radius: 5
                    color: popupRow.index % 2 === 0 ? Qt.rgba(0.02, 0.13, 0.17, 0.7)
                                                    : Qt.rgba(0.01, 0.08, 0.11, 0.6)

                    QGCColoredImage {
                        x: 12
                        width: 18
                        height: 18
                        anchors.verticalCenter: parent.verticalCenter
                        source: popupRow.modelData.severityIcon
                        color: popupRow.modelData.severityColor
                        sourceSize.height: 18
                        fillMode: Image.PreserveAspectFit
                    }

                    QGCLabel {
                        x: 40
                        width: 54
                        anchors.verticalCenter: parent.verticalCenter
                        text: "#" + popupRow.modelData.sequence
                        color: BigScreenTheme.textWeak
                        typographyRole: "caption"
                    }

                    QGCLabel {
                        x: 100
                        width: 88
                        anchors.verticalCenter: parent.verticalCenter
                        text: popupRow.modelData.timeText
                        color: BigScreenTheme.textSecondary
                        typographyRole: "body"
                    }

                    QGCLabel {
                        x: 196
                        width: popupRow.width - 400
                        anchors.verticalCenter: parent.verticalCenter
                        text: popupRow.modelData.reasonText
                        color: BigScreenTheme.text
                        typographyRole: "body-emphasis"
                        elide: Text.ElideRight
                    }

                    QGCLabel {
                        x: popupRow.width - 196
                        width: 110
                        horizontalAlignment: Text.AlignRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: popupRow.modelData.severityText
                        color: popupRow.modelData.severityColor
                        typographyRole: "body-emphasis"
                    }

                    QGCLabel {
                        x: popupRow.width - 78
                        width: 66
                        horizontalAlignment: Text.AlignRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("事件 %1").arg(popupRow.modelData.eventId)
                        color: BigScreenTheme.textWeak
                        typographyRole: "micro"
                    }
                }
            }
        }
    }
}
