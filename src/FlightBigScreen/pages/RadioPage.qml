import QtQuick
import QtQuick.Controls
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
///     RC_AUX_n / RC_REV_n 的只读真实值（功能绑定、反向、模式通道）；
/// 固件未暴露的 RC_MIN_n / RC_MAX_n / RC_TRIM_n / RC_CAL_OK 显示「未提供」，寄存器读数、
/// 响应曲线等无后端数据的位置一律标注未提供，不再渲染固定示意值。
Item {
    id: root

    objectName: "bigScreen_radioPage"

    property int moduleIndex: 0
    property int pageIndex: 0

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
    function _firmwareText(name) {
        const value = root._firmwareValue(name)
        return value === null ? root._unprovided : Math.round(value).toString()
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
            return root._unprovided
        return aux === 0 ? qsTr("未分配") : qsTr("辅助：%1").arg(root._modeFunctionLabel(aux))
    }
    function _channelSwitchType(channel) {
        if (channel <= 4)
            return "center"
        if (channel === root._modeChannel)
            return "mode"
        const aux = root._firmwareValue("RC_AUX_" + channel)
        return aux === null || aux === 0 ? "unassigned" : "two"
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
    readonly property bool _rcReceiving: root._channelCount > 0
    readonly property bool _sticksAvailable: root._channelCount >= 4
    readonly property bool _connected: root._vehicle !== null
    readonly property bool _linkLost: root._vehicle && root._vehicle.vehicleLinkManager
                                     ? root._vehicle.vehicleLinkManager.communicationLost : true
    readonly property bool _armed: root._vehicle ? root._vehicle.armed : false
    readonly property bool _flying: root._vehicle ? root._vehicle.flying : false
    readonly property bool _canCalibrate: root._connected && !root._armed && !root._flying
                                          && !root._linkLost

    readonly property int _calState: root._radioComponent ? root._radioComponent.calibrationState : 0
    readonly property int _calProgress: root._radioComponent ? root._radioComponent.calibrationProgress : 0

    /// 遥控器协议由固件固定为 CRSF/ELRS（USART3，elrs.c 只解析 CRSF 帧）。
    readonly property string _protocolText: "CRSF"

    // 页面实测 RC_CHANNELS 帧率（不读取、不假设固件配置值）。
    property var _channelFrameTimes: []
    property int _frameRateTick: 0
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
            const now = Date.now()
            const times = root._channelFrameTimes
            times.push(now)
            while (times.length > 90)
                times.shift()
            root._channelFrameTimes = times
            root._frameRateTick++
        }
    }

    // ---------------------------------------------------- 通道读取 / 百分比换算
    /// 1000 µs = 0 %，1500 µs = 50 %，2000 µs = 100 %；无效值返回 -1。
    function _channelValue(channelIndex) {
        if (!root._rcMonitor || channelIndex < 0 || channelIndex >= root._channelCount)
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

    // 摇杆盘取值：优先 rcMonitor 的 CH1–CH4（美国手：右横滚 / 右俯仰 / 左油门 / 左偏航），
    // 通道未上报时退回 FlightTelemetry 的归一化摇杆量。
    readonly property real _rollFraction: {
        if (root._channelValue(0) >= 0)
            return root._channelFraction(0)
        const norm = root._telemetryValue("rcRollNorm")
        return norm !== null ? Math.max(0, Math.min(1, norm)) : 0.5
    }
    readonly property real _pitchFraction: {
        if (root._channelValue(1) >= 0)
            return root._channelFraction(1)
        const norm = root._telemetryValue("rcPitchNorm")
        return norm !== null ? Math.max(0, Math.min(1, norm)) : 0.5
    }
    readonly property real _throttleFraction: {
        if (root._channelValue(2) >= 0)
            return root._channelFraction(2)
        const norm = root._telemetryValue("rcThrottleNorm")
        return norm !== null ? Math.max(0, Math.min(1, norm)) : 0.5
    }
    readonly property real _yawFraction: {
        if (root._channelValue(3) >= 0)
            return root._channelFraction(3)
        const norm = root._telemetryValue("rcYawNorm")
        return norm !== null ? Math.max(0, Math.min(1, norm)) : 0.5
    }
    readonly property bool _stickDataAvailable: root._channelValue(0) >= 0 || root._channelValue(1) >= 0
                                               || root._channelValue(2) >= 0 || root._channelValue(3) >= 0
                                               || root._telemetryValue("rcRollNorm") !== null

    // ------------------------------------------------------------ 通道绑定表
    // 功能/类型来自固件参数（RC_MODE_CH / RC_AUX_n / RC_REV_n）；CH1-4 的功能由
    // 固件固定，其余辅助通道按固件参数快照显示，未配置时显示「未分配」。
    readonly property var _channelRows: {
        const rows = []
        for (let channel = 1; channel <= 16; ++channel) {
            rows.push({
                channel: channel,
                func: root._channelFunctionText(channel),
                type: root._channelSwitchType(channel),
                reverse: root._firmwareValue("RC_REV_" + channel) === 1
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
            return qsTr("未上报")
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

    /// 通道「反向」为固件参数 RC_REV_n 的真实取值（只读展示）。
    function _rowReverseChecked(row) {
        return row.reverse === true
    }

    // ------------------------------------------------------- 顶部状态条文案
    // 链路数值全部取自 FlightLinkSummary：固件只在 validity_mask 对应位置位时
    // 才提供 RSSI / 链路质量，未提供时必须显示「未提供」而不是 0% / 0 dBm。
    /// 遥控链路（linkKind = 1）的固件回传：FCU_LINK_STATUS 按实例分别发布。
    readonly property var _rcLinkStatus: {
        const statuses = root._telemetry ? root._telemetry.linkStatuses : null
        if (!statuses)
            return null
        for (let index = 0; index < statuses.length; ++index) {
            if (Number(statuses[index].linkKind) === 1)
                return statuses[index]
        }
        return null
    }
    readonly property int _rcLinkValidity: root._rcLinkStatus ? Number(root._rcLinkStatus.validityMask) : 0
    readonly property bool _rcLinkFresh: root._rcLinkStatus !== null &&
                                         Number(root._rcLinkStatus.receiveAgeMs) >= 0 &&
                                         Number(root._rcLinkStatus.receiveAgeMs) < 5500
    /// validity_mask bit8 RSSI / bit9 LQ / bit10 packet loss。
    readonly property string _rcRssiText: {
        if (!root._rcLinkFresh || (root._rcLinkValidity & 0x100) === 0)
            return root._unprovided
        const value = Number(root._rcLinkStatus.rssiDbm)
        return Number.isFinite(value) ? value.toFixed(0) + qsTr(" dBm") : root._unprovided
    }
    readonly property string _rcLinkQualityText: {
        if (!root._rcLinkFresh || (root._rcLinkValidity & 0x200) === 0)
            return root._unprovided
        const value = Number(root._rcLinkStatus.linkQualityPermille)
        return Number.isFinite(value) ? (value / 10).toFixed(0) + "%" : root._unprovided
    }
    readonly property string _rcLossText: {
        if (!root._rcLinkFresh || (root._rcLinkValidity & 0x400) === 0)
            return root._unprovided
        const value = Number(root._rcLinkStatus.packetLossPpm)
        return Number.isFinite(value) ? (value / 10000).toFixed(1) + "%" : root._unprovided
    }
    readonly property string _refreshRateText: root._rcFrameRateHz > 0
                                               ? (root._rcFrameRateHz >= 10 ? root._rcFrameRateHz.toFixed(0)
                                                                            : root._rcFrameRateHz.toFixed(1)) + " Hz"
                                               : qsTr("未上报")
    readonly property string _signalText: root._rcRssiText !== root._unprovided
                                           ? root._rcRssiText : FlightLinkSummary.rssiText
    readonly property bool _signalValid: root._rcRssiText !== root._unprovided
                                         ? true : FlightLinkSummary.rssiValid
    readonly property string _qualityText: root._rcLinkQualityText !== root._unprovided
                                           ? root._rcLinkQualityText : FlightLinkSummary.qualityText
    readonly property real _qualityLevel: FlightLinkSummary.qualityLevel
    /// 信号格：按链路质量 0..1 点亮 4 格；未提供（<0）时全部暗态。
    readonly property int _signalBarCount: root._qualityLevel < 0
                                           ? 0
                                           : Math.max(0, Math.min(4, Math.round(root._qualityLevel * 4)))
    readonly property color _qualityTone: root._qualityLevel < 0 ? BigScreenTheme.textDisabled
                                        : root._qualityLevel >= 0.6 ? BigScreenTheme.green
                                        : root._qualityLevel >= 0.3 ? BigScreenTheme.amber
                                                                    : BigScreenTheme.red
    readonly property string _channelCountText: root._rcReceiving ? root._channelCount.toString() : qsTr("未上报")

    // -------------------------------------------------- 底部通道校准/调试状态
    property int _selectedChannel: 2

    readonly property var _selectedRow: {
        const index = Math.max(0, Math.min(root._selectedChannel, root._channelRows.length - 1))
        return root._channelRows[index]
    }
    readonly property int _selectedValue: root._channelValue(root._selectedChannel)
    readonly property string _selectedValueText: root._selectedValue >= 0 ? root._selectedValue.toString()
                                                                         : qsTr("未上报")
    readonly property int _selectedPercent: root._channelUnsignedPercent(root._selectedChannel)
    readonly property string _selectedPercentText: root._selectedPercent >= 0
                                                   ? qsTr("%1%").arg(root._selectedPercent) : qsTr("未上报")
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
        return root._canCalibrate ? qsTr("待校准") : qsTr("操作已锁定")
    }

    readonly property string _fingerprintNote: qsTr("只读 · 固件参数快照（RC_*）")

    // ------------------------------------------------------------- 通用组件
    /// 标准卡片：渐变底 + 1px 青色描边 + 渐变标题条。
    component Card: Item {
        id: card

        property string title: ""
        property string helpText: ""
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

    /// 只读下拉（通道映射模板 / 通道类型等无固化写入接口的配置项）。
    component ReadonlyDropdown: Rectangle {
        id: readonlyDropdown

        property string text: ""
        property string hint: ""
        property color tone: BigScreenTheme.accent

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
            cursorShape: Qt.PointingHandCursor

            ToolTip.visible: readonlyDropdown.hint !== "" && containsMouse
            ToolTip.text: readonlyDropdown.hint
            ToolTip.delay: 400
        }
    }

    /// 数值输入框（带上下调节箭头）。无固件写入接口时保持只读并给出提示。
    component ValueInput: Rectangle {
        id: valueInput

        property string text: ""
        property bool readonlyInput: true
        property string hint: qsTr("固件协议未提供写入")

        implicitHeight: 30
        radius: 6
        color: BigScreenTheme.rowActive
        border.width: 1
        border.color: BigScreenTheme.borderSoft

        QGCLabel {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: valueInput.text
            color: BigScreenTheme.textDisabled
            typographyRole: "subtitle"
        }

        Column {
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            QGCColoredImage {
                width: 11
                height: 10
                source: "/InstrumentValueIcons/cheveron-up.svg"
                color: BigScreenTheme.textWeak
                sourceSize.height: 10
                fillMode: Image.PreserveAspectFit
            }

            QGCColoredImage {
                width: 11
                height: 10
                source: "/InstrumentValueIcons/cheveron-down.svg"
                color: BigScreenTheme.textWeak
                sourceSize.height: 10
                fillMode: Image.PreserveAspectFit
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            ToolTip.visible: valueInput.hint !== "" && containsMouse
            ToolTip.text: valueInput.hint
            ToolTip.delay: 400
        }
    }

    /// 只读开关：复用共享 BsToggle 尺寸，禁用态保持完整可见的胶囊轮廓。
    component BsSwitch: BsToggle {
        id: switchItem

        property bool operable: false
        property string hint: qsTr("固件协议未提供写入")

        trackWidth: 40
        trackHeight: 24
        enabled: false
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
            cursorShape: Qt.PointingHandCursor

            ToolTip.visible: switchItem.hint !== "" && containsMouse
            ToolTip.text: switchItem.hint
            ToolTip.delay: 400
        }
    }

    /// Canvas 文本：绕过 typographyRole 的像素字号上限，用于效果图大号数值。
    /// 字号按 ScreenTools.defaultFontPixelHeight 等比换算，字体继承 ScreenTools.normalFontFamily。
    component CanvasText: Item {
        id: canvasText

        property string text: ""
        property color tone: BigScreenTheme.text
        property bool bold: true
        property string align: "left"
        property real fontScale: 3.0

        readonly property int pixelSize: Math.max(10, Math.round(ScreenTools.defaultFontPixelHeight * canvasText.fontScale))

        Canvas {
            id: textCanvas
            anchors.fill: parent

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.clearRect(0, 0, width, height)
                ctx.font = (canvasText.bold ? "bold " : "") + canvasText.pixelSize
                           + "px \"" + ScreenTools.normalFontFamily + "\""
                ctx.fillStyle = canvasText.tone.toString()
                ctx.textBaseline = "middle"
                ctx.textAlign = canvasText.align
                const x = canvasText.align === "center" ? width / 2
                        : canvasText.align === "right" ? width : 0
                ctx.fillText(canvasText.text, x, height / 2)
            }

            Connections {
                target: canvasText
                function onTextChanged() { textCanvas.requestPaint() }
                function onToneChanged() { textCanvas.requestPaint() }
                function onPixelSizeChanged() { textCanvas.requestPaint() }
            }

            Component.onCompleted: requestPaint()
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

            function repaint() {
                requestPaint()
            }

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
        x: 16
        y: 3
        width: 1408
        height: 60

        Rectangle {
            anchors.fill: parent
            radius: BigScreenTheme.panelRadius
            border.width: 1
            border.color: BigScreenTheme.border
            gradient: Gradient {
                GradientStop { position: 0.0; color: BigScreenTheme.panelHeaderTop }
                GradientStop { position: 1.0; color: BigScreenTheme.panelBottom }
            }
        }

        Rectangle {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            radius: 7
            color: root._connected && !root._linkLost ? BigScreenTheme.green : BigScreenTheme.red
        }

        QGCLabel {
            x: 42
            anchors.verticalCenter: parent.verticalCenter
            text: root._connected && !root._linkLost ? qsTr("遥控器已连接") : qsTr("遥控器未连接")
            color: root._connected && !root._linkLost ? BigScreenTheme.green : BigScreenTheme.red
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }

        Rectangle {
            x: 167
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 22
            color: BigScreenTheme.divider
        }

        QGCLabel {
            x: 181
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("协议：")
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        QGCLabel {
            x: 233
            anchors.verticalCenter: parent.verticalCenter
            text: root._protocolText
            color: BigScreenTheme.text
            typographyRole: "subtitle"
            font.weight: ScreenTools.strongFontWeight
        }

        Rectangle {
            x: 300
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 22
            color: BigScreenTheme.divider
        }

        QGCLabel {
            x: 306
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("通道数：")
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        QGCLabel {
            x: 375
            anchors.verticalCenter: parent.verticalCenter
            text: root._channelCountText
            color: BigScreenTheme.text
            typographyRole: "subtitle"
            font.weight: ScreenTools.strongFontWeight
        }

        QGCLabel {
            x: 409
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("刷新：")
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        QGCLabel {
            x: 461
            anchors.verticalCenter: parent.verticalCenter
            text: root._refreshRateText
            color: BigScreenTheme.text
            typographyRole: "subtitle"
            font.weight: ScreenTools.strongFontWeight
        }

        Rectangle {
            x: 528
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 22
            color: BigScreenTheme.divider
        }

        QGCLabel {
            x: 538
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("信号强度：")
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        QGCLabel {
            x: 630
            anchors.verticalCenter: parent.verticalCenter
            text: root._signalText
            color: root._signalValid ? BigScreenTheme.text : BigScreenTheme.textDisabled
            typographyRole: "subtitle"
            font.weight: ScreenTools.strongFontWeight
        }

        /// 信号格：按链路质量点亮 4 格，未提供时全部暗态。
        Row {
            x: 704
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Repeater {
                model: 4

                Rectangle {
                    required property int index
                    width: 5
                    height: 8 + index * 4
                    radius: 1
                    color: index < root._signalBarCount ? root._qualityTone : BigScreenTheme.track
                }
            }
        }

        Rectangle {
            x: 750
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 22
            color: BigScreenTheme.divider
        }

        QGCLabel {
            x: 764
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("链路质量：")
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        QGCLabel {
            x: 864
            anchors.verticalCenter: parent.verticalCenter
            text: root._qualityText
            color: root._qualityTone
            typographyRole: "subtitle"
            font.weight: ScreenTools.strongFontWeight
        }

        QGCLabel {
            x: 950
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("丢包：")
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        QGCLabel {
            x: 1000
            anchors.verticalCenter: parent.verticalCenter
            text: root._rcLossText
            color: root._rcLossText !== root._unprovided ? BigScreenTheme.text
                                                        : BigScreenTheme.textDisabled
            typographyRole: "subtitle"
            font.weight: ScreenTools.strongFontWeight
        }

        ActionButton {
            x: 1084
            y: 10
            width: 176
            height: 38
            label: qsTr("通道映射模板")
            iconSource: "/InstrumentValueIcons/layers.svg"
            operable: false
            hint: qsTr("固件协议未提供通道映射模板写入 / 读取接口")
        }

        ActionButton {
            x: 1273
            y: 10
            width: 124
            height: 38
            label: qsTr("一键清空")
            iconSource: "/InstrumentValueIcons/refresh.svg"
            operable: false
            hint: qsTr("固件协议未提供通道映射清空接口")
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
            dataAvailable: root._stickDataAvailable
        }

        JoystickPad {
            x: 215
            y: 87
            horizontalFraction: root._rollFraction
            verticalFraction: root._pitchFraction
            dataAvailable: root._stickDataAvailable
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
                    text: {
                        if (valueRow.modelData.channel === 2) {
                            const throttle = root._channelUnsignedPercent(2)
                            return throttle < 0 ? qsTr("未上报") : throttle + "%"
                        }
                        const percent = root._channelSignedPercent(valueRow.modelData.channel)
                        if (percent === null)
                            return qsTr("未上报")
                        return (percent > 0 ? "+" : "") + percent + "%"
                    }
                    color: {
                        if (valueRow.modelData.channel === 2) {
                            const throttle = root._channelUnsignedPercent(2)
                            return throttle < 0 ? BigScreenTheme.textDisabled : BigScreenTheme.green
                        }
                        const percent = root._channelSignedPercent(valueRow.modelData.channel)
                        if (percent === null)
                            return BigScreenTheme.textDisabled
                        return percent >= 0 ? BigScreenTheme.green : BigScreenTheme.amber
                    }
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

        Repeater {
            model: root._channelRows

            Item {
                id: channelRow
                required property var modelData
                required property int index

                y: 63 + index * 33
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

                BsSwitch {
                    x: 706
                    anchors.verticalCenter: parent.verticalCenter
                    checked: root._rowReverseChecked(channelRow.modelData)
                    operable: false
                }
            }
        }

        /// 表格右侧滚动条（装饰，提示 8 行通道列表）
        Rectangle {
            x: 766
            y: 71
            width: 4
            height: 248
            radius: 2
            color: Qt.rgba(0.09, 0.35, 0.41, 0.75)
        }

        Rectangle {
            x: 765
            y: 95
            width: 6
            height: 160
            radius: 3
            color: Qt.rgba(0.14, 0.52, 0.58, 0.9)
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
        title: qsTr("单通道校准与调试")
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
            model: Math.min(6, root._channelRows.length)

            Rectangle {
                id: listRow
                required property int index

                x: 16
                y: 82 + index * 38.4
                width: 168
                height: 26
                radius: 5
                color: root._selectedChannel === index ? "transparent" : BigScreenTheme.rowActive
                border.width: 1
                border.color: root._selectedChannel === index ? BigScreenTheme.accent
                                                             : Qt.rgba(0.09, 0.35, 0.41, 0.8)

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: root._selectedChannel === index
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: BigScreenTheme.navActiveTop }
                        GradientStop { position: 1.0; color: BigScreenTheme.navActiveBottom }
                    }
                }

                QGCLabel {
                    x: 19
                    anchors.verticalCenter: parent.verticalCenter
                    text: "CH" + root._channelRows[listRow.index].channel
                    color: root._selectedChannel === listRow.index ? BigScreenTheme.textBright : BigScreenTheme.text
                    typographyRole: "subtitle"
                }

                QGCLabel {
                    x: 86
                    width: 78
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        const func = root._channelRows[listRow.index].func
                        return func.split(" ")[0]
                    }
                    color: root._selectedChannel === listRow.index ? BigScreenTheme.textBright : BigScreenTheme.textSecondary
                    typographyRole: "subtitle"
                    elide: Text.ElideRight
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._selectedChannel = listRow.index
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
            onClicked: root._selectedChannel = Math.max(0, root._selectedChannel - 1)
        }

        ActionButton {
            x: 93
            y: 307
            width: 68
            height: 32
            iconSource: "/InstrumentValueIcons/cheveron-down.svg"
            operable: root._selectedChannel < Math.min(6, root._channelRows.length) - 1
            hint: qsTr("选中下一通道")
            onClicked: root._selectedChannel = Math.min(Math.min(6, root._channelRows.length) - 1,
                                                       root._selectedChannel + 1)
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
            text: "CH" + root._selectedRow.channel + "  " + root._selectedRow.func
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

        ReadonlyDropdown {
            x: 341
            y: 87
            width: 220
            height: 30
            text: root._typeText(root._selectedRow.type) + qsTr(" · 0%–100%")
            hint: qsTr("固件协议未提供通道类型写入接口")
        }

        // 实时输入
        Rectangle {
            x: 222
            y: 133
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
                valueText: root._selectedValueText
                unitText: root._selectedValue >= 0 ? qsTr("μs") : ""
                tone: root._selectedValue >= 0 ? BigScreenTheme.green : BigScreenTheme.textDisabled
                fontScale: 2.1
            }
        }

        QGCLabel {
            x: 445
            y: 118
            text: root._selectedChannel < 4 ? qsTr("寄存器读数（RC_MIN / RC_MAX / RC_TRIM）")
                                           : qsTr("寄存器读数（仅前 4 通道）")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }

        QGCLabel {
            x: 445
            y: 140
            text: qsTr("最小值")
            color: BigScreenTheme.textSecondary
            typographyRole: "body-emphasis"
        }

        ValueInput {
            x: 500
            y: 133
            width: 90
            height: 30
            text: root._selectedChannel < 4
                  ? root._firmwareText("RC_MIN_" + (root._selectedChannel + 1)) : root._unprovided
        }

        QGCLabel {
            x: 600
            y: 140
            text: qsTr("中位值")
            color: BigScreenTheme.textSecondary
            typographyRole: "body-emphasis"
        }

        ValueInput {
            x: 660
            y: 133
            width: 90
            height: 30
            text: root._selectedChannel < 4
                  ? root._firmwareText("RC_TRIM_" + (root._selectedChannel + 1)) : root._unprovided
        }

        QGCLabel {
            x: 765
            y: 140
            text: qsTr("最大值")
            color: BigScreenTheme.textSecondary
            typographyRole: "body-emphasis"
        }

        ValueInput {
            x: 835
            y: 133
            width: 90
            height: 30
            text: root._selectedChannel < 4
                  ? root._firmwareText("RC_MAX_" + (root._selectedChannel + 1)) : root._unprovided
        }

        // 0% ~ 100% 刻度条
        Rectangle {
            x: 255
            y: 218
            width: 593
            height: 24
            radius: 12
            color: BigScreenTheme.track
            border.width: 1
            border.color: Qt.rgba(0.09, 0.35, 0.41, 0.6)

            readonly property real valueFraction: Math.max(0, Math.min(1,
                                                                        (root._selectedPercent < 0 ? 0 : root._selectedPercent) / 100))

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.valueFraction * parent.width
                radius: parent.radius
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0.25, 0.88, 0.56, 0.75) }
                    GradientStop { position: 1.0; color: BigScreenTheme.green }
                }
            }

            Rectangle {
                width: 12
                height: 12
                radius: 6
                y: (parent.height - height) / 2
                x: Math.max(0, Math.min(parent.width - width,
                                        parent.valueFraction * parent.width - width / 2))
                color: BigScreenTheme.textBright
            }
        }

        QGCLabel {
            x: 256
            y: 250
            text: "0%"
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
        }

        QGCLabel {
            visible: root._selectedPercent > 8
            width: 90
            x: 255 + Math.round((root._selectedPercent < 0 ? 0 : root._selectedPercent) / 100 * 593) - 45
            y: 250
            text: root._selectedPercentText
            color: BigScreenTheme.accentBright
            typographyRole: "body-emphasis"
            font.weight: ScreenTools.emphasisFontWeight
            horizontalAlignment: Text.AlignHCenter
        }

        QGCLabel {
            x: 797
            y: 250
            width: 50
            text: "100%"
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
        }

        // 三个采集按钮
        ActionButton {
            x: 203
            y: 305
            width: 203
            height: 42
            label: qsTr("采集最小值")
            iconSource: "/InstrumentValueIcons/target.svg"
            operable: false
            hint: qsTr("固件协议未提供单步采集最小值接口；请使用校准流程")
        }

        ActionButton {
            x: 423
            y: 305
            width: 203
            height: 42
            label: qsTr("采集中位值")
            iconSource: "/InstrumentValueIcons/target.svg"
            operable: false
            hint: qsTr("固件协议未提供单步采集中位值接口；请使用校准流程")
        }

        ActionButton {
            x: 644
            y: 305
            width: 203
            height: 42
            label: qsTr("采集最大值")
            iconSource: "/InstrumentValueIcons/target.svg"
            operable: false
            hint: qsTr("固件协议未提供单步采集最大值接口；请使用校准流程")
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
            text: qsTr("通道调试")
            color: BigScreenTheme.textHeader
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }

        QGCLabel {
            x: 957
            y: 99
            text: qsTr("反向")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        BsSwitch {
            x: 1056
            y: 97
            // RC_REV_n 是固件参数的真实取值，这里只展示不写入。
            checked: root._firmwareValue("RC_REV_" + (root._selectedChannel + 1)) === 1
            operable: false
        }

        QGCLabel {
            x: 957
            y: 137
            text: qsTr("死区")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        ValueInput {
            x: 1054
            y: 132
            width: 100
            height: 30
            text: qsTr("未提供")
        }

        QGCLabel {
            x: 957
            y: 183
            text: qsTr("中点微调")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        ValueInput {
            x: 1054
            y: 178
            width: 100
            height: 30
            text: root._selectedChannel < 4
                  ? root._firmwareText("RC_TRIM_" + (root._selectedChannel + 1)) : root._unprovided
        }

        QGCLabel {
            x: 957
            y: 229
            text: qsTr("中性微调")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        ValueInput {
            x: 1054
            y: 224
            width: 100
            height: 30
            text: qsTr("未提供")
        }

        /// 线性响应曲线：固件未提供校准响应数据，只画刻度网格并标注未上报。
        Rectangle {
            x: 1189
            y: 118
            width: 188
            height: 139
            radius: 7
            color: "#041A21"
            border.width: 1
            border.color: Qt.rgba(0.09, 0.42, 0.48, 0.85)

            Canvas {
                id: curveCanvas
                anchors.fill: parent
                anchors.margins: 1

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.clearRect(0, 0, width, height)

                    ctx.strokeStyle = "rgba(35,224,230,0.16)"
                    ctx.lineWidth = 1
                    for (let step = 1; step < 4; ++step) {
                        const gx = width * step / 4
                        const gy = height * step / 4
                        ctx.beginPath()
                        ctx.moveTo(gx, 0)
                        ctx.lineTo(gx, height)
                        ctx.stroke()
                        ctx.beginPath()
                        ctx.moveTo(0, gy)
                        ctx.lineTo(width, gy)
                        ctx.stroke()
                    }
                }

                Component.onCompleted: requestPaint()
            }

            QGCLabel {
                anchors.centerIn: parent
                text: qsTr("未上报")
                color: BigScreenTheme.textWeak
                typographyRole: "caption"
            }
        }

        // ---------------------------------------------------------- 主操作按钮
        ActionButton {
            x: 894
            y: 305
            width: 166
            height: 42
            label: qsTr("应用并验证")
            iconSource: "/InstrumentValueIcons/checkmark.svg"
            tone: BigScreenTheme.green
            primary: true
            operable: root._canCalibrate
            hint: root._canCalibrate ? qsTr("保存固件校准结果（FlightRadioComponent.saveCalibration）")
                                    : qsTr("飞控已解锁 / 飞行中 / 链路中断：校准操作已锁定")
            onClicked: {
                if (!root._radioComponent || !root._canCalibrate)
                    return
                if (root._calState === 1)
                    root._radioComponent.saveCalibration()
                else if (root._calState !== 1)
                    root._radioComponent.startCalibration()
            }
        }

        ActionButton {
            x: 1075
            y: 305
            width: 153
            height: 42
            label: qsTr("保存配置")
            iconSource: "/InstrumentValueIcons/save-disk.svg"
            operable: root._calState === 1
            hint: root._calState === 1 ? qsTr("保存当前校准结果")
                                        : qsTr("固件协议未提供独立保存接口；请先完成校准")
            onClicked: {
                if (root._radioComponent && root._calState === 1)
                    root._radioComponent.saveCalibration()
            }
        }

        ActionButton {
            x: 1244
            y: 305
            width: 155
            height: 42
            label: qsTr("取消校准")
            iconSource: "/InstrumentValueIcons/close.svg"
            operable: root._calRunning
            hint: root._calRunning ? qsTr("中止当前遥控器校准（MAV_CMD_USER_2 action=2）")
                                    : qsTr("当前没有正在进行的校准")
            onClicked: {
                if (root._radioComponent && root._calRunning)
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
            operable: root._canCalibrate && !root._calRunning && root._calState === 2
            hint: qsTr("把本次行程校准结果复制为 RC 微调（MAV_CMD_USER_2 action=4）")
            onClicked: {
                if (root._radioComponent)
                    root._radioComponent.copyTrims()
            }
        }

        ActionButton {
            x: 1073
            y: 262
            width: 108
            height: 30
            label: qsTr("CRSF 绑定")
            operable: root._connected && !root._calRunning
            hint: qsTr("请求 ELRS 接收机进入绑定（MAV_CMD_USER_2 action=5）")
            onClicked: {
                if (root._radioComponent)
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
    }
}
