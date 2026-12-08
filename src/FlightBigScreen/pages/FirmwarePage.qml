pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Shapes

import QGroundControl
import QGroundControl.Controls
import QGroundControl.VehicleSetup

import QGroundControl.FlightBigScreen

/// 固件管理（固件刷写）—— 大屏系统维护模块已移除；本页仍由飞行视图配置面板按需加载。
///
/// 版式对齐《02_固件管理_简化版》效果图（1672 x 941 设计画布，页面内坐标 = 效果图坐标 − (0,60)）：
/// - 无页面统一标题行；最外层大卡 x=27 y=34 w=1618 h=746，底部 780 以下留给波浪装饰；
/// - 大卡标题带：64x71 六边形芯片图标 + 「固件刷写」+ 竖分隔线 + 副标题，底部分隔线 y=128；
/// - 三张信息卡 y=147：刷写工具 x=53 w=462、固件文件 x=535 w=700、刷写信息 x=1255 w=365 h=248；
/// - 刷写进度卡 x=53 y=317 w=1181 h=338：5 步步骤条、进度条、百分比、已用时间/已写入；
/// - 底部三按钮 y=693 h=74 水平居中：开始刷写 x=364 w=342、暂停 x=738 w=260、取消 x=1025 w=284。
/// 页面内容原点 (0,60)，尺寸 1672 x 881。
/// 刷写工具、固件文件元数据、刷写阶段与进度全部来自真实 FlightFirmwareInstaller
/// （STM32CubeProgrammer CLI 输出解析）；固件版本与连接状态来自真实 Vehicle 链路。
/// 没有可连接刷写器时按钮 disabled，并在页面内注明真实原因。
///
/// ST-LINK 序列号 + 探测目标、重启飞控是后加的真实功能：效果图标题带右侧为空，
/// 因此这两个入口放在标题带右侧；探测状态提示放在刷写工具卡底部。
Item {
    id: root
    objectName: "bigScreen_firmwarePage"

    property int moduleIndex: 0
    property int pageIndex: 0

    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: _vehicle ? _vehicle.flightTelemetry : null
    readonly property var _linkManager: _vehicle ? _vehicle.vehicleLinkManager : null
    readonly property bool _linkConnected: _vehicle !== null && _linkManager !== null &&
                                           !_linkManager.communicationLost

    // ------------------------------------------------------- real flash backend
    readonly property bool _busy: FlightFirmwareInstaller.busy
    readonly property string _stage: FlightFirmwareInstaller.stage
    readonly property int _progress: FlightFirmwareInstaller.progress
    readonly property bool _targetReady: FlightFirmwareInstaller.targetReady
    readonly property bool _imageSelected: FlightFirmwareInstaller.imageName !== ""
    readonly property bool _imageValid: _imageSelected && FlightFirmwareInstaller.imageSizeBytes > 0
    readonly property bool _programmerConfigured: String(FlightFirmwareInstaller.defaultProgrammer) !== ""
    // STM32CubeProgrammer requires the vehicle MAVLink link to be disconnected while flashing.
    readonly property bool _canFlash: root._targetReady && root._imageValid && !root._busy &&
                                      !root._linkConnected && root._programmerConfigured
    readonly property bool _canPause: false
    readonly property bool _canCancel: root._busy

    /// ST-LINK 探测：STM32CubeProgrammer 需要 `sn=<24 位十六进制>` 才能连接目标。
    /// 探测成功（Device ID 0x483）后 FlightFirmwareInstaller.targetReady 才为 true，
    /// 刷写按钮才有意义；这之前整个刷写链路是走不到的（历史缺陷）。
    property string _stLinkSerial: ""
    readonly property bool _canProbe: !root._busy && root._programmerConfigured &&
                                      /^[A-Fa-f0-9]{24}$/.test(root._stLinkSerial.trim())

    function _probeTarget() {
        if (!root._canProbe)
            return
        FlightFirmwareInstaller.probe(FlightFirmwareInstaller.defaultProgrammer,
                                      root._stLinkSerial.trim())
    }

    // 固件契约里 PREFLIGHT_REBOOT_SHUTDOWN(246) 是少数已实现的命令之一，要求 DISARMED。
    // 这是大屏唯一可以真实下发的飞控级动作，因此放在固件页而不是安全/任务页。
    readonly property bool _canReboot: root._linkConnected && root._vehicle !== null &&
                                       !root._vehicle.armed && !root._busy
    readonly property string _rebootBlockedReason: {
        if (root._vehicle === null)
            return qsTr("未连接飞控")
        if (!root._linkConnected)
            return qsTr("链路中断")
        if (root._vehicle.armed)
            return qsTr("飞控已解锁，需先上锁")
        if (root._busy)
            return qsTr("固件刷写进行中")
        return ""
    }

    function _rebootVehicle() {
        if (!root._canReboot || !root._vehicle)
            return
        QGroundControl.showMessageDialog(root, qsTr("重启飞控"),
            qsTr("将向飞控发送 MAV_CMD_PREFLIGHT_REBOOT_SHUTDOWN，飞控预计断开数秒后重新启动。确认继续？"),
            Dialog.Yes | Dialog.Cancel, function() {
                if (root._vehicle)
                    root._vehicle.rebootVehicle()
            })
    }

    property url _imageUrl
    property string _lastProbeTarget: ""

    Component.onCompleted: {
        FlightFirmwareInstaller.invalidateTarget()
    }

    Connections {
        target: FlightFirmwareInstaller
        function onStateChanged() {
            if (FlightFirmwareInstaller.targetReady) {
                root._lastProbeTarget = FlightFirmwareInstaller.target
            }
        }
    }

    FileDialog {
        id: imageDialog
        title: qsTr("选择 Flight 固件")
        nameFilters: [ qsTr("Flight 固件 (*.bin)"), qsTr("全部文件 (*)") ]
        onAccepted: {
            root._imageUrl = selectedFile
            FlightFirmwareInstaller.selectImage(selectedFile)
        }
    }

    // --------------------------------------------------------------- formatting
    function _formatBytes(bytes) {
        const value = Number(bytes)
        if (!isFinite(value) || value < 0) return qsTr("未提供")
        if (value >= 1024 * 1024) return (value / (1024 * 1024)).toFixed(1) + " MB"
        if (value >= 1024) return (value / 1024).toFixed(1) + " KB"
        return Math.round(value) + " B"
    }

    function _programmerName() {
        const program = String(FlightFirmwareInstaller.defaultProgrammer)
        if (program === "") return qsTr("未配置")
        const parts = program.split("/")
        return parts.length > 0 ? parts[parts.length - 1] : program
    }

    function _currentFirmwareText() {
        const vehicle = root._vehicle
        if (!vehicle) return qsTr("未连接")
        const major = Number(vehicle.firmwareMajorVersion)
        const minor = Number(vehicle.firmwareMinorVersion)
        const patch = Number(vehicle.firmwarePatchVersion)
        if (major > 0 || minor > 0 || patch > 0) {
            return "v" + major + "." + minor + "." + patch
        }
        if (root._telemetry && root._telemetry.factExists("buildProductRevision")) {
            const revision = root._telemetry.getFact("buildProductRevision")
            if (revision && revision.rawValue !== null && revision.rawValue !== undefined &&
                    Number(revision.rawValue) > 0) {
                return qsTr("构建修订 %1").arg(Number(revision.rawValue))
            }
        }
        if (root._telemetry && root._telemetry.factExists("buildSchemaMajor")) {
            const schemaMajor = root._telemetry.getFact("buildSchemaMajor")
            const schemaMinor = root._telemetry.getFact("buildSchemaMinor")
            if (schemaMajor && schemaMinor && schemaMajor.rawValue !== null &&
                    schemaMinor.rawValue !== null) {
                return qsTr("协议 %1.%2").arg(Number(schemaMajor.rawValue)).arg(Number(schemaMinor.rawValue))
            }
        }
        return qsTr("未上报")
    }

    function _targetFirmwareText() {
        if (!root._imageSelected) return qsTr("未选择固件")
        return FlightFirmwareInstaller.imageVersion !== "" ? FlightFirmwareInstaller.imageVersion
                                                           : qsTr("未提供")
    }

    function _connectionText() {
        if (!root._vehicle) return qsTr("未连接")
        return root._linkConnected ? qsTr("已连接") : qsTr("未连接")
    }

    function _stageIndex() {
        switch (root._stage) {
        case "probing":
        case "preparing": return 0
        case "erase": return 1
        case "write": return 2
        case "verify": return 3
        case "done": return 4
        default: return -1
        }
    }

    function _stepState(index) {
        if (root._stage === "error") return index === Math.max(0, root._stageIndex()) ? "error" : "pending"
        const active = root._stageIndex()
        if (root._stage === "done") return "done"
        if (active < 0) return "pending"
        if (index < active) return "done"
        return index === active ? "active" : "pending"
    }

    function _stepColor(index) {
        switch (root._stepState(index)) {
        case "done": return BigScreenTheme.green
        case "active": return BigScreenTheme.accent
        case "error": return BigScreenTheme.red
        default: return BigScreenTheme.textDisabled
        }
    }

    function _progressColor() {
        if (root._stage === "error") return BigScreenTheme.red
        if (root._stage === "done") return BigScreenTheme.green
        return BigScreenTheme.accent
    }

    function _stageText() {
        switch (root._stage) {
        case "probing": return qsTr("探测目标…")
        case "preparing": return qsTr("连接准备…")
        case "erase": return qsTr("擦除中…")
        case "write": return qsTr("写入中…")
        case "verify": return qsTr("校验中…")
        case "done": return qsTr("刷写完成")
        case "error": return qsTr("刷写失败")
        default: return root._busy ? qsTr("执行中…") : qsTr("空闲")
        }
    }

    function _statusText() {
        if (FlightFirmwareInstaller.statusText !== "") return FlightFirmwareInstaller.statusText
        if (root._busy) return root._stageText()
        if (root._targetReady) return qsTr("目标已就绪：%1").arg(root._lastProbeTarget)
        return qsTr("等待探测刷写目标（ST-LINK）")
    }

    function _elapsedText() {
        const match = /Time elapsed during download operation:\s*([0-9:.]+)/i.exec(FlightFirmwareInstaller.output)
        return match ? match[1] : qsTr("未提供")
    }

    function _writtenDataText() {
        if (FlightFirmwareInstaller.imageSizeBytes <= 0) return qsTr("未提供")
        const written = Math.round(FlightFirmwareInstaller.imageSizeBytes * root._progress / 100)
        return root._formatBytes(written) + " / " + root._formatBytes(FlightFirmwareInstaller.imageSizeBytes)
    }

    function _flashBlockedReason() {
        if (root._linkConnected) return qsTr("刷写前须断开载具链路：ST-LINK 与飞控串口同时连接可能导致刷写失败。")
        if (!root._programmerConfigured) return qsTr("未找到 STM32_Programmer_CLI，刷写后端不可用。")
        if (!root._targetReady) return qsTr("尚未探测到 ST-LINK 目标（需连接刷写器并探测）。")
        if (!root._imageValid) return qsTr("尚未选择有效的 .bin 固件文件。")
        if (root._busy) return qsTr("正在执行上一次刷写操作。")
        return ""
    }

    function _imageInfoText() {
        if (!root._imageSelected) return qsTr("未选择固件")
        const size = FlightFirmwareInstaller.imageSizeBytes > 0
                     ? root._formatBytes(FlightFirmwareInstaller.imageSizeBytes) : qsTr("大小未提供")
        const date = FlightFirmwareInstaller.imageDate !== ""
                     ? FlightFirmwareInstaller.imageDate.substring(0, 10) : qsTr("日期未提供")
        return size + " · " + date
    }

    /// 5 步步骤条的圆心（页面坐标，取自效果图：圆点直径 44，圆心 y=421）。
    readonly property var _stepCenters: [ 213, 433, 647, 869, 1096 ]

    // ------------------------------------------------------------ components
    /// 卡片底板：与效果图一致——顶部轻微提亮后无缝过渡到卡片底色，没有内部分隔线
    /// （标题与下拉/数据行之间不画线）。
    component CardFrame: Rectangle {
        radius: BigScreenTheme.panelRadius
        border.width: 1
        border.color: BigScreenTheme.border
        gradient: Gradient {
            GradientStop { position: 0.0; color: BigScreenTheme.panelTop }
            GradientStop { position: 1.0; color: BigScreenTheme.panelBottom }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: Math.min(parent.height, BigScreenTheme.panelHeaderHeight)
            radius: parent.radius
            gradient: Gradient {
                GradientStop { position: 0.0; color: BigScreenTheme.panelHeaderTop }
                GradientStop { position: 1.0; color: BigScreenTheme.panelTop }
            }
        }
    }

    component CardHeading: Row {
        id: heading
        property string iconSource: ""
        property string titleText: ""
        property color iconColor: BigScreenTheme.accent
        property real iconSize: 24
        height: iconSize
        spacing: 21
        QGCColoredImage {
            width: heading.iconSize
            height: heading.iconSize
            anchors.verticalCenter: parent.verticalCenter
            source: heading.iconSource
            color: heading.iconColor
            sourceSize.height: heading.iconSize
            fillMode: Image.PreserveAspectFit
        }
        QGCLabel {
            anchors.verticalCenter: parent.verticalCenter
            text: heading.titleText
            color: BigScreenTheme.textHeader
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }
    }

    /// 六边形芯片图标（效果图大卡标题带左侧 64 x 71）。
    component HexChipIcon: Item {
        id: hexIcon
        property color lineColor: BigScreenTheme.accentBright
        width: 64
        height: 71
        Shape {
            anchors.fill: parent
            antialiasing: true
            ShapePath {
                fillColor: "#0B3B45"
                strokeColor: Qt.rgba(hexIcon.lineColor.r, hexIcon.lineColor.g, hexIcon.lineColor.b, 0.28)
                strokeWidth: 7
                startX: 32; startY: 1
                PathLine { x: 62; y: 18 }
                PathLine { x: 62; y: 53 }
                PathLine { x: 32; y: 70 }
                PathLine { x: 2; y: 53 }
                PathLine { x: 2; y: 18 }
                PathLine { x: 32; y: 1 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: hexIcon.lineColor
                strokeWidth: 2
                startX: 32; startY: 3
                PathLine { x: 60; y: 19 }
                PathLine { x: 60; y: 52 }
                PathLine { x: 32; y: 68 }
                PathLine { x: 4; y: 52 }
                PathLine { x: 4; y: 19 }
                PathLine { x: 32; y: 3 }
            }
        }
        // 芯片本体 + 引脚
        Rectangle {
            anchors.centerIn: parent
            width: 24
            height: 24
            radius: 4
            color: "#06202A"
            border.width: 1.5
            border.color: hexIcon.lineColor
        }
        Rectangle {
            anchors.centerIn: parent
            width: 8
            height: 8
            radius: 2
            color: hexIcon.lineColor
        }
        Repeater {
            model: [ [25, 17, 3, 6], [36, 17, 3, 6], [25, 48, 3, 6], [36, 48, 3, 6],
                     [15, 27, 6, 3], [15, 41, 6, 3], [43, 27, 6, 3], [43, 41, 6, 3] ]
            Rectangle {
                required property var modelData
                x: modelData[0]
                y: modelData[1]
                width: modelData[2]
                height: modelData[3]
                color: hexIcon.lineColor
            }
        }
    }

    component InfoRow: Item {
        id: infoRow
        property string labelText: ""
        property string valueText: ""
        property color valueColor: BigScreenTheme.text
        property real valueWidth: 130
        height: 40
        QGCLabel {
            x: 2
            anchors.verticalCenter: parent.verticalCenter
            text: infoRow.labelText
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
        }
        QGCLabel {
            x: infoRow.width - infoRow.valueWidth
            width: infoRow.valueWidth
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: infoRow.valueText
            color: infoRow.valueColor
            typographyRole: "body"
            font.family: ScreenTools.fixedFontFamily
            elide: Text.ElideRight
        }
    }

    component GhostButton: Rectangle {
        id: ghost
        property string label: ""
        property string iconSource: ""
        property bool enabledState: true
        property real iconSize: 22
        signal clicked()
        radius: 9
        border.width: 1
        border.color: ghost.enabledState ? Qt.rgba(0.09, 0.42, 0.48, 0.9) : BigScreenTheme.borderSoft
        gradient: Gradient {
            GradientStop { position: 0.0; color: ghost.enabledState ? BigScreenTheme.ghostTop : BigScreenTheme.controlDisabled }
            GradientStop { position: 1.0; color: ghost.enabledState ? BigScreenTheme.ghostBottom : BigScreenTheme.controlDisabled }
        }
        Row {
            anchors.centerIn: parent
            spacing: 10
            QGCColoredImage {
                width: ghost.iconSize
                height: ghost.iconSize
                anchors.verticalCenter: parent.verticalCenter
                source: ghost.iconSource
                color: ghost.enabledState ? BigScreenTheme.text : BigScreenTheme.textDisabled
                sourceSize.height: ghost.iconSize
                fillMode: Image.PreserveAspectFit
            }
            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: ghost.label
                color: ghost.enabledState ? BigScreenTheme.text : BigScreenTheme.textDisabled
                typographyRole: "subtitle"
                font.weight: ScreenTools.emphasisFontWeight
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: ghost.enabledState
            cursorShape: Qt.PointingHandCursor
            onClicked: ghost.clicked()
        }
    }

    // ============================================================ page layout
    // ----------------------------------------------------------- 最外层大卡
    // 效果图：x 27..1644、y 94..840（页面 34..780）；底部 780 以下保留波浪装饰。
    Rectangle {
        x: 27
        y: 34
        width: 1618
        height: 746
        radius: 18
        border.width: 1
        border.color: BigScreenTheme.borderAccent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#06232C" }
            GradientStop { position: 1.0; color: "#031820" }
        }
    }

    // ------------------------------------------------------------- 标题带
    // 六边形芯片图标（效果图 x 77..141、y 107..178）。
    HexChipIcon {
        x: 77
        y: 47
    }
    QGCLabel {
        x: 169
        y: 52
        height: 60
        verticalAlignment: Text.AlignVCenter
        text: qsTr("固件刷写")
        color: BigScreenTheme.textHeader
        typographyRole: "hero"
        font.weight: ScreenTools.strongFontWeight
    }
    Rectangle {
        x: 367
        y: 69
        width: 2
        height: 28
        radius: 1
        color: Qt.rgba(0.14, 0.85, 0.88, 0.55)
    }
    QGCLabel {
        x: 400
        y: 60
        height: 48
        verticalAlignment: Text.AlignVCenter
        text: qsTr("为飞控写入固件，升级版本")
        color: BigScreenTheme.textSecondary
        typographyRole: "subtitle"
    }

    // 后加的真实功能入口：效果图标题带右侧为空，这里放 ST-LINK 输入/探测与重启飞控。
    QGCTextField {
        x: 930
        y: 63
        width: 310
        height: 36
        fieldColor: Qt.rgba(0.01, 0.09, 0.12, 0.95)
        placeholderText: qsTr("ST-LINK 24 位十六进制序列号")
        placeholderTextColor: BigScreenTheme.textWeak
        color: BigScreenTheme.text
        text: root._stLinkSerial
        onTextChanged: root._stLinkSerial = text
    }
    GhostButton {
        x: 1252
        y: 63
        width: 130
        height: 36
        iconSource: "/InstrumentValueIcons/search.svg"
        label: qsTr("探测目标")
        enabledState: root._canProbe
        onClicked: root._probeTarget()
    }
    GhostButton {
        x: 1400
        y: 63
        width: 200
        height: 36
        iconSource: "/InstrumentValueIcons/refresh.svg"
        label: qsTr("重启飞控")
        enabledState: root._canReboot
        onClicked: root._rebootVehicle()
    }
    QGCLabel {
        x: 930
        y: 105
        width: 670
        height: 14
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignRight
        visible: root._rebootBlockedReason !== ""
        text: qsTr("重启不可用：%1").arg(root._rebootBlockedReason)
        color: BigScreenTheme.textWeak
        typographyRole: "micro"
        elide: Text.ElideRight
    }

    // 标题带底部分隔线（效果图 y=188，左侧较亮向右渐隐）。
    Rectangle {
        x: 40
        y: 128
        width: 1592
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.2; color: Qt.rgba(0.09, 0.72, 0.78, 0.5) }
            GradientStop { position: 0.62; color: Qt.rgba(0.09, 0.62, 0.68, 0.34) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    // ------------------------------------------------------------- 刷写工具卡
    // 效果图：x 53..515、y 207..356（页面 53..515、147..296）。
    CardFrame {
        x: 53
        y: 147
        width: 462
        height: 150
    }
    CardHeading {
        x: 89
        y: 166
        iconSize: 28
        iconSource: "/InstrumentValueIcons/wrench.svg"
        titleText: qsTr("刷写工具")
    }
    Rectangle {
        x: 87
        y: 215
        width: 410
        height: 54
        radius: 6
        color: Qt.rgba(0.01, 0.09, 0.12, 0.95)
        border.width: 1
        border.color: BigScreenTheme.border
        QGCLabel {
            x: 21
            width: 340
            anchors.verticalCenter: parent.verticalCenter
            text: root._programmerName()
            color: BigScreenTheme.text
            typographyRole: "body"
            elide: Text.ElideMiddle
        }
        QGCColoredImage {
            x: parent.width - 33
            width: 18
            height: 18
            anchors.verticalCenter: parent.verticalCenter
            source: "/InstrumentValueIcons/cheveron-down.svg"
            color: BigScreenTheme.textSecondary
            sourceSize.height: 18
            fillMode: Image.PreserveAspectFit
        }
    }
    // ST-LINK 探测状态提示（真实状态，放在工具下拉框下方）。
    QGCLabel {
        x: 87
        y: 278
        width: 410
        height: 14
        verticalAlignment: Text.AlignVCenter
        text: root._targetReady ? qsTr("已连接目标：%1").arg(FlightFirmwareInstaller.target)
                                : qsTr("输入 ST-LINK 序列号后探测（固件写入前需断开 MAVLink 链路）")
        color: root._targetReady ? BigScreenTheme.green : BigScreenTheme.textWeak
        typographyRole: "micro"
        elide: Text.ElideRight
    }

    // ------------------------------------------------------------- 固件文件卡
    // 效果图：x 535..1234、y 207..356（页面 535..1234、147..296）。
    CardFrame {
        x: 535
        y: 147
        width: 700
        height: 150
    }
    CardHeading {
        x: 570
        y: 166
        iconSize: 28
        iconSource: "/InstrumentValueIcons/folder.svg"
        titleText: qsTr("固件文件")
    }
    Rectangle {
        x: 561
        y: 215
        width: 305
        height: 54
        radius: 6
        color: Qt.rgba(0.01, 0.09, 0.12, 0.95)
        border.width: 1
        border.color: root._imageSelected ? BigScreenTheme.borderAccent : BigScreenTheme.border
        QGCLabel {
            x: 23
            width: 270
            anchors.verticalCenter: parent.verticalCenter
            text: root._imageSelected ? FlightFirmwareInstaller.imageName : qsTr("未选择固件（*.bin）")
            color: root._imageSelected ? BigScreenTheme.text : BigScreenTheme.textWeak
            typographyRole: "body"
            elide: Text.ElideMiddle
        }
    }
    Rectangle {
        x: 886
        y: 215
        width: 160
        height: 54
        radius: 6
        border.width: 1
        border.color: root._busy ? BigScreenTheme.borderSoft : BigScreenTheme.accentBright
        gradient: Gradient {
            GradientStop { position: 0.0; color: root._busy ? BigScreenTheme.controlDisabled : BigScreenTheme.primaryTop }
            GradientStop { position: 1.0; color: root._busy ? BigScreenTheme.controlDisabled : BigScreenTheme.primaryBottom }
        }
        Row {
            anchors.centerIn: parent
            spacing: 7
            QGCColoredImage {
                width: 18
                height: 18
                anchors.verticalCenter: parent.verticalCenter
                source: "/InstrumentValueIcons/folder.svg"
                color: root._busy ? BigScreenTheme.textDisabled : BigScreenTheme.textOnAccent
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }
            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("选择固件")
                color: root._busy ? BigScreenTheme.textDisabled : BigScreenTheme.textOnAccent
                typographyRole: "body"
                font.weight: ScreenTools.strongFontWeight
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: !root._busy
            cursorShape: Qt.PointingHandCursor
            onClicked: imageDialog.open()
        }
    }
    Rectangle {
        x: 1068
        y: 215
        width: 148
        height: 54
        radius: 6
        color: BigScreenTheme.controlDisabled
        border.width: 1
        border.color: BigScreenTheme.borderSoft
        Row {
            anchors.centerIn: parent
            spacing: 7
            QGCColoredImage {
                width: 18
                height: 18
                anchors.verticalCenter: parent.verticalCenter
                source: "/InstrumentValueIcons/inbox-download.svg"
                color: BigScreenTheme.textDisabled
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }
            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("下载固件")
                color: BigScreenTheme.textDisabled
                typographyRole: "body"
                font.weight: ScreenTools.strongFontWeight
            }
        }
    }
    QGCLabel {
        x: 561
        y: 278
        width: 660
        height: 14
        verticalAlignment: Text.AlignVCenter
        text: root._imageSelected ? root._imageInfoText() : qsTr("下载固件需固件服务器后端（当前构建未提供），请本地选择 .bin 文件。")
        color: root._imageSelected ? BigScreenTheme.textWeak : BigScreenTheme.amber
        typographyRole: "micro"
        elide: Text.ElideRight
    }

    // ------------------------------------------------------------- 刷写信息卡
    // 效果图：x 1255..1620、y 207..454（页面 1255..1620、147..395），比分列的两张卡更高。
    CardFrame {
        x: 1255
        y: 147
        width: 365
        height: 248
    }
    CardHeading {
        x: 1286
        y: 165
        iconSize: 30
        iconSource: "/InstrumentValueIcons/information-outline.svg"
        titleText: qsTr("刷写信息")
    }
    Rectangle {
        x: 1288
        y: 212
        width: 303
        height: 1
        color: BigScreenTheme.divider
    }
    InfoRow {
        x: 1288
        y: 220
        width: 258
        valueWidth: 130
        labelText: qsTr("当前固件版本：")
        valueText: root._currentFirmwareText()
    }
    InfoRow {
        x: 1288
        y: 276
        width: 258
        valueWidth: 130
        labelText: qsTr("目标固件版本：")
        valueText: root._targetFirmwareText()
        valueColor: root._imageSelected ? BigScreenTheme.text : BigScreenTheme.textDisabled
    }
    Item {
        x: 1288
        y: 332
        width: 258
        height: 40
        QGCLabel {
            x: 2
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("设备连接状态：")
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
        }
        BsChip {
            x: 191
            y: (parent.height - height) / 2
            width: 99
            height: 34
            text: root._connectionText()
            chipColor: root._linkConnected ? BigScreenTheme.green : BigScreenTheme.red
            strong: root._linkConnected
        }
    }

    // ------------------------------------------------------------- 刷写进度卡
    // 效果图：x 53..1234、y 377..715（页面 53..1234、317..655）。
    CardFrame {
        x: 53
        y: 317
        width: 1181
        height: 338
    }
    CardHeading {
        x: 90
        y: 335
        iconSize: 34
        iconSource: "/InstrumentValueIcons/layers.svg"
        titleText: qsTr("刷写进度")
    }

    // 步骤条：圆心取自效果图，圆点直径 44，连线从首圆圆心到末圆圆心。
    Rectangle {
        x: root._stepCenters[0]
        y: 420
        width: root._stepCenters[4] - root._stepCenters[0]
        height: 5
        radius: 2.5
        color: BigScreenTheme.track
    }
    Rectangle {
        x: root._stepCenters[0]
        y: 420
        width: Math.max(0, Math.min(1, Math.max(0, Math.min(4, root._stageIndex())) / 4)) *
               (root._stepCenters[4] - root._stepCenters[0])
        height: 5
        radius: 2.5
        color: Qt.rgba(0.13, 0.85, 0.88, 0.9)
    }
    Repeater {
        model: [ qsTr("准备"), qsTr("擦除"), qsTr("写入"), qsTr("校验"), qsTr("完成") ]
        Item {
            id: stepNode
            required property int index
            required property string modelData
            x: root._stepCenters[index] - width / 2
            y: 399
            width: 108
            height: 79

            // 当前步骤的外圈光环
            Rectangle {
                x: (parent.width - width) / 2
                y: -10
                width: 64
                height: 64
                radius: 32
                visible: root._stepState(stepNode.index) === "active"
                color: "transparent"
                border.width: 2
                border.color: Qt.rgba(0.14, 0.88, 0.90, 0.35)
            }
            Rectangle {
                x: (parent.width - width) / 2
                y: 0
                width: 44
                height: 44
                radius: 22
                color: {
                    switch (root._stepState(stepNode.index)) {
                    case "done": return BigScreenTheme.accent
                    case "active": return "#07242B"
                    case "error": return BigScreenTheme.red
                    default: return "#0A2A33"
                    }
                }
                border.width: 2
                border.color: root._stepColor(stepNode.index)

                QGCLabel {
                    anchors.centerIn: parent
                    visible: root._stepState(stepNode.index) === "done"
                    text: "\u2713"
                    color: BigScreenTheme.textOnAccent
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.strongFontWeight
                }
                QGCColoredImage {
                    anchors.centerIn: parent
                    visible: root._stepState(stepNode.index) !== "done"
                    width: 18
                    height: 18
                    source: "/InstrumentValueIcons/cheveron-right.svg"
                    color: root._stepColor(stepNode.index)
                    sourceSize.height: 18
                    fillMode: Image.PreserveAspectFit
                }
            }
            QGCLabel {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 57
                text: stepNode.modelData
                color: root._stepState(stepNode.index) === "active" || root._stepState(stepNode.index) === "done"
                       ? BigScreenTheme.text : BigScreenTheme.textSecondary
                typographyRole: "subtitle"
                font.weight: root._stepState(stepNode.index) === "active" ? ScreenTools.strongFontWeight
                                                                          : ScreenTools.regularFontWeight
            }
        }
    }

    // 进度容器：进度条 + 62% + 已用时间 / 已写入 / 刷写目标
    // 效果图：x 77..1211、y 568..691（页面 77..1211、508..631）。
    Rectangle {
        x: 77
        y: 508
        width: 1135
        height: 123
        radius: 8
        color: Qt.rgba(0.01, 0.08, 0.11, 0.55)
        border.width: 1
        border.color: BigScreenTheme.borderSoft

        BsBar {
            x: 31
            y: 28
            width: 985
            height: 28
            barHeight: 28
            value: Math.max(0, Math.min(1, root._progress / 100))
            fillColor: root._progressColor()
        }
        QGCLabel {
            x: 1023
            y: 18
            width: 90
            height: 48
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignRight
            text: root._progress + "%"
            color: BigScreenTheme.text
            typographyRole: "metric"
            font.family: ScreenTools.fixedFontFamily
            font.weight: ScreenTools.strongFontWeight
        }

        QGCColoredImage {
            x: 36
            y: 81
            width: 24
            height: 24
            source: "/InstrumentValueIcons/timer.svg"
            color: BigScreenTheme.textSecondary
            sourceSize.height: 24
            fillMode: Image.PreserveAspectFit
        }
        QGCLabel {
            x: 78
            y: 73
            height: 40
            verticalAlignment: Text.AlignVCenter
            text: qsTr("已用时间：")
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
        }
        QGCLabel {
            x: 187
            y: 73
            height: 40
            verticalAlignment: Text.AlignVCenter
            text: root._elapsedText()
            color: BigScreenTheme.text
            typographyRole: "body"
            font.family: ScreenTools.fixedFontFamily
        }
        Rectangle {
            x: 347
            y: 83
            width: 1
            height: 22
            color: BigScreenTheme.divider
        }
        QGCColoredImage {
            x: 410
            y: 81
            width: 24
            height: 24
            source: "/InstrumentValueIcons/hard-drive.svg"
            color: BigScreenTheme.textSecondary
            sourceSize.height: 24
            fillMode: Image.PreserveAspectFit
        }
        QGCLabel {
            x: 452
            y: 73
            height: 40
            verticalAlignment: Text.AlignVCenter
            text: qsTr("已写入：")
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
        }
        QGCLabel {
            x: 541
            y: 73
            height: 40
            verticalAlignment: Text.AlignVCenter
            text: root._writtenDataText()
            color: BigScreenTheme.text
            typographyRole: "body"
            font.family: ScreenTools.fixedFontFamily
        }

        QGCColoredImage {
            x: 896
            y: 81
            width: 24
            height: 24
            source: "/InstrumentValueIcons/target.svg"
            color: BigScreenTheme.textSecondary
            sourceSize.height: 24
            fillMode: Image.PreserveAspectFit
        }
        QGCLabel {
            x: 928
            y: 73
            height: 40
            verticalAlignment: Text.AlignVCenter
            text: qsTr("刷写目标：")
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
        }
        QGCLabel {
            x: 998
            y: 73
            width: 112
            height: 40
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignRight
            text: root._lastProbeTarget !== "" ? root._lastProbeTarget : qsTr("未提供")
            color: BigScreenTheme.text
            typographyRole: "body"
            font.family: ScreenTools.fixedFontFamily
            elide: Text.ElideRight
        }
    }

    // 真实阶段/阻断状态（效果图此处留白，仅保留真实状态文本）。
    QGCLabel {
        x: 53
        y: 660
        width: 1181
        height: 14
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        text: root._statusText()
        color: root._stage === "error" ? BigScreenTheme.red
             : (root._busy ? BigScreenTheme.accent : BigScreenTheme.textWeak)
        typographyRole: "caption"
        elide: Text.ElideRight
    }
    QGCLabel {
        x: 53
        y: 676
        width: 1181
        height: 14
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        text: root._flashBlockedReason() !== ""
              ? root._flashBlockedReason()
              : qsTr("CubeProgrammer 不支持暂停单次刷写；取消会终止进程，目标可能半写入，需重新探测后再刷写。")
        color: root._flashBlockedReason() !== "" ? BigScreenTheme.amber : BigScreenTheme.textWeak
        typographyRole: "micro"
        elide: Text.ElideRight
    }

    // --------------------------------------------------------------- 操作按钮
    // 效果图：y 753..827（页面 693..767），三个按钮整体水平居中。
    Rectangle {
        x: 364
        y: 693
        width: 342
        height: 74
        radius: 9
        border.width: 1
        border.color: root._canFlash ? BigScreenTheme.accentBright : BigScreenTheme.borderSoft
        gradient: Gradient {
            GradientStop { position: 0.0; color: root._canFlash ? BigScreenTheme.primaryTop : BigScreenTheme.controlDisabled }
            GradientStop { position: 1.0; color: root._canFlash ? BigScreenTheme.primaryBottom : BigScreenTheme.controlDisabled }
        }
        Row {
            anchors.centerIn: parent
            spacing: 12
            QGCColoredImage {
                width: 26
                height: 26
                anchors.verticalCenter: parent.verticalCenter
                source: "/InstrumentValueIcons/play.svg"
                color: root._canFlash ? BigScreenTheme.textOnAccent : BigScreenTheme.textDisabled
                sourceSize.height: 26
                fillMode: Image.PreserveAspectFit
            }
            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("开始刷写")
                color: root._canFlash ? BigScreenTheme.textOnAccent : BigScreenTheme.textDisabled
                typographyRole: "title"
                font.weight: ScreenTools.strongFontWeight
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: root._canFlash
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                const selectedImage = FlightFirmwareInstaller.imageName
                QGroundControl.showMessageDialog(root, qsTr("开始刷写固件"),
                    qsTr("将 %1 写入目标 %2 并校验？").arg(selectedImage).arg(root._lastProbeTarget),
                    Dialog.Yes | Dialog.Cancel, function() {
                        if (!FlightFirmwareInstaller.busy) {
                            FlightFirmwareInstaller.flash(root._imageUrl)
                        }
                    })
            }
        }
    }
    GhostButton {
        x: 738
        y: 693
        width: 260
        height: 74
        iconSource: "/InstrumentValueIcons/pause-solid.svg"
        label: qsTr("暂停")
        enabledState: root._canPause
        onClicked: {}
    }
    GhostButton {
        x: 1025
        y: 693
        width: 284
        height: 74
        iconSource: "/InstrumentValueIcons/close-outline.svg"
        label: qsTr("取消")
        enabledState: root._canCancel
        onClicked: {
            QGroundControl.showMessageDialog(root, qsTr("取消刷写"),
                qsTr("将终止 STM32CubeProgrammer 进程。目标可能处于半写入状态，取消后必须重新探测再刷写。确认继续？"),
                Dialog.Yes | Dialog.Cancel, function() {
                    FlightFirmwareInstaller.cancel()
                })
        }
    }
}
