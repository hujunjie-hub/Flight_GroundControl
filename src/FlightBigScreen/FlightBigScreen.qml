import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// Flight 无人机地面控制系统 —— 全屏大屏外壳。
///
/// 1672 x 941（16:9）设计画布，铺满窗口使用（与 Fly 视图地图一致）。顶部状态栏、左侧常驻导航、
/// 模块页签只负责页面路由；所有动态数值来自真实 Vehicle / FlightTelemetry。
///
/// 画布保持 941 设计高度，直接按窗口宽高分别缩放铺满（16:10 为 +11% 纵向拉伸），
/// 避免为更高画布重排页面时把页面自身的底部留白放大；比例偏差超过 25% 才退回等比缩放。
/// 侧栏常驻，页面统一使用 BigScreenTheme 的外边距与栏距。
Item {
    id: bigScreen

    objectName: "flightBigScreen_root"

    // 键盘焦点兜底：任何页面/控件没有焦点时，Esc 也能退出大屏返回飞行视图。
    focus: true
    Keys.onEscapePressed: function(event) {
        event.accepted = true
        bigScreen._exitToFlyView()
    }

    property int moduleIndex: 0
    property int pageIndex: 0

    readonly property var modules: [
        {
            key: "overview",
            title: qsTr("总览总控"),
            icon: "/InstrumentValueIcons/dashboard.svg",
            page: "pages/OverviewPage.qml",
            pageTitle: qsTr("总览总控"),
            nav: true,
            tabs: [],
            tabInTopBar: false
        },
        {
            key: "prepare",
            title: qsTr("飞行准备"),
            icon: "/InstrumentValueIcons/drone.svg",
            page: "pages/SensorCalibrationPage.qml",
            pageTitle: qsTr("传感器校准"),
            nav: true,
            tabs: [qsTr("传感器校准"), qsTr("遥控器配置"), qsTr("飞行模式设置"), qsTr("安全设置")],
            // 四个子页共用同一条固定表头：标题与说明是模块级文案，切换页签时文字、
            // 位置、结构都不变化；子页身份由右侧页签高亮与顶栏面包屑表达。
            titleIcon: "/InstrumentValueIcons/layers.svg",
            titleText: qsTr("飞行准备"),
            titleDesc: qsTr("起飞前完成传感器校准、遥控器配置、飞行模式与安全策略设置，确保整机状态就绪。"),
            tabPages: ["pages/SensorCalibrationPage.qml", "pages/RadioPage.qml",
                       "pages/ModesPage.qml", "pages/SafetyPage.qml"],
            tabIcons: ["/InstrumentValueIcons/target.svg", "/InstrumentValueIcons/radio.svg",
                       "/InstrumentValueIcons/airplane.svg", "/InstrumentValueIcons/shield.svg"],
            tabInTopBar: false
        },
        {
            key: "device",
            title: qsTr("设备与数据"),
            icon: "/InstrumentValueIcons/gimbal-1.svg",
            page: "pages/DevicePage.qml",
            pageTitle: qsTr("设备与数据"),
            nav: true,
            tabs: [],
            tabInTopBar: false
        },
        {
            key: "parameters",
            title: qsTr("参数中心"),
            icon: "/InstrumentValueIcons/tuning.svg",
            page: "pages/ParametersPage.qml",
            pageTitle: qsTr("参数中心"),
            nav: true,
            tabs: [],
            tabInTopBar: false
        }
    ]

    readonly property var currentModule: modules[Math.max(0, Math.min(moduleIndex, modules.length - 1))]
    readonly property var currentTabs: currentModule.tabs ? currentModule.tabs : []
    readonly property string currentPageSource: {
        const moduleData = currentModule
        if (moduleData.tabPages && moduleData.tabPages.length > 0) {
            return moduleData.tabPages[Math.max(0, Math.min(pageIndex, moduleData.tabPages.length - 1))]
        }
        return moduleData.page
    }
    readonly property string currentPageTitle: {
        const moduleData = currentModule
        if (moduleData.tabs && moduleData.tabs.length > 0) {
            return moduleData.tabs[Math.max(0, Math.min(pageIndex, moduleData.tabs.length - 1))]
        }
        return moduleData.pageTitle
    }

    /// 带固定模块表头的模块（飞行准备）：表头恒为 54 px，页面区因此始终至少为设计稿的
    /// 1440 × 827（更高的窗口继续向下延伸），页面内部绝对坐标不需要任何缩放。
    readonly property bool hasSectionHeader: currentModule.titleText !== undefined &&
                                             currentModule.titleText !== "" && currentTabs.length > 0
    readonly property bool hasTopBarTabs: currentTabs.length > 0 && currentModule.tabInTopBar === true
    /// 表头文案取模块级配置，切换页签时不变化（子页名由页签高亮与顶栏面包屑表达）。
    readonly property string currentModuleTitleText: currentModule.titleText ? currentModule.titleText : ""
    readonly property string currentModuleDescText: currentModule.titleDesc ? currentModule.titleDesc : ""
    /// The side navigation is persistent: every module keeps the same 232 px rail,
    /// so the page host is always the 1440 px wide area to its right.
    readonly property bool hasSideNav: true
    readonly property bool isOverview: moduleIndex === 0

    // ------------------------------------------------------------ canvas fit
    /// The console fills the window without ever stretching it. The canvas is
    /// always drawn with one uniform scale:
    /// - a window taller than 16:9 keeps the width fill and hands the extra
    ///   height to the page area (up to `maxExtraHeight`), so text, circles and
    ///   the drone artwork stay round;
    /// - a window wider than 16:9 (21:9) falls back to uniform fit with
    ///   background bars, because pages cannot get wider than 1440.
    readonly property real _scaleToWidth: width / BigScreenTheme.designWidth
    readonly property real _requiredCanvasHeight: width > 0
                                                  ? height / _scaleToWidth
                                                  : BigScreenTheme.designHeight
    readonly property real _maxCanvasHeight: BigScreenTheme.designHeight + BigScreenTheme.maxExtraHeight
    readonly property bool fillViewport: _requiredCanvasHeight >= BigScreenTheme.designHeight
                                        && _requiredCanvasHeight <= _maxCanvasHeight
    readonly property real targetCanvasHeight: fillViewport ? _requiredCanvasHeight
                                                            : BigScreenTheme.designHeight
    /// One scale for both axes: the console never stretches.
    readonly property real canvasScaleX: fillViewport
                                         ? _scaleToWidth
                                         : Math.min(_scaleToWidth, height / BigScreenTheme.designHeight)
    readonly property real canvasScaleY: canvasScaleX

    // ------------------------------------------------------------------ data
    readonly property var activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var telemetry: activeVehicle ? activeVehicle.flightTelemetry : null
    readonly property var linkManager: activeVehicle ? activeVehicle.vehicleLinkManager : null
    readonly property bool communicationLost: linkManager ? linkManager.communicationLost : true
    readonly property bool connected: activeVehicle !== null && !communicationLost

    readonly property var _gps: activeVehicle ? activeVehicle.gps : null
    readonly property bool _gpsAvailable: _gps ? _gps.telemetryAvailable : false
    readonly property var _batteries: activeVehicle ? activeVehicle.batteries : null
    readonly property var _battery: (_batteries && _batteries.count > 0) ? _batteries.get(0) : null


    function selectModule(index) {
        if (index < 0 || index >= modules.length) return
        if (moduleIndex === index) return
        moduleIndex = index
        pageIndex = 0
    }

    function selectPage(index) {
        if (index < 0 || index >= currentTabs.length) return
        pageIndex = index
    }

    // ------------------------------------------------------------ link values
    readonly property string linkQualityText: FlightLinkSummary.qualityText
    readonly property string linkRssiText: FlightLinkSummary.rssiText
    readonly property string satelliteText: {
        if (!_gpsAvailable || !_gps) return qsTr("未上报")
        const count = Number(_gps.count.rawValue)
        return (Number.isFinite(count) && count >= 0 && count <= 100)
                ? (count + " " + qsTr("颗")) : qsTr("未上报")
    }
    readonly property string batteryText: {
        if (!_battery) return qsTr("未上报")
        const value = Number(_battery.percentRemaining.rawValue)
        return (Number.isFinite(value) && value >= 0) ? Math.round(value) + "%" : qsTr("未上报")
    }

    // ---- 顶栏状态条（与飞行视图顶部一致）：载具/准备状态、飞行模式、GPS、电量 ----
    readonly property string flightModeText: (activeVehicle && activeVehicle.flightMode !== "")
                                            ? activeVehicle.flightMode : qsTr("未提供")
    readonly property string gpsFixText: {
        if (!_gpsAvailable || !_gps) return qsTr("未定位")
        const lock = _gps.lock ? _gps.lock.enumStringValue : ""
        switch (lock) {
        case "No Lock":
        case "No GPS":      return qsTr("无定位")
        case "2D Lock":     return qsTr("2D 定位")
        case "3D Lock":     return qsTr("3D 定位")
        case "DGPS":        return qsTr("DGPS")
        case "RTK Float":   return qsTr("RTK 浮动解")
        case "RTK Fixed":   return qsTr("RTK 固定解")
        case "Static":      return qsTr("静态")
        default:            return lock !== "" ? lock : qsTr("未定位")
        }
    }
    readonly property string gpsDetailText: {
        if (!_gpsAvailable || !_gps) return qsTr("卫星与 HDOP 未上报")
        const count = Number(_gps.count.rawValue)
        const hdop = Number(_gps.hdop.rawValue)
        const countText = (Number.isFinite(count) && count >= 0 && count <= 100)
                          ? Math.round(count) + qsTr(" 颗卫星") : qsTr("卫星未上报")
        // 固件未提供 DOP 时 GPS_RAW_INT 填 0xFFFF，不能当作真实 HDOP 展示。
        const hdopText = (Number.isFinite(hdop) && hdop > 0 && hdop < 50)
                         ? "HDOP " + hdop.toFixed(1) : qsTr("HDOP 未上报")
        return countText + " · " + hdopText
    }
    readonly property real batteryPercentValue: {
        if (!_battery) return -1
        const value = Number(_battery.percentRemaining.rawValue)
        return (Number.isFinite(value) && value >= 0 && value <= 100) ? value : -1
    }
    readonly property color batteryColor: {
        if (batteryPercentValue < 0) return BigScreenTheme.textWeak
        if (batteryPercentValue <= 20) return BigScreenTheme.red
        if (batteryPercentValue <= 40) return BigScreenTheme.amber
        return BigScreenTheme.green
    }

    // --------------------------------------------------------------- painting
    // 窗口铺满时的底色：画布本身已带顶部辉光与底部光带，这里用同一条纵向渐变承接，
    // 让超宽/超高窗口的等比留白也落在同一场景里，而不是一圈突兀的纯色边框。
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: BigScreenTheme.pageBase }
            GradientStop { position: 0.55; color: BigScreenTheme.pageDeep }
            GradientStop { position: 1.0; color: BigScreenTheme.pageDeep }
        }
    }

    // Absorb pointer and hover events so the Fly-view widgets behind the console never
    // receive them (otherwise their tool tips bleed through the overlay).
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
    }

    Item {
        id: canvas
        objectName: "flightBigScreen_canvas"
        width: BigScreenTheme.designWidth
        // Debug capture renders the design canvas 1:1; normal display (and the
        // `--bigscreen-capture-viewport` screen-adaptation harness) scales to the window.
        property bool captureMode: bigScreen._captureDirectory !== ""
        property bool captureViewportMode: captureMode && bigScreen.captureViewportSize.width > 0
        readonly property bool designCaptureMode: captureMode && !captureViewportMode

        readonly property real effectiveScaleX: designCaptureMode ? 1.0 : bigScreen.canvasScaleX
        readonly property real effectiveScaleY: designCaptureMode ? 1.0 : bigScreen.canvasScaleY
        height: designCaptureMode ? BigScreenTheme.designHeight : bigScreen.targetCanvasHeight
        transform: Scale {
            xScale: canvas.effectiveScaleX
            yScale: canvas.effectiveScaleY
            origin.x: 0
            origin.y: 0
        }
        x: Math.round((bigScreen.width - width * effectiveScaleX) / 2)
        y: Math.round((bigScreen.height - height * effectiveScaleY) / 2)
        clip: true

        Rectangle {
            anchors.fill: parent
            color: BigScreenTheme.pageBase
        }

        // 顶部环境辉光：用主题里的 pageGlow 令牌把顶栏与内容区从纯色底上托起来。
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 360
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Qt.rgba(BigScreenTheme.pageGlow.r, BigScreenTheme.pageGlow.g,
                                   BigScreenTheme.pageGlow.b, 0.65)
                }
                GradientStop {
                    position: 0.45
                    color: Qt.rgba(BigScreenTheme.pageGlow.r, BigScreenTheme.pageGlow.g,
                                   BigScreenTheme.pageGlow.b, 0.18)
                }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        // 底部与霓虹波峰衔接的收纳光带，避免波峰上缘出现硬切边。
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 240
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop {
                    position: 1.0
                    color: Qt.rgba(BigScreenTheme.pageGlow.r, BigScreenTheme.pageGlow.g,
                                   BigScreenTheme.pageGlow.b, 0.30)
                }
            }
        }

        // Bottom neon horizon from the reference artwork. It sits behind the page
        // cards and fills the breathing room below them, so pages without a full
        // bottom row do not end in a flat empty band.
        Image {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 150
            source: "/qmlimages/BigScreen/wave_strip_keyed.png"
            fillMode: Image.Stretch
            smooth: true
            opacity: 0.42
        }

        // ----------------------------------------------------------- top bar
        Item {
            id: topBar
            objectName: "flightBigScreen_topBar"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: BigScreenTheme.topBarHeight

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#082129" }
                    GradientStop { position: 0.42; color: "#04171E" }
                    GradientStop { position: 1.0; color: "#061C24" }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: BigScreenTheme.topBarLine
            }

            // ---- brand lockup
            Rectangle {
                anchors.fill: brandRow
                anchors.margins: -6
                radius: 6
                antialiasing: true
                color: brandMouse.containsMouse ? Qt.rgba(0.06, 0.40, 0.46, 0.35) : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            RowLayout {
                id: brandRow
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: 10

                Image {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 29
                    source: "/qmlimages/BigScreen/brand_logo.png"
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    Layout.alignment: Qt.AlignVCenter
                    text: "Flight"
                    color: BigScreenTheme.textBright
                    typographyRole: "title"
                    font.weight: ScreenTools.strongFontWeight
                }
            }

            // The brand lockup always returns to the overview; the side navigation stays on every module.
            MouseArea {
                id: brandMouse
                objectName: "flightBigScreen_brand"
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: brandRow.width + 14
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: bigScreen.selectModule(0)
            }

            // ---- top status strip (same readouts as the Fly view top bar):
            //      vehicle/pre-flight state, flight mode, GPS fix, battery percentage.
            RowLayout {
                id: statusStrip
                anchors.left: brandRow.right
                anchors.leftMargin: 20
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: 18

                // 飞行模式
                RowLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 8
                    QGCColoredImage {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        Layout.alignment: Qt.AlignVCenter
                        source: "/InstrumentValueIcons/airplane.svg"
                        color: BigScreenTheme.accent
                        sourceSize.height: 18
                        fillMode: Image.PreserveAspectFit
                    }
                    QGCLabel {
                        objectName: "flightBigScreen_flightMode"
                        text: bigScreen.flightModeText
                        color: BigScreenTheme.text
                        typographyRole: "body-emphasis"
                        font.weight: ScreenTools.emphasisFontWeight
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 26
                    color: BigScreenTheme.topBarLine
                }

                // GPS 定位状态 + 卫星数 / HDOP
                RowLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 8
                    QGCColoredImage {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        Layout.alignment: Qt.AlignVCenter
                        source: "/InstrumentValueIcons/target.svg"
                        color: bigScreen._gpsAvailable ? BigScreenTheme.accent : BigScreenTheme.textWeak
                        sourceSize.height: 18
                        fillMode: Image.PreserveAspectFit
                    }
                    ColumnLayout {
                        spacing: 0
                        QGCLabel {
                            text: bigScreen.gpsFixText
                            color: bigScreen._gpsAvailable ? BigScreenTheme.text : BigScreenTheme.textWeak
                            typographyRole: "body-emphasis"
                            font.weight: ScreenTools.emphasisFontWeight
                        }
                        QGCLabel {
                            text: bigScreen.gpsDetailText
                            color: BigScreenTheme.textWeak
                            typographyRole: "micro"
                        }
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 26
                    color: BigScreenTheme.topBarLine
                }

                // 电量：电量图标内部填充宽度按真实百分比，文本同色
                RowLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 8
                    Item {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 14
                        Rectangle {
                            id: batteryOutline
                            width: 24
                            height: 14
                            radius: 3
                            antialiasing: true
                            color: "transparent"
                            border.width: 1
                            border.color: bigScreen.batteryColor
                            Rectangle {
                                x: 2
                                y: 2
                                height: parent.height - 4
                                width: bigScreen.batteryPercentValue >= 0
                                       ? Math.max(0, Math.min(1, bigScreen.batteryPercentValue / 100)) * (parent.width - 4)
                                       : 0
                                radius: 1
                                antialiasing: true
                                color: bigScreen.batteryColor
                                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 200 } }
                            }
                        }
                        Rectangle {
                            x: batteryOutline.width + 1
                            y: 4
                            width: 3
                            height: 6
                            radius: 1
                            antialiasing: true
                            color: bigScreen.batteryColor
                            Behavior on color { ColorAnimation { duration: 200 } }
                        }
                    }
                    QGCLabel {
                        objectName: "flightBigScreen_batteryPercent"
                        text: bigScreen.batteryPercentValue >= 0
                              ? Math.round(bigScreen.batteryPercentValue) + "%" : qsTr("未上报")
                        color: bigScreen.batteryColor
                        typographyRole: "body-emphasis"
                        font.weight: ScreenTools.strongFontWeight
                    }
                }
            }

            // ---- module breadcrumb + top-bar page tabs
            RowLayout {
                id: moduleRow
                anchors.left: statusStrip.right
                anchors.leftMargin: 24
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: 10
                visible: !bigScreen.isOverview

                QGCLabel {
                    Layout.alignment: Qt.AlignVCenter
                    text: bigScreen.currentModule.title
                    color: BigScreenTheme.textBright
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.strongFontWeight
                }

                QGCLabel {
                    Layout.alignment: Qt.AlignVCenter
                    visible: bigScreen.currentTabs.length > 0 && !bigScreen.hasTopBarTabs
                    text: "›"
                    color: BigScreenTheme.textWeak
                    typographyRole: "subtitle"
                }

                QGCLabel {
                    Layout.alignment: Qt.AlignVCenter
                    visible: bigScreen.currentTabs.length > 0 && !bigScreen.hasTopBarTabs
                    text: bigScreen.currentPageTitle
                    color: BigScreenTheme.text
                    typographyRole: "subtitle"
                }

                RowLayout {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.leftMargin: 16
                    spacing: 10
                    visible: bigScreen.hasTopBarTabs

                    Repeater {
                        model: bigScreen.hasTopBarTabs ? bigScreen.currentTabs : []

                        Rectangle {
                            required property string modelData
                            required property int index
                            objectName: "flightBigScreen_topTab_" + index
                            width: Math.max(112, tabLabel.implicitWidth + 58)
                            height: 34
                            radius: 17
                            antialiasing: true
                            color: bigScreen.pageIndex === index ? "#0B4952" : "transparent"
                            Behavior on color { ColorAnimation { duration: 140 } }
                            border.width: 1
                            border.color: bigScreen.pageIndex === index ? BigScreenTheme.borderAccent
                                                                        : Qt.rgba(0.09, 0.32, 0.38, 0.85)
                            Behavior on border.color { ColorAnimation { duration: 140 } }

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 7
                                QGCColoredImage {
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    source: bigScreen.currentModule.tabIcons[index]
                                    color: bigScreen.pageIndex === index ? BigScreenTheme.accentBright
                                                                         : BigScreenTheme.textSecondary
                                    sourceSize.height: 15
                                    fillMode: Image.PreserveAspectFit
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                }
                                QGCLabel {
                                    id: tabLabel
                                    text: modelData
                                    color: bigScreen.pageIndex === index ? BigScreenTheme.textBright : BigScreenTheme.textSecondary
                                    typographyRole: "body"
                                    font.weight: ScreenTools.emphasisFontWeight
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: bigScreen.selectPage(index)
                            }
                        }
                    }
                }
            }

            // ---- right-hand status cluster: connection + link + 常驻「退出」按钮。
            //      大屏是无边框全屏窗口，必须始终提供可见退出入口；Esc 同样退出。
            RowLayout {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: 13

                RowLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 8
                    Rectangle {
                        Layout.preferredWidth: 8
                        Layout.preferredHeight: 8
                        radius: 4
                        antialiasing: true
                        color: bigScreen.connected ? BigScreenTheme.green : BigScreenTheme.red
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                    QGCLabel {
                        text: bigScreen.connected ? qsTr("已连接") : qsTr("未连接")
                        color: BigScreenTheme.text
                        typographyRole: "caption"
                    }
                }

                // 顶部退出入口：只有一个箭头图标（悬停高亮），不画按钮框；Esc 同样退出。
                Item {
                    objectName: "flightBigScreen_exitButton"
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28

                    QGCColoredImage {
                        anchors.fill: parent
                        anchors.margins: 5
                        source: "/InstrumentValueIcons/arrow-simple-left.svg"
                        color: exitMouse.containsMouse ? BigScreenTheme.accentBright
                                                       : BigScreenTheme.textSecondary
                        sourceSize.height: 18
                        fillMode: Image.PreserveAspectFit
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }

                    MouseArea {
                        id: exitMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bigScreen._exitToFlyView()
                    }

                    ToolTip.visible: exitMouse.containsMouse
                    ToolTip.text: qsTr("退出大屏（Esc）")
                }
            }
        }
        // ---------------------------------------------------------- side nav
        Item {
            id: sideNav
            objectName: "flightBigScreen_sideNav"
            anchors.left: parent.left
            anchors.top: topBar.bottom
            anchors.bottom: parent.bottom
            width: BigScreenTheme.navWidthWide
            visible: bigScreen.hasSideNav

            Rectangle {
                anchors.fill: parent
                color: BigScreenTheme.navBase
            }

            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                color: BigScreenTheme.navLine
            }

            // 上半部分：分组标题 + 四个模块入口；下半部分：快捷入口与「关于系统」。
            ColumnLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.topMargin: 14
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                anchors.bottomMargin: 22
                spacing: 6

                QGCLabel {
                    Layout.leftMargin: 10
                    Layout.bottomMargin: 2
                    text: qsTr("导航")
                    color: BigScreenTheme.textWeak
                    typographyRole: "caption"
                }

                Repeater {
                    model: bigScreen.modules

                    Rectangle {
                        id: navItem

                        required property int index
                        required property var modelData
                        readonly property bool active: bigScreen.moduleIndex === index

                        objectName: "flightBigScreen_nav_" + modelData.key
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        radius: BigScreenTheme.smallRadius
                        antialiasing: true
                        color: navItem.active ? BigScreenTheme.stateFill(BigScreenTheme.accent, 0.13)
                                              : navPointer.containsMouse ? BigScreenTheme.panelInner : "transparent"
                        border.width: navItem.active ? 1 : 0
                        border.color: Qt.rgba(0.14, 0.85, 0.88, 0.32)
                        Behavior on color { ColorAnimation { duration: 140 } }

                        // 当前模块的左侧强调条，与页面卡片标题前的强调条同一语言。
                        Rectangle {
                            visible: navItem.active
                            x: 0
                            width: 3
                            height: 22
                            radius: 1.5
                            anchors.verticalCenter: parent.verticalCenter
                            color: BigScreenTheme.accentBright
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 15
                            anchors.rightMargin: 10
                            spacing: 11

                            QGCColoredImage {
                                Layout.preferredWidth: 19
                                Layout.preferredHeight: 19
                                source: navItem.modelData.icon
                                color: navItem.active ? BigScreenTheme.textBright : BigScreenTheme.textSecondary
                                sourceSize.height: 19
                                fillMode: Image.PreserveAspectFit
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }

                            QGCLabel {
                                Layout.fillWidth: true
                                text: navItem.modelData.title
                                color: navItem.active ? BigScreenTheme.textBright : BigScreenTheme.text
                                typographyRole: "subtitle"
                                font.weight: navItem.active ? ScreenTools.strongFontWeight
                                                            : ScreenTools.emphasisFontWeight
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }

                            QGCColoredImage {
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                visible: !navItem.active
                                source: "/InstrumentValueIcons/cheveron-right.svg"
                                color: BigScreenTheme.textWeak
                                sourceSize.height: 12
                                fillMode: Image.PreserveAspectFit
                            }
                        }

                        MouseArea {
                            id: navPointer
                            hoverEnabled: true
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bigScreen.selectModule(navItem.index)
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                QGCLabel {
                    Layout.leftMargin: 10
                    Layout.bottomMargin: 2
                    text: qsTr("快捷入口")
                    color: BigScreenTheme.textWeak
                    typographyRole: "caption"
                }

                // 离开控制台的真实入口：航线规划切到地面站规划视图，飞行视图即退出大屏。
                Repeater {
                    model: [
                        { kind: "plan", icon: "/InstrumentValueIcons/map.svg", label: qsTr("航线规划") },
                        { kind: "fly", icon: "/InstrumentValueIcons/airplane.svg", label: qsTr("飞行视图") }
                    ]

                    Item {
                        id: navQuick

                        required property int index
                        required property var modelData

                        Layout.fillWidth: true
                        Layout.preferredHeight: 38

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            antialiasing: true
                            color: navQuickMouse.containsMouse ? Qt.rgba(0.06, 0.40, 0.46, 0.55) : "transparent"
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 13
                            spacing: 10

                            QGCColoredImage {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                source: navQuick.modelData.icon
                                color: navQuickMouse.containsMouse ? BigScreenTheme.accentBright
                                                                   : BigScreenTheme.textSecondary
                                sourceSize.height: 16
                                fillMode: Image.PreserveAspectFit
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }

                            QGCLabel {
                                text: navQuick.modelData.label
                                color: navQuickMouse.containsMouse ? BigScreenTheme.text
                                                                   : BigScreenTheme.textSecondary
                                typographyRole: "body"
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }
                        }

                        MouseArea {
                            id: navQuickMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (navQuick.modelData.kind === "plan")
                                    bigScreen._openPlanView()
                                else
                                    bigScreen._exitToFlyView()
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.leftMargin: 13
                    Layout.topMargin: 8
                    spacing: 8
                    QGCColoredImage {
                        Layout.preferredWidth: 15
                        Layout.preferredHeight: 15
                        source: "/InstrumentValueIcons/information-outline.svg"
                        color: BigScreenTheme.textWeak
                        sourceSize.height: 15
                        fillMode: Image.PreserveAspectFit
                    }
                    QGCLabel {
                        text: qsTr("关于系统")
                        color: BigScreenTheme.textSecondary
                        typographyRole: "body"
                    }
                }
            }
        }

        // -------------------------------------------------------- module header
        // 飞行准备四个子页共用这一条 54 px 固定表头：左侧模块标题与说明，右侧四个页签。
        // 切换页签只改变页签高亮和页面内容，表头文字、位置、高度全部不动，页面区也
        // 始终至少是完整的设计尺寸 1440 × 827（不再纵向压缩页面内容）。
        Item {
            id: tabRow
            objectName: "flightBigScreen_tabRow"
            anchors.left: bigScreen.hasSideNav ? sideNav.right : parent.left
            anchors.right: parent.right
            anchors.top: topBar.bottom
            height: bigScreen.hasSectionHeader ? BigScreenTheme.moduleHeaderHeight : 0
            visible: height > 0

            // 表头底纹 + 1 px 基线，把表头和下方页面区在视觉上分开。
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0.04, 0.42, 0.50, 0.14) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: BigScreenTheme.borderSoft
            }

            // 左：模块图标 + 模块标题 + 竖分隔线 + 模块说明（文字与位置固定）。
            RowLayout {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: headerTabs.left
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 11

                QGCColoredImage {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    source: bigScreen.currentModule.titleIcon ? bigScreen.currentModule.titleIcon : ""
                    color: BigScreenTheme.accent
                    sourceSize.height: 26
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    Layout.alignment: Qt.AlignVCenter
                    text: bigScreen.currentModuleTitleText
                    color: BigScreenTheme.textBright
                    typographyRole: "title"
                    font.weight: ScreenTools.strongFontWeight
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 22
                    color: BigScreenTheme.divider
                }

                QGCLabel {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                    Layout.maximumWidth: 620
                    text: bigScreen.currentModuleDescText
                    color: BigScreenTheme.textSecondary
                    typographyRole: "body"
                    elide: Text.ElideRight
                }
            }

            // 右侧页签胶囊：四页共用同一条，只切换高亮，位置固定不抖动。
            RowLayout {
                id: headerTabs
                objectName: "flightBigScreen_headerTabs"
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Repeater {
                    model: bigScreen.currentTabs

                    Rectangle {
                        required property string modelData
                        required property int index
                        objectName: "flightBigScreen_titleTab_" + index
                        width: Math.max(158, headerTabContent.implicitWidth + 40)
                        height: 38
                        radius: 7
                        antialiasing: true
                        color: bigScreen.pageIndex !== index && headerTabMouse.containsMouse
                               ? Qt.rgba(0.06, 0.40, 0.46, 0.55) : "transparent"
                        Behavior on color { ColorAnimation { duration: 140 } }
                        border.width: 1
                        border.color: bigScreen.pageIndex === index ? BigScreenTheme.accent
                                                                    : Qt.rgba(0.08, 0.30, 0.36, 0.9)
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            antialiasing: true
                            visible: bigScreen.pageIndex === index
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: BigScreenTheme.navActiveTop }
                                GradientStop { position: 1.0; color: BigScreenTheme.navActiveBottom }
                            }
                        }

                        RowLayout {
                            id: headerTabContent
                            anchors.centerIn: parent
                            spacing: 9
                            QGCColoredImage {
                                Layout.preferredWidth: 17
                                Layout.preferredHeight: 17
                                source: bigScreen.currentModule.tabIcons ? bigScreen.currentModule.tabIcons[index] : ""
                                color: bigScreen.pageIndex === index ? BigScreenTheme.textBright : BigScreenTheme.textSecondary
                                sourceSize.height: 17
                                fillMode: Image.PreserveAspectFit
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }
                            QGCLabel {
                                text: modelData
                                color: bigScreen.pageIndex === index ? BigScreenTheme.textBright : BigScreenTheme.text
                                typographyRole: "body"
                                font.weight: ScreenTools.emphasisFontWeight
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }
                        }

                        MouseArea {
                            id: headerTabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bigScreen.selectPage(index)
                        }
                    }
                }
            }
        }

        // ----------------------------------------------------------- page host
        // 表头恒为 54 px，因此带表头的页面区至少是设计稿的 1440 × 827（无表头的页面至少
        // 1440 × 881），更高的窗口让这里继续向下延伸；页面内部绝对坐标等比落位，
        // 不再做任何纵向压缩。
        Loader {
            id: pageLoader
            objectName: "flightBigScreen_pageLoader"
            anchors.left: bigScreen.hasSideNav ? sideNav.right : parent.left
            anchors.right: parent.right
            anchors.top: tabRow.bottom
            anchors.bottom: parent.bottom
            asynchronous: false
            source: Qt.resolvedUrl(bigScreen.currentPageSource)

            onLoaded: {
                if (item) {
                    item.moduleIndex = bigScreen.moduleIndex
                    item.pageIndex = bigScreen.pageIndex
                }
                pageFadeIn.restart()
            }
        }

        // 页面切换时轻微淡入，避免硬切造成的闪烁；不影响加载守卫与截图（截图在 250 ms 后）。
        NumberAnimation {
            id: pageFadeIn
            target: pageLoader
            property: "opacity"
            from: 0
            to: 1
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    function _hdopText() {
        if (!_gpsAvailable || !_gps) return qsTr("未上报")
        const value = Number(_gps.hdop.rawValue)
        return Number.isFinite(value) && value >= 0 ? value.toFixed(1) : qsTr("未上报")
    }

    /// 退出大屏控制台并回到飞行视图（顶部「退出」按钮与 Esc 共用）。
    function _exitToFlyView() {
        if (FlightConsoleBridge.appWindow)
            FlightConsoleBridge.appWindow.showFlyView()
    }

    /// 打开地面站的航线规划视图。控制台覆盖在主窗口内容之上，必须先退出控制台，
    /// 否则规划视图会被大屏遮住。
    function _openPlanView() {
        const appWindow = FlightConsoleBridge.appWindow
        if (!appWindow)
            return
        appWindow.showFlyView()
        appWindow.showPlanView()
    }

    Shortcut {
        sequence: "Escape"
        onActivated: bigScreen._exitToFlyView()
    }

    // -------------------------------------------------- offscreen page capture
    /// `--bigscreen-capture <dir>` renders every module page at 1672x941 and exits.
    /// Used by the local visual-regression harness; has no effect in normal runs.
    property string _captureDirectory: ""
    property int _captureModule: 0
    property int _capturePage: 0
    property var _captureList: []
    property int _captureCursor: 0
    property int _captureWaitTicks: 0

    function _captureNames() {
        return ["overview", "sensors_gyro", "sensors_accel", "sensors_mag", "sensors_baro",
                "radio", "modes", "safety", "device", "parameters"]
    }

    function _capturePages() {
        // Sensor calibration is one page with four variants; capture all four.
        const result = [
            { module: 0, page: 0, sensor: -1 },
            { module: 1, page: 0, sensor: 0 },
            { module: 1, page: 0, sensor: 1 },
            { module: 1, page: 0, sensor: 2 },
            { module: 1, page: 0, sensor: 3 }
        ]
        for (let pageIdx = 1; pageIdx < 4; ++pageIdx) {
            result.push({ module: 1, page: pageIdx, sensor: -1 })
        }
        for (let moduleIdx = 2; moduleIdx < modules.length; ++moduleIdx) {
            const moduleData = modules[moduleIdx]
            const pageCount = moduleData.tabPages && moduleData.tabPages.length > 0
                              ? moduleData.tabPages.length : 1
            for (let pageIdx = 0; pageIdx < pageCount; ++pageIdx) {
                result.push({ module: moduleIdx, page: pageIdx, sensor: -1 })
            }
        }
        return result
    }

    function _startCaptureIfRequested() {
        const args = Qt.application.arguments
        for (let index = 0; index < args.length; ++index) {
            const arg = args[index]
            let directory = ""
            if (arg.indexOf("--bigscreen-capture=") === 0) {
                directory = arg.substring("--bigscreen-capture=".length)
            } else if (arg === "--bigscreen-capture" && index + 1 < args.length) {
                directory = args[index + 1]
            }
            if (directory !== "") {
                _captureDirectory = directory.replace(/\\/g, "/")
                _captureList = _capturePages()
                _captureCursor = 0
                captureWaitTimer.start()
                return
            }
        }
    }

    function _captureStep() {
        if (_captureCursor >= _captureList.length) {
            captureFinishTimer.start()
            return
        }
        const entry = _captureList[_captureCursor]
        _captureModule = entry.module
        _capturePage = entry.page
        _captureRetryTicks = 0
        moduleIndex = entry.module
        pageIndex = entry.page
        if (entry.sensor !== undefined && entry.sensor >= 0) {
            sensorCaptureIndex = entry.sensor
        }
        captureDelayTimer.restart()
    }

    /// Sensor variant requested by the capture harness (-1 = keep page default).
    property int sensorCaptureIndex: -1

    /// Optional `--bigscreen-capture-viewport WxH`: render the whole console (including
    /// the letterbox background) at an explicit logical viewport size instead of the
    /// 1672x941 design canvas. Used by the local screen-adaptation harness.
    readonly property var captureViewportSize: {
        const args = Qt.application.arguments
        for (let index = 0; index < args.length; ++index) {
            let value = ""
            if (args[index].indexOf("--bigscreen-capture-viewport=") === 0) {
                value = args[index].substring("--bigscreen-capture-viewport=".length)
            } else if (args[index] === "--bigscreen-capture-viewport" && index + 1 < args.length) {
                value = args[index + 1]
            }
            if (value !== "") {
                const parts = value.split("x")
                if (parts.length === 2) {
                    const viewportWidth = Number(parts[0])
                    const viewportHeight = Number(parts[1])
                    if (Number.isFinite(viewportWidth) && Number.isFinite(viewportHeight) &&
                            viewportWidth > 0 && viewportHeight > 0) {
                        return Qt.size(Math.round(viewportWidth), Math.round(viewportHeight))
                    }
                }
            }
        }
        return Qt.size(0, 0)
    }

    function _captureCurrentPage() {
        if (sensorCaptureIndex >= 0 && pageLoader.item &&
            pageLoader.item.sensorIndex !== undefined) {
            pageLoader.item.sensorIndex = sensorCaptureIndex
        }
        // Switching the sensor variant re-lays out its cards; grab only once the layouts
        // have polished, so the PNG shows the settled frame an operator actually sees.
        capturePolishTimer.restart()
    }

    /// Expected page object for the current capture slot. Guards against a slow page
    /// load or a sensor-variant switch saving the previous page under the next name.
    function _capturePageObjectName(index) {
        const names = _captureNames()
        if (index < 0 || index >= names.length)
            return ""
        const name = names[index]
        return name.indexOf("sensors_") === 0 ? "bigScreen_sensorsPage"
                                              : ("bigScreen_" + name + "Page")
    }

    property int _captureRetryTicks: 0

    function _capturePageReady() {
        const item = pageLoader.item
        if (!item)
            return false
        const expected = _capturePageObjectName(_captureCursor)
        if (expected !== "" && item.objectName !== expected)
            return false
        if (sensorCaptureIndex >= 0 && item.sensorIndex !== undefined
                && item.sensorIndex !== sensorCaptureIndex) {
            return false
        }
        return true
    }

    function _grabCurrentPage() {
        // Wait for the requested page (and sensor variant) to actually be on screen.
        // Without this check a slow load could save the previous page under the next
        // capture name; 3 s is a hard stop so a genuinely broken page still yields a PNG.
        if (!_capturePageReady() && _captureRetryTicks < 25) {
            _captureRetryTicks++
            captureRetryTimer.restart()
            return
        }
        _captureRetryTicks = 0
        const names = _captureNames()
        const viewport = captureViewportSize
        const suffix = viewport.width > 0 ? ("_" + viewport.width + "x" + viewport.height) : ""
        const path = _captureDirectory + "/" + (_captureCursor < names.length ? names[_captureCursor]
                                                                            : ("page" + _captureCursor)) + suffix + ".png"
        if (viewport.width > 0) {
            bigScreen.grabToImage(function(result) {
                result.saveToFile("file:///" + path)
                _captureCursor++
                _captureStep()
            }, Qt.size(viewport.width, viewport.height))
        } else {
            canvas.grabToImage(function(result) {
                result.saveToFile("file:///" + path)
                _captureCursor++
                _captureStep()
            }, Qt.size(BigScreenTheme.designWidth, BigScreenTheme.designHeight))
        }
    }

    Timer {
        id: captureWaitTimer
        interval: 500
        repeat: true
        onTriggered: {
            bigScreen._captureWaitTicks++
            const vehicleReady = bigScreen.activeVehicle !== null
            if (vehicleReady || bigScreen._captureWaitTicks > 40) {
                if (vehicleReady && bigScreen._captureWaitTicks < 6) {
                    return
                }
                captureWaitTimer.stop()
                captureSettleTimer.start()
            }
        }
    }

    Timer {
        id: captureSettleTimer
        interval: 3000
        repeat: false
        onTriggered: bigScreen._captureStep()
    }

    Timer {
        id: captureDelayTimer
        interval: 420
        repeat: false
        onTriggered: bigScreen._captureCurrentPage()
    }

    Timer {
        id: capturePolishTimer
        interval: 250
        repeat: false
        onTriggered: bigScreen._grabCurrentPage()
    }

    Timer {
        id: captureRetryTimer
        interval: 120
        repeat: false
        onTriggered: bigScreen._grabCurrentPage()
    }

    Timer {
        id: captureFinishTimer
        interval: 300
        repeat: false
        onTriggered: Qt.quit()
    }

    Component.onCompleted: {
        // 暴露给页面级二级导航（例如系统维护左栏）做真实页面切换。
        FlightConsoleBridge.bigScreen = bigScreen
        forceActiveFocus()
        _startCaptureIfRequested()
    }
}
