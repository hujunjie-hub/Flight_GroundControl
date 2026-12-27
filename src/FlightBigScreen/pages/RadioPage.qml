import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// 遥控器配置 —— 大屏飞行准备模块第二页。
///
/// 版式按 1672 x 941 最终确认效果图逐块复刻（本页内容区原点 = 外壳 (232,114)，
/// 页面尺寸 1440 x 827），全部控件使用页面内绝对坐标。
///
/// 数据来源（只读，不编造遥测）：
///   * FlightRadioComponent.rcMonitor.channels / channelCount —— RC_CHANNELS 实时通道；
///   * FlightRadioComponent.calibrationState / calibrationProgress / calibrationDetail
///     —— 固件 FCAL 分流校准状态，startCalibration() / saveCalibration() / cancelCalibration()
///     为固件已实现命令，直接驱动底部主操作按钮；
///   * VehicleFactGroup rcRSSI —— 接收机 RSSI（255 = 未上报）；
///   * FlightTelemetry.rcRollNorm / rcPitchNorm / rcYawNorm / rcThrottleNorm 仅作摇杆盘备用来源；
///   * FlightTelemetry.firmwareParameters —— 固件参数快照：RC_MODE_CH / RC_MODE_n /
///     RC_AUX_n / RC_REV_n 的真实值（功能绑定、反向、模式通道）；
///   * RC_REV_1..4（通道反向）与 RC_AUX_6..16（辅助开关功能）由本页经参数 Fact 写入飞控
///     （PARAM_SET，固件仅在上锁前接受，写入后立即生效并持久化）；
/// 行程、链路质量等读数仅在飞控提供有效数据时展示。
Item {
    id: root

    objectName: "bigScreen_radioPage"

    // ---------------------------------------------------------------- 数据源
    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: _vehicle ? _vehicle.flightTelemetry : null
    readonly property string _unprovided: qsTr("未提供")

    /// 固件参数快照（RC_* 配置：模式通道 / 辅助开关功能 / 通道反向 / 行程校准），来自飞行器
    /// ParameterManager 的真实参数值，只读展示。
    readonly property var _firmwareParameters: _telemetry ? _telemetry.firmwareParameters : null
    function _firmwareValue(name) {
        const parameters = root._firmwareParameters
        if (!parameters || parameters[name] === undefined || parameters[name] === null)
            return null
        const value = Number(parameters[name])
        return Number.isFinite(value) ? value : null
    }
    /// RC_MODE_CH：0 停用，5..16 选择辅助通道作为飞行模式开关。
    readonly property int _modeChannel: {
        const value = root._firmwareValue("RC_MODE_CH")
        return value !== null && value >= 5 && value <= 16 ? value : 0
    }
    /// RC_AUX_<ch>：0 无，1 角速度，2 姿态，3 定高，4 定点。
    function _modeFunctionLabel(value) {
        switch (value) {
        case 1: return qsTr("角速度")
        case 2: return qsTr("姿态")
        case 3: return qsTr("定高")
        case 4: return qsTr("定点")
        default: return qsTr("保持当前")
        }
    }
    function _channelFunctionText(channel) {
        if (channel <= 4)
            return [qsTr("横滚 Roll"), qsTr("俯仰 Pitch"), qsTr("油门 Throttle"), qsTr("偏航 Yaw")][channel - 1]
        if (channel === root._modeChannel)
            return qsTr("飞行模式开关")
        const aux = root._firmwareValue("RC_AUX_" + channel)
        if (aux === null)
            return ""
        return aux === 0 ? qsTr("未分配") : qsTr("辅助：%1").arg(root._modeFunctionLabel(aux))
    }
    function _channelSwitchType(channel) {
        if (channel <= 4)
            return "center"
        if (channel === root._modeChannel)
            return "mode"
        const aux = root._firmwareValue("RC_AUX_" + channel)
        if (aux === null)
            return channel === 5 ? "unassigned" : "pending"
        return aux === 0 ? "unassigned" : "two"
    }

    /// 在 autopilotPlugin.vehicleComponents 中查找暴露 rcMonitor 的 FlightRadioComponent。
    readonly property var _radioComponent: {
        const autopilot = root._vehicle ? root._vehicle.autopilotPlugin : null
        if (!autopilot)
            return null
        const components = autopilot.vehicleComponents
        if (!components || components.length === undefined)
            return null
        for (let index = 0; index < components.length; ++index) {
            const component = components[index]
            if (component && component.rcMonitor !== undefined && component.rcMonitor !== null)
                return component
        }
        return null
    }
    readonly property var _rcMonitor: root._radioComponent ? root._radioComponent.rcMonitor : null
    readonly property int _channelCount: root._rcMonitor ? root._rcMonitor.channelCount : 0
    readonly property bool _rcReceiving: {
        root._frameRateTick
        const times = root._channelFrameTimes
        return !root._linkLost && root._channelCount > 0 && times.length > 0 &&
                Date.now() - times[times.length - 1] <= 2500
    }
    readonly property bool _connected: root._vehicle !== null
    readonly property bool _linkLost: root._vehicle && root._vehicle.vehicleLinkManager
                                     ? root._vehicle.vehicleLinkManager.communicationLost : true
    readonly property bool _armed: root._vehicle ? root._vehicle.armed : false
    readonly property bool _flying: root._vehicle ? root._vehicle.flying : false
    /// 与 FlightRadioComponent 的 C++ 守卫（canCalibrateVehicle）保持一致：未解锁、未飞行、
    /// 链路正常。按钮的可用条件必须与 C++ 一致，否则会出现点了没有反应的「死按钮」。
    readonly property bool _controlUnlocked: root._connected && !root._armed && !root._flying
                                              && !root._linkLost
    /// 固件校准至少需要 4 路有效遥控输入（startCalibration / copyTrims 的 C++ 守卫）。
    readonly property bool _rcUsable: root._rcReceiving && root._channelCount >= 4
    readonly property bool _canStartCalibration: root._controlUnlocked && root._rcUsable &&
                                                  root._calState !== 1
    readonly property string _lockedReason: {
        if (!root._connected)
            return qsTr("未连接飞控")
        if (root._linkLost)
            return qsTr("链路中断")
        if (root._armed)
            return qsTr("飞控已解锁，需先上锁")
        if (root._flying)
            return qsTr("飞行中禁止校准操作")
        if (!root._rcUsable)
            return qsTr("遥控输入不足 4 路（当前 %1 路）").arg(root._rcReceiving ? root._channelCount : 0)
        return ""
    }

    readonly property int _calState: root._radioComponent ? root._radioComponent.calibrationState : 0
    readonly property int _calProgress: root._radioComponent ? root._radioComponent.calibrationProgress : 0
    /// 固件经 STATUSTEXT 回传的校准/绑定提示（操作指引、失败原因）。
    readonly property string _calDetail: root._radioComponent ? root._radioComponent.calibrationDetail : ""

    // ------------------------------------------------------ RC 配置参数写入
    /// RC_REV_n / RC_AUX_n 走飞行器参数 Fact（PARAM_SET）。固件只在上锁前接受这两类参数，
    /// 写入后立即生效（RC_REV 每帧读取，RC_AUX 由模式映射实时读取）并持久化。
    FactPanelController {
        id: parameterController
    }
    readonly property var _parameterManager: root._vehicle ? root._vehicle.parameterManager : null
    readonly property bool _parametersReady: root._parameterManager !== null &&
                                             root._parameterManager.parametersReady &&
                                             !root._parameterManager.missingParameters &&
                                             !root._parameterManager.parameterDownloadSkipped
    readonly property bool _canWriteRcSetup: root._connected && !root._linkLost && root._parametersReady &&
                                             !root._armed && !root._writeActive && root._calState !== 1
    readonly property string _writeBlockedReason: {
        if (!root._connected)
            return qsTr("未连接飞控")
        if (root._linkLost)
            return qsTr("链路中断")
        if (!root._parametersReady)
            return qsTr("飞控参数尚未同步完成")
        if (root._armed)
            return qsTr("飞控已解锁：反向与辅助功能只能在上锁前修改")
        if (root._calState === 1)
            return qsTr("遥控器校准进行中")
        return ""
    }

    property bool _writeActive: false
    property string _writeName: ""
    property real _writeExpected: 0
    property var _writeFact: null
    property string _writeStatus: ""

    function _parameterFact(name) {
        if (!root._parametersReady || !root._vehicle || !parameterController.vehicle ||
                parameterController.vehicle.id !== root._vehicle.id)
            return null
        if (!parameterController.parameterExists(-1, name))
            return null
        return parameterController.getParameterFact(-1, name, false)
    }

    /// RC_AUX_n 取值 → 名称（0 无，1 角速度，2 姿态，3 定高，4 定点，与固件 task_rc.c 一致）。
    readonly property var _auxOptions: [
        { value: 0, label: qsTr("未分配"), icon: "/InstrumentValueIcons/time.svg" },
        { value: 1, label: qsTr("角速度"), icon: "/InstrumentValueIcons/gimbal-2.svg" },
        { value: 2, label: qsTr("姿态"), icon: "/InstrumentValueIcons/target.svg" },
        { value: 3, label: qsTr("定高"), icon: "/InstrumentValueIcons/arrow-thin-up.svg" },
        { value: 4, label: qsTr("定点"), icon: "/InstrumentValueIcons/target.svg" }
    ]
    function _rcSetupValueText(name, value) {
        if (name.indexOf("RC_AUX_") === 0)
            return value === 0 ? qsTr("未分配") : root._modeFunctionLabel(value)
        return value === 1 ? qsTr("反向") : qsTr("正常")
    }

    function _finishRcWrite(success) {
        writeTimeout.stop()
        if (!root._writeActive)
            return
        root._writeActive = false
        root._writeStatus = success
                ? qsTr("已写入飞控：%1 = %2").arg(root._writeName).arg(root._rcSetupValueText(root._writeName, root._writeExpected))
                : qsTr("写入失败：%1，请检查飞控状态后重试").arg(root._writeName)
        root._writeFact = null
    }

    function _writeRcParameter(name, value) {
        if (!root._canWriteRcSetup)
            return
        const fact = root._parameterFact(name)
        if (!fact) {
            root._writeStatus = qsTr("飞控未上报参数 %1，无法写入").arg(name)
            return
        }
        root._writeName = name
        root._writeExpected = value
        root._writeFact = fact
        root._writeActive = true
        root._writeStatus = qsTr("正在写入 %1…").arg(name)
        writeTimeout.restart()
        fact.rawValue = value
    }

    /// 写入前逐项确认，并回显旧值 → 新值；只有飞控回传新值才报告成功。
    function _confirmRcWrite(name, value) {
        if (!root._canWriteRcSetup)
            return
        const fact = root._parameterFact(name)
        const current = fact ? Math.round(Number(fact.rawValue)) : null
        if (current !== null && current === value)
            return
        const previous = current === null ? qsTr("未上报") : root._rcSetupValueText(name, current)
        QGroundControl.showMessageDialog(root, qsTr("写入遥控器配置"),
            qsTr("将向飞控写入参数 %1：%2 → %3\n飞控未解锁时立即生效并保存。").arg(name).arg(previous)
                .arg(root._rcSetupValueText(name, value)),
            Dialog.Yes | Dialog.Cancel, function() { root._writeRcParameter(name, value) })
    }

    Timer {
        id: writeTimeout
        interval: 5000
        repeat: false
        onTriggered: root._finishRcWrite(false)
    }

    Connections {
        target: root._writeFact
        function onVehicleUpdated(rawValue) {
            if (root._writeActive && Number.isFinite(Number(rawValue)) &&
                    Math.abs(Number(rawValue) - root._writeExpected) < 0.0001)
                root._finishRcWrite(true)
        }
    }

    Connections {
        target: QGroundControl.multiVehicleManager
        function onActiveVehicleChanged() {
            writeTimeout.stop()
            root._writeActive = false
            root._writeFact = null
            root._writeStatus = ""
        }
    }

    // ------------------------------------------------------------- 下拉菜单
    property var _menuOptions: []
    property var _menuCurrent: null
    property var _menuCallback: null
    property real _menuX: 0
    property real _menuY: 0
    property real _menuAnchorWidth: 180

    function _openMenu(anchor, options, current, callback) {
        if (!anchor || !options || options.length === 0)
            return
        const origin = anchor.mapToItem(root, 0, anchor.height + 4)
        root._menuOptions = options
        root._menuCurrent = current
        root._menuCallback = callback
        root._menuAnchorWidth = anchor.width
        root._menuX = origin.x
        root._menuY = origin.y
        optionPopup.open()
    }

    Popup {
        id: optionPopup
        objectName: "bigScreen_radioOptionPopup"
        width: Math.max(160, root._menuAnchorWidth)
        height: root._menuOptions.length * 32 + 8
        x: Math.max(4, Math.min(root.width - width - 4, root._menuX))
        y: Math.max(4, Math.min(root.height - height - 4, root._menuY))
        padding: 4
        modal: false
        dim: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: 8
            color: "#041C24"
            border.width: 1
            border.color: BigScreenTheme.borderAccent
        }

        Column {
            anchors.fill: parent

            Repeater {
                model: root._menuOptions

                Rectangle {
                    id: optionRow
                    required property var modelData
                    objectName: "bigScreen_radioOption_" + optionRow.modelData.value
                    width: parent.width
                    height: 32
                    radius: 5
                    color: root._menuCurrent === optionRow.modelData.value
                           ? Qt.rgba(0.14, 0.88, 0.90, 0.18)
                           : (optionMouse.containsMouse ? Qt.rgba(0.14, 0.88, 0.90, 0.10) : "transparent")

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        QGCColoredImage {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 15
                            height: 15
                            visible: optionRow.modelData.icon !== undefined && optionRow.modelData.icon !== ""
                            source: optionRow.modelData.icon !== undefined ? optionRow.modelData.icon : ""
                            color: BigScreenTheme.accent
                            sourceSize.height: 15
                            fillMode: Image.PreserveAspectFit
                        }

                        QGCLabel {
                            anchors.verticalCenter: parent.verticalCenter
                            text: optionRow.modelData.label
                            color: BigScreenTheme.text
                            typographyRole: "body"
                        }
                    }

                    MouseArea {
                        id: optionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const callback = root._menuCallback
                            optionPopup.close()
                            if (callback)
                                callback(optionRow.modelData.value)
                        }
                    }
                }
            }
        }
    }

    // 页面实测 RC_CHANNELS 帧率（不读取、不假设固件配置值）。
    property var _channelFrameTimes: []
    property int _frameRateTick: 0
    on_RcMonitorChanged: root._channelFrameTimes = []
    on_LinkLostChanged: root._channelFrameTimes = []
    readonly property real _rcFrameRateHz: {
        root._frameRateTick
        const times = root._channelFrameTimes
        if (!times || times.length < 3)
            return -1
        const now = Date.now()
        let firstIndex = times.length - 1
        while (firstIndex > 0 && (now - times[firstIndex - 1]) <= 2500)
            firstIndex--
        const count = times.length - firstIndex
        if (count < 3)
            return -1
        const span = times[times.length - 1] - times[firstIndex]
        return span > 0 ? (count - 1) * 1000 / span : -1
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: root._frameRateTick++
    }

    Connections {
        target: root._rcMonitor
        function onChannelsChanged() {
            root._channelFrameTimes = root._channelFrameTimes.slice(-89).concat(Date.now())
        }
    }

    // ---------------------------------------------------- 通道读取 / 百分比换算
    /// 1000 µs = 0 %，1500 µs = 50 %，2000 µs = 100 %；无效值返回 -1。
    function _channelValue(channelIndex) {
        if (!root._rcReceiving || channelIndex < 0 || channelIndex >= root._channelCount)
            return -1
        const value = Number(root._rcMonitor.channels[channelIndex])
        return (value >= 800 && value <= 2200) ? value : -1
    }

    function _channelFraction(channelIndex) {
        const value = root._channelValue(channelIndex)
        return value < 0 ? 0 : Math.max(0, Math.min(1, (value - 1000) / 1000))
    }

    /// 回中通道的操作量：中位为 0 %，满行程 ±100 %。
    function _channelSignedPercent(channelIndex) {
        const value = root._channelValue(channelIndex)
        if (value < 0)
            return null
        return Math.round(Math.max(-100, Math.min(100, (value - 1500) / 500 * 100)))
    }

    function _channelUnsignedPercent(channelIndex) {
        const value = root._channelValue(channelIndex)
        return value < 0 ? -1 : Math.round(Math.max(0, Math.min(1, (value - 1000) / 1000)) * 100)
    }

    function _telemetryValue(name) {
        const telemetry = root._telemetry
        if (!telemetry || !telemetry.factExists(name))
            return null
        const fact = telemetry.getFact(name)
        if (!fact)
            return null
        const value = Number(fact.rawValue)
        return Number.isFinite(value) ? value : null
    }

    readonly property int _validStickAxes: {
        const stale = root._telemetry ? root._telemetry.familyStale : null
        return !root._linkLost && stale && stale.rcInput === false &&
                root._telemetryValue("rcInputAvailable") === 1 &&
                root._telemetryValue("rcReceiverFailsafe") === 0
                ? root._telemetryValue("rcValidAxesMask") : 0
    }

    // 通道未上报时使用飞控已标记有效的轴。横滚、俯仰和偏航在 −1…1，油门在 0…1。
    function _stickFraction(channel, factName, axisBit, centered) {
        if (root._channelValue(channel) >= 0)
            return root._channelFraction(channel)
        const norm = (root._validStickAxes & (1 << axisBit)) !== 0 ? root._telemetryValue(factName) : null
        if (norm === null)
            return -1
        return centered ? (norm + 1) / 2 : norm
    }

    readonly property real _rollFraction: root._stickFraction(0, "rcRollNorm", 0, true)
    readonly property real _pitchFraction: root._stickFraction(1, "rcPitchNorm", 1, true)
    readonly property real _throttleFraction: root._stickFraction(2, "rcThrottleNorm", 3, false)
    readonly property real _yawFraction: root._stickFraction(3, "rcYawNorm", 2, true)

    // ------------------------------------------------------------ 通道绑定表
    // 功能/类型来自固件参数（RC_MODE_CH / RC_AUX_n / RC_REV_n）；CH1-4 的功能由
    // 固件固定，其余辅助通道按固件参数快照显示，未配置时显示「未分配」。
    // RC_AUX 从 CH6 起（CH5 没有辅助功能参数）；模式开关通道的辅助功能被固件忽略。
    function _hasAuxParameter(channel) {
        return channel >= 6 && channel <= 16 && channel !== root._modeChannel
    }
    readonly property var _channelRows: {
        const rows = []
        for (let channel = 1; channel <= 16; ++channel) {
            const reverse = root._firmwareValue("RC_REV_" + channel)
            rows.push({
                channel: channel,
                func: root._channelFunctionText(channel),
                type: root._channelSwitchType(channel),
                reverse: reverse === 1,
                reverseProvided: reverse !== null
            })
        }
        return rows
    }

    function _typeText(type) {
        switch (type) {
        case "three": return qsTr("三挡开关")
        case "two":   return qsTr("两档开关")
        case "mode":  return qsTr("模式开关")
        case "unassigned": return qsTr("未分配")
        case "pending": return qsTr("等待参数回读")
        default:      return qsTr("连续(回中)")
        }
    }

    function _typeIcon(type) {
        switch (type) {
        case "three": return "/InstrumentValueIcons/view-list.svg"
        case "two":   return "/InstrumentValueIcons/swap.svg"
        case "mode":  return "/InstrumentValueIcons/view-list.svg"
        case "unassigned": return "/InstrumentValueIcons/time.svg"
        default:      return "/InstrumentValueIcons/gimbal-2.svg"
        }
    }

    /// 表格「百分比」列文案：回中通道显示有符号百分比；开关通道显示档位。
    function _rowPercentText(row) {
        const channelIndex = row.channel - 1
        const value = root._channelValue(channelIndex)
        if (value < 0)
            return "—"
        if (row.type === "center") {
            if (row.channel === 3) {
                const throttle = root._channelUnsignedPercent(channelIndex)
                return throttle + "%"
            }
            const percent = root._channelSignedPercent(channelIndex)
            return (percent > 0 ? "+" : "") + percent + "%"
        }
        const fraction = root._channelFraction(channelIndex)
        if (row.type === "two") {
            const high = fraction >= 0.5
            return high ? qsTr("高档") : qsTr("低档")
        }
        // 模式开关档位由固件 PWM 分段决定，地面站只显示原始输入百分比。
        return root._channelUnsignedPercent(channelIndex) + "%"
    }

    function _rowPercentColor(row) {
        const channelIndex = row.channel - 1
        if (root._channelValue(channelIndex) < 0)
            return BigScreenTheme.textDisabled
        if (row.type !== "center")
            return BigScreenTheme.text
        const percent = root._channelSignedPercent(channelIndex)
        return percent >= 0 ? BigScreenTheme.green : BigScreenTheme.amber
    }

    /// 通道「反向」为固件参数 RC_REV_n 的真实取值；CH1-4 可在本页改写。
    function _rowReverseChecked(row) {
        return row.reverse === true
    }

    // ------------------------------------------------------- 顶部状态条文案
    /// 遥控链路使用 FCU_LINK_STATUS 中独立的 RC 实例。
    readonly property var _rcLinkStatus: FlightLinkSummary.rcStatus
    readonly property int _rcLinkValidity: root._rcLinkStatus ? Number(root._rcLinkStatus.validityMask) : 0
    /// validity_mask bit8 RSSI / bit9 LQ / bit10 packet loss。
    readonly property string _rcRssiText: {
        if ((root._rcLinkValidity & 0x100) === 0)
            return root._unprovided
        const value = Number(root._rcLinkStatus.rssiDbm)
        return Number.isFinite(value) ? value.toFixed(0) + qsTr(" dBm") : root._unprovided
    }
    readonly property real _qualityLevel: (root._rcLinkValidity & 0x200) !== 0
                                          ? root._rcLinkStatus.linkQualityPermille / 1000 : -1
    readonly property string _rcLossText: {
        if ((root._rcLinkValidity & 0x400) === 0)
            return root._unprovided
        const value = Number(root._rcLinkStatus.packetLossPpm)
        return Number.isFinite(value) ? (value / 10000).toFixed(1) + "%" : root._unprovided
    }
    readonly property string _refreshRateText: root._rcFrameRateHz > 0
                                               ? (root._rcFrameRateHz >= 10 ? root._rcFrameRateHz.toFixed(0)
                                                                            : root._rcFrameRateHz.toFixed(1)) + " Hz"
                                               : qsTr("未上报")
    readonly property bool _signalValid: root._rcRssiText !== root._unprovided
    readonly property string _qualityText: root._qualityLevel >= 0
                                           ? Math.round(root._qualityLevel * 100) + "%" : root._unprovided
    readonly property color _qualityTone: root._qualityLevel < 0 ? BigScreenTheme.textDisabled
                                        : root._qualityLevel >= 0.6 ? BigScreenTheme.green
                                        : root._qualityLevel >= 0.3 ? BigScreenTheme.amber
                                                                    : BigScreenTheme.red

    // -------------------------------------------------- 底部通道校准/调试状态
    property int _selectedChannel: 2
    /// 左侧通道列表一屏 6 行，列表窗口随选中通道滚动，使 CH1–16 都能选中配置。
    readonly property int _listRows: 6
    property int _listOffset: 0

    function _selectChannel(index) {
        const count = root._channelRows.length
        const selected = Math.max(0, Math.min(count - 1, index))
        root._selectedChannel = selected
        if (selected < root._listOffset)
            root._listOffset = selected
        else if (selected >= root._listOffset + root._listRows)
            root._listOffset = selected - root._listRows + 1
    }

    readonly property var _selectedRow: {
        const index = Math.max(0, Math.min(root._selectedChannel, root._channelRows.length - 1))
        return root._channelRows[index]
    }
    /// 固件未上报 RC_AUX_n 时为 null。
    readonly property var _selectedAux: root._firmwareValue("RC_AUX_" + root._selectedRow.channel)
    readonly property int _selectedValue: root._channelValue(root._selectedChannel)
    readonly property int _selectedPercent: root._channelUnsignedPercent(root._selectedChannel)
    readonly property bool _calRunning: root._calState === 1
    readonly property string _calStateText: {
        if (!root._connected)
            return qsTr("未连接飞控")
        if (root._calState === 1)
            return qsTr("校准进行中 %1%").arg(root._calProgress)
        if (root._calState === 2)
            return qsTr("校准已完成")
        if (root._calState === 3)
            return qsTr("校准已中断")
        return root._canStartCalibration ? qsTr("待校准")
               : (root._lockedReason !== "" ? root._lockedReason : qsTr("操作已锁定"))
    }

    readonly property string _fingerprintNote: qsTr("固件参数快照（RC_*）· 反向与辅助功能可写入")

    // ------------------------------------------------------------- 通用组件
    /// 标准卡片：渐变底 + 1px 青色描边 + 渐变标题条。
    component Card: Item {
        id: card

        property string title: ""
        property bool showHelp: false
        property string trailingText: ""
        property color headerTone: BigScreenTheme.textHeader

        Rectangle {
            anchors.fill: parent
            radius: BigScreenTheme.panelRadius
            border.width: 1
            border.color: BigScreenTheme.border
            gradient: Gradient {
                GradientStop { position: 0.0; color: BigScreenTheme.panelTop }
                GradientStop { position: 1.0; color: BigScreenTheme.panelBottom }
            }
        }

        Rectangle {
            id: header
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 40
            radius: BigScreenTheme.panelRadius
            gradient: Gradient {
                GradientStop { position: 0.0; color: BigScreenTheme.panelHeaderTop }
                GradientStop { position: 1.0; color: BigScreenTheme.panelHeaderBottom }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: BigScreenTheme.borderSoft
            }
        }

        QGCLabel {
            id: headerTitle
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: header.verticalCenter
            text: card.title
            color: card.headerTone
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }

        QGCColoredImage {
            anchors.left: parent.left
            anchors.leftMargin: 12 + headerTitle.implicitWidth + 8
            anchors.verticalCenter: header.verticalCenter
            visible: card.showHelp
            width: 17
            height: 17
            source: "/InstrumentValueIcons/question.svg"
            color: BigScreenTheme.textWeak
            sourceSize.height: 17
            fillMode: Image.PreserveAspectFit
        }

        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: header.verticalCenter
            spacing: 8

            QGCLabel {
                visible: card.trailingText !== ""
                text: card.trailingText
                color: BigScreenTheme.textWeak
                typographyRole: "micro"
            }
        }
    }

    /// 顶部 / 底部动作按钮：统一复用共享 BsButton（含统一的禁用视觉）。
    component ActionButton: BsButton {
        id: actionButton

        property string hint: ""
        property bool operable: true

        radius: 8
        enabled: actionButton.operable
        ToolTip.visible: actionButton.hint !== "" && actionButton.hovered
        ToolTip.text: actionButton.hint
        ToolTip.delay: 400
    }

    /// 下拉（通道类型等）。interactive 为 false 时只读展示；为 true 时点击发出 clicked()，
    /// 由页面弹出选项菜单，确认后再写入飞控（选中值始终绑定固件参数）。
    component ReadonlyDropdown: Rectangle {
        id: readonlyDropdown

        property string text: ""
        property string hint: ""
        property color tone: BigScreenTheme.accent
        property bool interactive: false

        signal clicked()

        implicitHeight: 32
        radius: 7
        color: Qt.rgba(readonlyDropdown.tone.r, readonlyDropdown.tone.g, readonlyDropdown.tone.b, 0.10)
        border.width: 1
        border.color: Qt.rgba(readonlyDropdown.tone.r, readonlyDropdown.tone.g, readonlyDropdown.tone.b, 0.55)

        RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            QGCLabel {
                Layout.fillWidth: true
                text: readonlyDropdown.text
                color: BigScreenTheme.text
                typographyRole: "body-emphasis"
                elide: Text.ElideRight
            }

            QGCColoredImage {
                Layout.preferredWidth: 12
                Layout.preferredHeight: 12
                source: "/InstrumentValueIcons/cheveron-down.svg"
                color: readonlyDropdown.tone
                sourceSize.height: 12
                fillMode: Image.PreserveAspectFit
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: readonlyDropdown.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor

            ToolTip.visible: readonlyDropdown.hint !== "" && containsMouse
            ToolTip.text: readonlyDropdown.hint
            ToolTip.delay: 400
            onClicked: {
                if (readonlyDropdown.interactive)
                    readonlyDropdown.clicked()
            }
        }
    }

    /// 开关：复用共享 BsToggle 尺寸，禁用态保持完整可见的胶囊轮廓。
    /// checked 始终绑定固件参数值，所以点击只发出 clicked()，由页面确认后再写入飞控，
    /// 不在本地翻转状态（否则会打断绑定并显示尚未生效的值）。
    component BsSwitch: BsToggle {
        id: switchItem

        property bool operable: false
        property string hint: qsTr("固件协议未提供写入")
        signal clicked()

        trackWidth: 40
        trackHeight: 24
        enabled: switchItem.operable
        opacity: 1.0

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(0.30, 0.50, 0.55, 0.85)
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: switchItem.operable ? Qt.PointingHandCursor : Qt.ArrowCursor

            ToolTip.visible: switchItem.hint !== "" && containsMouse
            ToolTip.text: switchItem.hint
            ToolTip.delay: 400
            onClicked: {
                if (switchItem.operable)
                    switchItem.clicked()
            }
        }
    }

    /// Canvas 大号数值 + 小号单位（如「1547 μs」），单位字号约为数值的 0.56。
    component MetricCanvas: Item {
        id: metricCanvas

        property string valueText: ""
        property string unitText: ""
        property color tone: BigScreenTheme.green
        property real fontScale: 3.0

        readonly property int pixelSize: Math.max(10, Math.round(ScreenTools.defaultFontPixelHeight * metricCanvas.fontScale))
        readonly property int unitSize: Math.max(8, Math.round(metricCanvas.pixelSize * 0.56))

        Canvas {
            id: metricDraw
            anchors.fill: parent

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.clearRect(0, 0, width, height)
                ctx.textBaseline = "middle"
                ctx.textAlign = "left"
                ctx.fillStyle = metricCanvas.tone.toString()
                ctx.font = "bold " + metricCanvas.pixelSize
                           + "px \"" + ScreenTools.normalFontFamily + "\""
                const valueWidth = ctx.measureText(metricCanvas.valueText).width
                ctx.fillText(metricCanvas.valueText, 0, height / 2)
                if (metricCanvas.unitText !== "") {
                    ctx.font = metricCanvas.unitSize
                               + "px \"" + ScreenTools.normalFontFamily + "\""
                    ctx.fillText(metricCanvas.unitText, valueWidth + 6, height / 2 + metricCanvas.pixelSize * 0.16)
                }
            }

            Connections {
                target: metricCanvas
                function onValueTextChanged() { metricDraw.requestPaint() }
                function onUnitTextChanged() { metricDraw.requestPaint() }
                function onToneChanged() { metricDraw.requestPaint() }
                function onPixelSizeChanged() { metricDraw.requestPaint() }
            }

            Component.onCompleted: requestPaint()
        }
    }

    /// 摇杆盘：Canvas 绘制同心圆 + 十字刻度 + 摇杆光点。
    component JoystickPad: Item {
        id: joystickPad

        property real horizontalFraction: 0.5
        property real verticalFraction: 0.5
        property bool dataAvailable: false

        implicitWidth: 210
        implicitHeight: 210

        Canvas {
            id: padCanvas
            anchors.fill: parent

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2
                const cy = height / 2
                const radius = 84

                ctx.clearRect(0, 0, width, height)

                // 外圈光晕
                ctx.beginPath()
                ctx.arc(cx, cy, radius + 6, 0, Math.PI * 2)
                ctx.strokeStyle = "rgba(35,224,230,0.18)"
                ctx.lineWidth = 2
                ctx.stroke()

                // 外圈
                ctx.beginPath()
                ctx.arc(cx, cy, radius, 0, Math.PI * 2)
                ctx.strokeStyle = BigScreenTheme.accent
                ctx.lineWidth = 2
                ctx.stroke()

                // 内圈虚线
                ctx.beginPath()
                ctx.arc(cx, cy, radius * 0.62, 0, Math.PI * 2)
                ctx.strokeStyle = "rgba(35,224,230,0.42)"
                ctx.lineWidth = 1
                ctx.stroke()

                ctx.beginPath()
                ctx.arc(cx, cy, radius * 0.30, 0, Math.PI * 2)
                ctx.strokeStyle = "rgba(35,224,230,0.30)"
                ctx.lineWidth = 1
                ctx.stroke()

                // 十字准线（虚线）
                ctx.save()
                ctx.setLineDash([5, 5])
                ctx.beginPath()
                ctx.moveTo(cx - radius - 14, cy)
                ctx.lineTo(cx + radius + 14, cy)
                ctx.moveTo(cx, cy - radius - 14)
                ctx.lineTo(cx, cy + radius + 14)
                ctx.strokeStyle = "rgba(35,224,230,0.55)"
                ctx.lineWidth = 1
                ctx.stroke()
                ctx.restore()

                // 圆周刻度
                ctx.strokeStyle = "rgba(35,224,230,0.70)"
                ctx.lineWidth = 2
                for (let tick = 0; tick < 40; ++tick) {
                    const angle = tick * Math.PI * 2 / 40
                    const inner = radius - (tick % 5 === 0 ? 12 : 6)
                    ctx.beginPath()
                    ctx.moveTo(cx + Math.cos(angle) * inner, cy + Math.sin(angle) * inner)
                    ctx.lineTo(cx + Math.cos(angle) * radius, cy + Math.sin(angle) * radius)
                    ctx.stroke()
                }

                // 横轴端点菱形 / 竖轴端点三角
                ctx.fillStyle = "rgba(35,224,230,0.85)"
                const diamonds = [[cx - radius - 14, cy], [cx + radius + 14, cy]]
                for (let index = 0; index < diamonds.length; ++index) {
                    const dx = diamonds[index][0]
                    const dy = diamonds[index][1]
                    ctx.beginPath()
                    ctx.moveTo(dx, dy - 5)
                    ctx.lineTo(dx + 5, dy)
                    ctx.lineTo(dx, dy + 5)
                    ctx.lineTo(dx - 5, dy)
                    ctx.closePath()
                    ctx.fill()

                    ctx.beginPath()
                    ctx.moveTo(dx, dy - 10)
                    ctx.lineTo(dx + 1, dy - 5)
                    ctx.lineTo(dx - 1, dy - 5)
                    ctx.closePath()
                    ctx.fill()
                }
                const triangleUpY = cy - radius - 14
                const triangleDownY = cy + radius + 14
                ctx.beginPath()
                ctx.moveTo(cx, triangleUpY - 6)
                ctx.lineTo(cx + 6, triangleUpY + 4)
                ctx.lineTo(cx - 6, triangleUpY + 4)
                ctx.closePath()
                ctx.fill()
                ctx.beginPath()
                ctx.moveTo(cx, triangleDownY + 6)
                ctx.lineTo(cx + 6, triangleDownY - 4)
                ctx.lineTo(cx - 6, triangleDownY - 4)
                ctx.closePath()
                ctx.fill()

                // 中心点
                ctx.beginPath()
                ctx.arc(cx, cy, 5, 0, Math.PI * 2)
                ctx.fillStyle = BigScreenTheme.accentBright
                ctx.fill()

                // 摇杆光点（无实时 RC 通道时不绘制，避免看起来像中立位有效数据）
                if (joystickPad.dataAvailable) {
                    const dotX = cx + (Math.max(0, Math.min(1, joystickPad.horizontalFraction)) - 0.5) * (radius - 22) * 2
                    const dotY = cy + (0.5 - Math.max(0, Math.min(1, joystickPad.verticalFraction))) * (radius - 22) * 2
                    const glow = ctx.createRadialGradient(dotX, dotY, 1, dotX, dotY, 26)
                    glow.addColorStop(0.0, "rgba(124,248,255,0.95)")
                    glow.addColorStop(0.45, "rgba(63,224,143,0.55)")
                    glow.addColorStop(1.0, "rgba(63,224,143,0.0)")
                    ctx.beginPath()
                    ctx.arc(dotX, dotY, 26, 0, Math.PI * 2)
                    ctx.fillStyle = glow
                    ctx.fill()

                    ctx.beginPath()
                    ctx.arc(dotX, dotY, 9, 0, Math.PI * 2)
                    ctx.fillStyle = BigScreenTheme.green
                    ctx.fill()

                    ctx.beginPath()
                    ctx.arc(dotX, dotY, 4, 0, Math.PI * 2)
                    ctx.fillStyle = "rgba(240,255,250,0.95)"
                    ctx.fill()
                }
            }

            Connections {
                target: joystickPad
                function onHorizontalFractionChanged() { padCanvas.requestPaint() }
                function onVerticalFractionChanged() { padCanvas.requestPaint() }
                function onDataAvailableChanged() { padCanvas.requestPaint() }
            }

            Component.onCompleted: requestPaint()
        }
    }

    /// 表格内通道输入进度条：轨道 + 填充 + 白色滑块 + 开关分档刻度。
    component ChannelBar: Item {
        id: channelBar

        property real fraction: 0
        property real signedFraction: 0.5
        property bool segmented: false
        property bool valid: false
        property color tone: BigScreenTheme.green

        implicitHeight: 12

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: BigScreenTheme.track
            border.width: 1
            border.color: Qt.rgba(0.09, 0.35, 0.41, 0.6)
        }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(0, Math.min(1, channelBar.fraction)) * parent.width
            radius: height / 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(channelBar.tone.r, channelBar.tone.g, channelBar.tone.b, 0.45) }
                GradientStop { position: 1.0; color: channelBar.tone }
            }
            visible: channelBar.valid
        }

        Item {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.width * 0.33
            visible: channelBar.segmented

            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: parent.height + 8
                color: Qt.rgba(0.09, 0.35, 0.41, 0.9)
            }
        }

        Item {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.width * 0.66
            visible: channelBar.segmented

            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: parent.height + 8
                color: Qt.rgba(0.09, 0.35, 0.41, 0.9)
            }
        }

        Rectangle {
            width: 11
            height: 11
            radius: 5.5
            y: (parent.height - height) / 2
            x: Math.max(0, Math.min(parent.width - width,
                                    channelBar.fraction * parent.width - width / 2))
            color: BigScreenTheme.textBright
            visible: channelBar.valid
        }
    }

    // =====================================================================
    // 顶部状态条
    // =====================================================================
    Item {
        id: statusStrip
        x: BigScreenTheme.pageMargin
        y: 3
        width: 1408
        height: 60

        Rectangle {
            anchors.fill: parent
            radius: BigScreenTheme.panelRadius
            border.color: BigScreenTheme.cardBorder
            color: BigScreenTheme.panelTop
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 16

            BsChip {
                readonly property bool receivingInput: root._rcReceiving || root._validStickAxes !== 0
                text: root._linkLost ? qsTr("未连接飞控")
                      : receivingInput ? qsTr("遥控输入在线") : qsTr("等待遥控输入")
                chipColor: receivingInput ? BigScreenTheme.green : BigScreenTheme.textWeak
            }

            Repeater {
                id: linkMetrics
                model: {
                    if (root._linkLost) return []
                    const metrics = []
                    if (root._rcReceiving)
                        metrics.push({ title: qsTr("通道数"), value: root._channelCount.toString(), tone: BigScreenTheme.text })
                    if (root._rcReceiving && root._rcFrameRateHz > 0)
                        metrics.push({ title: qsTr("通道更新率"), value: root._refreshRateText, tone: BigScreenTheme.text })
                    if (root._signalValid)
                        metrics.push({ title: qsTr("信号强度"), value: root._rcRssiText, tone: BigScreenTheme.text })
                    if (root._qualityLevel >= 0)
                        metrics.push({ title: qsTr("链路质量"), value: root._qualityText, tone: root._qualityTone })
                    if (root._rcLossText !== root._unprovided)
                        metrics.push({ title: qsTr("丢包率"), value: root._rcLossText, tone: BigScreenTheme.text })
                    return metrics
                }

                RowLayout {
                    id: linkMetric
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 24
                        color: BigScreenTheme.divider
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        QGCLabel {
                            text: linkMetric.modelData.title
                            color: BigScreenTheme.textSecondary
                            typographyRole: "caption"
                        }

                        QGCLabel {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: linkMetric.modelData.value
                            color: linkMetric.modelData.tone
                            typographyRole: "body-emphasis"
                        }
                    }
                }
            }
            Item {
                visible: linkMetrics.count === 0
                Layout.fillWidth: true
            }
        }
    }

    // =====================================================================
    // 左卡「摇杆实时输入」
    // =====================================================================
    Card {
        id: leftCard
        x: 16
        y: 72
        width: 619
        height: 339
        title: qsTr("摇杆实时输入")
        showHelp: true

        // 摇杆标题胶囊
        Rectangle {
            x: 50
            y: 51
            width: 123
            height: 25
            radius: 13
            color: Qt.rgba(0.09, 0.30, 0.35, 0.95)
            border.width: 1
            border.color: BigScreenTheme.borderSoft

            QGCLabel {
                anchors.centerIn: parent
                text: qsTr("左摇杆(偏航/油门)")
                color: BigScreenTheme.text
                typographyRole: "body-emphasis"
                font.weight: ScreenTools.emphasisFontWeight
            }
        }

        Rectangle {
            x: 260
            y: 51
            width: 123
            height: 25
            radius: 13
            color: Qt.rgba(0.09, 0.30, 0.35, 0.95)
            border.width: 1
            border.color: BigScreenTheme.borderSoft

            QGCLabel {
                anchors.centerIn: parent
                text: qsTr("右摇杆(横滚/俯仰)")
                color: BigScreenTheme.text
                typographyRole: "body-emphasis"
                font.weight: ScreenTools.emphasisFontWeight
            }
        }

        JoystickPad {
            x: 3
            y: 87
            horizontalFraction: root._yawFraction
            verticalFraction: root._throttleFraction
            dataAvailable: root._yawFraction >= 0 && root._throttleFraction >= 0
        }

        JoystickPad {
            x: 215
            y: 87
            horizontalFraction: root._rollFraction
            verticalFraction: root._pitchFraction
            dataAvailable: root._rollFraction >= 0 && root._pitchFraction >= 0
        }

        Rectangle {
            x: 411
            y: 100
            width: 1
            height: 190
            color: BigScreenTheme.divider
        }

        // 实时数值 4 行
        Repeater {
            model: [
                { role: qsTr("横滚 Roll"), icon: "/InstrumentValueIcons/swap.svg", channel: 0 },
                { role: qsTr("俯仰 Pitch"), icon: "/InstrumentValueIcons/refresh.svg", channel: 1 },
                { role: qsTr("油门 Thr"), icon: "/InstrumentValueIcons/arrow-outline-up.svg", channel: 2 },
                { role: qsTr("偏航 Yaw"), icon: "/InstrumentValueIcons/refresh.svg", channel: 3 }
            ]

            Item {
                id: valueRow
                required property var modelData
                required property int index

                x: 441
                y: 101 + index * 53
                width: 158
                height: 30

                /// 行间分隔线：让 4 行读数的基线对齐更清晰（与表格行距一致）。
                Rectangle {
                    visible: valueRow.index < 3
                    x: 0
                    y: parent.height + 11
                    width: parent.width
                    height: 1
                    color: BigScreenTheme.divider
                }

                QGCColoredImage {
                    x: 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    source: valueRow.modelData.icon
                    color: BigScreenTheme.text
                    sourceSize.height: 20
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    x: 32
                    anchors.verticalCenter: parent.verticalCenter
                    text: valueRow.modelData.role
                    color: BigScreenTheme.text
                    typographyRole: "subtitle"
                }

                QGCLabel {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property real fraction: [root._rollFraction, root._pitchFraction,
                                                      root._throttleFraction, root._yawFraction][valueRow.index]
                    readonly property int percent: valueRow.index === 2 ? Math.round(fraction * 100)
                                                                        : Math.round(fraction * 200 - 100)
                    text: fraction < 0 ? "—" : (valueRow.index !== 2 && percent > 0 ? "+" : "") + percent + "%"
                    color: fraction < 0 ? BigScreenTheme.textDisabled
                                        : percent >= 0 ? BigScreenTheme.green : BigScreenTheme.amber
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.strongFontWeight
                }
            }
        }
    }

    // =====================================================================
    // 右卡「通道监控与功能绑定」
    // =====================================================================
    Card {
        id: monitorCard
        x: 649
        y: 72
        width: 775
        height: 339
        title: qsTr("通道监控与功能绑定")
        trailingText: qsTr("只读 · RC_* 固件参数")

        // 表头
        QGCLabel {
            x: 19
            y: 41
            width: 44
            text: qsTr("通道")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
        }
        QGCLabel {
            x: 91
            y: 41
            width: 150
            text: qsTr("功能定义（固件参数）")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
        }
        QGCLabel {
            x: 240
            width: 123
            y: 41
            text: qsTr("类型")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
            horizontalAlignment: Text.AlignHCenter
        }
        QGCLabel {
            x: 411
            width: 143
            y: 41
            text: qsTr("输入进度")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
            horizontalAlignment: Text.AlignHCenter
        }
        QGCLabel {
            x: 588
            width: 90
            y: 41
            text: qsTr("百分比")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
            horizontalAlignment: Text.AlignHCenter
        }
        QGCLabel {
            x: 702
            width: 44
            y: 41
            text: qsTr("反向")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
            horizontalAlignment: Text.AlignHCenter
        }

        ListView {
            x: 0
            y: 63
            width: parent.width
            height: parent.height - y - 10
            clip: true
            spacing: 3
            model: root._channelRows

            delegate: Item {
                id: channelRow
                required property var modelData
                required property int index

                width: 758
                height: 30

                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    height: 30
                    radius: 6
                    color: channelRow.index % 2 === 0 ? BigScreenTheme.rowAlt : "transparent"
                }

                QGCLabel {
                    x: 19
                    anchors.verticalCenter: parent.verticalCenter
                    text: "CH" + channelRow.modelData.channel
                    color: BigScreenTheme.textHeader
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.strongFontWeight
                }

                Row {
                    x: 91
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    QGCLabel {
                        id: funcLabel
                        text: channelRow.modelData.func
                        color: BigScreenTheme.text
                        typographyRole: "subtitle"
                    }
                }

                // 类型胶囊：统一使用共享 BsChip 外观。
                BsChip {
                    x: 240
                    anchors.verticalCenter: parent.verticalCenter
                    width: 123
                    height: 22
                    text: root._typeText(channelRow.modelData.type)
                    chipColor: channelRow.index === 3 ? BigScreenTheme.amber : BigScreenTheme.accent
                    iconSource: root._typeIcon(channelRow.modelData.type)
                    horizontalPadding: 0
                    verticalPadding: 0
                }

                ChannelBar {
                    x: 411
                    anchors.verticalCenter: parent.verticalCenter
                    width: 143
                    height: 12
                    fraction: root._channelFraction(channelRow.index)
                    signedFraction: (root._channelSignedPercent(channelRow.index) === null ? 0
                                                                                         : root._channelSignedPercent(channelRow.index) / 200 + 0.5)
                    segmented: channelRow.modelData.type !== "center"
                    valid: root._channelValue(channelRow.index) >= 0
                    tone: {
                        if (channelRow.modelData.type !== "center")
                            return BigScreenTheme.green
                        const percent = root._channelSignedPercent(channelRow.index)
                        if (percent === null)
                            return BigScreenTheme.textDisabled
                        return percent >= 0 ? BigScreenTheme.green : BigScreenTheme.amber
                    }
                }

                QGCLabel {
                    x: 588
                    width: 90
                    anchors.verticalCenter: parent.verticalCenter
                    text: root._rowPercentText(channelRow.modelData)
                    color: root._rowPercentColor(channelRow.modelData)
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.strongFontWeight
                    horizontalAlignment: Text.AlignHCenter
                }

                // 反向 = 固件参数 RC_REV_n（仅 CH1–4）；点击确认后写入，状态回读固件值。
                BsSwitch {
                    id: rowReverseSwitch

                    x: 706
                    anchors.verticalCenter: parent.verticalCenter

                    readonly property string parameterName: "RC_REV_" + channelRow.modelData.channel
                    readonly property bool provided: channelRow.modelData.reverseProvided === true
                    checked: root._rowReverseChecked(channelRow.modelData)
                    operable: rowReverseSwitch.provided && root._canWriteRcSetup
                    hint: {
                        if (!rowReverseSwitch.provided)
                            return qsTr("固件只支持 CH1–4 反向")
                        return root._canWriteRcSetup
                                ? qsTr("写入固件参数 %1（上锁前有效，立即生效）").arg(rowReverseSwitch.parameterName)
                                : root._writeBlockedReason
                    }
                    onClicked: root._confirmRcWrite(rowReverseSwitch.parameterName, rowReverseSwitch.checked ? 0 : 1)
                }
            }
            ScrollBar.vertical: ScrollBar {
                width: 7
                policy: ScrollBar.AlwaysOn
                contentItem: Rectangle {
                    radius: 3
                    color: Qt.rgba(0.14, 0.52, 0.58, 0.9)
                }
            }
        }
    }

    // =====================================================================
    // 底部卡「单通道校准与调试」
    // =====================================================================
    Card {
        id: calibrationCard
        x: 16
        y: 427
        width: 1408
        height: 370
        title: qsTr("遥控校准与通道读数")
        trailingText: root._fingerprintNote

        // ---------------------------------------------------------- 左侧列表
        QGCLabel {
            x: 20
            y: 51
            text: qsTr("通道列表（%1）").arg(root._rcReceiving ? root._channelCount : 0)
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        Repeater {
            model: Math.min(root._listRows, root._channelRows.length)

            Rectangle {
                id: listRow
                required property int index
                /// 列表窗口内第 index 行对应的通道下标（随 _listOffset 滚动）。
                readonly property int rowIndex: listRow.index + root._listOffset

                x: 16
                y: 82 + index * 38.4
                width: 168
                height: 26
                radius: 5
                color: root._selectedChannel === listRow.rowIndex ? "transparent" : BigScreenTheme.rowActive
                border.width: 1
                border.color: root._selectedChannel === listRow.rowIndex ? BigScreenTheme.accent
                                                             : Qt.rgba(0.09, 0.35, 0.41, 0.8)

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: root._selectedChannel === listRow.rowIndex
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: BigScreenTheme.navActiveTop }
                        GradientStop { position: 1.0; color: BigScreenTheme.navActiveBottom }
                    }
                }

                QGCLabel {
                    x: 19
                    anchors.verticalCenter: parent.verticalCenter
                    text: "CH" + root._channelRows[listRow.rowIndex].channel
                    color: root._selectedChannel === listRow.rowIndex ? BigScreenTheme.textBright : BigScreenTheme.text
                    typographyRole: "subtitle"
                }

                QGCLabel {
                    x: 86
                    width: 78
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        const func = root._channelRows[listRow.rowIndex].func
                        return func.split(" ")[0]
                    }
                    color: root._selectedChannel === listRow.rowIndex ? BigScreenTheme.textBright : BigScreenTheme.textSecondary
                    typographyRole: "subtitle"
                    elide: Text.ElideRight
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._selectChannel(listRow.rowIndex)
                }
            }
        }

        ActionButton {
            x: 16
            y: 307
            width: 68
            height: 32
            iconSource: "/InstrumentValueIcons/cheveron-up.svg"
            operable: root._selectedChannel > 0
            hint: qsTr("选中上一通道")
            onClicked: root._selectChannel(root._selectedChannel - 1)
        }

        ActionButton {
            x: 93
            y: 307
            width: 68
            height: 32
            iconSource: "/InstrumentValueIcons/cheveron-down.svg"
            operable: root._selectedChannel < root._channelRows.length - 1
            hint: qsTr("选中下一通道")
            onClicked: root._selectChannel(root._selectedChannel + 1)
        }

        // ------------------------------------------------------ 中部校准内容
        QGCLabel {
            x: 225
            y: 51
            text: qsTr("当前通道：")
            color: BigScreenTheme.textHeader
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }

        QGCLabel {
            x: 325
            y: 51
            text: "CH" + root._selectedRow.channel + (root._selectedRow.func ? "  " + root._selectedRow.func : "")
            color: BigScreenTheme.accent
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }

        QGCLabel {
            x: 225
            y: 92
            text: qsTr("通道类型：")
            color: BigScreenTheme.textHeader
            typographyRole: "subtitle"
        }

        /// 通道类型：CH1–4 由固件固定为连续(回中)；模式开关通道在「飞行模式设置」页配置；
        /// 其余 CH6–16 在这里选择辅助开关功能并写入 RC_AUX_n（固件参数）。
        ReadonlyDropdown {
            id: typeDropdown

            x: 341
            y: 87
            width: 220
            height: 30

            readonly property int channel: root._selectedRow.channel
            readonly property bool auxConfigurable: root._hasAuxParameter(typeDropdown.channel) &&
                                                     root._selectedAux !== null
            text: typeDropdown.channel <= 4 ? qsTr("连续(回中)") + qsTr(" · 0%–100%")
                                            : root._typeText(root._selectedRow.type)
            interactive: typeDropdown.auxConfigurable && root._canWriteRcSetup
            hint: {
                if (typeDropdown.channel <= 4)
                    return qsTr("CH1–4 的通道类型由固件固定")
                if (typeDropdown.channel === root._modeChannel)
                    return qsTr("该通道已用作飞行模式开关，辅助功能不生效")
                if (!root._hasAuxParameter(typeDropdown.channel))
                    return qsTr("固件没有该通道的辅助功能参数（RC_AUX 从 CH6 起）")
                if (root._selectedAux === null)
                    return qsTr("飞控未上报 RC_AUX_%1").arg(typeDropdown.channel)
                return root._canWriteRcSetup
                        ? qsTr("选择辅助开关功能，写入固件参数 RC_AUX_%1（上锁前有效）").arg(typeDropdown.channel)
                        : root._writeBlockedReason
            }
            onClicked: {
                const channel = typeDropdown.channel
                const auxOptions = root._auxOptions
                root._openMenu(typeDropdown, auxOptions, root._selectedAux,
                               function(value) { root._confirmRcWrite("RC_AUX_" + channel, value) })
            }
        }

        // 实时输入
        Rectangle {
            x: 222
            y: 133
            visible: root._selectedValue >= 0
            width: 182
            height: 56
            radius: 7
            color: BigScreenTheme.rowActive
            border.width: 1
            border.color: BigScreenTheme.borderSoft

            QGCLabel {
                x: 12
                y: 4
                text: qsTr("实时输入")
                color: BigScreenTheme.textWeak
                typographyRole: "body-emphasis"
            }

            MetricCanvas {
                x: 20
                y: 19
                width: 158
                height: 34
                valueText: root._selectedValue.toString()
                unitText: root._selectedValue >= 0 ? qsTr("μs") : ""
                tone: root._selectedValue >= 0 ? BigScreenTheme.green : BigScreenTheme.textDisabled
                fontScale: 2.1
            }
        }

        RowLayout {
            x: 445
            y: 124
            width: 450
            visible: travelMetrics.count > 0
            spacing: 12

            QGCLabel {
                text: qsTr("校准行程")
                color: BigScreenTheme.textSecondary
                typographyRole: "caption"
            }

            Repeater {
                id: travelMetrics
                model: {
                    if (root._selectedChannel >= 4 || root._linkLost) return []
                    const channel = root._selectedRow.channel
                    return [
                        { label: qsTr("最小"), value: root._firmwareValue("RC_MIN_" + channel) },
                        { label: qsTr("中位"), value: root._firmwareValue("RC_TRIM_" + channel) },
                        { label: qsTr("最大"), value: root._firmwareValue("RC_MAX_" + channel) }
                    ].filter(metric => metric.value !== null)
                }

                ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 4

                    QGCLabel {
                        text: modelData.label
                        color: BigScreenTheme.textSecondary
                        typographyRole: "caption"
                    }

                    QGCLabel {
                        text: qsTr("%1 μs").arg(Math.round(modelData.value))
                        color: BigScreenTheme.text
                        typographyRole: "body-emphasis"
                    }
                }
            }
        }

        QGCLabel {
            x: 255
            y: 220
            visible: root._selectedPercent < 0
            text: root._linkLost ? qsTr("连接飞控后查看实时通道")
                                 : qsTr("等待 CH%1 输入").arg(root._selectedRow.channel)
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
        }

        BsBar {
            x: 255
            y: 218
            width: 593
            height: 18
            visible: root._selectedPercent >= 0
            value: root._selectedPercent / 100
            fillColor: BigScreenTheme.green
            glow: false
        }

        QGCLabel {
            x: 255
            y: 250
            visible: root._selectedPercent >= 0
            text: "0%"
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }

        QGCLabel {
            x: 503
            y: 250
            width: 90
            visible: root._selectedPercent >= 0
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("%1%").arg(root._selectedPercent)
            color: BigScreenTheme.accentBright
            typographyRole: "body-emphasis"
        }

        QGCLabel {
            x: 798
            y: 250
            width: 50
            visible: root._selectedPercent >= 0
            horizontalAlignment: Text.AlignRight
            text: "100%"
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }

        // ------------------------------------------------------ 右侧通道调试
        Rectangle {
            x: 911
            y: 59
            width: 1
            height: 236
            color: BigScreenTheme.divider
        }

        QGCLabel {
            x: 954
            y: 51
            visible: reverseSwitch.visible
            text: qsTr("通道方向")
            color: BigScreenTheme.textHeader
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }

        QGCLabel {
            x: 957
            y: 99
            visible: reverseSwitch.visible
            text: qsTr("反向")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        /// 通道反向 = 固件参数 RC_REV_n（仅 CH1–4）。点击后确认再写入，开关状态始终回读固件值。
        BsSwitch {
            id: reverseSwitch

            x: 1056
            y: 97

            readonly property string parameterName: "RC_REV_" + root._selectedRow.channel
            readonly property var firmwareValue: root._selectedChannel < 4
                                                 ? root._firmwareValue(reverseSwitch.parameterName) : null
            visible: !root._linkLost && reverseSwitch.firmwareValue !== null
            checked: reverseSwitch.firmwareValue === 1
            operable: reverseSwitch.firmwareValue !== null && root._canWriteRcSetup
            hint: {
                if (reverseSwitch.firmwareValue === null)
                    return root._selectedChannel < 4
                            ? qsTr("飞控未上报 %1").arg(reverseSwitch.parameterName)
                            : qsTr("固件只支持 CH1–4 反向")
                return root._canWriteRcSetup
                        ? qsTr("写入固件参数 %1（上锁前有效，立即生效）").arg(reverseSwitch.parameterName)
                        : root._writeBlockedReason
            }
            onClicked: root._confirmRcWrite(reverseSwitch.parameterName, reverseSwitch.checked ? 0 : 1)
        }

        // ---------------------------------------------------------- 主操作按钮
        ActionButton {
            x: 894
            y: 305
            width: 166
            height: 42
            label: root._calRunning ? qsTr("保存校准") : qsTr("开始校准")
            iconSource: "/InstrumentValueIcons/checkmark.svg"
            tone: BigScreenTheme.green
            primary: true
            operable: root._calRunning ? root._controlUnlocked : root._canStartCalibration
            hint: root._calRunning
                   ? (root._controlUnlocked ? qsTr("保存固件校准结果（MAV_CMD_USER_2 action=3）")
                                            : root._lockedReason)
                   : (root._canStartCalibration ? qsTr("开始遥控器行程校准（MAV_CMD_PREFLIGHT_CALIBRATION param4=1）")
                                                : root._lockedReason)
            onClicked: {
                if (!root._radioComponent || !(root._calRunning ? root._controlUnlocked : root._canStartCalibration))
                    return
                if (root._calRunning)
                    root._radioComponent.saveCalibration()
                else
                    root._radioComponent.startCalibration()
            }
        }

        ActionButton {
            x: 1075
            y: 305
            width: 155
            height: 42
            label: qsTr("取消校准")
            iconSource: "/InstrumentValueIcons/close.svg"
            operable: root._calRunning && root._controlUnlocked
            hint: root._calRunning ? (root._controlUnlocked
                                      ? qsTr("中止当前遥控器校准（MAV_CMD_USER_2 action=2）") : root._lockedReason)
                                   : qsTr("当前没有正在进行的校准")
            onClicked: {
                if (root._radioComponent && root._calRunning && root._controlUnlocked)
                    root._radioComponent.cancelCalibration()
            }
        }

        // -------------------------------------------- 校准维护（固件已实现的附加动作）
        ActionButton {
            x: 956
            y: 262
            width: 108
            height: 30
            label: qsTr("复制微调")
            operable: root._controlUnlocked && root._calState === 2 && root._rcUsable
            hint: root._calState === 2 ? qsTr("把本次行程校准结果复制为 RC 微调（MAV_CMD_USER_2 action=4）")
                                       : qsTr("需要先完成一次遥控器校准")
            onClicked: {
                if (root._radioComponent && root._controlUnlocked && root._calState === 2 && root._rcUsable)
                    root._radioComponent.copyTrims()
            }
        }

        ActionButton {
            x: 1073
            y: 262
            width: 108
            height: 30
            label: qsTr("CRSF 绑定")
            // 与 FlightRadioComponent::bindCrsf 一致：未解锁、链路正常且没有校准在进行。
            operable: root._controlUnlocked && !root._calRunning
            hint: root._controlUnlocked && !root._calRunning
                  ? qsTr("请求 ELRS 接收机进入绑定（MAV_CMD_USER_2 action=5）") : root._lockedReason
            onClicked: {
                if (root._radioComponent && root._controlUnlocked && !root._calRunning)
                    root._radioComponent.bindCrsf()
            }
        }

        /// 校准状态说明（替代效果图中的叠加文字占位）
        QGCLabel {
            x: 430
            y: 180
            text: root._calStateText
            color: root._calState === 2 ? BigScreenTheme.green
                                        : root._calState === 3 ? BigScreenTheme.amber
                                                               : BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
        }

        /// 固件经 STATUSTEXT 回传的校准 / 绑定提示：操作指引与失败原因（FlightRadioComponent::calibrationDetail）。
        QGCLabel {
            x: 430
            y: 203
            width: 540
            visible: root._calDetail !== ""
            text: root._calDetail
            color: BigScreenTheme.accentBright
            typographyRole: "body"
            elide: Text.ElideRight
        }

        /// RC_REV_n / RC_AUX_n 写入结果（以飞控回传值为准）。
        QGCLabel {
            x: 894
            y: 350
            width: 336
            visible: root._writeStatus !== ""
            text: root._writeStatus
            color: root._writeStatus.indexOf(qsTr("已写入")) === 0 ? BigScreenTheme.green
                   : root._writeStatus.indexOf(qsTr("失败")) >= 0 ? BigScreenTheme.amber : BigScreenTheme.textSecondary
            typographyRole: "body-emphasis"
            elide: Text.ElideRight
        }
    }
}
