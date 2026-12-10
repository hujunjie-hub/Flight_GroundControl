import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// 飞行准备 → 传感器校准（大屏版）。
///
/// 4 个传感器变体共用三栏骨架：左侧「校准项目列表 + 校准提示」，中间
/// 「标题 / 步骤条 / 主视觉（含内嵌实时读数）/ 进度 / 状态胶囊 / 操作按钮」，
/// 右侧「校准结果 / 趋势 / 校准质量」。点击左侧列表切换 sensorIndex。
///
/// 动态数据全部来自 FlightSensorsComponent 的固件校准回报（FCAL 状态文本、
/// 采集面掩码、进度、完成位）以及 Vehicle / FlightTelemetry 的真实遥测。
/// 固件未上报的偏置、磁场强度、采样时长等字段一律显示「未提供」，不做估算。
Item {
    id: root
    objectName: "bigScreen_sensorsPage"

    /// 窗口比 16:9 设计稿更高时页面区多出的高度：中栏卡片长高（主视觉等比放大，
    /// 进度 / 状态 / 操作区贴底），左栏列表与提示卡各分一半，右栏三张卡片按 2 : 5 : 3 分摊。
    readonly property real extraHeight: Math.max(0, height - BigScreenTheme.preparePageHeight)

    property int moduleIndex: 0
    property int pageIndex: 0
    property int sensorIndex: 0

    // ------------------------------------------------------------------ theme
    readonly property color _accent: BigScreenTheme.accent
    readonly property color _accentBright: BigScreenTheme.accentBright
    readonly property color _green: BigScreenTheme.green
    readonly property color _amber: BigScreenTheme.amber
    readonly property color _blue: BigScreenTheme.blue
    readonly property color _red: BigScreenTheme.red
    readonly property color _purple: BigScreenTheme.purple
    readonly property color _orange: BigScreenTheme.orange
    readonly property color _text: BigScreenTheme.text
    readonly property color _textSecondary: BigScreenTheme.textSecondary
    readonly property color _textWeak: BigScreenTheme.textWeak
    readonly property color _textDisabled: BigScreenTheme.textDisabled
    readonly property color _borderSoft: BigScreenTheme.borderSoft
    readonly property color _rowAlt: BigScreenTheme.rowAlt
    readonly property color _track: BigScreenTheme.track

    readonly property string _unprovided: qsTr("未提供")
    readonly property string _notReported: qsTr("未上报")

    // ------------------------------------------------------------------- data
    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: root._vehicle ? root._vehicle.flightTelemetry : null
    readonly property bool _linkLost: root._vehicle && root._vehicle.vehicleLinkManager
                                      ? root._vehicle.vehicleLinkManager.communicationLost : true

    /// FlightSensorsComponent：唯一带 calibrationKind 属性的整车组件。
    readonly property var _sensor: {
        if (!root._vehicle || !root._vehicle.autopilotPlugin)
            return null
        const components = root._vehicle.autopilotPlugin.vehicleComponents
        if (!components)
            return null
        for (let index = 0; index < components.length; ++index) {
            const candidate = components[index]
            if (candidate && typeof candidate.calibrationKind !== "undefined")
                return candidate
        }
        return null
    }

    // 固件校准会话状态：0 空闲，1 进行中，2 已完成，3 已取消/丢失。
    readonly property int _calKind: root._sensor ? root._sensor.calibrationKind : 0
    readonly property int _calState: root._sensor ? root._sensor.calibrationState : 0
    readonly property bool _running: root._calState === 1
    readonly property bool _completedCurrent: root._calKind === root.sensorIndex + 1 &&
                                              root._calState === 2
    readonly property bool _capturePending: root._sensor ? root._sensor.capturePending : false
    readonly property int _faces: root._sensor ? Math.max(0, Math.min(6, root._sensor.capturedFaces)) : 0
    readonly property int _progressRaw: root._sensor
                                       ? Math.max(0, Math.min(100, root._sensor.calibrationProgress)) : 0
    readonly property int _completedMask: root._sensor ? root._sensor.completedMask : 0
    readonly property string _detail: root._sensor ? root._sensor.calibrationDetail : ""
    readonly property bool _canCalibrate: !!root._vehicle && !root._vehicle.armed &&
                                          !root._vehicle.flying && !root._linkLost && !root._running
    /// FlightSensorsComponent 要求加速度计校准完成（completedMask bit1）后才允许磁罗盘/LEVEL 校准；
    /// 未满足时 UI 必须禁用并写明原因，而不是点击后静默返回。
    readonly property bool _levelPrerequisiteMet: root._sensor !== null &&
                                                  (Number(root._sensor.completedMask) & 2) !== 0
    readonly property bool _armed: root._vehicle ? root._vehicle.armed : false
    readonly property bool _flying: root._vehicle ? root._vehicle.flying : false

    /// 校准服务在固件内部写参数，不会主动推送 PARAM_VALUE；完成后重新拉取一次，
    /// 让 CAL_* 结果列显示刚写入的值而不是旧快照。
    readonly property var _parameterManager: root._vehicle ? root._vehicle.parameterManager : null
    on_CalStateChanged: {
        if (root._calState === 2 && root._parameterManager)
            root._parameterManager.refreshAllParameters()
    }

    // --------------------------------------------------- real value accessors
    function _fact(name) {
        if (!root._telemetry || !root._telemetry.factExists(name))
            return null
        const fact = root._telemetry.getFact(name)
        return fact ? fact.rawValue : null
    }

    function _sensorMetricsAvailable() {
        const available = root._fact("sensorMetricsAvailable")
        const stale = root._telemetry ? root._telemetry.familyStale : null
        return !root._linkLost && Number(available) === 1 && stale && stale.sensorMetrics === false
    }

    function _sensorMetricValid(bit) {
        if (!root._sensorMetricsAvailable())
            return false
        const mask = Number(root._fact("sensorMetricsValidityMask"))
        if (!Number.isFinite(mask))
            return false
        return (mask & (1 << bit)) !== 0
    }

    /// 固件参数快照：传感器校准结果（CAL_*）由固件参数目录暴露，只读展示。
    readonly property var _firmwareParameters: root._telemetry ? root._telemetry.firmwareParameters : null
    function _firmwareValue(name) {
        const parameters = root._firmwareParameters
        if (!parameters || parameters[name] === undefined || parameters[name] === null)
            return null
        const value = Number(parameters[name])
        return Number.isFinite(value) ? value : null
    }
    function _firmwareText(name, decimals, suffix) {
        const value = root._firmwareValue(name)
        return value === null ? root._unprovided : value.toFixed(decimals) + suffix
    }
    function _calibrationFlagText(name) {
        const value = root._firmwareValue(name)
        if (value === null)
            return root._unprovided
        return Math.round(value) === 1 ? qsTr("有效") : qsTr("无效")
    }
    function _calibrationFlagColor(name) {
        const value = root._firmwareValue(name)
        if (value === null)
            return root._textWeak
        return Math.round(value) === 1 ? root._green : root._amber
    }

    /// 固件派生传感器指标；validity 位为 0 时保持诚实的「未提供」。
    function _sensorMetricText(factName, decimals, suffix, bit) {
        if (!root._vehicle)
            return root._notReported
        if (!root._sensorMetricValid(bit))
            return root._unprovided
        const value = Number(root._fact(factName))
        if (!Number.isFinite(value))
            return root._unprovided
        return value.toFixed(decimals) + suffix
    }

    /// 状态胶囊：数值一律来自 FCU_SENSOR_METRICS（validity 位门控），
    /// 固件未计算该指标时显示「未提供」，不预设「稳定 / 正常」。
    function _metricChip(label, factName, decimals, suffix, bit) {
        const value = root._sensorMetricText(factName, decimals, suffix, bit)
        const provided = value !== root._unprovided && value !== root._notReported
        return {
            text: label + " " + value,
            color: provided ? root._text : root._textWeak,
            icon: provided ? "/InstrumentValueIcons/checkmark.svg"
                           : "/InstrumentValueIcons/time.svg",
            strong: false
        }
    }

    function _pressureValue() {
        if (!root._vehicle || !root._vehicle.temperature)
            return NaN
        return Number(root._vehicle.temperature.pressure1.value)
    }

    function _temperatureValue() {
        if (!root._vehicle || !root._vehicle.temperature)
            return NaN
        return Number(root._vehicle.temperature.temperature1.value)
    }

    function _pressureText() {
        const value = root._pressureValue()
        return Number.isFinite(value) && value > 0 ? value.toFixed(1) + qsTr(" hPa") : root._notReported
    }

    function _temperatureText() {
        const value = root._temperatureValue()
        return Number.isFinite(value) && value > 0 ? value.toFixed(1) + qsTr(" °C") : root._notReported
    }

    function _altitudeValue() {
        if (!root._vehicle || !root._vehicle.altitudeRelative)
            return NaN
        return Number(root._vehicle.altitudeRelative.value)
    }

    function _altitudeText() {
        const value = root._altitudeValue()
        return Number.isFinite(value) ? value.toFixed(1) + qsTr(" m") : root._notReported
    }

    // --------------------------------------------------- calibration helpers
    function _countBits(mask) {
        let count = 0
        let value = mask
        while (value > 0) {
            count += value & 1
            value >>= 1
        }
        return count
    }

    function _kindCompleted(kind) {
        return (root._completedMask & (1 << (kind - 1))) !== 0
    }

    function _kindRunning(kind) {
        return root._running && root._calKind === kind
    }

    /// 左侧列表状态：只反映固件回报的校准会话，不按当前查看页推断。
    function _rowStatusText(kind) {
        if (root._kindCompleted(kind))
            return qsTr("已完成")
        if (root._kindRunning(kind))
            return qsTr("进行中")
        if (!root._vehicle)
            return qsTr("未连接")
        return qsTr("未开始")
    }

    function _rowStatusColor(kind) {
        if (root._kindCompleted(kind))
            return root._green
        if (root._kindRunning(kind))
            return root._accent
        return root._textWeak
    }

    function _rowStatusIcon(kind) {
        if (root._kindCompleted(kind))
            return "/InstrumentValueIcons/checkmark.svg"
        if (root._kindRunning(kind))
            return "/InstrumentValueIcons/play-outline.svg"
        return "/InstrumentValueIcons/time.svg"
    }

    /// 当前变体对应的步骤状态：0 = 已完成，1 = 进行中，2 = 待完成。
    /// 未开始校准会话时三步都是待完成（不按向导进度伪造）。
    function _stepState(stepIndex) {
        const kind = root.sensorIndex + 1
        if (root._kindCompleted(kind))
            return 0
        if (root._kindRunning(kind)) {
            if (stepIndex === 0)
                return 0
            if (stepIndex === 1)
                return 1
            return 2
        }
        return 2
    }

    function _stepChipText(stepIndex) {
        const state = root._stepState(stepIndex)
        return state === 0 ? qsTr("已完成") : state === 1 ? qsTr("进行中") : qsTr("待完成")
    }

    function _stepChipColor(stepIndex) {
        const state = root._stepState(stepIndex)
        return state === 0 ? root._green : state === 1 ? root._accent : root._textWeak
    }

    function _currentStepIndex() {
        const kind = root.sensorIndex + 1
        if (root._kindCompleted(kind))
            return 3
        if (root._kindRunning(kind))
            return 2
        return 0
    }

    function _currentStepText() {
        if (!root._vehicle)
            return root._notReported
        if (root._currentStepIndex() === 0)
            return qsTr("未开始")
        return qsTr("%1 / 3").arg(root._currentStepIndex())
    }

    function _progressPercent() {
        const kind = root.sensorIndex + 1
        if (root._kindCompleted(kind))
            return 100
        if (root._kindRunning(kind))
            return root._progressRaw
        return 0
    }

    function _progressValue() {
        return root._progressPercent() / 100
    }

    function _progressText() {
        if (!root._vehicle)
            return root._notReported
        return root._progressPercent() + "%"
    }

    function _qualityText() {
        const kind = root.sensorIndex + 1
        if (root._kindCompleted(kind))
            return qsTr("已完成")
        if (root._kindRunning(kind))
            return qsTr("采样中")
        if (!root._vehicle)
            return qsTr("未连接")
        if (root._calState === 3 && root._calKind === kind)
            return qsTr("未通过")
        return qsTr("未开始")
    }

    function _qualityColor() {
        const kind = root.sensorIndex + 1
        if (root._kindCompleted(kind))
            return root._green
        if (root._kindRunning(kind))
            return root._accent
        if (root._calState === 3 && root._calKind === kind)
            return root._amber
        return root._textWeak
    }

    /// 六面采集顺序与固件一致：底、顶、左、右、前、后。
    /// 主视觉据此把「当前采集面」映射成机体的真实三维姿态：
    /// 顶 / 左 / 右是绕画面法向的滚转，前 / 后是绕水平轴的俯仰。
    function _facePose(index) {
        switch (index) {
        case 1: return { roll: 180, tilt: 0 }     // 顶部：倒扣
        case 2: return { roll: -90, tilt: 0 }     // 左侧
        case 3: return { roll: 90, tilt: 0 }      // 右侧
        case 4: return { roll: 0, tilt: 62 }      // 前面：机头朝下
        case 5: return { roll: 0, tilt: -62 }     // 后面：机头朝上
        default: return { roll: 0, tilt: 0 }      // 底面：水平
        }
    }

    /// 当前采集面索引；六面全部完成后回到水平姿态。
    readonly property int _heroFaceIndex: root._faces < 6 ? root._faces : -1
    readonly property var _heroPose: root._facePose(root._heroFaceIndex)

    function _blockedReason() {
        if (!root._vehicle)
            return qsTr("未连接飞控")
        if (root._linkLost)
            return qsTr("通信中断")
        if (root._armed)
            return qsTr("飞控已解锁")
        if (root._flying)
            return qsTr("飞行器飞行中")
        if (root._running)
            return qsTr("校准进行中")
        return qsTr("当前状态不允许校准")
    }

    // ------------------------------------------------------------- actions
    /// Page variant -> firmware calibration kind. Firmware enum
    /// (sensor_calibration_service.h): 1 gyro / 2 accel / 3 mag / 4 level / 5 baro / 6 rc.
    /// The baro variant must map to 5; kind 4 is the level (horizontal) calibration.
    readonly property var _calibrationKinds: [1, 2, 3, 5]

    function _startCalibration() {
        if (!root._sensor || !root._canCalibrate)
            return
        if (root.sensorIndex < 0 || root.sensorIndex >= root._calibrationKinds.length)
            return
        root._sensor.startCalibration(root._calibrationKinds[root.sensorIndex])
    }

    function _cancelCalibration() {
        if (!root._sensor || !root._running)
            return
        root._sensor.calibrationAction(2)
    }

    /// 固件 kind 4 = LEVEL（水平姿态校准）。固件已实现（PREFLIGHT_CALIBRATION param5=2），
    /// 此前页面没有入口，操作员无法到达该功能。
    function _startLevelCalibration() {
        if (!root._sensor || !root._canCalibrate)
            return
        root._sensor.startCalibration(4)
    }

    function _resample() {
        if (!root._sensor || !root._running || root._calKind !== 2)
            return
        root._sensor.calibrationAction(1)
    }

    // ---------------------------------- baro dual-axis trend live sampling
    property var _baroPressureHistory: []
    property var _baroAltitudeHistory: []
    property int _baroHistoryRevision: 0

    // 陀螺仪稳定性趋势：Vehicle 的 rollRate/pitchRate/yawRate 是真实角速度（°/s）。
    property var _gyroRateXHistory: []
    property var _gyroRateYHistory: []
    property var _gyroRateZHistory: []
    property int _gyroRateRevision: 0

    function _pushHistory(series, value, limit) {
        const values = series.slice()
        values.push(value)
        while (values.length > limit) values.shift()
        return values
    }

    function _sampleGyroRates() {
        if (!root._vehicle)
            return
        const rollRate = root._vehicle.rollRate ? Number(root._vehicle.rollRate.rawValue) : NaN
        const pitchRate = root._vehicle.pitchRate ? Number(root._vehicle.pitchRate.rawValue) : NaN
        const yawRate = root._vehicle.yawRate ? Number(root._vehicle.yawRate.rawValue) : NaN
        root._gyroRateXHistory = root._pushHistory(root._gyroRateXHistory, rollRate, 60)
        root._gyroRateYHistory = root._pushHistory(root._gyroRateYHistory, pitchRate, 60)
        root._gyroRateZHistory = root._pushHistory(root._gyroRateZHistory, yawRate, 60)
        root._gyroRateRevision++
    }

    function _sampleBaroHistory() {
        if (!root._vehicle)
            return
        const pressure = root._pressureValue()
        const altitude = root._altitudeValue()
        if (!Number.isFinite(pressure) && !Number.isFinite(altitude))
            return
        const pressureSeries = root._baroPressureHistory.slice()
        const altitudeSeries = root._baroAltitudeHistory.slice()
        pressureSeries.push(Number.isFinite(pressure) && pressure > 0 ? pressure : NaN)
        altitudeSeries.push(Number.isFinite(altitude) ? altitude : NaN)
        while (pressureSeries.length > 60) pressureSeries.shift()
        while (altitudeSeries.length > 60) altitudeSeries.shift()
        root._baroPressureHistory = pressureSeries
        root._baroAltitudeHistory = altitudeSeries
        root._baroHistoryRevision++
    }

    function _sampleTelemetryHistory() {
        root._sampleGyroRates()
        root._sampleBaroHistory()
    }

    Timer {
        interval: 400
        repeat: true
        running: true
        onTriggered: root._sampleTelemetryHistory()
    }

    // ================================================================ helpers
    /// 与 BsPanel 一致的面板背景（自定义内容面板使用）。
    component PanelFrame: Rectangle {
        id: frame
        radius: BigScreenTheme.panelRadius
        border.width: 1
        border.color: BigScreenTheme.border
        gradient: Gradient {
            GradientStop { position: 0.0; color: BigScreenTheme.panelTop }
            GradientStop { position: 1.0; color: BigScreenTheme.panelBottom }
        }
    }

    /// 标准卡片：复用共享 BsPanel（渐变压暗底色 + 青色描边 + 图标标题行）。
    /// 内容区：标题下方 bodyInset 内缩，子项按绝对坐标定位。
    component PanelCard: BsPanel {
        id: panelCard
    }

    // ============================================================ 左侧列表行
    component SensorListRow: Item {
        id: row
        property int rowIndex: 0
        property string name: ""
        property string subtitle: ""
        property bool selected: false
        property bool showBadge: false
        property bool showSubtitle: true
        property bool numberInName: false
        property string statusText: ""
        property color statusColor: BigScreenTheme.green
        property string statusIcon: ""
        property string iconSource: ""

        signal clicked()

        Rectangle {
            id: rowBg
            anchors.fill: parent
            radius: 6
            border.width: 1
            border.color: row.selected ? BigScreenTheme.borderAccent
                                       : Qt.rgba(0.06, 0.26, 0.31, 0.9)
            color: "transparent"

            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0.0
                    color: row.selected ? Qt.rgba(0.07, 0.48, 0.52, 0.95)
                                        : Qt.rgba(0.03, 0.16, 0.20, 0.92)
                }
                GradientStop {
                    position: 1.0
                    color: row.selected ? Qt.rgba(0.03, 0.20, 0.24, 0.95)
                                        : Qt.rgba(0.02, 0.12, 0.16, 0.92)
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 6
            visible: rowMouse.containsMouse && !row.selected
            color: BigScreenTheme.stateFill(BigScreenTheme.accent, 0.06)
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: 8
            visible: row.selected
            color: "transparent"
            border.width: 2
            border.color: Qt.rgba(0.09, 0.85, 0.88, 0.30)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            Rectangle {
                visible: row.showBadge
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                color: row.statusText === qsTr("已完成") ? root._green
                                                        : row.selected ? root._accent
                                                                       : Qt.rgba(0.25, 0.36, 0.40, 0.9)

                QGCLabel {
                    anchors.centerIn: parent
                    text: row.rowIndex + 1
                    color: BigScreenTheme.textOnAccent
                    typographyRole: "caption"
                    font.weight: ScreenTools.strongFontWeight
                }
            }

            QGCColoredImage {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                source: row.iconSource
                color: row.selected ? root._accentBright
                                    : row.statusText === qsTr("已完成") ? root._textSecondary
                                                                       : root._textSecondary
                sourceSize.height: 26
                fillMode: Image.PreserveAspectFit
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                QGCLabel {
                    Layout.fillWidth: true
                    text: row.numberInName ? (row.rowIndex + 1) + ". " + row.name : row.name
                    color: row.selected ? BigScreenTheme.textBright : root._text
                    typographyRole: "body-emphasis"
                    font.weight: row.selected ? ScreenTools.strongFontWeight
                                              : ScreenTools.emphasisFontWeight
                    elide: Text.ElideRight
                }

                QGCLabel {
                    Layout.fillWidth: true
                    visible: row.showSubtitle
                    text: row.subtitle
                    color: root._textWeak
                    typographyRole: "micro"
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 4

                // 选中项：状态改为高亮胶囊（与效果图一致）。
                Rectangle {
                    visible: row.selected
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: statusPill.implicitWidth + 18
                    implicitHeight: 24
                    radius: 12
                    color: Qt.rgba(row.statusColor.r, row.statusColor.g,
                                   row.statusColor.b, 0.88)

                    RowLayout {
                        id: statusPill
                        anchors.centerIn: parent
                        spacing: 4

                        QGCLabel {
                            text: row.statusText
                            color: "#04232A"
                            typographyRole: "caption"
                            font.weight: ScreenTools.strongFontWeight
                        }
                    }
                }

                RowLayout {
                    visible: !row.selected
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 5

                    QGCColoredImage {
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        visible: row.statusIcon !== ""
                        source: row.statusIcon
                        color: row.statusColor
                        sourceSize.height: 14
                        fillMode: Image.PreserveAspectFit
                    }

                    QGCLabel {
                        text: row.statusText
                        color: row.statusColor
                        typographyRole: "caption"
                        font.weight: ScreenTools.emphasisFontWeight
                    }
                }

                QGCColoredImage {
                    Layout.preferredWidth: 12
                    Layout.preferredHeight: 12
                    visible: !row.selected
                    source: "/InstrumentValueIcons/cheveron-right.svg"
                    color: root._textWeak
                    sourceSize.height: 12
                    fillMode: Image.PreserveAspectFit
                }
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.clicked()
        }
    }

    // ============================================================ 左侧列表卡
    component SensorListCard: Item {
        id: listCard
        property int rowStyle: 0
        property var rowNames: []
        property var rowSubtitles: []
        property string headerTitle: qsTr("校准项目列表")
        property string headerSubtitle: ""
        /// 固件 kind 4（LEVEL 水平姿态校准）没有独立变体页，用一个入口按钮在所有变体里可达。
        property bool showLevelAction: true
        readonly property real _levelActionHeight: showLevelAction ? 34 : 0

        PanelCard {
            anchors.fill: parent
            title: listCard.headerTitle
            subtitle: listCard.headerSubtitle
            iconSource: listCard.rowStyle === 3 ? "/InstrumentValueIcons/view-list.svg"
                                                : "/InstrumentValueIcons/list.svg"

            Column {
                id: rowColumn
                anchors.fill: parent
                spacing: 7

                Repeater {
                    model: 4

                    SensorListRow {
                        required property int index
                        width: rowColumn.width
                        height: (rowColumn.height - 4 * rowColumn.spacing
                                 - (listCard.showLevelAction ? listCard._levelActionHeight + rowColumn.spacing : 0)) / 4
                        rowIndex: index
                        name: listCard.rowNames.length > index ? listCard.rowNames[index] : ""
                        subtitle: listCard.rowSubtitles.length > index ? listCard.rowSubtitles[index] : ""
                        showBadge: listCard.rowStyle === 2 || listCard.rowStyle === 3
                        showSubtitle: listCard.rowStyle !== 0
                        numberInName: listCard.rowStyle === 0 || listCard.rowStyle === 1
                        selected: root.sensorIndex === index
                        statusText: root._rowStatusText(index + 1)
                        statusColor: root._rowStatusColor(index + 1)
                        statusIcon: root._rowStatusIcon(index + 1)
                        iconSource: [
                            "/InstrumentValueIcons/adjust.svg",
                            "/InstrumentValueIcons/vector.svg",
                            "/InstrumentValueIcons/explore.svg",
                            "/InstrumentValueIcons/timer.svg"
                        ][index]
                        onClicked: root.sensorIndex = index
                    }
                }

                // 固件/组件要求先完成加速度计校准（completedMask bit1）才允许 LEVEL，
                // 未满足时按钮必须禁用并说明原因，避免点击后静默无响应。
                BsButton {
                    visible: listCard.showLevelAction
                    width: rowColumn.width
                    height: listCard._levelActionHeight
                    label: root._levelPrerequisiteMet ? qsTr("水平姿态校准（LEVEL）")
                                                     : qsTr("水平姿态校准（需先完成加速度计）")
                    iconSource: "/InstrumentValueIcons/adjust.svg"
                    enabled: root._canCalibrate && root._levelPrerequisiteMet
                    onClicked: root._startLevelCalibration()
                }
            }
        }
    }

    // ============================================================== 校准提示
    component TipCard: Item {
        id: tipCard
        property int variantIndex: 0
        property var tips: []
        property string infoText: ""
        property bool showDrone: false
        property bool showInfo: false
        /// 高窗口交给无人机示意图的额外高度（仅带示意图的变体使用）。
        property real extraIllustration: 0

        PanelCard {
            anchors.fill: parent
            title: qsTr("校准提示")
            iconSource: "/InstrumentValueIcons/light-bulb.svg"

            Column {
                id: tipColumn
                anchors.fill: parent
                spacing: 7

                Item {
                    width: tipColumn.width
                    height: (tipCard.showDrone ? 124 : 0) + tipCard.extraIllustration
                    visible: tipCard.showDrone

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: Qt.rgba(0.02, 0.11, 0.14, 0.65)
                        border.width: 1
                        border.color: "#0E5A68"
                    }

                    Image {
                        anchors.centerIn: parent
                        width: parent.width - 12
                        height: parent.height - 8
                        source: "/qmlimages/BigScreen/tip_drone.png"
                        fillMode: Image.PreserveAspectFit
                    }
                }

                Rectangle {
                    width: tipColumn.width
                    height: tipCard.showInfo ? 54 : 0
                    visible: tipCard.showInfo
                    radius: 6
                    color: Qt.rgba(0.05, 0.30, 0.22, 0.55)
                    border.width: 1
                    border.color: Qt.rgba(0.25, 0.88, 0.56, 0.55)

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 8

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            radius: 11
                            color: root._green

                            QGCLabel {
                                anchors.centerIn: parent
                                text: "i"
                                color: BigScreenTheme.textOnAccent
                                typographyRole: "caption"
                                font.weight: ScreenTools.strongFontWeight
                            }
                        }

                        QGCLabel {
                            Layout.fillWidth: true
                            text: tipCard.infoText
                            color: root._text
                            typographyRole: "caption"
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                Repeater {
                    model: tipCard.tips

                    RowLayout {
                        required property var modelData
                        required property int index
                        width: tipColumn.width
                        spacing: 8

                        Rectangle {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 2
                            Layout.preferredWidth: 21
                            Layout.preferredHeight: 21
                            radius: 11
                            color: root._green

                            QGCLabel {
                                anchors.centerIn: parent
                                text: index + 1
                                color: BigScreenTheme.textOnAccent
                                typographyRole: "micro"
                                font.weight: ScreenTools.strongFontWeight
                            }
                        }

                        QGCLabel {
                            Layout.fillWidth: true
                            text: modelData
                            color: root._textSecondary
                            typographyRole: "body"
                            wrapMode: Text.WordWrap
                            lineHeight: 1.1
                        }
                    }
                }
            }
        }
    }

    // ============================================================== 步骤条
    component StepBar: Item {
        id: stepBar
        property var stepNames: []
        property bool showChips: false

        readonly property real circleSize: 44
        // 三个节点圆心（相对中栏左边缘），与效果图位置一致。
        readonly property var circleCenters: [118, 292, 466]
        readonly property real labelWidth: 152

        // 连接线
        Rectangle {
            x: stepBar.circleCenters[0] + stepBar.circleSize / 2
            y: 21
            width: stepBar.circleCenters[1] - stepBar.circleCenters[0] - stepBar.circleSize
            height: 2
            color: {
                if (root._stepState(0) === 0 && root._stepState(1) !== 2)
                    return Qt.rgba(0.25, 0.88, 0.56, 0.9)
                return Qt.rgba(0.35, 0.55, 0.60, 0.5)
            }
        }

        Rectangle {
            x: stepBar.circleCenters[1] + stepBar.circleSize / 2
            y: 21
            width: stepBar.circleCenters[2] - stepBar.circleCenters[1] - stepBar.circleSize
            height: 2
            color: root._stepState(2) === 0 ? Qt.rgba(0.25, 0.88, 0.56, 0.9)
                                            : Qt.rgba(0.35, 0.55, 0.60, 0.5)
        }

        Repeater {
            model: 3

            Item {
                required property int index
                x: stepBar.circleCenters[index] - stepBar.circleSize / 2
                y: 0
                width: stepBar.circleSize
                height: stepBar.circleSize + 24

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: stepBar.circleSize
                    height: stepBar.circleSize
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: {
                        const state = root._stepState(index)
                        return state === 0 ? root._green
                                           : state === 1 ? root._accent : Qt.rgba(0.35, 0.55, 0.60, 0.9)
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: width / 2
                        color: {
                            const state = root._stepState(index)
                            if (state === 0)
                                return Qt.rgba(0.25, 0.88, 0.56, 0.30)
                            if (state === 1)
                                return Qt.rgba(0.09, 0.85, 0.88, 0.16)
                            return "transparent"
                        }
                    }

                    QGCLabel {
                        anchors.centerIn: parent
                        visible: root._stepState(index) !== 0
                        text: index + 1
                        color: root._stepState(index) === 1 ? root._accentBright : root._textSecondary
                        typographyRole: "subtitle"
                        font.weight: ScreenTools.strongFontWeight
                    }

                    QGCColoredImage {
                        anchors.centerIn: parent
                        visible: root._stepState(index) === 0
                        width: 18
                        height: 18
                        source: "/InstrumentValueIcons/checkmark.svg"
                        color: root._green
                        sourceSize.height: 18
                        fillMode: Image.PreserveAspectFit
                    }
                }

                // 步骤名称：显式给足宽度并居中，避免窄父项把中文裁成单字。
                QGCLabel {
                    width: stepBar.labelWidth
                    x: (parent.width - width) / 2
                    y: stepBar.circleSize + 10
                    horizontalAlignment: Text.AlignHCenter
                    text: stepBar.stepNames.length > index ? stepBar.stepNames[index] : ""
                    color: root._stepState(index) === 2 ? root._textSecondary : root._text
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.emphasisFontWeight
                }

                BsChip {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: stepBar.circleSize + 36
                    visible: stepBar.showChips
                    text: root._stepChipText(index)
                    chipColor: root._stepChipColor(index)
                    iconSource: root._stepState(index) === 2 ? "/InstrumentValueIcons/lock-closed.svg"
                                                             : root._stepState(index) === 0
                                                               ? "/InstrumentValueIcons/checkmark.svg" : ""
                    verticalPadding: 2
                    horizontalPadding: 8
                }
            }
        }
    }

    // ============================================================== 主视觉画布
    /// 主视觉画布：插画按画布做等比 contain 适配并居中，四周保留统一留白，
    /// 机体完整可见、不贴边也不被裁切；画布底层垫一层柔和的径向光晕，
    /// 让插画从面板底色中浮出来，避免大面积空档显得单调。
    /// 机体还承载「六面采集」的实时姿态反馈：`rollAngle` 绕画面法向滚转，
    /// `tiltAngle` 绕水平轴俯仰，两者都带缓动，切换采集面时平滑过渡。
    component HeroStage: Item {
        id: heroStage
        property url source
        /// 插画原始像素尺寸，用于等比适配。
        property real sourceWidth: 410
        property real sourceHeight: 340
        /// 裁掉插画底部多余的渐变/空白像素（例如加速度计素材底部的绿色残影）。
        property real cropBottom: 0
        /// 画布四周留白。
        property real padding: 32
        /// 当前采集面驱动的机体姿态（度）。
        property real rollAngle: 0
        property real tiltAngle: 0

        readonly property real visibleSourceHeight: Math.max(1, heroStage.sourceHeight - heroStage.cropBottom)

        readonly property real imageScale: {
            const availableWidth = heroStage.width - 2 * heroStage.padding
            const availableHeight = heroStage.height - 2 * heroStage.padding
            return Math.max(0, Math.min(availableWidth / heroStage.sourceWidth,
                                        availableHeight / heroStage.visibleSourceHeight))
        }
        readonly property real imageWidth: heroStage.sourceWidth * heroStage.imageScale
        readonly property real imageHeight: heroStage.visibleSourceHeight * heroStage.imageScale
        readonly property real imageX: (heroStage.width - heroStage.imageWidth) / 2
        readonly property real imageY: (heroStage.height - heroStage.imageHeight) / 2

        /// 滚转后包围盒仍保持在画布留白内所需的比例（90° 侧翻时自动收缩）。
        readonly property real poseScale: {
            const radians = Math.abs(heroStage.rollAngle) * Math.PI / 180
            const cos = Math.abs(Math.cos(radians))
            const sin = Math.abs(Math.sin(radians))
            const rotatedWidth = heroStage.imageWidth * cos + heroStage.imageHeight * sin
            const rotatedHeight = heroStage.imageWidth * sin + heroStage.imageHeight * cos
            const availableWidth = heroStage.width - 2 * heroStage.padding
            const availableHeight = heroStage.height - 2 * heroStage.padding
            if (rotatedWidth <= availableWidth && rotatedHeight <= availableHeight)
                return 1
            return Math.min(availableWidth / rotatedWidth, availableHeight / rotatedHeight)
        }

        Behavior on rollAngle { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

        Behavior on tiltAngle { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

        clip: true

        // 背景径向光晕：用 Canvas 绘制（QtQuick 的 Gradient 只有线性渐变）。
        Canvas {
            anchors.fill: parent

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Component.onCompleted: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.clearRect(0, 0, width, height)
                const cx = width / 2
                const cy = height * 0.54
                const radius = Math.max(width, height) * 0.5
                const glow = ctx.createRadialGradient(cx, cy, 1, cx, cy, radius)
                glow.addColorStop(0.0, "rgba(26,158,168,0.18)")
                glow.addColorStop(0.55, "rgba(13,89,102,0.07)")
                glow.addColorStop(1.0, "rgba(13,89,102,0.0)")
                ctx.fillStyle = glow
                ctx.fillRect(0, 0, width, height)
            }
        }

        Image {
            objectName: heroStage.objectName + "_image"
            x: heroStage.imageX
            y: heroStage.imageY
            width: heroStage.imageWidth
            height: heroStage.imageHeight
            source: heroStage.source
            sourceClipRect: heroStage.cropBottom > 0
                            ? Qt.rect(0, 0, heroStage.sourceWidth, heroStage.visibleSourceHeight)
                            : undefined
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            scale: heroStage.poseScale
            rotation: heroStage.rollAngle
            transform: Rotation {
                origin.x: heroStage.imageWidth / 2
                origin.y: heroStage.imageHeight / 2
                axis { x: 1; y: 0; z: 0 }
                angle: heroStage.tiltAngle
            }
        }
    }

    // ============================================================== 进度行
    component ProgressRow: Item {
        id: progressRow
        property string label: qsTr("采样进度")
        property string valueText: ""
        property string pillText: ""
        property color pillColor: BigScreenTheme.green
        property color barColor: BigScreenTheme.green
        property real barValue: 0

        QGCLabel {
            id: progressLabel
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: progressRow.label
            color: root._text
            typographyRole: "body-emphasis"
            font.weight: ScreenTools.emphasisFontWeight
        }

        BsBar {
            anchors.left: progressLabel.right
            anchors.leftMargin: 14
            anchors.right: pill.left
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            height: 20
            barHeight: 20
            value: Math.max(0, Math.min(1, progressRow.barValue))
            fillColor: progressRow.barColor
        }

        Rectangle {
            id: pill
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(110, pillContent.implicitWidth + 26)
            height: 34
            radius: 17
            color: Qt.rgba(0.02, 0.15, 0.18, 0.9)
            border.width: 1
            border.color: Qt.rgba(progressRow.pillColor.r, progressRow.pillColor.g,
                                  progressRow.pillColor.b, 0.85)

            QGCLabel {
                id: ratioLabel
                anchors.centerIn: parent
                visible: progressRow.pillText === ""
                text: progressRow.valueText
                color: progressRow.pillColor
                typographyRole: "subtitle"
                font.weight: ScreenTools.strongFontWeight
            }

            RowLayout {
                id: pillContent
                anchors.centerIn: parent
                spacing: 6
                visible: progressRow.pillText !== ""

                QGCLabel {
                    text: progressRow.pillText
                    color: progressRow.pillColor
                    typographyRole: "body-emphasis"
                    font.weight: ScreenTools.strongFontWeight
                }

                QGCLabel {
                    text: progressRow.valueText
                    color: root._text
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.strongFontWeight
                }
            }
        }
    }

    // ============================================================ 状态胶囊行
    component StatusChipRow: Item {
        id: chipRow
        property var chips: []

        Row {
            anchors.left: parent.left
            spacing: 12

            Repeater {
                model: chipRow.chips

                Rectangle {
                    required property var modelData
                    width: Math.max(146, chipContent.implicitWidth + 34)
                    height: 44
                    radius: 22
                    color: Qt.rgba(0.02, 0.13, 0.16, 0.9)
                    border.width: 1
                    border.color: Qt.rgba(modelData.color.r, modelData.color.g,
                                          modelData.color.b, modelData.strong ? 0.95 : 0.55)

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        visible: modelData.strong === true
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#06666E" }
                            GradientStop { position: 1.0; color: "#053A42" }
                        }
                    }

                    RowLayout {
                        id: chipContent
                        anchors.centerIn: parent
                        spacing: 7

                        QGCColoredImage {
                            Layout.preferredWidth: 17
                            Layout.preferredHeight: 17
                            source: modelData.icon
                            color: modelData.color
                            sourceSize.height: 17
                            fillMode: Image.PreserveAspectFit
                        }

                        QGCLabel {
                            text: modelData.text
                            color: modelData.color
                            typographyRole: "body-emphasis"
                            font.weight: ScreenTools.emphasisFontWeight
                        }
                    }
                }
            }
        }
    }

    // ============================================================== 操作按钮
    component ActionRow: Item {
        id: actionRow
        property bool canStart: false
        property bool showResample: false
        property bool canResample: false
        property bool canCancel: false
        readonly property real availableWidth: width - (showResample ? 28 : 14)

        Row {
            anchors.fill: parent
            spacing: 14

            BsButton {
                width: actionRow.availableWidth * (actionRow.showResample ? 0.36 : 0.6)
                height: 46
                label: qsTr("开始校准")
                iconSource: "/InstrumentValueIcons/play.svg"
                primary: true
                tone: root._green
                enabled: actionRow.canStart
                onClicked: root._startCalibration()
            }

            BsButton {
                visible: actionRow.showResample
                width: actionRow.availableWidth * 0.36
                height: 46
                label: qsTr("采集当前面")
                iconSource: "/InstrumentValueIcons/refresh.svg"
                enabled: actionRow.canResample
                onClicked: root._resample()
            }

            BsButton {
                width: actionRow.availableWidth * (actionRow.showResample ? 0.28 : 0.4)
                height: 46
                label: qsTr("取消")
                iconSource: "/InstrumentValueIcons/close.svg"
                danger: true
                enabled: actionRow.canCancel
                onClicked: root._cancelCalibration()
            }
        }
    }

    // ============================================================ 校准结果表
    component ResultTableCard: Item {
        id: resultCard
        property string title: qsTr("校准结果")
        property string iconSource: "/InstrumentValueIcons/chart-bar.svg"
        property var headers: []
        property var rows: []
        property var footer: null
        property real headerHeight: 34

        PanelCard {
            anchors.fill: parent
            title: resultCard.title
            iconSource: resultCard.iconSource
            bodyInset: 10

            Column {
                id: tableColumn
                anchors.fill: parent
                spacing: 0

                Rectangle {
                    width: tableColumn.width
                    height: resultCard.headerHeight
                    radius: 5
                    color: Qt.rgba(0.03, 0.18, 0.22, 0.95)
                    border.width: 1
                    border.color: BigScreenTheme.borderSoft

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10

                        Repeater {
                            model: resultCard.headers

                            Item {
                                required property var modelData
                                width: (tableColumn.width - 20) * modelData.flex
                                height: parent.height

                                QGCLabel {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    horizontalAlignment: modelData.align === "right" ? Text.AlignRight
                                                                                     : (modelData.align === "center"
                                                                                        ? Text.AlignHCenter
                                                                                        : Text.AlignLeft)
                                    text: modelData.text
                                    color: root._textSecondary
                                    typographyRole: "caption"
                                    font.weight: ScreenTools.emphasisFontWeight
                                }
                            }
                        }
                    }
                }

                Repeater {
                    model: resultCard.rows

                    Rectangle {
                        required property var modelData
                        required property int index
                        width: tableColumn.width
                        height: (tableColumn.height - resultCard.headerHeight -
                                 (resultCard.footer !== null ? 54 : 0)) / resultCard.rows.length
                        color: index % 2 === 0 ? "#051E26" : "transparent"
                        border.width: 1
                        border.color: Qt.rgba(0.04, 0.24, 0.28, 0.65)

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Repeater {
                                model: modelData.cells

                                RowLayout {
                                    required property var modelData
                                    required property int index
                                    width: (tableColumn.width - 20) * resultCard.headers[Math.min(index,
                                                                                                  resultCard.headers.length - 1)].flex
                                    height: parent.height
                                    spacing: 6

                                    QGCColoredImage {
                                        visible: modelData && modelData.icon !== undefined && modelData.icon !== ""
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                        Layout.alignment: Qt.AlignVCenter
                                        source: modelData && modelData.icon ? modelData.icon : ""
                                        color: modelData && modelData.color ? modelData.color : root._text
                                        sourceSize.height: 16
                                        fillMode: Image.PreserveAspectFit
                                    }

                                    QGCLabel {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        horizontalAlignment: resultCard.headers.length > 0 &&
                                                             resultCard.headers[Math.min(index,
                                                                                         resultCard.headers.length - 1)].align === "right"
                                                             ? Text.AlignRight : Text.AlignLeft
                                        text: modelData && modelData.text !== undefined ? modelData.text : ""
                                        color: modelData && modelData.color ? modelData.color : root._text
                                        typographyRole: "body"
                                        font.weight: modelData && modelData.strong === true
                                                     ? ScreenTools.emphasisFontWeight : Font.Normal
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    width: tableColumn.width
                    height: resultCard.footer ? 54 : 0
                    visible: resultCard.footer !== null

                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 6
                        radius: 6
                        color: Qt.rgba(0.05, 0.30, 0.22, 0.45)
                        border.width: 1
                        border.color: Qt.rgba(0.25, 0.88, 0.56, 0.55)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 14
                            spacing: 8

                            QGCColoredImage {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                source: resultCard.footer && resultCard.footer.icon
                                            ? resultCard.footer.icon : "/InstrumentValueIcons/target.svg"
                                color: root._green
                                sourceSize.height: 18
                                fillMode: Image.PreserveAspectFit
                            }

                            QGCLabel {
                                Layout.fillWidth: true
                                text: resultCard.footer ? resultCard.footer.label : ""
                                color: root._text
                                typographyRole: "body-emphasis"
                                font.weight: ScreenTools.emphasisFontWeight
                            }

                            QGCLabel {
                                text: resultCard.footer ? resultCard.footer.value : ""
                                color: resultCard.footer && resultCard.footer.color
                                            ? resultCard.footer.color : root._green
                                typographyRole: "subtitle"
                                font.weight: ScreenTools.strongFontWeight
                            }
                        }
                    }
                }
            }
        }
    }

    // ============================================================ 趋势图卡
    component TrendCard: Item {
        id: trendCard
        /// "tri" 三轴折线 / "dual" 双 Y 轴 / "coverage" 磁场覆盖
        property string mode: "tri"
        property string title: qsTr("稳定性趋势")
        property string iconSource: "/InstrumentValueIcons/chart.svg"
        property var legend: []
        property bool showData: false
        /// 真实采样序列（每轴一个数组）；无序列时显示「固件未上报」。
        property var series: []
        property int seriesRevision: 0
        property real yLimit: 0.06
        /// 横轴最大采样点数（用于把真实采样映射到整个绘图区）
        property int sampleCapacity: 60
        /// 纵轴标题（Canvas 旋转绘制，效果图左轴说明）。
        property string yAxisTitle: ""

        function _hasSeriesData() {
            for (let axis = 0; axis < trendCard.series.length; ++axis) {
                const values = trendCard.series[axis]
                if (!values)
                    continue
                for (let index = 0; index < values.length; ++index) {
                    if (Number.isFinite(Number(values[index])))
                        return true
                }
            }
            return false
        }

        PanelCard {
            anchors.fill: parent
            title: trendCard.title
            iconSource: trendCard.iconSource
            bodyInset: 10

            Item {
                anchors.fill: parent

                // ---------------------------------------------------------- 三轴曲线
                Item {
                    anchors.fill: parent
                    visible: trendCard.mode === "tri"

                    Canvas {
                        id: triCanvas
                        anchors.fill: parent
                        anchors.bottomMargin: 30
                        property int revision: trendCard.seriesRevision
                        onRevisionChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            const w = width
                            const h = height
                            ctx.clearRect(0, 0, w, h)
                            if (w < 40 || h < 40)
                                return
                            const left = trendCard.yAxisTitle !== "" ? 50 : 38
                            const right = 8
                            const top = 22
                            const bottom = 24
                            const plotW = w - left - right
                            const plotH = h - top - bottom
                            const gridColor = Qt.rgba(0.06, 0.30, 0.36, 0.85)
                            const labelColor = Qt.rgba(0.56, 0.72, 0.77, 1.0)
                            ctx.lineWidth = 1
                            ctx.strokeStyle = gridColor
                            ctx.fillStyle = labelColor
                            ctx.font = ScreenTools.microFontPointSize + "pt \"" +
                                       ScreenTools.normalFontFamily + "\""
                            // Y 轴量程：有真实采样时按数据自适应，否则用设计量程；
                            // 每格 0.01 保证刻度标签整齐（陀螺仪 ±0.06、加速度计 ±0.04）。
                            let maxAbs = 0
                            for (let axis = 0; axis < trendCard.series.length; ++axis) {
                                const values = trendCard.series[axis]
                                if (!values)
                                    continue
                                for (let index = 0; index < values.length; ++index) {
                                    const value = Number(values[index])
                                    if (Number.isFinite(value))
                                        maxAbs = Math.max(maxAbs, Math.abs(value))
                                }
                            }
                            let yMax = trendCard.yLimit
                            if (trendCard._hasSeriesData())
                                yMax = Math.max(trendCard.yLimit, maxAbs * 1.2)
                            yMax = Math.max(0.01, Math.ceil(yMax * 100) / 100)
                            const divisions = Math.max(2, Math.min(10, Math.round(yMax / 0.01)))
                            ctx.textAlign = "right"
                            for (let index = 0; index <= divisions; ++index) {
                                const y = top + plotH * index / divisions
                                ctx.beginPath()
                                ctx.moveTo(left, y)
                                ctx.lineTo(left + plotW, y)
                                ctx.stroke()
                            }
                            for (let index = 0; index <= 6; ++index) {
                                const x = left + plotW * index / 6
                                ctx.beginPath()
                                ctx.moveTo(x, top)
                                ctx.lineTo(x, top + plotH)
                                ctx.stroke()
                            }
                            for (let index = 0; index <= divisions; ++index) {
                                const value = yMax * (1 - 2 * index / divisions)
                                const y = top + plotH * index / divisions
                                ctx.fillText(value.toFixed(2), left - 6, y + 3)
                            }
                            // 真实采样折线
                            const colors = ["#F25C5C", "#3FE08F", "#52A9FF"]
                            const capacity = Math.max(2, trendCard.sampleCapacity)
                            const stepX = plotW / (capacity - 1)
                            for (let axis = 0; axis < trendCard.series.length && axis < 3; ++axis) {
                                const values = trendCard.series[axis]
                                if (!values || values.length === 0)
                                    continue
                                ctx.strokeStyle = colors[axis]
                                ctx.lineWidth = 1.4
                                ctx.beginPath()
                                let started = false
                                for (let index = 0; index < values.length; ++index) {
                                    const value = Number(values[index])
                                    const x = left + index * stepX
                                    if (!Number.isFinite(value)) {
                                        started = false
                                        continue
                                    }
                                    const clamped = Math.max(-yMax, Math.min(yMax, value))
                                    const y = top + plotH * (yMax - clamped) / (2 * yMax)
                                    if (!started) {
                                        ctx.moveTo(x, y)
                                        started = true
                                    } else {
                                        ctx.lineTo(x, y)
                                    }
                                }
                                ctx.stroke()
                            }
                            // X 轴时间刻度
                            ctx.fillStyle = labelColor
                            ctx.textAlign = "center"
                            for (let index = 0; index <= 6; ++index) {
                                const x = left + plotW * index / 6
                                ctx.fillText((index * 3) + " s", x, top + plotH + 16)
                            }
                            // 纵轴标题（旋转）
                            if (trendCard.yAxisTitle !== "") {
                                ctx.save()
                                ctx.translate(12, top + plotH / 2)
                                ctx.rotate(-Math.PI / 2)
                                ctx.textAlign = "center"
                                ctx.fillText(trendCard.yAxisTitle, 0, 0)
                                ctx.restore()
                            }
                        }
                    }

                    Row {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 2
                        anchors.rightMargin: 6
                        spacing: 16

                        Repeater {
                            model: trendCard.legend

                            Row {
                                required property var modelData
                                spacing: 5

                                Rectangle {
                                    y: (parent.height - height) / 2
                                    width: 18
                                    height: 3
                                    radius: 2
                                    color: modelData.color
                                }

                                QGCLabel {
                                    text: modelData.text
                                    color: root._textSecondary
                                    typographyRole: "micro"
                                }
                            }
                        }
                    }

                    QGCLabel {
                        anchors.centerIn: parent
                        visible: !trendCard._hasSeriesData()
                        text: qsTr("固件未上报采样数据")
                        color: root._textWeak
                        typographyRole: "caption"
                    }

                    QGCLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        text: trendCard.mode === "tri" && trendCard.title.indexOf("g") >= 0
                              ? qsTr("采样时间（秒）") : qsTr("采样时间")
                        color: root._textSecondary
                        typographyRole: "micro"
                    }
                }

                // ------------------------------------------------------- 双 Y 轴曲线
                Item {
                    anchors.fill: parent
                    visible: trendCard.mode === "dual"

                    Canvas {
                        id: dualCanvas
                        anchors.fill: parent
                        anchors.bottomMargin: 30
                        property var revision: root._baroHistoryRevision
                        onRevisionChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            const w = width
                            const h = height
                            ctx.clearRect(0, 0, w, h)
                            if (w < 40 || h < 40)
                                return
                            const left = 52
                            const right = 52
                            const top = 30
                            const bottom = 24
                            const plotW = w - left - right
                            const plotH = h - top - bottom
                            const gridColor = Qt.rgba(0.06, 0.30, 0.36, 0.8)
                            const labelColor = Qt.rgba(0.56, 0.72, 0.77, 1.0)
                            ctx.lineWidth = 1
                            ctx.strokeStyle = gridColor
                            ctx.fillStyle = labelColor
                            ctx.font = ScreenTools.microFontPointSize + "pt \"" +
                                       ScreenTools.normalFontFamily + "\""
                            for (let index = 0; index <= 4; ++index) {
                                const y = top + plotH * index / 4
                                ctx.beginPath()
                                ctx.moveTo(left, y)
                                ctx.lineTo(left + plotW, y)
                                ctx.stroke()
                            }
                            for (let index = 0; index <= 6; ++index) {
                                const x = left + plotW * index / 6
                                ctx.beginPath()
                                ctx.moveTo(x, top)
                                ctx.lineTo(x, top + plotH)
                                ctx.stroke()
                            }
                            // 无真实遥测时只画网格，并给出诚实的等待状态。
                            let hasData = false
                            for (let index = 0; index < root._baroPressureHistory.length; ++index) {
                                if (Number.isFinite(Number(root._baroPressureHistory[index])))
                                    hasData = true
                            }
                            for (let index = 0; index < root._baroAltitudeHistory.length; ++index) {
                                if (Number.isFinite(Number(root._baroAltitudeHistory[index])))
                                    hasData = true
                            }
                            if (!hasData) {
                                ctx.textAlign = "center"
                                ctx.fillText(qsTr("等待气压与高度遥测"), left + plotW / 2,
                                             top + plotH / 2)
                                return
                            }
                            // 左轴：气压 hPa
                            const pressure = root._baroPressureHistory
                            let pressureMin = Infinity
                            let pressureMax = -Infinity
                            for (let index = 0; index < pressure.length; ++index) {
                                const value = Number(pressure[index])
                                if (Number.isFinite(value)) {
                                    pressureMin = Math.min(pressureMin, value)
                                    pressureMax = Math.max(pressureMax, value)
                                }
                            }
                            if (!Number.isFinite(pressureMin)) {
                                pressureMin = 0
                                pressureMax = 1
                            }
                            if (pressureMax - pressureMin < 0.2) {
                                const middle = (pressureMax + pressureMin) / 2
                                pressureMin = middle - 0.1
                                pressureMax = middle + 0.1
                            }
                            // 右轴：相对高度 m
                            const altitude = root._baroAltitudeHistory
                            let altitudeMin = Infinity
                            let altitudeMax = -Infinity
                            for (let index = 0; index < altitude.length; ++index) {
                                const value = Number(altitude[index])
                                if (Number.isFinite(value)) {
                                    altitudeMin = Math.min(altitudeMin, value)
                                    altitudeMax = Math.max(altitudeMax, value)
                                }
                            }
                            if (!Number.isFinite(altitudeMin)) {
                                altitudeMin = 0
                                altitudeMax = 1
                            }
                            if (altitudeMax - altitudeMin < 0.4) {
                                const middle = (altitudeMax + altitudeMin) / 2
                                altitudeMin = middle - 0.2
                                altitudeMax = middle + 0.2
                            }
                            const pressureSpan = Math.max(0.01, pressureMax - pressureMin)
                            const pressureDecimals = pressureSpan < 1 ? 2 : 1
                            const altitudeSpan = Math.max(0.01, altitudeMax - altitudeMin)
                            const altitudeDecimals = altitudeSpan < 1 ? 2 : 1
                            ctx.textAlign = "right"
                            for (let index = 0; index <= 4; ++index) {
                                const value = pressureMax - (pressureMax - pressureMin) * index / 4
                                ctx.fillText(value.toFixed(pressureDecimals), left - 6,
                                             top + plotH * index / 4 + 3)
                            }
                            ctx.textAlign = "left"
                            for (let index = 0; index <= 4; ++index) {
                                const value = altitudeMax - (altitudeMax - altitudeMin) * index / 4
                                ctx.fillText(value.toFixed(altitudeDecimals), left + plotW + 6,
                                             top + plotH * index / 4 + 3)
                            }
                            // 左右轴标题（水平绘制在绘图区顶部，和参考效果图一致）
                            ctx.textAlign = "left"
                            ctx.fillText(qsTr("气压 (hPa)"), left + 2, top - 10)
                            ctx.textAlign = "right"
                            ctx.fillText(qsTr("相对高度 (m)"), left + plotW - 2, top - 10)
                            // 曲线
                            const stepX = plotW / 59
                            const drawSeries = function(series, minValue, maxValue, color, fill) {
                                ctx.strokeStyle = color
                                ctx.lineWidth = 1.6
                                ctx.beginPath()
                                let started = false
                                for (let index = 0; index < series.length; ++index) {
                                    const value = Number(series[index])
                                    if (!Number.isFinite(value)) {
                                        started = false
                                        continue
                                    }
                                    const x = left + index * stepX
                                    const y = top + plotH * (maxValue - value) / (maxValue - minValue)
                                    if (!started) {
                                        ctx.moveTo(x, y)
                                        started = true
                                    } else {
                                        ctx.lineTo(x, y)
                                    }
                                }
                                ctx.stroke()
                                if (fill) {
                                    ctx.lineTo(left + (series.length - 1) * stepX, top + plotH)
                                    ctx.lineTo(left, top + plotH)
                                    ctx.closePath()
                                    ctx.fillStyle = Qt.rgba(0.09, 0.85, 0.88, 0.10)
                                    ctx.fill()
                                }
                            }
                            drawSeries(pressure, pressureMin, pressureMax, "#23E0E6", true)
                            drawSeries(altitude, altitudeMin, altitudeMax, "#3FE08F", false)
                            // X 轴时间
                            ctx.fillStyle = labelColor
                            ctx.textAlign = "center"
                            for (let index = 0; index <= 6; ++index)
                                ctx.fillText((index * 5) + " s", left + plotW * index / 6,
                                             top + plotH + 16)
                        }
                    }

                    Row {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 2
                        anchors.rightMargin: 6
                        spacing: 16

                        Repeater {
                            model: trendCard.legend

                            Row {
                                required property var modelData
                                spacing: 5

                                Rectangle {
                                    y: (parent.height - height) / 2
                                    width: 18
                                    height: 3
                                    radius: 2
                                    color: modelData.color
                                }

                                QGCLabel {
                                    text: modelData.text
                                    color: root._textSecondary
                                    typographyRole: "micro"
                                }
                            }
                        }
                    }

                    QGCLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        text: qsTr("时间（秒）")
                        color: root._textSecondary
                        typographyRole: "micro"
                    }
                }

                // ------------------------------------------------------- 磁场覆盖
                Item {
                    anchors.fill: parent
                    visible: trendCard.mode === "coverage"

                    Row {
                        anchors.fill: parent
                        spacing: 8

                        Item {
                            width: 148
                            height: parent.height

                            Canvas {
                                id: sphereCanvas
                                anchors.fill: parent
                                onPaint: {
                                    const ctx = getContext("2d")
                                    const w = width
                                    const h = height
                                    ctx.clearRect(0, 0, w, h)
                                    if (w < 40 || h < 40)
                                        return
                                    const cx = w / 2
                                    const cy = h / 2 + 4
                                    const radius = Math.min(w, h) * 0.40
                                    // 球体
                                    const gradient = ctx.createRadialGradient(cx - radius * 0.3,
                                                                              cy - radius * 0.35,
                                                                              radius * 0.1,
                                                                              cx, cy, radius)
                                    gradient.addColorStop(0, Qt.rgba(0.06, 0.30, 0.35, 0.85))
                                    gradient.addColorStop(1, Qt.rgba(0.02, 0.10, 0.13, 0.95))
                                    ctx.fillStyle = gradient
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, radius, 0, Math.PI * 2)
                                    ctx.fill()
                                    ctx.strokeStyle = Qt.rgba(0.09, 0.85, 0.88, 0.85)
                                    ctx.lineWidth = 1.4
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, radius, 0, Math.PI * 2)
                                    ctx.stroke()
                                    // 经线
                                    ctx.lineWidth = 0.8
                                    ctx.strokeStyle = Qt.rgba(0.09, 0.85, 0.88, 0.35)
                                    const meridians = 6
                                    for (let index = 0; index < meridians; ++index) {
                                        const angle = Math.PI * index / meridians
                                        const halfWidth = Math.abs(radius * Math.cos(angle))
                                        ctx.save()
                                        ctx.translate(cx, cy)
                                        ctx.scale(Math.max(0.001, halfWidth / radius), 1)
                                        ctx.beginPath()
                                        ctx.arc(0, 0, radius, 0, Math.PI * 2)
                                        ctx.stroke()
                                        ctx.restore()
                                    }
                                    // 纬线
                                    const parallels = 5
                                    for (let index = 1; index < parallels; ++index) {
                                        const ratio = index / parallels
                                        const y = cy - radius + 2 * radius * ratio
                                        const halfWidth = radius * Math.sqrt(Math.max(0,
                                                                                      1 - Math.pow((y - cy) / radius, 2)))
                                        ctx.save()
                                        ctx.translate(cx, y)
                                        ctx.scale(1, 0.20)
                                        ctx.beginPath()
                                        ctx.arc(0, 0, halfWidth, 0, Math.PI * 2)
                                        ctx.stroke()
                                        ctx.restore()
                                    }
                                    // 轴标签
                                    ctx.fillStyle = Qt.rgba(0.86, 0.97, 1.0, 1.0)
                                    ctx.font = ScreenTools.microFontPointSize + "pt \"" +
                                               ScreenTools.normalFontFamily + "\""
                                    ctx.textAlign = "center"
                                    ctx.fillText("Z+", cx, cy - radius - 6)
                                    ctx.fillText("Z-", cx, cy + radius + 12)
                                    ctx.textAlign = "left"
                                    ctx.fillText("X+", cx + radius + 4, cy + 3)
                                    ctx.textAlign = "right"
                                    ctx.fillText("X-", cx - radius - 4, cy + 3)
                                }
                            }
                        }

                        Column {
                            width: parent.width - 156
                            height: parent.height
                            spacing: 4

                            QGCLabel {
                                text: qsTr("覆盖度趋势")
                                color: root._text
                                typographyRole: "body-emphasis"
                                font.weight: ScreenTools.emphasisFontWeight
                            }

                            Rectangle {
                                width: parent.width
                                height: parent.height - 26
                                radius: 4
                                color: Qt.rgba(0.02, 0.12, 0.15, 0.7)
                                border.width: 1
                                border.color: BigScreenTheme.borderSoft

                                Canvas {
                                    id: coverageCanvas
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    onPaint: {
                                        const ctx = getContext("2d")
                                        const w = width
                                        const h = height
                                        ctx.clearRect(0, 0, w, h)
                                        if (w < 40 || h < 30)
                                            return
                                        const left = 30
                                        const bottom = 16
                                        const plotW = w - left - 6
                                        const plotH = h - bottom - 4
                                        const gridColor = Qt.rgba(0.06, 0.30, 0.36, 0.8)
                                        const labelColor = Qt.rgba(0.56, 0.72, 0.77, 1.0)
                                        ctx.lineWidth = 1
                                        ctx.strokeStyle = gridColor
                                        ctx.fillStyle = labelColor
                                        ctx.font = ScreenTools.microFontPointSize + "pt \"" +
                                                   ScreenTools.normalFontFamily + "\""
                                        ctx.textAlign = "right"
                                        for (let index = 0; index <= 4; ++index) {
                                            const y = 4 + plotH * index / 4
                                            ctx.beginPath()
                                            ctx.moveTo(left, y)
                                            ctx.lineTo(left + plotW, y)
                                            ctx.stroke()
                                            ctx.fillText((100 - index * 25) + "%", left - 4, y + 3)
                                        }
                                        for (let index = 0; index <= 5; ++index) {
                                            const x = left + plotW * index / 5
                                            ctx.textAlign = index === 0 ? "left"
                                                           : index === 5 ? "right" : "center"
                                            ctx.fillText((index * 20) + "", x, h - 4)
                                        }
                                    }
                                }

                                QGCLabel {
                                    anchors.centerIn: parent
                                    visible: root._progressPercent() === 0
                                    text: qsTr("固件未上报覆盖采样")
                                    color: root._textWeak
                                    typographyRole: "micro"
                                }

                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 6
                                    height: 24
                                    width: coverageTag.implicitWidth + 20
                                    radius: 12
                                    color: Qt.rgba(0.05, 0.30, 0.22, 0.85)
                                    border.width: 1
                                    border.color: Qt.rgba(0.25, 0.88, 0.56, 0.7)

                                    QGCLabel {
                                        id: coverageTag
                                        anchors.centerIn: parent
                                        text: qsTr("当前覆盖度：%1").arg(root._progressText())
                                        color: root._green
                                        typographyRole: "micro"
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ============================================================ 校准质量卡
    component QualityCard: Item {
        id: qualityCard
        /// 0 陀螺仪 / 1 加速度计 / 2 磁罗盘 / 3 气压计
        property int mode: 0
        property var rows: []

        PanelCard {
            anchors.fill: parent
            title: qsTr("校准质量")
            iconSource: qualityCard.mode === 1 ? "/InstrumentValueIcons/mood-happy-outline.svg"
                                               : qualityCard.mode === 3 ? "/InstrumentValueIcons/layers.svg"
                                                                        : qualityCard.mode === 2
                                                                          ? "/InstrumentValueIcons/view-list.svg"
                                                                          : "/InstrumentValueIcons/shield.svg"
            bodyInset: 10

            Item {
                anchors.fill: parent

                // 左侧大质量结论（陀螺仪 / 磁罗盘）
                Item {
                    id: qualityBadge
                    visible: qualityCard.mode === 0 || qualityCard.mode === 2
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * 0.40
                    height: parent.height

                    Column {
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        QGCLabel {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: qsTr("质量评估")
                            color: root._textSecondary
                            typographyRole: "body-emphasis"
                        }

                        Rectangle {
                            x: (parent.width - width) / 2
                            width: 140
                            height: 56
                            radius: 28
                            color: Qt.rgba(root._qualityColor().r, root._qualityColor().g,
                                           root._qualityColor().b, 0.16)
                            border.width: 1
                            border.color: Qt.rgba(root._qualityColor().r, root._qualityColor().g,
                                                  root._qualityColor().b, 0.85)

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 8

                                QGCColoredImage {
                                    Layout.preferredWidth: 24
                                    Layout.preferredHeight: 24
                                    source: root._qualityText() === qsTr("良好")
                                                ? "/InstrumentValueIcons/checkmark.svg"
                                                : "/InstrumentValueIcons/time.svg"
                                    color: root._qualityColor()
                                    sourceSize.height: 24
                                    fillMode: Image.PreserveAspectFit
                                }

                                QGCLabel {
                                    text: root._qualityText()
                                    color: root._qualityColor()
                                    typographyRole: "hero"
                                    font.weight: ScreenTools.strongFontWeight
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: qualityCard.mode === 0 || qualityCard.mode === 2
                    anchors.left: qualityBadge.right
                    anchors.leftMargin: 4
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: root._borderSoft
                }

                Column {
                    id: rowColumn
                    anchors.left: qualityCard.mode === 0 || qualityCard.mode === 2
                                    ? qualityBadge.right : parent.left
                    anchors.leftMargin: qualityCard.mode === 0 || qualityCard.mode === 2 ? 16 : 0
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    spacing: 0

                    Repeater {
                        model: qualityCard.rows

                        Item {
                            required property var modelData
                            required property int index
                            width: rowColumn.width
                            height: rowColumn.height / qualityCard.rows.length

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                visible: index < qualityCard.rows.length - 1
                                color: root._borderSoft
                            }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 8

                                QGCColoredImage {
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20
                                    Layout.alignment: Qt.AlignVCenter
                                    source: modelData.icon
                                    color: root._textSecondary
                                    sourceSize.height: 20
                                    fillMode: Image.PreserveAspectFit
                                }

                                QGCLabel {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    text: modelData.label
                                    color: root._textSecondary
                                    typographyRole: "body"
                                }

                                BsChip {
                                    visible: modelData.chip === true
                                    text: modelData.value
                                    chipColor: modelData.color ? modelData.color : root._green
                                    iconSource: modelData.value === qsTr("良好")
                                                ? "/InstrumentValueIcons/checkmark.svg"
                                                : "/InstrumentValueIcons/time.svg"
                                    strong: true
                                    horizontalPadding: 12
                                    verticalPadding: 3
                                }

                                QGCLabel {
                                    visible: modelData.chip !== true
                                    text: modelData.value
                                    color: modelData.color ? modelData.color : root._text
                                    typographyRole: "subtitle"
                                    font.weight: ScreenTools.emphasisFontWeight
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ============================================================ 数据装配
    readonly property var _stepNamesGyro: [qsTr("准备"), qsTr("静置采样"), qsTr("完成")]
    readonly property var _stepNamesAccel: [qsTr("准备"), qsTr("采集数据"), qsTr("完成")]
    readonly property var _stepNamesMag: [qsTr("准备"), qsTr("旋转采样"), qsTr("完成")]
    readonly property var _stepNamesBaro: [qsTr("准备"), qsTr("稳定采样"), qsTr("完成")]

    readonly property var _tipsGyro: [
        qsTr("请将无人机放置在稳定平面并保持静止，避免振动。"),
        qsTr("确保周围无强烈震动源（如风扇、机械设备等）。"),
        qsTr("校准过程中请勿移动无人机、触碰机身或扰动平台。")
    ]
    readonly property var _tipsAccel: [
        qsTr("将无人机放置在水平、稳定、无振动的平整平面上；"),
        qsTr("点击“开始校准”后，按照界面提示依次切换无人机的六个面（底、顶、左、右、前、后）；"),
        qsTr("每个面保持静止不动，待采集完成自动提示后再切换下一面；"),
        qsTr("采集过程中请勿移动或晃动无人机。")
    ]
    readonly property var _tipsMag: [
        qsTr("在开阔、无强磁干扰的环境中进行校准（远离高压线、金属物体、磁性设备等）；"),
        qsTr("缓慢、均匀地旋转机体，依次覆盖水平旋转、垂直旋转与八字旋转；"),
        qsTr("旋转过程中保持平稳，尽量完整覆盖球面各方向的空间；"),
        qsTr("覆盖度达到 100% 后，系统将自动完成校准并给出结果。")
    ]
    readonly property var _tipsBaro: [
        qsTr("保持设备静止，放置在平稳、无振动的水平表面；"),
        qsTr("避免气流干扰（如风扇、空调出风口等），保持周围环境稳定；"),
        qsTr("等待气压与高度估计稳定，系统将自动采集稳定数据完成校准。")
    ]

    function _axisColor(index) {
        return [root._red, root._green, root._blue][index]
    }

    function _statusCellText() {
        const kind = root.sensorIndex + 1
        if (root._kindCompleted(kind))
            return qsTr("已优化")
        if (root._kindRunning(kind))
            return qsTr("进行中")
        return qsTr("待完成")
    }

    function _statusCellColor() {
        const kind = root.sensorIndex + 1
        if (root._kindCompleted(kind))
            return root._green
        if (root._kindRunning(kind))
            return root._accent
        return root._textWeak
    }

    readonly property var _axisSuffixes: ["X", "Y", "Z"]

    function _gyroResultRows() {
        const rows = []
        const axes = [qsTr("X 轴"), qsTr("Y 轴"), qsTr("Z 轴")]
        for (let index = 0; index < axes.length; ++index) {
            rows.push({ cells: [
                { text: axes[index], color: root._axisColor(index), strong: true },
                { text: root._firmwareText("CAL_GYRO_" + root._axisSuffixes[index], 4, qsTr(" °/s")),
                  color: root._text },
                { text: index === 0 ? root._sensorMetricText("sensorGyroBiasStabilityDps", 4,
                                                            qsTr(" °/s"), 0)
                                    : root._unprovided, color: root._textWeak },
                { text: root._calibrationFlagText("CAL_GYRO_OK"),
                  color: root._calibrationFlagColor("CAL_GYRO_OK"), strong: true }
            ] })
        }
        return rows
    }

    function _accelResultRows() {
        const rows = []
        const axes = [qsTr("X 轴"), qsTr("Y 轴"), qsTr("Z 轴")]
        for (let index = 0; index < axes.length; ++index) {
            rows.push({ cells: [
                { text: axes[index], color: root._axisColor(index), strong: true },
                { text: root._firmwareText("CAL_ACC_" + root._axisSuffixes[index], 4, qsTr(" m/s²")),
                  color: root._text },
                { text: root._firmwareText("CAL_ACC_S" + root._axisSuffixes[index], 4, ""),
                  color: root._text },
                { text: root._calibrationFlagText("CAL_ACC_OK"),
                  color: root._calibrationFlagColor("CAL_ACC_OK"), strong: true }
            ] })
        }
        return rows
    }

    function _magResultRows() {
        const rows = []
        const axes = [qsTr("X 轴"), qsTr("Y 轴"), qsTr("Z 轴")]
        for (let index = 0; index < axes.length; ++index) {
            rows.push({ cells: [
                { text: axes[index], color: root._axisColor(index), strong: true },
                { text: root._firmwareText("CAL_MAG_" + root._axisSuffixes[index], 2, qsTr(" µT")),
                  color: root._text },
                { text: root._firmwareText("CAL_MAG_S" + root._axisSuffixes[index], 4, ""),
                  color: root._text },
                { text: root._calibrationFlagText("CAL_MAG_OK"),
                  color: root._calibrationFlagColor("CAL_MAG_OK"), strong: true }
            ] })
        }
        return rows
    }

    function _baroResultRows() {
        const status = root._statusCellText()
        const statusColor = root._statusCellColor()
        const levelFlag = root._calibrationFlagText("CAL_LVL_OK")
        const levelColor = root._calibrationFlagColor("CAL_LVL_OK")
        return [
            { cells: [
                { text: qsTr("气压基准"), strong: true },
                { text: root._firmwareText("CAL_BARO_P0", 1, qsTr(" Pa")), color: root._text },
                { text: qsTr("参考压力"), color: root._textWeak },
                { text: status, color: statusColor, strong: true }
            ] },
            { cells: [
                { text: qsTr("水平滚转"), strong: true },
                { text: root._firmwareText("CAL_LVL_ROLL", 3, qsTr(" °")), color: root._text },
                { text: qsTr("水平校准"), color: root._textWeak },
                { text: levelFlag, color: levelColor, strong: true }
            ] },
            { cells: [
                { text: qsTr("水平俯仰"), strong: true },
                { text: root._firmwareText("CAL_LVL_PITCH", 3, qsTr(" °")), color: root._text },
                { text: qsTr("水平校准"), color: root._textWeak },
                { text: levelFlag, color: levelColor, strong: true }
            ] }
        ]
    }

    function _gyroQualityRows() {
        return [
            { icon: "/InstrumentValueIcons/timer.svg", label: qsTr("采样时长"),
              value: root._unprovided, color: root._textWeak },
            { icon: "/InstrumentValueIcons/target.svg", label: qsTr("零偏稳定性"),
              value: root._sensorMetricText("sensorGyroBiasStabilityDps", 4, qsTr(" °/s"), 0),
              color: root._sensorMetricValid(0) ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/list.svg", label: qsTr("当前步骤"),
              value: root._currentStepText(), color: root._accent }
        ]
    }

    function _accelQualityRows() {
        return [
            { icon: "/InstrumentValueIcons/chart-bar.svg", label: qsTr("质量评估"),
              value: root._qualityText(), color: root._qualityColor(), chip: true },
            { icon: "/InstrumentValueIcons/hard-drive.svg", label: qsTr("采样数据"),
              value: root._faces + qsTr(" / 6 面"), color: root._faces > 0 ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/target.svg", label: qsTr("振动 RMS"),
              value: root._sensorMetricText("sensorVibrationRmsG", 4, qsTr(" g"), 3),
              color: root._sensorMetricValid(3) ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/box.svg", label: qsTr("姿态误差"),
              value: root._sensorMetricText("sensorImuAttitudeErrorDeg", 2, qsTr(" °"), 5),
              color: root._sensorMetricValid(5) ? root._text : root._textWeak }
        ]
    }

    function _magQualityRows() {
        return [
            { icon: "/InstrumentValueIcons/layers.svg", label: qsTr("覆盖面"),
              value: qsTr("：") + root._progressText(), color: root._green },
            { icon: "/InstrumentValueIcons/chart.svg", label: qsTr("磁场干扰"),
              value: qsTr("：") + root._sensorMetricText("sensorMagInterferenceGauss", 4, qsTr(" G"), 1),
              color: root._sensorMetricValid(1) ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/explore.svg", label: qsTr("姿态误差"),
              value: qsTr("：") + root._sensorMetricText("sensorImuAttitudeErrorDeg", 2, qsTr(" °"), 5),
              color: root._sensorMetricValid(5) ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/list.svg", label: qsTr("当前步骤"),
              value: qsTr("：") + root._currentStepText(), color: root._accent }
        ]
    }

    function _baroQualityRows() {
        return [
            { icon: "/InstrumentValueIcons/chart-bar.svg", label: qsTr("质量评估"),
              value: root._qualityText(), color: root._qualityColor(), chip: true },
            { icon: "/InstrumentValueIcons/timer.svg", label: qsTr("气压漂移"),
              value: root._sensorMetricText("sensorBaroDriftMPerMin", 3, qsTr(" m/min"), 2),
              color: root._sensorMetricValid(2) ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/arrow-thin-up.svg", label: qsTr("高度稳定性"),
              value: root._sensorMetricText("sensorBaroDriftMPerMin", 3, qsTr(" m/min"), 2),
              color: root._sensorMetricValid(2) ? root._text : root._textWeak },
            { icon: "/InstrumentValueIcons/list.svg", label: qsTr("当前步骤"),
              value: root._currentStepText(), color: root._accent }
        ]
    }

    function _actionHint(accelOnly) {
        if (!root._sensor)
            return qsTr("未检测到 FlightSensorsComponent：校准命令不可用")
        if (root._running)
            return accelOnly && root._faces < 6 ? qsTr("采集当前面（%1 / 6）").arg(root._faces + 1)
                                               : qsTr("等待固件返回校准结果")
        if (!root._canCalibrate)
            return qsTr("校准已锁定：%1").arg(root._blockedReason())
        return ""
    }

    // ============================================================ 变体 0 陀螺仪
    Item {
        id: variantGyro
        anchors.fill: parent
        anchors.topMargin: 15
        anchors.bottomMargin: 15
        visible: root.sensorIndex === 0

        // 上排：校准项目列表 + 紧凑主视觉 + 采样状态/操作（与遥控页上排等高）。
        SensorListCard {
            x: 16; y: 16; width: 320; height: 400
            rowStyle: 0
            rowNames: [qsTr("陀螺仪校准"), qsTr("加速度计校准"), qsTr("磁罗盘校准"), qsTr("气压计校准")]
        }

        Item {
            x: 350; y: 16; width: 574; height: 400

            PanelFrame { anchors.fill: parent }

            QGCColoredImage {
                x: 18; y: 18; width: 40; height: 40
                source: "/InstrumentValueIcons/adjust.svg"
                color: root._accent
                sourceSize.height: 40
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                x: 68; y: 14
                text: qsTr("陀螺仪校准")
                color: root._text
                typographyRole: "hero"
                font.weight: ScreenTools.strongFontWeight
            }

            QGCLabel {
                x: 20; y: 64; width: 538
                text: qsTr("采集无人机三轴角速度静止数据，计算并修正陀螺仪零偏，提升姿态解算精度。")
                color: root._textSecondary
                typographyRole: "compact-body"
                elide: Text.ElideRight
            }

            StepBar {
                x: 0; y: 96; width: parent.width; height: 100
                stepNames: root._stepNamesGyro
            }

            HeroStage {
                objectName: "bigScreen_sensorHeroStage_gyro"
                x: 18; y: 196; width: 538; height: 190
                padding: 6
                source: "/qmlimages/BigScreen/sensor_hero_gyro.png"
                sourceWidth: 410
                sourceHeight: 340
            }
        }

        PanelCard {
            x: 938; y: 16; width: 486; height: 400
            title: qsTr("采样状态与操作")
            iconSource: "/InstrumentValueIcons/chart.svg"

            ProgressRow {
                x: 0; y: 4; width: 466; height: 44
                label: qsTr("采样进度")
                valueText: root._progressText()
                barValue: root._progressValue()
                barColor: root._green
                pillColor: root._green
            }

            StatusChipRow {
                x: 0; y: 58; width: 466; height: 46
                chips: [
                    root._metricChip(qsTr("振动"), "sensorVibrationRmsG", 4, qsTr(" g"), 3),
                    root._metricChip(qsTr("零偏稳定性"), "sensorGyroBiasStabilityDps", 4, qsTr(" °/s"), 0),
                    { text: root._kindRunning(1) ? qsTr("正在采样") : qsTr("等待开始"),
                      color: root._kindRunning(1) ? root._accent : root._textWeak,
                      icon: "/InstrumentValueIcons/chart.svg", strong: root._kindRunning(1) }
                ]
            }

            ActionRow {
                x: 0; y: 118; width: 466; height: 46
                canStart: root._sensor !== null && root._canCalibrate
                canCancel: root._sensor !== null && root._running
            }

            QGCLabel {
                x: 0; y: 174; width: 466
                text: root._actionHint(false)
                color: root._textWeak
                typographyRole: "micro"
                elide: Text.ElideRight
            }

            Column {
                x: 0; y: 206; width: 466; spacing: 5

                QGCLabel {
                    text: qsTr("校准提示")
                    color: root._textWeak
                    typographyRole: "caption"
                }

                Repeater {
                    model: root._tipsGyro.slice(0, 2)

                    Row {
                        required property var modelData
                        width: 466
                        spacing: 6

                        QGCColoredImage {
                            width: 12
                            height: 12
                            source: "/InstrumentValueIcons/light-bulb.svg"
                            color: root._textWeak
                            sourceSize.height: 12
                            fillMode: Image.PreserveAspectFit
                            anchors.top: parent.top
                            anchors.topMargin: 3
                        }

                        QGCLabel {
                            width: 448
                            text: modelData
                            color: root._textWeak
                            typographyRole: "micro"
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }
        }

        // 下排：结果 / 趋势 / 质量通栏排列。
        ResultTableCard {
            x: 16; y: 430; width: 480; height: 351
            title: qsTr("校准结果")
            iconSource: "/InstrumentValueIcons/chart-bar.svg"
            headers: [
                { text: qsTr("轴向"), flex: 0.18 },
                { text: qsTr("校准偏置（°/s）"), flex: 0.30, align: "right" },
                { text: qsTr("零偏稳定性"), flex: 0.30, align: "right" },
                { text: qsTr("状态"), flex: 0.22, align: "right" }
            ]
            rows: root._gyroResultRows()
        }

        TrendCard {
            x: 510; y: 430; width: 450; height: 351
            mode: "tri"
            title: qsTr("稳定性趋势（°/s）")
            iconSource: "/InstrumentValueIcons/chart.svg"
            yLimit: 0.06
            yAxisTitle: qsTr("角速度（°/s）")
            series: [root._gyroRateXHistory, root._gyroRateYHistory, root._gyroRateZHistory]
            seriesRevision: root._gyroRateRevision
            legend: [
                { text: qsTr("X 轴"), color: root._red },
                { text: qsTr("Y 轴"), color: root._green },
                { text: qsTr("Z 轴"), color: root._blue }
            ]
        }

        QualityCard {
            x: 974; y: 430; width: 450; height: 351
            mode: 0
            rows: root._gyroQualityRows()
        }
    }

    // ========================================================== 变体 1 加速度计
    Item {
        id: variantAccel
        anchors.fill: parent
        anchors.topMargin: 15
        anchors.bottomMargin: 15
        visible: root.sensorIndex === 1

        SensorListCard {
            x: 16; y: 16; width: 320; height: 400
            rowStyle: 1
            rowNames: [qsTr("陀螺仪校准"), qsTr("加速度计校准"), qsTr("磁罗盘校准"), qsTr("气压计校准")]
            rowSubtitles: [qsTr("测量角速度零偏"), qsTr("测量线加速度偏移"),
                           qsTr("校准航向磁场偏差"), qsTr("校准高度测量基准")]
        }

        Item {
            x: 350; y: 16; width: 574; height: 400

            PanelFrame { anchors.fill: parent }

            QGCColoredImage {
                x: 18; y: 18; width: 40; height: 40
                source: "/InstrumentValueIcons/box.svg"
                color: root._accent
                sourceSize.height: 40
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                x: 68; y: 14
                text: qsTr("加速度计校准")
                color: root._text
                typographyRole: "hero"
                font.weight: ScreenTools.strongFontWeight
            }

            QGCLabel {
                x: 20; y: 64; width: 538
                text: qsTr("通过在六个固定姿态下采集加速度数据，校准加速度计的零偏与比例系数，提高姿态与定位的准确性。")
                color: root._textSecondary
                typographyRole: "compact-body"
                elide: Text.ElideRight
            }

            StepBar {
                x: 0; y: 96; width: parent.width; height: 100
                stepNames: root._stepNamesAccel
            }

            HeroStage {
                objectName: "bigScreen_sensorHeroStage_accel"
                x: 18; y: 196; width: 538; height: 190
                padding: 6
                source: "/qmlimages/BigScreen/sensor_hero_accel.png"
                sourceWidth: 410
                sourceHeight: 350
                cropBottom: 115
                // 六面采集状态直接反馈在机体姿态上：当前采集面决定滚转 / 俯仰。
                rollAngle: root._heroPose.roll
                tiltAngle: root._heroPose.tilt
            }
        }

        PanelCard {
            x: 938; y: 16; width: 486; height: 400
            title: qsTr("采样状态与操作")
            iconSource: "/InstrumentValueIcons/chart.svg"

            ProgressRow {
                x: 0; y: 4; width: 466; height: 44
                label: qsTr("总体进度（六面采样）")
                valueText: root._progressText()
                barValue: root._progressValue()
                barColor: root._green
                pillColor: root._green
            }

            ActionRow {
                x: 0; y: 58; width: 466; height: 46
                canStart: root._sensor !== null && root._canCalibrate
                showResample: true
                canResample: root._sensor !== null && root._running && root._calKind === 2 &&
                             root._faces < 6 && !root._capturePending
                canCancel: root._sensor !== null && root._running
            }

            QGCLabel {
                x: 0; y: 114; width: 466
                text: root._actionHint(true)
                color: root._textWeak
                typographyRole: "micro"
                elide: Text.ElideRight
            }
        }

        ResultTableCard {
            x: 16; y: 430; width: 480; height: 351
            title: qsTr("校准结果")
            iconSource: "/InstrumentValueIcons/document.svg"
            headers: [
                { text: qsTr("轴向"), flex: 0.18 },
                { text: qsTr("零偏（m/s²）"), flex: 0.30, align: "right" },
                { text: qsTr("比例系数"), flex: 0.30, align: "right" },
                { text: qsTr("状态"), flex: 0.22, align: "right" }
            ]
            rows: root._accelResultRows()
        }

        TrendCard {
            x: 510; y: 430; width: 450; height: 351
            mode: "tri"
            title: qsTr("稳定性趋势（g）")
            iconSource: "/InstrumentValueIcons/chart.svg"
            yLimit: 0.04
            yAxisTitle: qsTr("加速度（g）")
            legend: [
                { text: qsTr("X 轴"), color: root._red },
                { text: qsTr("Y 轴"), color: root._green },
                { text: qsTr("Z 轴"), color: root._blue }
            ]
        }

        QualityCard {
            x: 974; y: 430; width: 450; height: 351
            mode: 1
            rows: root._accelQualityRows()
        }
    }

    // ========================================================== 变体 2 磁罗盘
    Item {
        id: variantMag
        anchors.fill: parent
        anchors.topMargin: 15
        anchors.bottomMargin: 15
        visible: root.sensorIndex === 2

        SensorListCard {
            x: 16; y: 16; width: 320; height: 400
            rowStyle: 2
            rowNames: [qsTr("陀螺仪校准"), qsTr("加速度计校准"), qsTr("磁罗盘校准"), qsTr("气压计校准")]
            rowSubtitles: [qsTr("角速度测量基准校准"), qsTr("线加速度测量校准"),
                           qsTr("航向与磁场测量校准"), qsTr("高度与气压测量校准")]
        }

        Item {
            x: 350; y: 16; width: 574; height: 400

            PanelFrame { anchors.fill: parent }

            QGCColoredImage {
                x: 18; y: 18; width: 40; height: 40
                source: "/InstrumentValueIcons/explore.svg"
                color: root._accent
                sourceSize.height: 40
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                x: 68; y: 14
                text: qsTr("磁罗盘校准")
                color: root._text
                typographyRole: "hero"
                font.weight: ScreenTools.strongFontWeight
            }

            QGCLabel {
                x: 20; y: 64; width: 538
                text: qsTr("通过多姿态旋转采集地磁场数据，建立磁场模型并补偿磁干扰，提升航向测量精度。")
                color: root._textSecondary
                typographyRole: "compact-body"
                elide: Text.ElideRight
            }

            StepBar {
                x: 0; y: 96; width: parent.width; height: 100
                stepNames: root._stepNamesMag
            }

            HeroStage {
                objectName: "bigScreen_sensorHeroStage_mag"
                x: 18; y: 196; width: 538; height: 190
                padding: 6
                source: "/qmlimages/BigScreen/sensor_hero_mag.png"
                sourceWidth: 466
                sourceHeight: 430
            }
        }

        PanelCard {
            x: 938; y: 16; width: 486; height: 400
            title: qsTr("采样状态与操作")
            iconSource: "/InstrumentValueIcons/chart.svg"

            ProgressRow {
                x: 0; y: 4; width: 466; height: 44
                label: qsTr("采样覆盖进度")
                pillText: qsTr("覆盖度")
                valueText: root._progressText()
                barValue: root._progressValue()
                barColor: root._green
                pillColor: root._green
            }

            StatusChipRow {
                x: 0; y: 58; width: 466; height: 46
                chips: [
                    root._metricChip(qsTr("磁场干扰"), "sensorMagInterferenceGauss", 4, qsTr(" G"), 1),
                    root._metricChip(qsTr("姿态误差"), "sensorImuAttitudeErrorDeg", 2, qsTr(" °"), 5),
                    { text: root._kindRunning(3) ? qsTr("正在采样") : qsTr("等待开始"),
                      color: root._kindRunning(3) ? root._accent : root._textWeak,
                      icon: "/InstrumentValueIcons/shuffle.svg", strong: root._kindRunning(3) }
                ]
            }

            ActionRow {
                x: 0; y: 118; width: 466; height: 46
                canStart: root._sensor !== null && root._canCalibrate
                canCancel: root._sensor !== null && root._running
            }

            QGCLabel {
                x: 0; y: 174; width: 466
                text: root._actionHint(false)
                color: root._textWeak
                typographyRole: "micro"
                elide: Text.ElideRight
            }

            Column {
                x: 0; y: 206; width: 466; spacing: 5

                QGCLabel {
                    text: qsTr("校准提示")
                    color: root._textWeak
                    typographyRole: "caption"
                }

                Repeater {
                    model: root._tipsMag.slice(0, 2)

                    Row {
                        required property var modelData
                        width: 466
                        spacing: 6

                        QGCColoredImage {
                            width: 12
                            height: 12
                            source: "/InstrumentValueIcons/light-bulb.svg"
                            color: root._textWeak
                            sourceSize.height: 12
                            fillMode: Image.PreserveAspectFit
                            anchors.top: parent.top
                            anchors.topMargin: 3
                        }

                        QGCLabel {
                            width: 448
                            text: modelData
                            color: root._textWeak
                            typographyRole: "micro"
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }
        }

        ResultTableCard {
            x: 16; y: 430; width: 480; height: 351
            title: qsTr("校准结果")
            iconSource: "/InstrumentValueIcons/chart-bar.svg"
            headers: [
                { text: qsTr("轴向"), flex: 0.16 },
                { text: qsTr("硬铁偏移（µT）"), flex: 0.28, align: "right" },
                { text: qsTr("软铁比例"), flex: 0.28, align: "right" },
                { text: qsTr("状态"), flex: 0.28, align: "right" }
            ]
            rows: root._magResultRows()
            footer: ({
                label: qsTr("拟合改善幅度（综合）"),
                value: root._unprovided,
                color: root._textWeak,
                icon: "/InstrumentValueIcons/target.svg"
            })
        }

        TrendCard {
            x: 510; y: 430; width: 450; height: 351
            mode: "coverage"
            title: qsTr("磁场覆盖趋势")
            iconSource: "/InstrumentValueIcons/chart.svg"
        }

        QualityCard {
            x: 974; y: 430; width: 450; height: 351
            mode: 2
            rows: root._magQualityRows()
        }
    }

    // ========================================================== 变体 3 气压计
    Item {
        id: variantBaro
        anchors.fill: parent
        anchors.topMargin: 15
        anchors.bottomMargin: 15
        visible: root.sensorIndex === 3

        SensorListCard {
            x: 16; y: 16; width: 320; height: 400
            rowStyle: 3
            headerTitle: qsTr("传感器校准项目")
            rowNames: [qsTr("陀螺仪校准"), qsTr("加速度计校准"), qsTr("磁罗盘校准"), qsTr("气压计校准")]
            rowSubtitles: [qsTr("姿态测量基准"), qsTr("线加速度测量"),
                           qsTr("航向测量"), qsTr("气压与高度估计")]
        }

        Item {
            x: 350; y: 16; width: 574; height: 400

            PanelFrame { anchors.fill: parent }

            QGCColoredImage {
                x: 18; y: 18; width: 40; height: 40
                source: "/InstrumentValueIcons/timer.svg"
                color: root._accent
                sourceSize.height: 40
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                x: 68; y: 14
                text: qsTr("气压计校准")
                color: root._text
                typographyRole: "hero"
                font.weight: ScreenTools.strongFontWeight
            }

            QGCLabel {
                x: 20; y: 64; width: 538
                text: qsTr("通过采集环境气压、温度等数据，修正气压计偏差，提高高度估计的准确性与稳定性。")
                color: root._textSecondary
                typographyRole: "compact-body"
                elide: Text.ElideRight
            }

            StepBar {
                x: 0; y: 96; width: parent.width; height: 100
                stepNames: root._stepNamesBaro
            }

            HeroStage {
                objectName: "bigScreen_sensorHeroStage_baro"
                x: 18; y: 196; width: 538; height: 190
                padding: 6
                source: "/qmlimages/BigScreen/sensor_hero_baro.png"
                sourceWidth: 460
                sourceHeight: 360

                // 主视觉内的真实气压 / 相对高度读数：位置按插画原始 360 px 高度换算，
                // 随画布缩放同步平移；数值全部来自 Vehicle Fact。
                Item {
                    id: baroHeroReadout
                    x: parent.imageX
                    y: parent.imageY
                    width: parent.imageWidth
                    height: parent.imageHeight

                    readonly property real s: height / 360

                    Column {
                        width: parent.width
                        y: 141 * baroHeroReadout.s
                        spacing: 1 * baroHeroReadout.s

                        QGCLabel {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: qsTr("气压")
                            color: root._accent
                            typographyRole: "caption-emphasis"
                            font.weight: ScreenTools.emphasisFontWeight
                            style: Text.Outline
                            styleColor: Qt.rgba(0.01, 0.06, 0.08, 0.92)
                        }

                        QGCLabel {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: root._pressureText()
                            color: root._pressureValue() > 0 ? root._green : root._textWeak
                            typographyRole: "hero"
                            font.weight: ScreenTools.strongFontWeight
                            style: Text.Outline
                            styleColor: Qt.rgba(0.01, 0.06, 0.08, 0.92)
                        }
                    }

                    Column {
                        width: parent.width
                        y: 258 * baroHeroReadout.s
                        spacing: 1 * baroHeroReadout.s

                        QGCLabel {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: qsTr("相对高度")
                            color: root._accent
                            typographyRole: "caption-emphasis"
                            font.weight: ScreenTools.emphasisFontWeight
                            style: Text.Outline
                            styleColor: Qt.rgba(0.01, 0.06, 0.08, 0.92)
                        }

                        QGCLabel {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: root._altitudeText()
                            color: Number.isFinite(root._altitudeValue()) ? root._green : root._textWeak
                            typographyRole: "hero"
                            font.weight: ScreenTools.strongFontWeight
                            style: Text.Outline
                            styleColor: Qt.rgba(0.01, 0.06, 0.08, 0.92)
                        }
                    }
                }
            }
        }

        PanelCard {
            x: 938; y: 16; width: 486; height: 400
            title: qsTr("采样状态与操作")
            iconSource: "/InstrumentValueIcons/chart.svg"

            ProgressRow {
                x: 0; y: 4; width: 466; height: 44
                label: qsTr("稳定采样进度")
                pillText: qsTr("稳定度")
                valueText: root._progressText()
                barValue: root._progressValue()
                barColor: root._green
                pillColor: root._green
            }

            StatusChipRow {
                x: 0; y: 58; width: 466; height: 46
                chips: [
                    root._metricChip(qsTr("气压漂移"), "sensorBaroDriftMPerMin", 3, qsTr(" m/min"), 2),
                    { text: qsTr("温度 ") + root._temperatureText(),
                      color: Number.isFinite(root._temperatureValue()) ? root._text : root._textWeak,
                      icon: "/InstrumentValueIcons/thermometer.svg" },
                    { text: root._kindRunning(5) ? qsTr("正在采样") : qsTr("等待开始"),
                      color: root._kindRunning(5) ? root._accent : root._textWeak,
                      icon: "/InstrumentValueIcons/chart.svg", strong: root._kindRunning(5) }
                ]
            }

            ActionRow {
                x: 0; y: 118; width: 466; height: 46
                canStart: root._sensor !== null && root._canCalibrate
                canCancel: root._sensor !== null && root._running
            }

            QGCLabel {
                x: 0; y: 174; width: 466
                text: root._actionHint(false)
                color: root._textWeak
                typographyRole: "micro"
                elide: Text.ElideRight
            }

            Column {
                x: 0; y: 206; width: 466; spacing: 5

                QGCLabel {
                    text: qsTr("校准提示")
                    color: root._textWeak
                    typographyRole: "caption"
                }

                Repeater {
                    model: root._tipsBaro.slice(0, 2)

                    Row {
                        required property var modelData
                        width: 466
                        spacing: 6

                        QGCColoredImage {
                            width: 12
                            height: 12
                            source: "/InstrumentValueIcons/light-bulb.svg"
                            color: root._textWeak
                            sourceSize.height: 12
                            fillMode: Image.PreserveAspectFit
                            anchors.top: parent.top
                            anchors.topMargin: 3
                        }

                        QGCLabel {
                            width: 448
                            text: modelData
                            color: root._textWeak
                            typographyRole: "micro"
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }
        }

        ResultTableCard {
            x: 16; y: 430; width: 480; height: 351
            title: qsTr("校准结果")
            iconSource: "/InstrumentValueIcons/target.svg"
            headers: [
                { text: qsTr("指标"), flex: 0.26 },
                { text: qsTr("数值"), flex: 0.24, align: "right" },
                { text: qsTr("说明"), flex: 0.24, align: "right" },
                { text: qsTr("状态"), flex: 0.26, align: "right" }
            ]
            rows: root._baroResultRows()
        }

        TrendCard {
            x: 510; y: 430; width: 450; height: 351
            mode: "dual"
            title: qsTr("气压稳定趋势")
            iconSource: "/InstrumentValueIcons/chart.svg"
            legend: [
                { text: qsTr("气压（hPa）"), color: root._accent },
                { text: qsTr("相对高度（m）"), color: root._green }
            ]
        }

        QualityCard {
            x: 974; y: 430; width: 450; height: 351
            mode: 3
            rows: root._baroQualityRows()
        }
    }
}
