import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// 飞行准备 → 安全设置（大屏版）。
///
/// 版面按 1672×941 最终效果图 02_飞行准备/07_安全设置.png 复刻：
/// 内容区原点 (232,114)，页面尺寸 1440×827，页面内坐标 = 效果图坐标 − (232,114)。
///
/// 数据边界（强制）：
/// - 只读真实来源：`Vehicle.flightTelemetry`（FlightTelemetryFactGroup 的
///   familyReceiveAgeMs / familyStale / prearmChecks / sensorHealthStatuses /
///   linkStatuses 与事实字段 failsafeLevel、rcReceiverFailsafe、solverStatus、
///   controllableDofMask、degradedDofMask、controlReasonCode、actuatorAvailableMask、
///   actuatorOutputPolicyId、actuatorFeedbackCapability 等）、
///   `Vehicle.homePosition`、电池 FactGroup。
/// - Flight 固件协议没有写入口的失效保护阈值、地理围栏几何、RTH 高度/速度、
///   高度/距离限制、安全策略开关一律显示「未提供」，控件保持禁用并在卡片标题
///   行标注「固件协议未提供」；页面不编造任何配置值，也不伪造飞控动作。
/// - 「控制与执行机构」卡展示 FCU_CONTROL_STATUS / FCU_ACTUATOR_STATUS 的真实回传。
Item {
    id: root
    objectName: "bigScreen_safetyPage"

    property int moduleIndex: 0
    property int pageIndex: 0

    // ------------------------------------------------------------------ theme
    readonly property color _text: BigScreenTheme.text
    readonly property color _textSecondary: BigScreenTheme.textSecondary
    readonly property color _textWeak: BigScreenTheme.textWeak
    readonly property color _textDisabled: BigScreenTheme.textDisabled
    readonly property color _green: BigScreenTheme.green
    readonly property color _amber: BigScreenTheme.amber
    readonly property color _red: BigScreenTheme.red
    readonly property color _accent: BigScreenTheme.accent
    readonly property color _accentBright: BigScreenTheme.accentBright
    readonly property color _blue: BigScreenTheme.blue
    readonly property color _borderSoft: BigScreenTheme.borderSoft
    readonly property color _rowAlt: BigScreenTheme.rowAlt

    /// 示意图美术色（地平仪/围栏/返航示意等 Canvas 装饰，不用于文本与控件）。
    readonly property color _sketchFence: "#37E08D"
    readonly property color _sketchFenceDim: "#1C8F68"
    readonly property color _sketchSky: "#0C8CF0"

    readonly property string _unprovided: qsTr("未提供")
    readonly property string _notReported: qsTr("未上报")

    // ------------------------------------------------------------------- data
    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: _vehicle ? _vehicle.flightTelemetry : null
    readonly property bool _communicationLost: _vehicle && _vehicle.vehicleLinkManager
                                               ? _vehicle.vehicleLinkManager.communicationLost
                                               : true
    readonly property var _battery: _vehicle && _vehicle.batteries && _vehicle.batteries.count > 0
                                    ? _vehicle.batteries.get(0)
                                    : null

    /// 每秒推进一次，驱动遥测年龄门槛与 Canvas 重绘。
    property int _ageTick: 0
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: root._ageTick++
    }

    readonly property var _receiveAges: {
        root._ageTick
        return root._telemetry && root._telemetry.familyReceiveAgeMs
               ? root._telemetry.familyReceiveAgeMs : ({})
    }
    readonly property var _familyStale: {
        root._ageTick
        return root._telemetry && root._telemetry.familyStale ? root._telemetry.familyStale : ({})
    }
    readonly property var _prearmChecks: {
        root._ageTick
        return root._telemetry ? root._telemetry.prearmChecks : []
    }
    readonly property var _sensorHealthStatuses: {
        root._ageTick
        return root._telemetry ? root._telemetry.sensorHealthStatuses : []
    }

    function _factValue(name) {
        if (!root._telemetry || !root._telemetry.factExists(name))
            return null
        const fact = root._telemetry.getFact(name)
        return fact ? fact.rawValue : null
    }

    /// 固件参数快照：安全保护组（SAF_*），只读展示。
    readonly property var _firmwareParameters: root._telemetry ? root._telemetry.firmwareParameters : null
    function _firmwareValue(name) {
        const parameters = root._firmwareParameters
        if (!parameters || parameters[name] === undefined || parameters[name] === null)
            return null
        const value = Number(parameters[name])
        return Number.isFinite(value) ? value : null
    }
    function _safetyParameterRows() {
        const rows = [
            { label: qsTr("遥控丢失超时"), name: "SAF_RC_LOST_MS", units: qsTr(" ms"), decimals: 0 },
            { label: qsTr("遥控恢复确认"), name: "SAF_RC_BACK_MS", units: qsTr(" ms"), decimals: 0 },
            { label: qsTr("导航进入确认"), name: "SAF_NAV_ENT_MS", units: qsTr(" ms"), decimals: 0 },
            { label: qsTr("姿态标准差门限"), name: "SAF_ATT_STD_RAD", units: qsTr(" rad"), decimals: 3 },
            { label: qsTr("位置标准差门限"), name: "SAF_POS_STD_M", units: qsTr(" m"), decimals: 2 },
            { label: qsTr("强制地理围栏"), name: "SAF_GEOFENCE", units: "", decimals: 0, flag: true }
        ]
        for (let index = 0; index < rows.length; ++index) {
            const value = root._firmwareValue(rows[index].name)
            if (value === null) {
                rows[index].valueText = root._unprovided
                rows[index].valueColor = root._textWeak
            } else if (rows[index].flag) {
                rows[index].valueText = value >= 0.5 ? qsTr("已启用") : qsTr("未启用")
                rows[index].valueColor = value >= 0.5 ? root._green : root._textSecondary
            } else {
                rows[index].valueText = value.toFixed(rows[index].decimals) + rows[index].units
                rows[index].valueColor = root._text
            }
        }
        return rows
    }

    function _familyFreshnessLimitMs(family) {
        return ["operation", "navigation", "actuator", "prearm", "time"].indexOf(family) >= 0
               ? 1000 : 5500
    }

    /// 遥测域状态：未连接 / 通信中断 / 等待遥测 / 数据超时 / 已接收。
    function _familyStatus(availableName) {
        if (!root._vehicle)
            return qsTr("未连接")
        if (root._communicationLost)
            return qsTr("通信中断")
        const raw = root._factValue(availableName)
        const available = raw === true || Number(raw) === 1
        if (!available)
            return qsTr("等待遥测")
        const family = availableName.substring(0, availableName.length - 9)
        const ageMs = Number(root._receiveAges[family])
        if (!Number.isFinite(ageMs) || ageMs < 0)
            return qsTr("等待遥测")
        return ageMs > root._familyFreshnessLimitMs(family) ? qsTr("数据超时") : qsTr("已接收")
    }

    function _familyStatusColor(statusText) {
        if (statusText === qsTr("已接收"))
            return root._accent
        if (statusText === qsTr("数据超时"))
            return root._amber
        if (statusText === qsTr("通信中断"))
            return root._red
        return root._textWeak
    }

    function _failsafeLevelValue() {
        if (root._familyStatus("operationAvailable") !== qsTr("已接收"))
            return null
        const raw = Number(root._factValue("failsafeLevel"))
        return Number.isInteger(raw) && raw >= 0 && raw <= 3 ? raw : null
    }

    function _rcFailsafeActive() {
        const raw = root._factValue("rcReceiverFailsafe")
        return raw === true || Number(raw) === 1
    }

    function _batteryPercentValue() {
        if (!root._battery)
            return null
        const raw = Number(root._battery.percentRemaining.rawValue)
        if (!Number.isFinite(raw) || raw < 0 || raw > 100)
            return null
        return raw
    }

    function _homeCoordinate() {
        if (!root._vehicle)
            return null
        const home = root._vehicle.homePosition
        if (!home || !home.isValid)
            return null
        const latitude = Number(home.latitude)
        const longitude = Number(home.longitude)
        if (!Number.isFinite(latitude) || !Number.isFinite(longitude))
            return null
        if (Math.abs(latitude) < 1e-7 && Math.abs(longitude) < 1e-7)
            return null
        return home
    }

    function _homePositionText() {
        const home = root._homeCoordinate()
        if (!home)
            return root._unprovided
        const latitude = Number(home.latitude)
        const longitude = Number(home.longitude)
        const latText = Math.abs(latitude).toFixed(6) + "°" + (latitude >= 0 ? "N" : "S")
        const lonText = Math.abs(longitude).toFixed(6) + "°" + (longitude >= 0 ? "E" : "W")
        return lonText + "  " + latText
    }

    // ------------------------------------------------ 控制 / 执行机构回传
    function _solverStatusText(value) {
        switch (Number(value)) {
        case 0: return qsTr("未运行")
        case 1: return qsTr("已求解")
        case 2: return qsTr("精度不足")
        case 3: return qsTr("迭代上限")
        case 4: return qsTr("原始不可行")
        case 5: return qsTr("对偶不可行")
        case 6: return qsTr("数值失败")
        case 7: return qsTr("截止超时")
        case 8: return qsTr("输入无效")
        default: return root._unprovided
        }
    }

    /// 自由度掩码：bit0 推力、bit1 滚转、bit2 俯仰、bit3 偏航。
    function _dofText(value) {
        if (value === null || value === undefined)
            return root._unprovided
        const mask = Number(value)
        if (!Number.isFinite(mask) || mask < 0)
            return root._unprovided
        const names = [qsTr("推力"), qsTr("滚转"), qsTr("俯仰"), qsTr("偏航")]
        const active = []
        for (let index = 0; index < names.length; ++index) {
            if (Math.round(mask) & (1 << index))
                active.push(names[index])
        }
        return active.length > 0 ? active.join("/") : qsTr("无")
    }

    function _hexText(value) {
        if (value === null || value === undefined)
            return root._unprovided
        const number = Number(value)
        return Number.isFinite(number) ? "0x" + Math.round(number).toString(16).toUpperCase()
                                      : root._unprovided
    }

    function _reasonText(value) {
        if (value === null || value === undefined)
            return root._unprovided
        const number = Number(value)
        if (!Number.isFinite(number))
            return root._unprovided
        return number === 0 ? qsTr("无") : "0x" + Math.round(number).toString(16).toUpperCase()
    }

    /// 控制 / 执行机构卡片行：全部来自 FCU_CONTROL_STATUS 与 FCU_ACTUATOR_STATUS。
    readonly property var _controlRows: {
        root._ageTick
        const available = root._familyStatus("controlAvailable") === qsTr("已接收") ||
                          root._familyStatus("actuatorAvailable") === qsTr("已接收")
        const solver = root._factValue("solverStatus")
        const degraded = root._factValue("degradedDofMask")
        const degradedMask = Number(degraded)
        const degradedActive = Number.isFinite(degradedMask) && degradedMask > 0
        return [
            { icon: "/InstrumentValueIcons/target.svg", label: qsTr("求解器状态"),
              statusText: available ? root._solverStatusText(solver) : root._unprovided,
              statusColor: !available ? root._textWeak
                            : Number(solver) === 1 ? root._green : root._amber },
            { icon: "/InstrumentValueIcons/gimbal-2.svg", label: qsTr("可控自由度"),
              statusText: available ? root._dofText(root._factValue("controllableDofMask")) : root._unprovided,
              statusColor: available ? root._accent : root._textWeak },
            { icon: "/InstrumentValueIcons/exclamation-outline.svg", label: qsTr("降级自由度"),
              statusText: available ? root._dofText(degraded) : root._unprovided,
              statusColor: !available ? root._textWeak : degradedActive ? root._amber : root._green },
            { icon: "/InstrumentValueIcons/cog.svg", label: qsTr("控制原因码"),
              statusText: available ? root._reasonText(root._factValue("controlReasonCode")) : root._unprovided,
              statusColor: available ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/radar.svg", label: qsTr("执行机构掩码"),
              statusText: available ? root._hexText(root._factValue("actuatorAvailableMask")) : root._unprovided,
              statusColor: available ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/layers.svg", label: qsTr("输出策略 / 反馈"),
              statusText: available
                          ? root._hexText(root._factValue("actuatorOutputPolicyId")) + " / " +
                            root._hexText(root._factValue("actuatorFeedbackCapability"))
                          : root._unprovided,
              statusColor: available ? root._text : root._textWeak }
        ]
    }

    /// 预解锁检查统计（真实 FCU_PREARM_STATUS 结果）。
    function _prearmStats() {
        const stats = { available: false, fresh: 0, passed: 0, failed: 0, warning: 0 }
        const status = root._familyStatus("prearmAvailable")
        if (status !== qsTr("已接收"))
            return stats
        stats.available = true
        const checks = root._prearmChecks
        for (let index = 0; index < checks.length; ++index) {
            const ageMs = Number(checks[index].receiveAgeMs)
            if (!Number.isFinite(ageMs) || ageMs > root._familyFreshnessLimitMs("prearm"))
                continue
            ++stats.fresh
            const state = Number(checks[index].checkState)
            if (state === 1)
                ++stats.passed
            else if (state === 2)
                ++stats.failed
            else if (state === 3)
                ++stats.warning
        }
        return stats
    }

    /// 总览行状态图标：绿=已启用/已配置、红=已触发、琥珀=超时、灰=未提供。
    function _stateIcon(statusText) {
        switch (statusText) {
        case qsTr("已启用"):
        case qsTr("已配置"):
            return "/InstrumentValueIcons/checkmark-outline.svg"
        case qsTr("已触发"):
        case qsTr("通信中断"):
            return "/InstrumentValueIcons/exclamation-outline.svg"
        case qsTr("数据超时"):
            return "/InstrumentValueIcons/time.svg"
        case qsTr("已上报"):
        case qsTr("已接收"):
        case qsTr("仅电池遥测"):
            return "/InstrumentValueIcons/information-outline.svg"
        default:
            return "/InstrumentValueIcons/minus-outline.svg"
        }
    }

    /// 安全状态总览 6 行；每行状态只由真实遥测字段推导，未知即「未提供/未上报」。
    function _buildOverviewRows() {
        const rows = []

        // 1. 失控保护：FCU_OPERATION_STATUS.failsafeLevel + FCU_RC_INPUT_STATUS.rcReceiverFailsafe
        let failsafeText = root._notReported
        let failsafeColor = root._textWeak
        const failsafeLevel = root._failsafeLevelValue()
        const operationStatus = root._familyStatus("operationAvailable")
        if (!root._vehicle) {
            failsafeText = qsTr("未连接")
        } else if (root._communicationLost) {
            failsafeText = qsTr("通信中断")
            failsafeColor = root._red
        } else if (root._rcFailsafeActive()) {
            failsafeText = qsTr("已触发")
            failsafeColor = root._red
        } else if (failsafeLevel !== null) {
            failsafeText = qsTr("已启用")
            failsafeColor = root._green
        } else {
            failsafeText = operationStatus
            failsafeColor = root._familyStatusColor(operationStatus)
        }
        rows.push({ label: qsTr("失控保护"), icon: "/InstrumentValueIcons/shield.svg",
                    statusText: failsafeText, statusColor: failsafeColor,
                    statusIcon: root._stateIcon(failsafeText) })

        // 2. 低电量保护：电池百分比真实存在只说明电池遥测可用，保护阈值/动作由固件提供，
        //    因此状态写成「仅电池遥测」，不能读成低电量保护已配置或已启用。
        let batteryText = root._notReported
        let batteryColor = root._textWeak
        if (!root._vehicle) {
            batteryText = qsTr("未连接")
        } else if (root._batteryPercentValue() === null) {
            batteryText = root._notReported
        } else {
            batteryText = qsTr("仅电池遥测")
            batteryColor = root._accent
        }
        rows.push({ label: qsTr("低电量保护"), icon: "/InstrumentValueIcons/battery-half.svg",
                    statusText: batteryText, statusColor: batteryColor,
                    statusIcon: root._stateIcon(batteryText) })

        // 3. 地理围栏：SAF_GEOFENCE 表示是否强制围栏；几何与半径仍由任务装订。
        const fenceRequired = root._firmwareValue("SAF_GEOFENCE")
        const fenceText = fenceRequired === null ? root._unprovided
                          : fenceRequired >= 0.5 ? qsTr("强制启用") : qsTr("未启用")
        rows.push({ label: qsTr("地理围栏"), icon: "/InstrumentValueIcons/location.svg",
                    statusText: fenceText,
                    statusColor: fenceRequired === null ? root._textWeak
                                 : fenceRequired >= 0.5 ? root._green : root._textSecondary,
                    statusIcon: root._stateIcon(fenceText) })
        // 4-5. 高度限制 / 距离限制：Flight 固件协议未上报配置。
        rows.push({ label: qsTr("高度限制"), icon: "/InstrumentValueIcons/arrow-outline-up.svg",
                    statusText: root._unprovided, statusColor: root._textWeak,
                    statusIcon: root._stateIcon(root._unprovided) })
        rows.push({ label: qsTr("距离限制"), icon: "/InstrumentValueIcons/swap.svg",
                    statusText: root._unprovided, statusColor: root._textWeak,
                    statusIcon: root._stateIcon(root._unprovided) })

        // 6. 返航点：homePosition 是飞控真实上报的返航点；RTH 参数本身未上报。
        const home = root._homeCoordinate()
        rows.push({
            label: qsTr("返航设置"),
            icon: "/InstrumentValueIcons/home.svg",
            statusText: home ? qsTr("已上报") : root._notReported,
            statusColor: home ? root._accent : root._textWeak,
            statusIcon: root._stateIcon(home ? qsTr("已上报") : root._notReported)
        })
        return rows
    }

    readonly property var _overviewRows: root._buildOverviewRows()

    function _prearmAllPassed() {
        const stats = root._prearmStats()
        return stats.available && stats.fresh > 0 && stats.failed === 0 && stats.warning === 0
               && stats.passed === stats.fresh
    }

    function _disarmPolicyChecked() {
        if (!root._vehicle)
            return false
        if (root._familyStatus("operationAvailable") === qsTr("已接收")) {
            const raw = Number(root._factValue("armState"))
            if (Number.isInteger(raw))
                return raw === 0 || raw === 3
        }
        return !root._vehicle.armed
    }

    // -------------------------------------------------------------- 绘制工具
    function _canvasColor(colorValue, alpha) {
        if (colorValue === undefined || colorValue === null)
            return "rgba(0,0,0,0)"
        // 字符串色值没有 r/g/b 分量，先解析为整数，避免拼出非法的 "rgba(NaN,...)"。
        if (typeof colorValue === "string") {
            const hex = colorValue.trim()
            if (hex.charAt(0) === "#" && (hex.length === 7 || hex.length === 9)) {
                const offset = hex.length === 9 ? 3 : 1
                return "rgba(" + parseInt(hex.substring(offset, offset + 2), 16) + ","
                        + parseInt(hex.substring(offset + 2, offset + 4), 16) + ","
                        + parseInt(hex.substring(offset + 4, offset + 6), 16) + "," + alpha + ")"
            }
            return hex
        }
        return "rgba(" + Math.round(colorValue.r * 255) + ","
                + Math.round(colorValue.g * 255) + ","
                + Math.round(colorValue.b * 255) + "," + alpha + ")"
    }

    // ------------------------------------------------------------- 共用组件
    /// 面板外框：深青渐变 + 1 px 描边 + 40 px 标题行。
    component SafeCard: Item {
        id: card

        property string title: ""
        property string subtitle: ""
        property bool showHeader: true
        property color accentColor: BigScreenTheme.border
        default property alias content: body.data
        property alias headerTrailing: trailingRow.data

        Rectangle {
            anchors.fill: parent
            radius: BigScreenTheme.panelRadius
            border.width: 1
            border.color: card.accentColor
            gradient: Gradient {
                GradientStop { position: 0.0; color: BigScreenTheme.panelTop }
                GradientStop { position: 1.0; color: BigScreenTheme.panelBottom }
            }
        }

        Rectangle {
            id: headerBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: card.showHeader ? BigScreenTheme.panelHeaderHeight : 0
            visible: card.showHeader
            radius: BigScreenTheme.panelRadius
            gradient: Gradient {
                GradientStop { position: 0.0; color: BigScreenTheme.panelHeaderTop }
                GradientStop { position: 1.0; color: BigScreenTheme.panelHeaderBottom }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 8

                QGCLabel {
                    text: card.title
                    color: BigScreenTheme.textHeader
                    typographyRole: "title"
                    font.weight: ScreenTools.strongFontWeight
                }

                QGCLabel {
                    Layout.alignment: Qt.AlignVCenter
                    visible: card.subtitle !== ""
                    text: card.subtitle
                    color: BigScreenTheme.textWeak
                    typographyRole: "micro"
                }

                Item { Layout.fillWidth: true }

                RowLayout {
                    id: trailingRow
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: BigScreenTheme.borderSoft
            }
        }

        Item {
            id: body
            anchors.fill: parent
        }
    }

    /// 下拉框外观（仅视觉；固件无写入接口，整行 enabled:false）。
    component FieldBox: Rectangle {
        id: field
        property string text: ""
        property bool showChevron: true
        implicitHeight: 39
        radius: 6
        border.width: 1
        border.color: Qt.rgba(0.16, 0.72, 0.78, 0.42)
        gradient: Gradient {
            GradientStop { position: 0.0; color: BigScreenTheme.innerPanelTop }
            GradientStop { position: 1.0; color: BigScreenTheme.innerPanelBottom }
        }

        QGCLabel {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: chevron.left
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            text: field.text
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
            elide: Text.ElideRight
        }

        QGCColoredImage {
            id: chevron
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            visible: field.showChevron
            width: 12
            height: 12
            source: "/InstrumentValueIcons/cheveron-down.svg"
            color: BigScreenTheme.accent
            sourceSize.height: 12
            fillMode: Image.PreserveAspectFit
        }
    }

    /// 数值输入框外观：数值 + 单位 + 步进箭头（只读禁用）。
    component NumberBox: Rectangle {
        id: numberField
        property string text: ""
        property string unit: ""
        implicitHeight: 39
        radius: 6
        border.width: 1
        border.color: Qt.rgba(0.16, 0.72, 0.78, 0.42)
        gradient: Gradient {
            GradientStop { position: 0.0; color: BigScreenTheme.innerPanelTop }
            GradientStop { position: 1.0; color: BigScreenTheme.innerPanelBottom }
        }

        QGCLabel {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: numberField.text
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
        }

        QGCLabel {
            anchors.right: stepper.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            visible: numberField.unit !== ""
            text: numberField.unit
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }

        Column {
            id: stepper
            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            QGCColoredImage {
                width: 11
                height: 11
                source: "/InstrumentValueIcons/cheveron-up.svg"
                color: BigScreenTheme.accent
                sourceSize.height: 11
                fillMode: Image.PreserveAspectFit
            }
            QGCColoredImage {
                width: 11
                height: 11
                source: "/InstrumentValueIcons/cheveron-down.svg"
                color: BigScreenTheme.accent
                sourceSize.height: 11
                fillMode: Image.PreserveAspectFit
            }
        }
    }

    /// 行内图标 + 中文标签。
    component RowIcon: QGCColoredImage {
        width: 18
        height: 18
        color: BigScreenTheme.accent
        sourceSize.height: 18
        fillMode: Image.PreserveAspectFit
    }

    component RowLabel: QGCLabel {
        color: BigScreenTheme.text
        typographyRole: "body"
    }

    /// 禁用态开关（固件协议未提供写接口）：共享 BsToggle 尺寸，
    /// 叠加 1 px 轮廓保证禁用态在渐变标题条上仍可辨认。
    component ReadOnlyToggle: BsToggle {
        trackWidth: 48
        trackHeight: 26
        checked: false
        enabled: false
        opacity: 1.0

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(0.30, 0.50, 0.55, 0.85)
        }
    }

    /// 说明图标 ⓘ。
    component InfoGlyph: Item {
        width: 18
        height: 18

        QGCColoredImage {
            anchors.centerIn: parent
            width: 16
            height: 16
            source: "/InstrumentValueIcons/information-outline.svg"
            color: BigScreenTheme.textWeak
            sourceSize.height: 16
            fillMode: Image.PreserveAspectFit
        }
    }

    /// 绿色圆形对勾（总览行状态）。
    component CheckGlyph: QGCColoredImage {
        width: 18
        height: 18
        source: "/InstrumentValueIcons/checkmark-outline.svg"
        sourceSize.height: 18
        fillMode: Image.PreserveAspectFit
    }

    /// 保护策略复选框：选中 = 青色描边方块 + 绿色对勾。
    component StrategyCheck: Item {
        id: check
        property bool checked: false
        implicitWidth: 22
        implicitHeight: 22

        Rectangle {
            anchors.fill: parent
            radius: 4
            color: check.checked ? Qt.rgba(0.16, 0.85, 0.55, 0.18) : "transparent"
            border.width: 1
            border.color: check.checked ? BigScreenTheme.green : BigScreenTheme.borderSoft
        }

        QGCColoredImage {
            anchors.centerIn: parent
            visible: check.checked
            width: 15
            height: 15
            source: "/InstrumentValueIcons/checkmark.svg"
            color: BigScreenTheme.green
            sourceSize.height: 15
            fillMode: Image.PreserveAspectFit
        }
    }

    /// 底部条按钮（启发式：标准方案=高亮，主=绿色，危险=红描边）。
    component StripAction: Rectangle {
        id: stripButton
        property string iconSource: ""
        property string labelText: ""
        property string subLabelText: ""
        property bool highlighted: false
        property bool success: false
        property color tone: BigScreenTheme.accent
        property string hint: qsTr("固件协议未提供安全配置写入接口")

        // 固件协议没有安全配置写入接口：方案条保留参考图布局，但整体保持禁用外观，
        // 避免「应用并保存」看起来可点击却没有任何后端动作。
        enabled: false
        opacity: enabled ? 1.0 : 0.5

        radius: 7
        border.width: 1
        border.color: stripButton.success ? BigScreenTheme.green
                                           : stripButton.highlighted
                                             ? Qt.rgba(0.14, 0.85, 0.88, 0.95)
                                             : Qt.rgba(0.13, 0.60, 0.66, 0.45)
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: stripButton.success ? "#2ED37B"
                      : stripButton.highlighted ? "#1FB6C4" : "#0A333D"
            }
            GradientStop {
                position: 1.0
                color: stripButton.success ? "#0F9B52"
                      : stripButton.highlighted ? "#0B6F7C" : "#072129"
            }
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: 8

            QGCColoredImage {
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                Layout.alignment: Qt.AlignVCenter
                visible: stripButton.iconSource !== ""
                source: stripButton.iconSource
                color: stripButton.success || stripButton.highlighted ? BigScreenTheme.textBright : BigScreenTheme.text
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                QGCLabel {
                    Layout.alignment: Qt.AlignHCenter
                    text: stripButton.labelText
                    color: stripButton.success || stripButton.highlighted ? BigScreenTheme.textBright : BigScreenTheme.text
                    typographyRole: "body-emphasis"
                }

                QGCLabel {
                    Layout.alignment: Qt.AlignHCenter
                    visible: stripButton.subLabelText !== ""
                    text: stripButton.subLabelText
                    color: stripButton.success || stripButton.highlighted ? BigScreenTheme.textBright
                                                                          : BigScreenTheme.textWeak
                    typographyRole: "micro"
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.ArrowCursor

            ToolTip.visible: stripButton.hint !== "" && containsMouse
            ToolTip.text: stripButton.hint
            ToolTip.delay: 400
        }
    }

    // ============================================================ 顶部安全总览
    /// 安全状态总览：6 行真实遥测状态。
    SafeCard {
        id: overviewCard
        x: 1108
        y: 6
        width: 316
        height: 296
        title: qsTr("安全状态总览")
        subtitle: qsTr("只读遥测")

        Repeater {
            model: root._overviewRows

            /// 6 行等高：标题行 41 px + 底部 8 px 内边距，剩余高度均分。
            Item {
                required property var modelData
                required property int index
                x: 0
                y: 41 + index * (overviewCard.height - 41 - 8) / root._overviewRows.length
                width: overviewCard.width
                height: (overviewCard.height - 41 - 8) / root._overviewRows.length

                Rectangle {
                    anchors.fill: parent
                    visible: index % 2 === 1
                    color: Qt.rgba(0.03, 0.20, 0.24, 0.55)
                }

                QGCColoredImage {
                    anchors.left: parent.left
                    anchors.leftMargin: 13
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    source: modelData.icon
                    color: BigScreenTheme.textSecondary
                    sourceSize.height: 20
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    anchors.left: parent.left
                    anchors.leftMargin: 43
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    color: BigScreenTheme.text
                    typographyRole: "body"
                }

                QGCLabel {
                    id: overviewStatus
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.statusText
                    color: modelData.statusColor
                    typographyRole: "body-emphasis"
                }

                QGCColoredImage {
                    anchors.right: overviewStatus.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    source: modelData.statusIcon
                    color: modelData.statusColor
                    sourceSize.height: 18
                    fillMode: Image.PreserveAspectFit
                }
            }
        }
    }

    // ============================================================ 失控保护卡
    SafeCard {
        id: failsafeCard
        x: 16
        y: 6
        width: 486
        height: 164
        title: qsTr("失控保护（遥控/链路丢失）")
        subtitle: qsTr("固件协议未提供")

        ReadOnlyToggle {
            checked: false
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.top: parent.top
            anchors.topMargin: 7
        }

        Item {
            id: failsafeRows
            anchors.fill: parent
            enabled: false

            // 触发条件
            RowIcon {
                x: 37
                y: 69
                source: "/InstrumentValueIcons/radio.svg"
            }
            RowLabel {
                x: 62
                y: 68
                text: qsTr("触发条件")
            }
            FieldBox {
                x: 161
                y: 58
                width: 136
                text: root._unprovided
            }
            RowLabel {
                x: 308
                y: 68
                text: qsTr("持续时间")
            }
            NumberBox {
                x: 374
                y: 58
                width: 92
                text: root._firmwareValue("SAF_RC_LOST_MS") !== null
                      ? root._firmwareValue("SAF_RC_LOST_MS").toFixed(0) : root._unprovided
                unit: qsTr("ms")
            }

            // 失控动作
            RowIcon {
                x: 37
                y: 121
                source: "/InstrumentValueIcons/shield.svg"
            }
            RowLabel {
                x: 62
                y: 120
                text: qsTr("失控动作")
            }
            FieldBox {
                x: 161
                y: 110
                width: 136
                text: root._unprovided
            }
            InfoGlyph {
                x: 310
                y: 120
            }
        }
    }

    // ============================================================ 低电量保护卡
    SafeCard {
        id: batteryCard
        x: 516
        y: 6
        width: 578
        height: 164
        title: qsTr("低电量保护")
        subtitle: qsTr("固件协议未提供")

        ReadOnlyToggle {
            checked: false
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.top: parent.top
            anchors.topMargin: 7
        }

        Item {
            anchors.fill: parent
            enabled: false

            RowIcon {
                x: 35
                y: 69
                source: "/InstrumentValueIcons/battery-low.svg"
                color: BigScreenTheme.amber
            }
            RowLabel {
                x: 67
                y: 68
                text: qsTr("低电量阈值（预警）")
            }
            NumberBox {
                x: 223
                y: 58
                width: 106
                text: root._unprovided
                unit: qsTr("%")
            }
            RowLabel {
                x: 342
                y: 68
                text: qsTr("执行动作")
            }
            FieldBox {
                x: 422
                y: 58
                width: 128
                text: root._unprovided
            }

            RowIcon {
                x: 35
                y: 121
                source: "/InstrumentValueIcons/battery-low.svg"
                color: BigScreenTheme.red
            }
            RowLabel {
                x: 67
                y: 120
                text: qsTr("极低电量阈值（危险）")
            }
            NumberBox {
                x: 223
                y: 110
                width: 106
                text: root._unprovided
                unit: qsTr("%")
            }
            RowLabel {
                x: 342
                y: 120
                text: qsTr("执行动作")
            }
            FieldBox {
                x: 422
                y: 110
                width: 128
                text: root._unprovided
            }
        }
    }

    // ============================================================ 地理围栏卡
    SafeCard {
        id: fenceCard
        x: 16
        y: 186
        width: 470
        height: 228
        title: qsTr("地理围栏（限制飞行区域）")
        subtitle: qsTr("固件协议未提供")

        ReadOnlyToggle {
            checked: false
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.top: parent.top
            anchors.topMargin: 7
        }

        Item {
            anchors.fill: parent
            enabled: false

            RowIcon {
                x: 26
                y: 61
                source: "/InstrumentValueIcons/box.svg"
            }
            RowLabel {
                x: 54
                y: 60
                text: qsTr("围栏类型")
            }
            FieldBox {
                x: 161
                y: 50
                width: 109
                text: root._unprovided
            }

            RowIcon {
                x: 26
                y: 106
                source: "/InstrumentValueIcons/location.svg"
            }
            RowLabel {
                x: 54
                y: 105
                text: qsTr("中心位置")
            }
            Rectangle {
                x: 161
                y: 95
                width: 253
                height: 39
                radius: 6
                border.width: 1
                border.color: Qt.rgba(0.16, 0.72, 0.78, 0.42)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: BigScreenTheme.innerPanelTop }
                    GradientStop { position: 1.0; color: BigScreenTheme.innerPanelBottom }
                }

                QGCLabel {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    verticalAlignment: Text.AlignVCenter
                    text: root._homePositionText()
                    color: root._homeCoordinate() ? BigScreenTheme.text : BigScreenTheme.textWeak
                    typographyRole: "body"
                    elide: Text.ElideRight
                }
            }
            Rectangle {
                x: 418
                y: 94
                width: 44
                height: 44
                radius: 7
                border.width: 1
                border.color: Qt.rgba(0.16, 0.80, 0.86, 0.65)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#12666F" }
                    GradientStop { position: 1.0; color: "#0A3B44" }
                }

                QGCColoredImage {
                    anchors.centerIn: parent
                    width: 22
                    height: 22
                    source: "/InstrumentValueIcons/target.svg"
                    color: BigScreenTheme.accentBright
                    sourceSize.height: 22
                    fillMode: Image.PreserveAspectFit
                }
            }

            RowIcon {
                x: 26
                y: 151
                source: "/InstrumentValueIcons/target.svg"
            }
            RowLabel {
                x: 54
                y: 150
                text: qsTr("半径")
            }
            NumberBox {
                x: 161
                y: 140
                width: 109
                text: root._unprovided
                unit: qsTr("m")
            }

            RowIcon {
                x: 26
                y: 196
                source: "/InstrumentValueIcons/shield.svg"
                color: BigScreenTheme.amber
            }
            RowLabel {
                x: 54
                y: 195
                text: qsTr("越界动作")
            }
            FieldBox {
                x: 161
                y: 185
                width: 109
                text: root._unprovided
            }
            InfoGlyph {
                x: 300
                y: 195
            }
        }
    }

    // ============================================================ 返航设置卡
    SafeCard {
        id: rthCard
        x: 500
        y: 186
        width: 594
        height: 228
        title: qsTr("返航设置（RTH）")
        subtitle: qsTr("固件协议未提供")

        Item {
            anchors.fill: parent
            enabled: false

            RowIcon {
                x: 24
                y: 62
                source: "/InstrumentValueIcons/home.svg"
            }
            RowLabel {
                x: 56
                y: 61
                text: qsTr("返航高度")
            }
            NumberBox {
                x: 184
                y: 50
                width: 128
                text: root._unprovided
                unit: qsTr("m")
            }

            RowIcon {
                x: 24
                y: 107
                source: "/InstrumentValueIcons/arrow-base-up.svg"
            }
            RowLabel {
                x: 56
                y: 106
                text: qsTr("爬升速度")
            }
            NumberBox {
                x: 184
                y: 95
                width: 128
                text: root._unprovided
                unit: qsTr("m/s")
            }

            RowIcon {
                x: 24
                y: 152
                source: "/InstrumentValueIcons/arrow-base-down.svg"
            }
            RowLabel {
                x: 56
                y: 151
                text: qsTr("下降速度")
            }
            NumberBox {
                x: 184
                y: 140
                width: 128
                text: root._unprovided
                unit: qsTr("m/s")
            }

            RowIcon {
                x: 24
                y: 197
                source: "/InstrumentValueIcons/arrow-outline-up.svg"
            }
            RowLabel {
                x: 56
                y: 196
                text: qsTr("返航后动作")
            }
            FieldBox {
                x: 184
                y: 185
                width: 128
                text: root._unprovided
            }
        }

        /// 返航示意图：真实返航点有效时绘制「返航点 → 载具」虚线弧，否则空态。
        Item {
            x: 310
            y: 36
            width: 262
            height: 180

            Canvas {
                id: rthCanvas
                anchors.fill: parent
                property int ageTick: root._ageTick
                onAgeTickChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    const homeX = 106
                    const homeY = 118
                    const droneX = 207
                    const droneY = 34

                    // 背景地形剪影
                    ctx.beginPath()
                    ctx.moveTo(56, height)
                    ctx.lineTo(96, height - 26)
                    ctx.lineTo(124, height - 12)
                    ctx.lineTo(150, height - 40)
                    ctx.lineTo(178, height - 16)
                    ctx.lineTo(206, height - 34)
                    ctx.lineTo(236, height - 10)
                    ctx.lineTo(width, height - 22)
                    ctx.lineTo(width, height)
                    ctx.closePath()
                    const terrain = ctx.createLinearGradient(0, height - 46, 0, height)
                    terrain.addColorStop(0.0, root._canvasColor(root._accent, 0.20))
                    terrain.addColorStop(1.0, root._canvasColor(root._accent, 0.02))
                    ctx.fillStyle = terrain
                    ctx.fill()
                    ctx.strokeStyle = root._canvasColor(root._accent, 0.30)
                    ctx.lineWidth = 1
                    ctx.stroke()

                    // 返航点周围同心圆（扁椭圆用 scale + arc 绘制）
                    for (let index = 2; index >= 0; --index) {
                        ctx.save()
                        ctx.translate(homeX, homeY + 8)
                        ctx.scale(1, 0.28)
                        ctx.beginPath()
                        ctx.arc(0, 0, 34 + index * 19, 0, Math.PI * 2)
                        ctx.restore()
                        ctx.strokeStyle = root._canvasColor(root._green, 0.22 + (2 - index) * 0.16)
                        ctx.lineWidth = index === 0 ? 2 : 1
                        ctx.stroke()
                    }

                    // 返航虚线弧
                    ctx.save()
                    ctx.beginPath()
                    ctx.moveTo(homeX + 8, homeY - 16)
                    ctx.quadraticCurveTo(homeX + 68, homeY - 104, droneX - 4, droneY + 24)
                    ctx.setLineDash([7, 6])
                    ctx.strokeStyle = root._canvasColor(root._green, 0.95)
                    ctx.lineWidth = 2
                    ctx.shadowColor = root._canvasColor(root._green, 0.35)
                    ctx.shadowBlur = 8
                    ctx.stroke()
                    ctx.restore()

                    // 箭头
                    ctx.beginPath()
                    ctx.moveTo(droneX - 1, droneY + 18)
                    ctx.lineTo(droneX - 16, droneY + 27)
                    ctx.lineTo(droneX - 8, droneY + 38)
                    ctx.closePath()
                    ctx.fillStyle = root._canvasColor(root._green, 0.95)
                    ctx.fill()
                }
            }

            QGCColoredImage {
                x: 86
                y: 92
                width: 30
                height: 38
                source: "/InstrumentValueIcons/location.svg"
                color: BigScreenTheme.textBright
                sourceSize.height: 38
                fillMode: Image.PreserveAspectFit
            }

            QGCColoredImage {
                x: 183
                y: 16
                width: 52
                height: 36
                source: "/InstrumentValueIcons/drone.svg"
                color: BigScreenTheme.textBright
                sourceSize.height: 36
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                text: root._homeCoordinate() ? qsTr("返航点已上报")
                                            : qsTr("返航点未上报")
                color: root._homeCoordinate() ? root._green : root._textWeak
                typographyRole: "micro"
            }
        }
    }

    // ============================================================ 围栏范围示意
    SafeCard {
        id: fenceSketchCard
        x: 1108
        y: 317
        width: 316
        height: 337
        showHeader: false
        title: qsTr("围栏范围")

        Canvas {
            id: fenceCanvas
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)

                // 与卡片内边距一致的示意图几何：圆柱左右各留 48 px，顶部留出半径标注。
                const centerX = 152
                const radiusX = 104
                const topY = 128
                const bottomY = 248
                const radiusY = 30

                // 地形剪影
                ctx.beginPath()
                ctx.moveTo(20, height)
                ctx.lineTo(52, height - 38)
                ctx.lineTo(80, height - 24)
                ctx.lineTo(112, height - 52)
                ctx.lineTo(146, height - 26)
                ctx.lineTo(182, height - 56)
                ctx.lineTo(216, height - 30)
                ctx.lineTo(250, height - 46)
                ctx.lineTo(width - 18, height - 22)
                ctx.lineTo(width - 18, height)
                ctx.closePath()
                const terrain = ctx.createLinearGradient(0, height - 60, 0, height)
                terrain.addColorStop(0.0, root._canvasColor(root._accent, 0.20))
                terrain.addColorStop(1.0, root._canvasColor(root._accent, 0.02))
                ctx.fillStyle = terrain
                ctx.fill()
                ctx.strokeStyle = root._canvasColor(root._accent, 0.30)
                ctx.lineWidth = 1
                ctx.stroke()

                // 圆柱侧面（半透明绿）
                const wallGradient = ctx.createLinearGradient(centerX - radiusX, 0, centerX + radiusX, 0)
                wallGradient.addColorStop(0.0, root._canvasColor(root._sketchFence, 0.10))
                wallGradient.addColorStop(0.45, root._canvasColor(root._sketchFence, 0.30))
                wallGradient.addColorStop(1.0, root._canvasColor(root._sketchFence, 0.10))
                ctx.beginPath()
                ctx.moveTo(centerX - radiusX, topY)
                ctx.lineTo(centerX - radiusX, bottomY)
                ctx.save()
                ctx.translate(centerX, bottomY)
                ctx.scale(1, radiusY / radiusX)
                ctx.arc(0, 0, radiusX, Math.PI, 0, true)
                ctx.restore()
                ctx.lineTo(centerX + radiusX, topY)
                ctx.closePath()
                ctx.fillStyle = wallGradient
                ctx.fill()
                ctx.strokeStyle = root._canvasColor(root._sketchFence, 0.55)
                ctx.lineWidth = 1.2
                ctx.stroke()

                // 顶面（绿色虚线椭圆）
                ctx.save()
                ctx.translate(centerX, topY)
                ctx.scale(1, radiusY / radiusX)
                ctx.beginPath()
                ctx.arc(0, 0, radiusX, 0, Math.PI * 2)
                ctx.restore()
                ctx.setLineDash([9, 7])
                ctx.strokeStyle = root._canvasColor(root._sketchFence, 0.9)
                ctx.lineWidth = 2
                ctx.stroke()
                ctx.setLineDash([])

                // 底面（青色椭圆）
                ctx.save()
                ctx.translate(centerX, bottomY)
                ctx.scale(1, radiusY / radiusX)
                ctx.beginPath()
                ctx.arc(0, 0, radiusX, 0, Math.PI * 2)
                ctx.restore()
                ctx.strokeStyle = root._canvasColor(root._accent, 0.95)
                ctx.lineWidth = 2
                ctx.shadowColor = root._canvasColor(root._accent, 0.55)
                ctx.shadowBlur = 12
                ctx.stroke()
                ctx.shadowBlur = 0

                // 地面光晕同心圆
                for (let index = 2; index >= 0; --index) {
                    ctx.save()
                    ctx.translate(centerX, bottomY + 4)
                    ctx.scale(1, 0.26)
                    ctx.beginPath()
                    ctx.arc(0, 0, 26 + index * 20, 0, Math.PI * 2)
                    ctx.restore()
                    ctx.strokeStyle = root._canvasColor(root._accent, 0.42 - index * 0.10)
                    ctx.lineWidth = index === 0 ? 2 : 1
                    ctx.stroke()
                }

                // 半径双箭头（顶面之上，随圆柱宽度居中）
                const arrowY = 72
                ctx.beginPath()
                ctx.moveTo(centerX - radiusX - 6, arrowY)
                ctx.lineTo(centerX + radiusX + 6, arrowY)
                ctx.strokeStyle = root._canvasColor(root._accentBright, 0.9)
                ctx.lineWidth = 1.5
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(centerX - radiusX - 8, arrowY)
                ctx.lineTo(centerX - radiusX + 6, arrowY - 6)
                ctx.lineTo(centerX - radiusX + 6, arrowY + 6)
                ctx.closePath()
                ctx.fillStyle = root._canvasColor(root._accentBright, 0.9)
                ctx.fill()
                ctx.beginPath()
                ctx.moveTo(centerX + radiusX + 8, arrowY)
                ctx.lineTo(centerX + radiusX - 6, arrowY - 6)
                ctx.lineTo(centerX + radiusX - 6, arrowY + 6)
                ctx.closePath()
                ctx.fill()

                // 最大高度竖向双箭头（圆柱右侧，留出卡片内边距）
                ctx.beginPath()
                ctx.moveTo(264, 88)
                ctx.lineTo(264, 240)
                ctx.strokeStyle = root._canvasColor(root._accentBright, 0.85)
                ctx.lineWidth = 1.5
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(264, 84)
                ctx.lineTo(259, 96)
                ctx.lineTo(269, 96)
                ctx.closePath()
                ctx.fillStyle = root._canvasColor(root._accentBright, 0.9)
                ctx.fill()
                ctx.beginPath()
                ctx.moveTo(264, 244)
                ctx.lineTo(259, 232)
                ctx.lineTo(269, 232)
                ctx.closePath()
                ctx.fill()
            }
        }

        QGCLabel {
            x: 72
            y: 40
            width: 160
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("半径：") + (root._homeCoordinate() ? qsTr("由飞控确认") : root._unprovided)
            color: BigScreenTheme.text
            typographyRole: "body"
        }

        QGCColoredImage {
            x: 130
            y: 158
            width: 44
            height: 30
            source: "/InstrumentValueIcons/drone.svg"
            color: BigScreenTheme.textBright
            sourceSize.height: 40
            fillMode: Image.PreserveAspectFit
        }

        QGCColoredImage {
            x: 139
            y: 214
            width: 26
            height: 32
            source: "/InstrumentValueIcons/location.svg"
            color: BigScreenTheme.textBright
            sourceSize.height: 38
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            x: 270
            y: 88
            width: 30
            text: qsTr("最\n大\n高\n度")
            color: BigScreenTheme.text
            typographyRole: "caption"
            horizontalAlignment: Text.AlignHCenter
            lineHeight: 1.05
        }

        QGCLabel {
            x: 270
            y: 200
            width: 36
            text: root._unprovided
            color: BigScreenTheme.textWeak
            typographyRole: "micro"
        }
    }

    // ============================================================ 高度与距离限制
    SafeCard {
        id: limitsCard
        x: 16
        y: 430
        width: 386
        height: 224
        title: qsTr("高度与距离限制")
        subtitle: qsTr("固件协议未提供")

        ReadOnlyToggle {
            checked: false
            anchors.right: parent.right
            anchors.rightMargin: 21
            anchors.top: parent.top
            anchors.topMargin: 7
        }

        Item {
            anchors.fill: parent
            enabled: false

            RowIcon {
                x: 24
                y: 62
                source: "/InstrumentValueIcons/arrow-outline-up.svg"
            }
            RowLabel {
                x: 57
                y: 61
                text: qsTr("最大飞行高度")
            }
            NumberBox {
                x: 242
                y: 51
                width: 124
                text: root._unprovided
                unit: qsTr("m")
            }

            RowIcon {
                x: 24
                y: 134
                source: "/InstrumentValueIcons/swap.svg"
            }
            RowLabel {
                x: 57
                y: 133
                text: qsTr("最大飞行距离（起飞点）")
            }
            NumberBox {
                x: 242
                y: 123
                width: 124
                text: root._unprovided
                unit: qsTr("m")
            }
        }
    }

    // ============================================================ 固件安全参数
    /// 安全保护组 SAF_*：由固件参数目录提供，运行时在 FMS 启动时生效。
    SafeCard {
        id: behaviorCard
        x: 416
        y: 430
        width: 346
        height: 224
        title: qsTr("固件安全参数")
        subtitle: qsTr("SAF_* 参数组（只读）")

        Repeater {
            model: root._safetyParameterRows()

            Item {
                required property var modelData
                required property int index
                x: 0
                y: 41 + index * (behaviorCard.height - 41 - 8) / 6
                width: behaviorCard.width
                height: (behaviorCard.height - 41 - 8) / 6

                Rectangle {
                    anchors.fill: parent
                    visible: index % 2 === 1
                    color: Qt.rgba(0.03, 0.20, 0.24, 0.55)
                }

                QGCLabel {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    color: BigScreenTheme.text
                    typographyRole: "body"
                }

                QGCLabel {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.valueText
                    color: modelData.valueColor
                    typographyRole: "body-emphasis"
                }
            }
        }
    }

    // ============================================================ 控制与执行机构
    /// 控制与执行机构：FCU_CONTROL_STATUS / FCU_ACTUATOR_STATUS 的真实回传。
    SafeCard {
        id: policyCard
        x: 776
        y: 430
        width: 318
        height: 224
        title: qsTr("控制与执行机构")
        subtitle: qsTr("控制 %1 · 执行 %2")
                  .arg(root._familyStatus("controlAvailable"))
                  .arg(root._familyStatus("actuatorAvailable"))

        Repeater {
            model: root._controlRows

            Item {
                required property var modelData
                required property int index
                x: 0
                y: 41 + index * (policyCard.height - 41 - 8) / root._controlRows.length
                width: policyCard.width
                height: (policyCard.height - 41 - 8) / root._controlRows.length

                Rectangle {
                    anchors.fill: parent
                    visible: index % 2 === 1
                    color: Qt.rgba(0.03, 0.20, 0.24, 0.55)
                }

                QGCColoredImage {
                    anchors.left: parent.left
                    anchors.leftMargin: 13
                    anchors.verticalCenter: parent.verticalCenter
                    width: 17
                    height: 17
                    source: modelData.icon
                    color: BigScreenTheme.textSecondary
                    sourceSize.height: 17
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    anchors.left: parent.left
                    anchors.leftMargin: 40
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    color: BigScreenTheme.text
                    typographyRole: "body"
                }

                QGCLabel {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 176
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    text: modelData.statusText
                    color: modelData.statusColor
                    typographyRole: "body-emphasis"
                }
            }
        }
    }

    // ============================================================ 底部方案条
    SafeCard {
        id: schemeBar
        x: 16
        y: 671
        width: 1408
        height: 126
        showHeader: false
        title: ""

        QGCColoredImage {
            x: 29
            y: 52
            width: 22
            height: 22
            source: "/InstrumentValueIcons/layers.svg"
            color: BigScreenTheme.accent
            sourceSize.height: 22
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            x: 64
            y: 52
            text: qsTr("安全方案")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
            font.weight: ScreenTools.emphasisFontWeight
        }

        StripAction {
            x: 130
            y: 31
            width: 177
            height: 64
            iconSource: "/InstrumentValueIcons/checkmark.svg"
            labelText: qsTr("标准方案")
            subLabelText: qsTr("（推荐）")
            highlighted: true
        }

        StripAction {
            x: 318
            y: 31
            width: 158
            height: 64
            iconSource: "/InstrumentValueIcons/information-outline.svg"
            labelText: qsTr("保守方案")
            subLabelText: qsTr("（更高安全）")
        }

        StripAction {
            x: 496
            y: 31
            width: 157
            height: 64
            iconSource: "/InstrumentValueIcons/view-tile.svg"
            labelText: qsTr("自定义方案")
            subLabelText: qsTr("（自由配置）")
        }

        Rectangle {
            x: 673
            y: 31
            width: 1
            height: 57
            color: Qt.rgba(0.09, 0.35, 0.41, 0.9)
        }

        StripAction {
            x: 710
            y: 37
            width: 141
            height: 52
            iconSource: "/InstrumentValueIcons/inbox-download.svg"
            labelText: qsTr("导入配置")
        }

        StripAction {
            x: 877
            y: 37
            width: 139
            height: 52
            iconSource: "/InstrumentValueIcons/cloud-upload.svg"
            labelText: qsTr("导出配置")
        }

        StripAction {
            x: 1068
            y: 37
            width: 159
            height: 52
            iconSource: "/InstrumentValueIcons/checkmark.svg"
            labelText: qsTr("应用并保存")
            success: true
        }

        StripAction {
            x: 1250
            y: 37
            width: 140
            height: 52
            iconSource: "/InstrumentValueIcons/reload.svg"
            labelText: qsTr("恢复默认")
        }

        QGCLabel {
            x: 1059
            y: 100
            text: qsTr("配置写入固件协议未提供")
            color: BigScreenTheme.textWeak
            typographyRole: "micro"
        }
    }
}

