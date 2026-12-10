import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// Flight firmware failsafe, prerequisites, and read-only safety parameters.
Item {
    id: root
    objectName: "bigScreen_safetyPage"

    property int moduleIndex: 0
    property int pageIndex: 0

    // ------------------------------------------------------------------ theme
    readonly property color _text: BigScreenTheme.text
    readonly property color _textSecondary: BigScreenTheme.textSecondary
    readonly property color _textWeak: BigScreenTheme.textWeak
    readonly property color _green: BigScreenTheme.green
    readonly property color _amber: BigScreenTheme.amber
    readonly property color _red: BigScreenTheme.red
    readonly property color _accent: BigScreenTheme.accent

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
    readonly property var _prearmChecks: {
        root._ageTick
        return root._telemetry ? root._telemetry.prearmChecks : []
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
        if (root._familyStatus("rcInputAvailable") !== qsTr("已接收"))
            return false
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
        const controlAvailable = root._familyStatus("controlAvailable") === qsTr("已接收")
        const actuatorAvailable = root._familyStatus("actuatorAvailable") === qsTr("已接收")
        const solver = root._factValue("solverStatus")
        const degraded = root._factValue("degradedDofMask")
        const degradedMask = Number(degraded)
        const degradedActive = Number.isFinite(degradedMask) && degradedMask > 0
        return [
            { icon: "/InstrumentValueIcons/target.svg", label: qsTr("求解器状态"),
              statusText: controlAvailable ? root._solverStatusText(solver) : root._unprovided,
              statusColor: !controlAvailable ? root._textWeak
                            : Number(solver) === 1 ? root._green : root._amber },
            { icon: "/InstrumentValueIcons/gimbal-2.svg", label: qsTr("可控自由度"),
              statusText: controlAvailable ? root._dofText(root._factValue("controllableDofMask")) : root._unprovided,
              statusColor: controlAvailable ? root._accent : root._textWeak },
            { icon: "/InstrumentValueIcons/exclamation-outline.svg", label: qsTr("降级自由度"),
              statusText: controlAvailable ? root._dofText(degraded) : root._unprovided,
              statusColor: !controlAvailable ? root._textWeak : degradedActive ? root._amber : root._green },
            { icon: "/InstrumentValueIcons/cog.svg", label: qsTr("控制原因码"),
              statusText: controlAvailable ? root._reasonText(root._factValue("controlReasonCode")) : root._unprovided,
              statusColor: controlAvailable ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/radar.svg", label: qsTr("执行机构掩码"),
              statusText: actuatorAvailable ? root._hexText(root._factValue("actuatorAvailableMask")) : root._unprovided,
              statusColor: actuatorAvailable ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/layers.svg", label: qsTr("输出策略 / 反馈"),
              statusText: actuatorAvailable
                          ? root._hexText(root._factValue("actuatorOutputPolicyId")) + " / " +
                            root._hexText(root._factValue("actuatorFeedbackCapability"))
                          : root._unprovided,
              statusColor: actuatorAvailable ? root._text : root._textWeak }
        ]
    }

    /// 预解锁检查统计（真实 FCU_PREARM_STATUS 结果）。
    function _stateIcon(statusText) {
        switch (statusText) {
        case qsTr("已启用"):
        case qsTr("已配置"):
            return "/InstrumentValueIcons/checkmark-outline.svg"
        case qsTr("已触发"):
        case qsTr("降级"):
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

    /// 安全状态总览读取实时状态和已下载的固件参数。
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
        } else if (root._rcFailsafeActive() || (failsafeLevel !== null && failsafeLevel >= 2)) {
            failsafeText = qsTr("已触发")
            failsafeColor = root._red
        } else if (failsafeLevel !== null) {
            failsafeText = failsafeLevel === 1 ? qsTr("降级") : qsTr("未触发")
            failsafeColor = failsafeLevel === 1 ? root._amber : root._textSecondary
        } else {
            failsafeText = operationStatus
            failsafeColor = root._familyStatusColor(operationStatus)
        }
        rows.push({ label: qsTr("失效保护"), icon: "/InstrumentValueIcons/shield.svg",
                    statusText: failsafeText, statusColor: failsafeColor,
                    statusIcon: root._stateIcon(failsafeText) })

        // 2. 低电量保护：电池百分比真实存在只说明电池遥测可用，保护阈值/动作由固件提供，
        //    因此状态写成「仅电池遥测」，不能读成低电量保护已配置或已启用。
        let batteryText = root._notReported
        let batteryColor = root._textWeak
        if (!root._vehicle) {
            batteryText = qsTr("未连接")
        } else if (root._communicationLost) {
            batteryText = qsTr("通信中断")
            batteryColor = root._red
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
        // HOME_POSITION carries the firmware-reported return point.
        const home = root._homeCoordinate()
        rows.push({
            label: qsTr("返航点"),
            icon: "/InstrumentValueIcons/home.svg",
            statusText: home ? root._homePositionText() : root._notReported,
            statusColor: home ? root._accent : root._textWeak,
            statusIcon: root._stateIcon(home ? qsTr("已上报") : root._notReported)
        })
        return rows
    }

    readonly property var _overviewRows: root._buildOverviewRows()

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

    // ============================================================ 顶部安全总览
    /// 安全状态总览：飞控回传与固件参数。
    SafeCard {
        id: overviewCard
        x: 16
        y: 16
        width: 452
        height: 296
        title: qsTr("安全状态总览")
        subtitle: qsTr("只读遥测")

        Repeater {
            model: root._overviewRows

            // 标题行和底部边距之间均分各行。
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

    // ============================================================ 固件安全参数
    /// 安全保护组 SAF_*：由固件参数目录提供，运行时在 FMS 启动时生效。
    SafeCard {
        id: behaviorCard
        x: overviewCard.x + overviewCard.width + BigScreenTheme.gutter
        y: overviewCard.y
        width: 464
        height: overviewCard.height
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
        x: behaviorCard.x + behaviorCard.width + BigScreenTheme.gutter
        y: overviewCard.y
        width: 464
        height: overviewCard.height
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

    SafeCard {
        id: prearmCard
        x: 16
        y: overviewCard.y + overviewCard.height + BigScreenTheme.gutter
        width: 1408
        height: Math.max(360, root.height - y - BigScreenTheme.pageMargin)
        title: qsTr("飞控预检")
        subtitle: root._familyStatus("prearmAvailable")
        readonly property var reports: root._communicationLost ? [] : root._prearmChecks.filter(
            check => check.receiveAgeMs >= 0 && check.receiveAgeMs <= 2000)

        // Stable PREARM_ID_* order from the Flight FMS contract.
        readonly property var checkLabels: [
            qsTr("平台就绪"), qsTr("惯性传感器"), qsTr("姿态估计"), qsTr("位置估计"), qsTr("遥控输入"),
            qsTr("执行机构"), qsTr("电池能量"), qsTr("气压高度"), qsTr("GNSS 与起飞点"), qsTr("罗盘航向"),
            qsTr("控制模型"), qsTr("控制求解器"), qsTr("安全包线"), qsTr("地理围栏"), qsTr("存储与事件日志")
        ]

        QGCLabel {
            anchors.centerIn: parent
            visible: prearmCard.reports.length === 0
            text: qsTr("尚未收到近期的飞控预检项目")
            typographyRole: "body"
            color: BigScreenTheme.textSecondary
        }

        GridLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            anchors.topMargin: 56
            columns: 3
            rowSpacing: 10
            columnSpacing: 12

            Repeater {
                model: prearmCard.reports

                Rectangle {
                    id: checkTile
                    required property var modelData
                    readonly property int checkState: modelData.checkState
                    readonly property color stateColor: checkState === 1 ? root._green
                                                        : checkState === 2 ? root._red
                                                        : checkState === 3 ? root._amber : root._textWeak

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 48
                    color: BigScreenTheme.panelInner
                    radius: BigScreenTheme.smallRadius
                    border.color: BigScreenTheme.borderSoft

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14

                        QGCLabel {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: prearmCard.checkLabels[checkTile.modelData.checkId]
                            typographyRole: "body"
                            color: root._text
                        }

                        BsChip {
                            text: checkTile.checkState === 1 ? qsTr("通过")
                                  : checkTile.checkState === 2 ? qsTr("失败")
                                  : checkTile.checkState === 3 ? qsTr("警告")
                                  : checkTile.checkState === 0 ? qsTr("未知") : root._notReported
                            chipColor: checkTile.stateColor
                        }
                    }
                }
            }
        }
    }
}
