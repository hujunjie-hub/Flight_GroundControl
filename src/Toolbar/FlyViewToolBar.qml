import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs

import QGroundControl
import QGroundControl.Controls

/// Flight configuration / parameter-center header bar.
///
/// It keeps the stock Fly view toolbar behavior when not configuring and switches
/// to a dark aerospace-style brand bar while a Flight vehicle configuration view
/// is open. All status values still come from the real vehicle/Flight telemetry;
/// the extra chips only surface connection state and the local wall clock.
Item {
    id:     control
    objectName: "flightConfig_toolbarContent"
    width:  parent.width
    // Reference baseline is a 56 px bar at 100 % UI scale; grows with ScreenTools.
    readonly property real configToolbarHeight: Math.max(56, ScreenTools.defaultFontPixelHeight * 3.3)
    height: control.configuring ? control.configToolbarHeight : ScreenTools.toolbarHeight

    property bool configuring: false
    property bool parameterCenter: false
    signal exitParameterCenter()

    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _linkManager: _activeVehicle ? _activeVehicle.vehicleLinkManager : null
    property bool   _communicationLost: _linkManager ? _linkManager.communicationLost : false
    property color  _mainStatusBGColor: qgcPal.brandingPurple
    property real   _leftRightMargin:   ScreenTools.defaultFontPixelWidth * 0.75

    readonly property bool _connectionLost: control._activeVehicle ? control._communicationLost : false
    readonly property string _connectionText: !control._activeVehicle ? qsTr("未连接")
                                               : control._communicationLost ? qsTr("通信丢失")
                                               : qsTr("已连接")
    readonly property color _connectionColor: !control._activeVehicle ? "#8A9A94"
                                              : control._communicationLost ? "#F06464"
                                              : "#45D39A"
    property string _clockText: ""

    // Reference top-bar status values. They are read from real Vehicle facts; the
    // reference artwork only fixes their position, typography and colour.
    readonly property var _gps: control._activeVehicle ? control._activeVehicle.gps : null
    readonly property var _batteryList: control._activeVehicle ? control._activeVehicle.batteries : null
    readonly property var _battery: control._batteryList && control._batteryList.count > 0
                                    ? control._batteryList.get(0) : null
    readonly property bool _gpsAvailable: !!(control._gps && control._gps.telemetryAvailable)
    readonly property string _gpsFixText: {
        if (!control._gpsAvailable || !control._gps) return qsTr("未定位")
        // GPSFact.json 的 lock 枚举：0 None，1 No Fix，2 2D Lock，3 3D Lock，4 3D DGPS Lock，
        // 5 3D RTK GPS Lock (float)，6 3D RTK GPS Lock (fixed)，7 Static (fixed)。
        // 按枚举值映射，避免字符串对不上时把英文枚举名直接显示给操作员。
        const value = control._gps.lock ? Number(control._gps.lock.rawValue) : NaN
        if (Number.isFinite(value)) {
            switch (value) {
            case 0:
            case 1:             return qsTr("无定位")
            case 2:             return qsTr("2D 定位")
            case 3:             return qsTr("3D 定位")
            case 4:             return qsTr("DGPS")
            case 5:             return qsTr("RTK 浮动解")
            case 6:             return qsTr("RTK 固定解")
            case 7:             return qsTr("静态")
            default:            break
            }
        }
        const lock = control._gps.lock ? control._gps.lock.enumStringValue : ""
        return lock !== "" ? lock : qsTr("未定位")
    }
    readonly property string _gpsCountText: {
        if (!control._gpsAvailable || !control._gps) return qsTr("未上报")
        const count = Number(control._gps.count.rawValue)
        return Number.isFinite(count) && count >= 0 ? String(count) : qsTr("未上报")
    }
    readonly property string _gpsHdopText: {
        if (!control._gpsAvailable || !control._gps) return qsTr("未上报")
        const value = Number(control._gps.hdop.rawValue)
        return Number.isFinite(value) && value >= 0 ? value.toFixed(1) : qsTr("未上报")
    }
    readonly property string _gpsDetailText: control._gpsAvailable
        ? qsTr("%1 颗卫星 · HDOP %2").arg(control._gpsCountText).arg(control._gpsHdopText)
        : qsTr("卫星与 HDOP 未上报")
    readonly property string _batteryPercentText: {
        if (!control._battery) return qsTr("未上报")
        const value = Number(control._battery.percentRemaining.rawValue)
        return Number.isFinite(value) && value >= 0 && value <= 100 ? value.toFixed(0) + " %" : qsTr("未上报")
    }
    readonly property color _batteryColor: {
        if (!control._battery) return "#8A9A94"
        const value = Number(control._battery.percentRemaining.rawValue)
        if (!Number.isFinite(value) || value < 0) return "#8A9A94"
        if (value <= 20) return "#F06464"
        if (value <= 40) return "#F0B94B"
        return "#45D39A"
    }
    readonly property string _stationStatusText: !control._activeVehicle ? qsTr("未连接")
                                               : control._communicationLost ? qsTr("通信丢失")
                                               : qsTr("良好")
    readonly property string _preflightText: {
        const telemetry = control._activeVehicle ? control._activeVehicle.flightTelemetry : null
        if (!telemetry) return qsTr("准备飞行")
        const checks = telemetry.prearmChecks
        if (!checks || checks.length === 0) return qsTr("准备飞行")
        let failed = 0
        let warning = 0
        for (let index = 0; index < checks.length; ++index) {
            switch (Number(checks[index].checkState)) {
            case 2: ++failed; break
            case 3: ++warning; break
            }
        }
        if (failed > 0) return qsTr("飞行前检查未通过")
        if (warning > 0) return qsTr("飞行前检查有警告")
        return qsTr("准备飞行")
    }
    readonly property color _preflightColor: {
        const telemetry = control._activeVehicle ? control._activeVehicle.flightTelemetry : null
        if (!telemetry) return "#8A9A94"
        const checks = telemetry.prearmChecks
        if (!checks || checks.length === 0) return "#8A9A94"
        let failed = 0
        let warning = 0
        for (let index = 0; index < checks.length; ++index) {
            switch (Number(checks[index].checkState)) {
            case 2: ++failed; break
            case 3: ++warning; break
            }
        }
        if (failed > 0) return "#F06464"
        if (warning > 0) return "#F0B94B"
        return "#45D39A"
    }

    function dropMainStatusIndicatorTool() {
        mainStatusIndicator.dropMainStatusIndicator();
    }

    function _refreshClock() {
        control._clockText = Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm:ss")
    }

    Component.onCompleted: _refreshClock()

    Timer {
        interval: 1000
        running:  control.configuring
        repeat:   true
        triggeredOnStart: true
        onTriggered: control._refreshClock()
    }

    QGCPalette { id: qgcPal }

    // Flight configuration backdrop: deep teal gradient with a hairline separator.
    Rectangle {
        anchors.fill: parent
        visible:      control.configuring
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#052B34" }
            GradientStop { position: 0.45; color: "#041E26" }
            GradientStop { position: 1.0; color: "#031A20" }
        }
    }

    // Stock Fly view keeps its purple status gradient behind the vehicle status area.
    Rectangle {
        width:     mainStatusLayout.width
        height:    parent.height
        visible:   !control.configuring
        opacity:   qgcPal.windowTransparent.a
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: control._mainStatusBGColor }
            GradientStop { position: 1.0; color: qgcPal.window }
        }
    }

    Rectangle {
        anchors.left:   parent.left
        anchors.right:  parent.right
        anchors.bottom: parent.bottom
        height:         1
        visible:        control.configuring
        color:          "#0B6873"
    }

    QGCFlickable {
        id: toolbarViewport
        anchors.fill:        parent
        anchors.rightMargin: control.parameterCenter ? returnButton.width + control._leftRightMargin * 2 : 0
        contentWidth:       toolBarLayout.width
        flickableDirection: Flickable.HorizontalFlick

        Row {
            id:         toolBarLayout
            height:     parent.height
            spacing:    0

            Item {
                id:     leftPanel
                width:  leftPanelLayout.implicitWidth
                height: parent.height

                RowLayout {
                    id:         leftPanelLayout
                    height:     parent.height
                    spacing:    ScreenTools.defaultFontPixelWidth * (control.configuring ? 1.1 : 2)

                    RowLayout {
                        id:         mainStatusLayout
                        height:     parent.height
                        spacing:    0

                        QGCToolBarButton {
                            id:                 qgcButton
                            objectName:         "toolbar_qgcLogo"
                            Layout.fillHeight:  true
                            icon.source:        control.configuring ? "/InstrumentValueIcons/drone.svg" : "/res/QGCLogoFull.svg"
                            logo:               !control.configuring
                            onClicked:          mainWindow.showToolSelectDialog()
                        }

                        // Parameter-center lockup only. The generic config pages no longer
                        // carry the marketing brand block; their status strip starts at the
                        // far left so pre-flight, GPS and battery are the first readouts.
                        ColumnLayout {
                            visible:        control.parameterCenter
                            Layout.alignment: Qt.AlignVCenter
                            Layout.leftMargin: ScreenTools.defaultFontPixelWidth * 0.25
                            spacing:        Math.max(0, ScreenTools.defaultFontPixelHeight * 0.05)
                            QGCLabel {
                                objectName: "flightConfig_brandTitle"
                                text:       qsTr("参数中心 3.0")
                                color:      "#EAF7F9"
                                typographyRole: "title"
                                font.weight: ScreenTools.strongFontWeight
                            }
                            QGCLabel {
                                objectName: "flightConfig_brandSubtitle"
                                text:       "PARAMETER CENTER 3.0"
                                color:      "#78AEB8"
                                typographyRole: "micro"
                            }
                        }

                        Rectangle {
                            visible:            control.parameterCenter
                            Layout.preferredWidth:  1
                            Layout.preferredHeight: Math.max(26, ScreenTools.defaultFontPixelHeight * 1.7)
                            Layout.alignment:   Qt.AlignVCenter
                            Layout.leftMargin:  ScreenTools.defaultFontPixelWidth * 0.55
                            Layout.rightMargin: ScreenTools.defaultFontPixelWidth * 0.55
                            color:              "#0D6670"
                        }

                        MainStatusIndicator {
                            id:                 mainStatusIndicator
                            objectName:         "toolbar_mainStatusIndicator"
                            disconnectedStatusColor: qgcPal.brandingPurple
                            visible:            !control.configuring
                            Layout.fillHeight:  true
                        }

                        // Reference-configuration status strip: pre-flight workflow, GPS fix and
                        // battery summary. Every value is read from the active Vehicle facts.
                        RowLayout {
                            id:         configStatusRow
                            objectName: "flightConfig_statusStrip"
                            visible:    control.configuring && !control.parameterCenter
                            Layout.alignment: Qt.AlignVCenter
                            spacing:    ScreenTools.defaultFontPixelWidth * 0.8

                            Rectangle {
                                objectName: "flightConfig_preflightChip"
                                readonly property real horizontalInset: ScreenTools.defaultFontPixelWidth * 0.55
                                implicitWidth:  preflightContent.implicitWidth + 2 * horizontalInset
                                implicitHeight: Math.max(24, ScreenTools.defaultFontPixelHeight * 1.65)
                                radius: height / 2
                                color:  "#0A3531"
                                border.width: 1
                                border.color: Qt.rgba(control._preflightColor.r, control._preflightColor.g,
                                                      control._preflightColor.b, 0.55)
                                RowLayout {
                                    id: preflightContent
                                    anchors.centerIn: parent
                                    spacing: ScreenTools.defaultFontPixelWidth * 0.3
                                    QGCColoredImage {
                                        Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 0.8
                                        Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 0.8
                                        Layout.alignment: Qt.AlignVCenter
                                        source: "/InstrumentValueIcons/checkmark.svg"
                                        color:  control._preflightColor
                                        sourceSize.height: height
                                        fillMode: Image.PreserveAspectFit
                                    }
                                    QGCLabel {
                                        text:  control._preflightText
                                        color: "#E4FFF1"
                                        typographyRole: "caption"
                                        font.weight: ScreenTools.strongFontWeight
                                    }
                                }
                            }

                            QGCLabel {
                                text:  qsTr("飞行前检查")
                                color: "#B7D8DE"
                                typographyRole: "caption"
                            }
                            QGCColoredImage {
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 0.55
                                Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 0.55
                                Layout.alignment: Qt.AlignVCenter
                                source: "/InstrumentValueIcons/cheveron-right.svg"
                                color:  "#5E939D"
                                sourceSize.height: height
                                fillMode: Image.PreserveAspectFit
                            }

                            Rectangle {
                                Layout.preferredWidth:  1
                                Layout.preferredHeight: Math.max(22, ScreenTools.defaultFontPixelHeight * 1.4)
                                Layout.alignment: Qt.AlignVCenter
                                Layout.leftMargin:  ScreenTools.defaultFontPixelWidth * 0.25
                                Layout.rightMargin: ScreenTools.defaultFontPixelWidth * 0.25
                                color: "#0E5A64"
                            }

                            QGCColoredImage {
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 1.15
                                Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.15
                                Layout.alignment: Qt.AlignVCenter
                                source: "/InstrumentValueIcons/target.svg"
                                color:  control._gpsAvailable ? "#19C9D1" : "#7C959D"
                                sourceSize.height: height
                                fillMode: Image.PreserveAspectFit
                            }
                            ColumnLayout {
                                spacing: Math.max(0, ScreenTools.defaultFontPixelHeight * 0.06)
                                QGCLabel {
                                    objectName: "flightConfig_gpsFix"
                                    text:  control._gpsFixText
                                    color: control._gpsAvailable ? "#EDF8FA" : "#8A9A94"
                                    typographyRole: "caption"
                                    font.weight: ScreenTools.strongFontWeight
                                }
                                QGCLabel {
                                    objectName: "flightConfig_gpsDetail"
                                    text:  control._gpsDetailText
                                    color: control._gpsAvailable ? "#6FB9C4" : "#7E959C"
                                    typographyRole: "micro"
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth:  1
                                Layout.preferredHeight: Math.max(22, ScreenTools.defaultFontPixelHeight * 1.4)
                                Layout.alignment: Qt.AlignVCenter
                                Layout.leftMargin:  ScreenTools.defaultFontPixelWidth * 0.25
                                Layout.rightMargin: ScreenTools.defaultFontPixelWidth * 0.25
                                color: "#0E5A64"
                            }

                            QGCColoredImage {
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 1.3
                                Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.3
                                Layout.alignment: Qt.AlignVCenter
                                source: "/InstrumentValueIcons/battery-full.svg"
                                color:  control._batteryColor
                                sourceSize.height: height
                                fillMode: Image.PreserveAspectFit
                            }
                            RowLayout {
                                spacing: ScreenTools.defaultFontPixelWidth * 0.25
                                QGCLabel {
                                    text:  qsTr("电量")
                                    color: "#B7D8DE"
                                    typographyRole: "caption"
                                }
                                QGCLabel {
                                    objectName: "flightConfig_batteryPercent"
                                    text:  control._batteryPercentText
                                    color: control._batteryColor
                                    typographyRole: "caption"
                                    font.weight: ScreenTools.strongFontWeight
                                }
                            }
                        }
                    }

                    QGCButton {
                        id:         disconnectButton
                        text:       qsTr("Disconnect")
                        onClicked:  _activeVehicle.closeVehicle()
                        visible:    _activeVehicle && _communicationLost
                    }

                    FlightModeIndicator {
                        objectName:         "toolbar_flightModeIndicator"
                        Layout.fillHeight:  true
                        visible:            _activeVehicle && !control.configuring
                    }

                    FlyViewToolBarIndicators {
                        visible:           !control.configuring && implicitWidth > 0
                        gpsAndBattery:     true
                        Layout.fillHeight: true
                    }
                }
            }

            Item {
                id:     centerPanel
                // center panel takes up all remaining space in toolbar between left and right panels
                width:  Math.max(0, toolbarViewport.width - (leftPanel.width + rightPanel.width))
                height: parent.height

                RowLayout {
                    id:       parameterNav
                    objectName: "flightConfig_parameterNav"
                    visible:  control.configuring && control.parameterCenter
                    anchors.left:           parent.left
                    anchors.leftMargin:     ScreenTools.defaultFontPixelWidth * 1.2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                ScreenTools.defaultFontPixelWidth * 1.4

                    Repeater {
                        model: [
                            { title: qsTr("参数调优"), icon: "/InstrumentValueIcons/tuning.svg", active: true },
                            { title: qsTr("仿真验证"), icon: "/InstrumentValueIcons/play-outline.svg", active: false },
                            { title: qsTr("参数应用"), icon: "/InstrumentValueIcons/layers.svg", active: false }
                        ]
                        delegate: RowLayout {
                            required property var modelData
                            spacing: ScreenTools.defaultFontPixelWidth * 0.35
                            QGCColoredImage {
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 0.85
                                Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 0.85
                                Layout.alignment: Qt.AlignVCenter
                                source: modelData.icon
                                color:  modelData.active ? "#18DDE2" : "#7F9FA8"
                                sourceSize.height: height
                                fillMode: Image.PreserveAspectFit
                            }
                            QGCLabel {
                                text:  modelData.title
                                color: modelData.active ? "#18DDE2" : "#8FAEB8"
                                typographyRole: "caption"
                                font.weight: modelData.active ? ScreenTools.strongFontWeight : Font.Normal
                            }
                        }
                    }
                }
            }

            Item {
                id:     rightPanel
                width:  Math.max(flyViewIndicators.width, configChips.width)
                height: parent.height

                FlyViewToolBarIndicators {
                    id:     flyViewIndicators
                    anchors.right: parent.right
                    height: parent.height
                    visible: !control.configuring
                }

                RowLayout {
                    id:       configChips
                    objectName: "flightConfig_statusChips"
                    visible:  control.configuring
                    anchors.right:          parent.right
                    anchors.rightMargin:    control.parameterCenter
                                            ? control._leftRightMargin + 104
                                            : ScreenTools.defaultFontPixelWidth * 0.75
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                ScreenTools.defaultFontPixelWidth * 0.8

                    // Ground-station link state (real vehicle link, not a vehicle health claim).
                    Rectangle {
                        objectName: "flightConfig_stationChip"
                        readonly property real horizontalInset: ScreenTools.defaultFontPixelWidth * 0.55
                        readonly property real verticalInset:   ScreenTools.defaultFontPixelHeight * 0.16
                        implicitHeight: stationChipContent.implicitHeight + 2 * verticalInset
                        implicitWidth:  stationChipContent.implicitWidth + 2 * horizontalInset
                        radius:         ScreenTools.defaultFontPixelHeight * 0.24
                        color:          Qt.rgba(control._connectionColor.r, control._connectionColor.g,
                                                control._connectionColor.b, 0.10)
                        border.width:   1
                        border.color:   Qt.rgba(control._connectionColor.r, control._connectionColor.g,
                                                control._connectionColor.b, 0.42)
                        RowLayout {
                            id: stationChipContent
                            anchors.centerIn: parent
                            spacing: ScreenTools.defaultFontPixelWidth * 0.3
                            QGCColoredImage {
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 0.85
                                Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 0.85
                                Layout.alignment: Qt.AlignVCenter
                                source: "/InstrumentValueIcons/cloud.svg"
                                color:  control._connectionColor
                                sourceSize.height: height
                                fillMode: Image.PreserveAspectFit
                            }
                            QGCLabel {
                                visible: !control.parameterCenter
                                text:  qsTr("地面站")
                                color: "#B7D8DE"
                                typographyRole: "caption"
                            }
                            QGCLabel {
                                objectName: "flightConfig_stationState"
                                text:  control._stationStatusText
                                color: control._connectionColor
                                typographyRole: "caption"
                                font.weight: ScreenTools.strongFontWeight
                            }
                        }
                    }

                    // Local wall clock: diagnostic context only.
                    RowLayout {
                        objectName: "flightConfig_clockChip"
                        visible:    !control.parameterCenter
                        spacing:    ScreenTools.defaultFontPixelWidth * 0.4
                        Rectangle {
                            Layout.preferredWidth:  1
                            Layout.preferredHeight: Math.max(20, ScreenTools.defaultFontPixelHeight * 1.3)
                            Layout.alignment: Qt.AlignVCenter
                            color: "#0E5A64"
                        }
                        QGCLabel {
                            text:  control._clockText
                            color: "#BFDCE2"
                            typographyRole: "caption"
                        }
                    }

                    // Parameter-center connection summary (reference top bar right side).
                    RowLayout {
                        objectName: "flightConfig_batteryChip"
                        visible:    control.parameterCenter
                        spacing:    ScreenTools.defaultFontPixelWidth * 0.3
                        Rectangle {
                            Layout.preferredWidth:  1
                            Layout.preferredHeight: Math.max(20, ScreenTools.defaultFontPixelHeight * 1.3)
                            Layout.alignment: Qt.AlignVCenter
                            color: "#0E5A64"
                        }
                        QGCColoredImage {
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 1.15
                            Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.15
                            Layout.alignment: Qt.AlignVCenter
                            source: "/InstrumentValueIcons/battery-full.svg"
                            color:  control._batteryColor
                            sourceSize.height: height
                            fillMode: Image.PreserveAspectFit
                        }
                        QGCLabel {
                            text:  qsTr("电量")
                            color: "#B7D8DE"
                            typographyRole: "caption"
                        }
                        QGCLabel {
                            text:  control._batteryPercentText
                            color: control._batteryColor
                            typographyRole: "caption"
                            font.weight: ScreenTools.strongFontWeight
                        }
                    }

                    RowLayout {
                        objectName: "flightConfig_hdopChip"
                        visible:    control.parameterCenter
                        spacing:    ScreenTools.defaultFontPixelWidth * 0.4
                        Rectangle {
                            Layout.preferredWidth:  1
                            Layout.preferredHeight: Math.max(20, ScreenTools.defaultFontPixelHeight * 1.3)
                            Layout.alignment: Qt.AlignVCenter
                            color: "#0E5A64"
                        }
                        QGCLabel {
                            text:  "HDOP " + control._gpsHdopText
                            color: "#BFDCE2"
                            typographyRole: "caption"
                            font.weight: ScreenTools.strongFontWeight
                        }
                    }

                    // Reference window/notification/settings affordances. They reuse the
                    // existing application actions; they are not decorative stubs.
                    RowLayout {
                        objectName: "flightConfig_toolIcons"
                        spacing:    ScreenTools.defaultFontPixelWidth * 0.55
                        Rectangle {
                            Layout.preferredWidth:  1
                            Layout.preferredHeight: Math.max(20, ScreenTools.defaultFontPixelHeight * 1.3)
                            Layout.alignment: Qt.AlignVCenter
                            Layout.rightMargin: ScreenTools.defaultFontPixelWidth * 0.2
                            color: "#0E5A64"
                        }
                        Item {
                            objectName: "flightConfig_fullscreenButton"
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 1.2
                            Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.2
                            QGCColoredImage {
                                anchors.fill: parent
                                source: "/InstrumentValueIcons/window-open.svg"
                                color: fullscreenMouse.containsMouse ? "#E8FAFC" : "#8FB6BE"
                                sourceSize.height: height
                                fillMode: Image.PreserveAspectFit
                            }
                            MouseArea {
                                id: fullscreenMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (mainWindow.visibility === Window.FullScreen) {
                                        mainWindow.showNormal()
                                    } else {
                                        mainWindow.showFullScreen()
                                    }
                                }
                            }
                        }
                        Item {
                            objectName: "flightConfig_notificationButton"
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 1.2
                            Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.2
                            QGCColoredImage {
                                anchors.fill: parent
                                source: "/InstrumentValueIcons/notifications.svg"
                                color: notificationMouse.containsMouse ? "#E8FAFC" : "#8FB6BE"
                                sourceSize.height: height
                                fillMode: Image.PreserveAspectFit
                            }
                            Rectangle {
                                width:  ScreenTools.defaultFontPixelHeight * 0.32
                                height: width
                                radius: width / 2
                                color:  control._connectionColor
                                anchors.right: parent.right
                                anchors.top: parent.top
                            }
                            MouseArea {
                                id: notificationMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mainStatusIndicator.dropMainStatusIndicator()
                            }
                        }
                        Item {
                            objectName: "flightConfig_settingsButton"
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 1.2
                            Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.2
                            QGCColoredImage {
                                anchors.fill: parent
                                source: "/res/gear-white.svg"
                                color: settingsMouse.containsMouse ? "#E8FAFC" : "#8FB6BE"
                                sourceSize.height: height
                                fillMode: Image.PreserveAspectFit
                            }
                            MouseArea {
                                id: settingsMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mainWindow.showSettingsTool()
                            }
                        }
                    }
                }
            }
        }
    }

    ParameterDownloadProgress {
        anchors.fill: parent
    }

    Rectangle {
        id: returnButton
        objectName: "parameterCenter_returnButton"
        visible: control.parameterCenter
        anchors.right: parent.right
        anchors.rightMargin: control._leftRightMargin
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(94, returnLabel.implicitWidth + 24)
        height: Math.min(parent.height - 12, 36)
        radius: 5
        color: returnMouse.containsMouse ? "#0B5962" : "#07313A"
        border.color: "#17BFC8"
        QGCLabel {
            id: returnLabel
            anchors.centerIn: parent
            text: qsTr("‹  返回设置")
            color: "#E8F4F6"
            font.pointSize: ScreenTools.bodyFontPointSize
            font.weight: ScreenTools.strongFontWeight
        }
        MouseArea {
            id: returnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: control.exitParameterCenter()
        }
    }

}
