import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// 传感器校准（大屏版）。
///
/// 4 个传感器变体共用三栏骨架：左侧「校准项目列表」，中间
/// 「标题 / 步骤条 / 主视觉（含内嵌实时读数）/ 进度 / 状态胶囊 / 操作按钮」，
/// 下排「校准结果 / 采样诊断或趋势 / 校准质量」。点击左侧列表切换 sensorIndex。
///
/// 动态数据全部来自 FlightSensorsComponent 的固件校准回报（FCAL 状态文本、
/// 采集面掩码、进度、完成位）以及 Vehicle / FlightTelemetry 的真实遥测。
/// 仅展示飞控回读的校准结果与有效的采样诊断。
Item {
    id: root
    objectName: "bigScreen_sensorsPage"

    property int sensorIndex: 0

    // ------------------------------------------------------------------ theme
    readonly property color _accent: BigScreenTheme.accent
    readonly property color _accentBright: BigScreenTheme.accentBright
    readonly property color _green: BigScreenTheme.green
    readonly property color _amber: BigScreenTheme.amber
    readonly property color _blue: BigScreenTheme.blue
    readonly property color _red: BigScreenTheme.red
    readonly property color _text: BigScreenTheme.text
    readonly property color _textSecondary: BigScreenTheme.textSecondary
    readonly property color _textWeak: BigScreenTheme.textWeak
    readonly property color _borderSoft: BigScreenTheme.borderSoft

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
    readonly property bool _capturePending: root._sensor ? root._sensor.capturePending : false
    readonly property int _faces: root._sensor ? Math.max(0, Math.min(6, root._sensor.capturedFaces)) : 0
    readonly property int _progressRaw: root._sensor
                                       ? Math.max(0, Math.min(100, root._sensor.calibrationProgress)) : 0
    readonly property int _completedMask: root._sensor ? root._sensor.completedMask : 0
    readonly property bool _canCalibrate: !!root._vehicle && !root._vehicle.armed &&
                                          !root._vehicle.flying && !root._linkLost && !root._running
    /// 水平姿态校准沿用加速度计校准前置条件。
    readonly property bool _levelPrerequisiteMet: root._sensor !== null &&
                                                  root._kindCompleted(2)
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

    readonly property var _samplingHealth: {
        if (!root._telemetry || root._linkLost)
            return null
        // FCU_SENSOR_HEALTH uses instance 1 for IMU, 2 for magnetometer and 3 for barometer.
        const instance = [1, 1, 2, 3][root.sensorIndex]
        const reports = root._telemetry.sensorHealthStatuses
        return reports ? (reports.find(report => report.sensorInstanceId === instance) || null) : null
    }

    readonly property bool _samplingHealthFresh: !!root._samplingHealth && root._samplingHealth.receiveAgeMs >= 0 &&
                                            root._samplingHealth.receiveAgeMs <= 3000 &&
                                            root._telemetry.familyStale.sensorHealth === false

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
    function _calibrationFlagText(name) {
        const value = root._firmwareValue(name)
        if (value === null)
            return ""
        return Math.round(value) === 1 ? qsTr("有效") : qsTr("无效")
    }
    function _calibrationFlagColor(name) {
        const value = root._firmwareValue(name)
        if (value === null)
            return root._textWeak
        return Math.round(value) === 1 ? root._green : root._amber
    }

    function _sensorMetricValue(factName, bit) {
        if (!root._sensorMetricValid(bit))
            return null
        const value = root._fact(factName)
        return value !== null && Number.isFinite(Number(value)) ? Number(value) : null
    }

    function _pressureValue() {
        if (root._linkLost || !root._vehicle.temperature)
            return NaN
        return Number(root._vehicle.temperature.pressure1.rawValue)
    }

    function _temperatureValue() {
        if (root._linkLost || !root._vehicle.temperature)
            return NaN
        return Number(root._vehicle.temperature.temperature1.rawValue)
    }

    // --------------------------------------------------- calibration helpers
    function _kindCompleted(kind) {
        return (root._completedMask & (1 << (kind - 1))) !== 0
    }

    function _kindRunning(kind) {
        return root._running && root._calKind === kind
    }

    function _kindAborted(kind) {
        return root._calState === 3 && root._calKind === kind
    }

    /// 左侧列表状态：只反映固件回报的校准会话，不按当前查看页推断。
    function _rowStatusText(kind) {
        if (root._linkLost)
            return qsTr("未连接")
        if (root._kindRunning(kind))
            return qsTr("进行中")
        if (root._kindAborted(kind))
            return qsTr("已中止")
        if (root._kindCompleted(kind))
            return qsTr("已完成")
        return qsTr("未开始")
    }

    function _rowStatusColor(kind) {
        if (root._linkLost)
            return root._textWeak
        if (root._kindRunning(kind))
            return root._accent
        if (root._kindAborted(kind))
            return root._amber
        if (root._kindCompleted(kind))
            return root._green
        return root._textWeak
    }

    /// 当前变体对应的步骤状态：0 = 已完成，1 = 进行中，2 = 待完成。
    /// 未开始校准会话时三步都是待完成（不按向导进度伪造）。
    function _stepState(stepIndex) {
        const kind = root._variantKind
        if (root._linkLost)
            return 2
        if (!root._kindRunning(kind) && !root._kindAborted(kind) && root._kindCompleted(kind))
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

    function _progressPercent() {
        if (root._linkLost)
            return 0
        const kind = root._variantKind
        if (root._kindRunning(kind))
            return root._progressRaw
        if (root._kindAborted(kind))
            return 0
        if (root._kindCompleted(kind))
            return 100
        return 0
    }

    function _progressValue() {
        return root._progressPercent() / 100
    }

    function _progressText() {
        if (root._linkLost)
            return "—"
        return root._progressPercent() + "%"
    }

    function _qualityText() {
        if (root._linkLost)
            return qsTr("未连接")
        const kind = root._variantKind
        if (root._kindRunning(kind))
            return qsTr("采样中")
        if (root._kindAborted(kind))
            return qsTr("校准已中止")
        if (root._kindCompleted(kind))
            return qsTr("已完成")
        return qsTr("未开始")
    }

    function _qualityColor() {
        if (root._linkLost)
            return root._textWeak
        const kind = root._variantKind
        if (root._kindRunning(kind))
            return root._accent
        if (root._kindAborted(kind))
            return root._amber
        if (root._kindCompleted(kind))
            return root._green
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
    readonly property var _calibrations: [
        { kind: 1, name: qsTr("陀螺仪校准"), summary: qsTr("角速度零偏"),
          icon: "/InstrumentValueIcons/adjust.svg", imageKey: "gyro", imageWidth: 410, imageHeight: 340,
          description: qsTr("采集静止时的三轴角速度，校准陀螺仪零偏。"),
          sampleStep: qsTr("静置采样"), tip: qsTr("将飞行器放在稳固的平面上，采样期间保持静止。") },
        { kind: 2, name: qsTr("加速度计校准"), summary: qsTr("六面静态采样"),
          icon: "/InstrumentValueIcons/vector.svg", imageKey: "accel", imageWidth: 410, imageHeight: 350,
          description: qsTr("按六个方向采样，校准加速度计的零偏和比例系数。"),
          sampleStep: qsTr("六面采样"), tip: qsTr("按机体示意摆放，在每个方向停稳后再采集。") },
        { kind: 3, name: qsTr("磁罗盘校准"), summary: qsTr("硬铁与软铁补偿"),
          icon: "/InstrumentValueIcons/explore.svg", imageKey: "mag", imageWidth: 466, imageHeight: 430,
          description: qsTr("通过多方向旋转采集地磁数据，计算硬铁偏移和软铁比例系数。"),
          sampleStep: qsTr("旋转采样"), tip: qsTr("远离磁铁、金属结构和大电流设备，缓慢旋转飞行器。") },
        { kind: 5, name: qsTr("气压计校准"), summary: qsTr("气压高度基准"),
          icon: "/InstrumentValueIcons/timer.svg", imageKey: "baro", imageWidth: 460, imageHeight: 360,
          description: qsTr("在稳定环境中采样，建立气压高度基准。"),
          sampleStep: qsTr("静置采样"), tip: qsTr("让飞行器保持静止，避免风直吹气压计或遮挡通气孔。") }
    ]
    readonly property var _selectedCalibration: root._calibrations[root.sensorIndex] || root._calibrations[0]
    /// 当前变体对应的固件校准类型（气压计变体是 5，不是 4）。状态、进度与结果一律按它判断。
    readonly property int _variantKind: root._selectedCalibration.kind

    function _startCalibration() {
        if (!root._sensor || !root._canCalibrate)
            return
        root._sensor.startCalibration(root._variantKind)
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
        property string name: ""
        property string subtitle: ""
        property bool selected: false
        property string statusText: ""
        property color statusColor: BigScreenTheme.green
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

            QGCColoredImage {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                source: row.iconSource
                color: row.selected ? root._accentBright : root._textSecondary
                sourceSize.height: 26
                fillMode: Image.PreserveAspectFit
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                QGCLabel {
                    Layout.fillWidth: true
                    text: row.name
                    color: row.selected ? BigScreenTheme.textBright : root._text
                    typographyRole: "body-emphasis"
                    font.weight: row.selected ? ScreenTools.strongFontWeight
                                              : ScreenTools.emphasisFontWeight
                    elide: Text.ElideRight
                }

                QGCLabel {
                    Layout.fillWidth: true
                    text: row.subtitle
                    color: root._textWeak
                    typographyRole: "micro"
                    elide: Text.ElideRight
                }
            }

            BsChip {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 70
                text: row.statusText
                chipColor: row.statusColor
                strong: row.selected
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
        readonly property real levelActionHeight: 34

        PanelCard {
            anchors.fill: parent
            title: qsTr("校准项目列表")
            iconSource: "/InstrumentValueIcons/list.svg"

            Column {
                id: rowColumn
                anchors.fill: parent
                spacing: 7

                Repeater {
                    model: root._calibrations

                    SensorListRow {
                        required property int index
                        required property var modelData
                        width: rowColumn.width
                        height: (rowColumn.height - 4 * rowColumn.spacing - listCard.levelActionHeight) / 4
                        name: modelData.name
                        subtitle: modelData.summary
                        selected: root.sensorIndex === index
                        statusText: root._rowStatusText(modelData.kind)
                        statusColor: root._rowStatusColor(modelData.kind)
                        iconSource: modelData.icon
                        onClicked: root.sensorIndex = index
                    }
                }

                // 水平姿态校准需要先完成加速度计校准。
                BsButton {
                    width: rowColumn.width
                    height: listCard.levelActionHeight
                    label: root._levelPrerequisiteMet ? qsTr("水平姿态校准（LEVEL）")
                                                     : qsTr("水平姿态校准（需先完成加速度计）")
                    iconSource: "/InstrumentValueIcons/adjust.svg"
                    enabled: root._canCalibrate && root._levelPrerequisiteMet
                    onClicked: root._startLevelCalibration()
                }
            }
        }
    }

    // ============================================================== 步骤条
    component StepBar: Item {
        id: stepBar
        property var stepNames: []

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
                    visible: resultCard.rows.length > 0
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
                        height: (tableColumn.height - resultCard.headerHeight) / resultCard.rows.length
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

            }

            QGCLabel {
                anchors.centerIn: parent
                visible: resultCard.rows.length === 0
                text: root._linkLost ? qsTr("连接飞控后读取校准结果") : qsTr("等待校准参数回读")
                color: root._textSecondary
                typographyRole: "body"
            }
        }
    }

    component SensorHealthCard: PanelCard {
        id: healthCard
        title: qsTr("传感器采样诊断")
        iconSource: "/InstrumentValueIcons/target.svg"
        bodyInset: 12

        readonly property int healthState: root._samplingHealthFresh ? root._samplingHealth.healthState : 0
        readonly property color statusColor: healthState === 2 ? root._green :
                                             healthState === 5 ? root._red :
                                             healthState >= 3 ? root._amber : root._textSecondary
        readonly property string statusText: {
            if (root._linkLost)
                return qsTr("未连接")
            if (!root._samplingHealth)
                return qsTr("等待健康上报")
            if (!root._samplingHealthFresh)
                return qsTr("健康上报超时")
            switch (healthState) {
            case 1: return qsTr("等待有效采样")
            case 2: return qsTr("采样正常")
            case 3: return qsTr("采样异常")
            case 4: return qsTr("采样降级")
            case 5: return qsTr("传感器已隔离")
            case 7: return qsTr("恢复观察中")
            default: return qsTr("状态未知")
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 82
                radius: 8
                color: BigScreenTheme.stateFill(healthCard.statusColor, 0.08)
                border.color: BigScreenTheme.stateFill(healthCard.statusColor, 0.30)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 10
                        Layout.preferredHeight: 10
                        radius: width / 2
                        color: healthCard.statusColor
                    }

                    QGCLabel {
                        Layout.fillWidth: true
                        text: healthCard.statusText
                        color: healthCard.statusColor
                        typographyRole: "hero"
                        elide: Text.ElideRight
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root._samplingHealthFresh
                spacing: 10

                Repeater {
                    model: !root._samplingHealthFresh ? [] : [
                        { label: qsTr("隔离次数"), field: "gapCount" },
                        { label: qsTr("拒绝样本数"), field: "rejectCount" }
                    ]
                    delegate: Rectangle {
                        id: metricTile
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        radius: 8
                        color: BigScreenTheme.stateFill(root._accent, 0.04)
                        border.color: root._borderSoft

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            QGCLabel {
                                text: metricTile.modelData.label
                                color: root._textSecondary
                                typographyRole: "compact-body"
                                anchors.horizontalCenter: parent.horizontalCenter
                            }

                            QGCLabel {
                                text: root._samplingHealthFresh ? String(root._samplingHealth[metricTile.modelData.field]) : ""
                                color: root._samplingHealthFresh ? root._text : root._textWeak
                                typographyRole: "hero"
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                        }
                    }
                }
            }

            QGCLabel {
                Layout.fillWidth: true
                visible: root._samplingHealthFresh
                Layout.preferredHeight: 26
                verticalAlignment: Text.AlignVCenter
                text: root._samplingHealthFresh ? qsTr("本次运行累计 · 状态更新于 %1 秒前").arg((root._samplingHealth.receiveAgeMs / 1000).toFixed(1)) :
                                             ""
                color: root._textSecondary
                typographyRole: "micro"
                elide: Text.ElideRight
            }
        }
    }

    component CalibrationStatusCard: PanelCard {
        id: statusCard
        title: qsTr("校准状态")
        iconSource: "/InstrumentValueIcons/shield.svg"
        bodyInset: 12

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 8

            BsChip {
                Layout.alignment: Qt.AlignHCenter
                text: root._qualityText()
                chipColor: root._qualityColor()
                strong: true
            }

            Repeater {
                model: root._resultDetails()

                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    QGCLabel {
                        Layout.fillWidth: true
                        text: modelData.label
                        color: root._textSecondary
                        typographyRole: "body"
                    }

                    QGCLabel {
                        text: modelData.value
                        color: modelData.color || root._text
                        typographyRole: "body-emphasis"
                    }
                }
            }
        }
    }

    function _axisColor(index) {
        return [root._red, root._green, root._blue][index]
    }

    readonly property var _calibrationFlags: ["CAL_GYRO_OK", "CAL_ACC_OK", "CAL_MAG_OK", "CAL_LVL_OK"]

    function _resultHeaders() {
        const headers = [
            { text: root.sensorIndex === 3 ? qsTr("项目") : qsTr("轴向"), flex: 0.34 },
            { text: root.sensorIndex === 0 ? qsTr("零偏（°/s）") :
                    root.sensorIndex === 1 ? qsTr("零偏（m/s²）") :
                    root.sensorIndex === 2 ? qsTr("硬铁偏移（µT）") : qsTr("读回值"),
              flex: root.sensorIndex === 1 || root.sensorIndex === 2 ? 0.33 : 0.66, align: "right" }
        ]
        if (root.sensorIndex === 1 || root.sensorIndex === 2)
            headers.push({ text: root.sensorIndex === 1 ? qsTr("比例系数") : qsTr("软铁比例"),
                           flex: 0.33, align: "right" })
        return headers
    }

    function _resultRows() {
        if (root._linkLost)
            return []
        const rows = []
        if (root.sensorIndex === 3) {
            const readings = [
                { label: qsTr("气压基准"), parameter: "CAL_BARO_P0", digits: 1, unit: qsTr(" Pa") },
                { label: qsTr("水平滚转"), parameter: "CAL_LVL_ROLL", digits: 3, unit: qsTr(" °") },
                { label: qsTr("水平俯仰"), parameter: "CAL_LVL_PITCH", digits: 3, unit: qsTr(" °") }
            ]
            for (const reading of readings) {
                const value = root._firmwareValue(reading.parameter)
                if (value !== null)
                    rows.push({ cells: [{ text: reading.label }, { text: value.toFixed(reading.digits) + reading.unit }] })
            }
            return rows
        }
        const axes = ["X", "Y", "Z"]
        const prefixes = ["CAL_GYRO_", "CAL_ACC_", "CAL_MAG_"]
        const units = [qsTr(" °/s"), qsTr(" m/s²"), qsTr(" µT")]
        for (let index = 0; index < axes.length; ++index) {
            const parameter = prefixes[root.sensorIndex] + axes[index]
            const value = root._firmwareValue(parameter)
            if (value === null)
                continue
            const cells = [
                { text: qsTr("%1 轴").arg(axes[index]), color: root._axisColor(index), strong: true },
                { text: value.toFixed(root.sensorIndex === 2 ? 2 : 4) + units[root.sensorIndex] }
            ]
            if (root.sensorIndex === 1 || root.sensorIndex === 2) {
                const scale = root._firmwareValue(prefixes[root.sensorIndex] + "S" + axes[index])
                cells.push({ text: scale === null ? "—" : scale.toFixed(4) })
            }
            rows.push({ cells: cells })
        }
        return rows
    }

    function _resultDetails() {
        if (root._linkLost)
            return []
        const rows = []
        const flagName = root._calibrationFlags[root.sensorIndex]
        if (root._firmwareValue(flagName) !== null) {
            rows.push({ label: root.sensorIndex === 3 ? qsTr("水平校准标志") : qsTr("固件校准标志"),
                        value: root._calibrationFlagText(flagName), color: root._calibrationFlagColor(flagName) })
        }
        if (root.sensorIndex === 1 && root._calKind === 2 &&
                (root._kindRunning(2) || root._kindCompleted(2))) {
            rows.push({ label: qsTr("已采集姿态"), value: qsTr("%1 / 6 面").arg(root._faces) })
        }
        const metrics = [
            [{ bit: 0, label: qsTr("零偏稳定性（整体）"), fact: "sensorGyroBiasStabilityDps", digits: 4, unit: qsTr(" °/s") },
             { bit: 3, label: qsTr("振动 RMS"), fact: "sensorVibrationRmsG", digits: 4, unit: qsTr(" g") }],
            [{ bit: 3, label: qsTr("振动 RMS"), fact: "sensorVibrationRmsG", digits: 4, unit: qsTr(" g") },
             { bit: 5, label: qsTr("IMU 姿态误差"), fact: "sensorImuAttitudeErrorDeg", digits: 2, unit: qsTr(" °") }],
            [{ bit: 1, label: qsTr("磁场干扰"), fact: "sensorMagInterferenceGauss", digits: 4, unit: qsTr(" G") }],
            [{ bit: 2, label: qsTr("气压高度漂移"), fact: "sensorBaroDriftMPerMin", digits: 3, unit: qsTr(" m/min") }]
        ][root.sensorIndex]
        for (const metric of metrics) {
            const value = root._sensorMetricValue(metric.fact, metric.bit)
            if (value !== null)
                rows.push({ label: metric.label, value: value.toFixed(metric.digits) + metric.unit })
        }
        if (root.sensorIndex === 3) {
            const pressure = root._pressureValue()
            const temperature = root._temperatureValue()
            if (Number.isFinite(pressure) && pressure > 0)
                rows.push({ label: qsTr("实时气压"), value: pressure.toFixed(1) + qsTr(" hPa") })
            if (Number.isFinite(temperature))
                rows.push({ label: qsTr("气压计温度"), value: temperature.toFixed(1) + qsTr(" °C") })
        }
        return rows
    }

    // Keep the navigation and the three result panels mounted across all four selections.
    SensorListCard { x: 16; y: 31; width: 320; height: 400 }

    ResultTableCard {
        x: 16; y: 445; width: 480; height: 351
        headers: root._resultHeaders()
        rows: root._resultRows()
    }
    SensorHealthCard { x: 510; y: 445; width: 450; height: 351 }
    CalibrationStatusCard { x: 974; y: 445; width: 450; height: 351 }

    function _actionHint() {
        if (root._linkLost)
            return qsTr("连接飞控后开始校准")
        if (!root._sensor)
            return qsTr("当前飞控未提供校准服务")
        if (root._calKind === root._variantKind && root._sensor.calibrationDetail)
            return root._sensor.calibrationDetail
        if (root._running) {
            if (root._calKind !== root._variantKind)
                return qsTr("另一项校准正在进行")
            if (root._variantKind === 2 && root._faces < 6 && !root._capturePending)
                return qsTr("采集当前面（%1 / 6）").arg(root._faces + 1)
            return qsTr("等待固件返回采样结果")
        }
        if (!root._canCalibrate)
            return qsTr("校准已锁定：%1").arg(root._blockedReason())
        return ""
    }

    Item {
        x: 350; y: 31; width: 574; height: 400

        PanelFrame { anchors.fill: parent }

        QGCColoredImage {
            x: 18; y: 18; width: 40; height: 40
            source: root._selectedCalibration.icon
            color: root._accent
            sourceSize.height: 40
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            x: 68; y: 14
            text: root._selectedCalibration.name
            color: root._text
            typographyRole: "hero"
            font.weight: ScreenTools.strongFontWeight
        }

        QGCLabel {
            x: 20; y: 64; width: 538
            text: root._selectedCalibration.description
            color: root._textSecondary
            typographyRole: "compact-body"
            elide: Text.ElideRight
        }

        StepBar {
            x: 0; y: 96; width: parent.width; height: 86
            stepNames: [qsTr("准备"), root._selectedCalibration.sampleStep, qsTr("完成")]
        }

        HeroStage {
            objectName: "bigScreen_sensorHeroStage_" + root._selectedCalibration.imageKey
            x: 18; y: 192; width: 538; height: 194
            padding: 6
            source: "/qmlimages/BigScreen/sensor_hero_" + root._selectedCalibration.imageKey + ".png"
            sourceWidth: root._selectedCalibration.imageWidth
            sourceHeight: root._selectedCalibration.imageHeight
            cropBottom: root.sensorIndex === 1 ? 115 : 0
            rollAngle: root.sensorIndex === 1 ? root._heroPose.roll : 0
            tiltAngle: root.sensorIndex === 1 ? root._heroPose.tilt : 0
        }
    }

    PanelCard {
        x: 938; y: 31; width: 486; height: 400
        title: qsTr("采样状态与操作")
        iconSource: "/InstrumentValueIcons/chart.svg"

        ProgressRow {
            x: 0; y: 4; width: 466; height: 44
            label: qsTr("校准进度")
            valueText: root._progressText()
            barValue: root._progressValue()
            barColor: root._linkLost ? root._textWeak : root._green
            pillColor: root._linkLost ? root._textWeak : root._green
        }

        ActionRow {
            x: 0; y: 66; width: 466; height: 46
            canStart: root._sensor !== null && root._canCalibrate
            showResample: root.sensorIndex === 1
            canResample: !!root._sensor && !root._linkLost && root._kindRunning(2) &&
                         root._faces < 6 && !root._capturePending
            canCancel: !!root._sensor && !root._linkLost && root._running
        }

        QGCLabel {
            id: actionHint
            x: 0; y: 124; width: 466
            text: root._actionHint()
            color: root._kindAborted(root._variantKind) && !root._linkLost ? root._amber : root._textWeak
            typographyRole: "micro"
            wrapMode: Text.Wrap
        }

        Column {
            x: 0; y: Math.max(154, actionHint.y + actionHint.height + 10); width: 466; spacing: 6

            QGCLabel {
                text: qsTr("校准提示")
                color: root._textSecondary
                typographyRole: "caption"
            }

            QGCLabel {
                width: parent.width
                text: root._selectedCalibration.tip
                color: root._textSecondary
                typographyRole: "compact-body"
                wrapMode: Text.WordWrap
            }
        }
    }
}
