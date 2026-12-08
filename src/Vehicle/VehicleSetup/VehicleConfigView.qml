import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Rectangle {
    id:             vehicleConfigView
    objectName:     "vehicleConfig_root"
    color:          _flightLayout ? "#031A20" : qgcPal.window
    z:      QGroundControl.zOrderTopMost

    // This need to block click event leakage to underlying map.
    DeadMouseArea {
        anchors.fill: parent
    }

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    readonly property real      _defaultTextHeight: ScreenTools.defaultFontPixelHeight
    readonly property real      _defaultTextWidth:  ScreenTools.defaultFontPixelWidth
    readonly property real      _horizontalMargin:  _defaultTextWidth / 2
    readonly property real      _verticalMargin:    _defaultTextHeight / 2
    readonly property real      _buttonWidth:       _defaultTextWidth * 18
    readonly property real      _flightSidebarWidth: Math.max(160, Math.min(240, _defaultTextWidth * 16))
    readonly property real      _flightSidebarTopInset: Math.max(18, _defaultTextHeight * 1.8)
    readonly property real      _flightSidebarHorizontalInset: Math.max(8, _defaultTextWidth * 0.8)
    readonly property real      _flightSidebarBottomInset: Math.max(7, _defaultTextHeight * 0.7)
    readonly property real      _flightSidebarSpacing: Math.max(8, _defaultTextHeight * 0.8)
    readonly property real      _flightSidebarButtonSpacing: Math.max(7, _defaultTextHeight * 0.7)
    readonly property real      _flightSidebarSectionPadding: Math.max(8, _defaultTextHeight * 0.8)
    readonly property real      _flightSidebarSectionLeftPadding: Math.max(28, _defaultTextWidth * 2.8)
    readonly property real      _flightSidebarDividerInset: Math.max(4, _defaultTextWidth * 0.4)
    readonly property string    _armedVehicleText:  qsTr("This operation cannot be performed while the vehicle is armed.")

    property var    _activeVehicle:                 QGroundControl.multiVehicleManager.activeVehicle
    property bool   _vehicleArmed:                  _activeVehicle ? _activeVehicle.armed : false
    property string _messagePanelText:              qsTr("missing message panel text")
    property bool   _fullParameterVehicleAvailable: _activeVehicle && QGroundControl.multiVehicleManager.parameterReadyVehicleAvailable && !_activeVehicle.parameterManager.missingParameters
    readonly property bool _flightLayout: _activeVehicle && _activeVehicle.supports.flightConfigurationLayout
    readonly property bool _flightNavigation: _flightLayout && _fullParameterVehicleAvailable
    readonly property bool _parameterCenterFullPage: _flightLayout && _selectedSpecial === "parameters"
    readonly property bool _flightRebootAvailable: _flightLayout && !_activeVehicle.armed &&
                                                   !_activeVehicle.flying && !_activeVehicle.vehicleLinkManager.communicationLost
    property var    _corePlugin:                    QGroundControl.corePlugin

    // Tree view state
    property int    _selectedComponentIndex: -1     // -1 = summary or special button
    property int    _selectedSectionIndex:   -1
    property string _selectedSpecial:        ""     // "summary", "parameters", "firmware", "opticalflow"
    property bool   _showingPrereqMessage:   false  // Panel area shows prerequisite message instead of selected component
    property var    _expandedComponents:     ({})
    property int    _expandedRevision:       0
    property string _searchQuery:            ""

    function _setExpanded(compIndex, value) {
        _expandedComponents[compIndex] = value
        _expandedRevision++
    }

    function _isExpanded(compIndex) {
        void _expandedRevision
        return !!_expandedComponents[compIndex]
    }

    /// Translated display name for a section ID. JSON-driven components translate via the JSON
    /// filename context; hand-coded components provide sectionDisplayName().
    function _sectionDisplayName(component, sectionId) {
        let context = _translationContext(component)
        if (context) {
            return qsTranslate(context, sectionId)
        }
        if (component && typeof component.sectionDisplayName === "function") {
            return component.sectionDisplayName(sectionId)
        }
        return sectionId
    }

    /// Get the section ID for a sidebar entry.
    function _sectionId(compIndex, sectionIndex) {
        if (sectionIndex < 0 || !_fullParameterVehicleAvailable) return ""
        var components = _activeVehicle.autopilotPlugin.vehicleComponents
        if (compIndex < 0 || compIndex >= components.length) return ""
        var secs = components[compIndex].sectionIds
        if (sectionIndex < secs.length) return secs[sectionIndex]
        return ""
    }

    /// Extract the translation context (JSON filename) from a component.
    function _translationContext(component) {
        if (!component || !component.vehicleConfigJson) return ""
        var path = component.vehicleConfigJson.toString()
        var slash = path.lastIndexOf("/")
        return slash >= 0 ? path.substring(slash + 1) : path
    }

    function _componentMatchesSearch(component) {
        if (_searchQuery.trim() === "") return true
        var query = _searchQuery.toLowerCase().trim()
        if (component.name.toLowerCase().indexOf(query) !== -1) return true
        var context = _translationContext(component)
        var secs = component.sectionIds
        if (secs) {
            for (var i = 0; i < secs.length; i++) {
                if (secs[i].toLowerCase().indexOf(query) !== -1) return true
                let displayName = _sectionDisplayName(component, secs[i])
                if (displayName !== secs[i] && displayName.toLowerCase().indexOf(query) !== -1) {
                    return true
                }
            }
        }
        var keywords = component.sectionKeywords
        if (keywords) {
            for (var key in keywords) {
                var terms = keywords[key]
                for (var j = 0; j < terms.length; j++) {
                    if (terms[j].toLowerCase().indexOf(query) !== -1) return true
                    if (context && qsTranslate(context, terms[j]).toLowerCase().indexOf(query) !== -1) return true
                }
            }
        }
        return false
    }

    function _sectionMatchesSearch(component, sectionId) {
        if (_searchQuery.trim() === "") return true
        var query = _searchQuery.toLowerCase().trim()
        if (sectionId.toLowerCase().indexOf(query) !== -1) return true
        var context = _translationContext(component)
        let displayName = _sectionDisplayName(component, sectionId)
        if (displayName !== sectionId && displayName.toLowerCase().indexOf(query) !== -1) {
            return true
        }
        var keywords = component.sectionKeywords
        if (keywords && keywords[sectionId]) {
            var terms = keywords[sectionId]
            for (var i = 0; i < terms.length; i++) {
                if (terms[i].toLowerCase().indexOf(query) !== -1) return true
                if (context && qsTranslate(context, terms[i]).toLowerCase().indexOf(query) !== -1) return true
            }
        }
        return false
    }

    function _componentVisible(component) {
        if (!component || component.setupSource.toString() === "") {
            return false
        }
        return _searchQuery.trim() === "" || _componentMatchesSearch(component)
    }

    function _anyComponentVisible() {
        if (!_fullParameterVehicleAvailable) {
            return false
        }
        return _activeVehicle.autopilotPlugin.vehicleComponents.some(_componentVisible)
    }

    function showSummaryPanel() {
        if (mainWindow.allowViewSwitch()) {
            _showSummaryPanel()
        }
    }

    function _showSummaryPanel() {
        _selectedSpecial = "summary"
        _selectedComponentIndex = -1
        _selectedSectionIndex = -1
        if (_fullParameterVehicleAvailable) {
            if (_activeVehicle.autopilotPlugin.vehicleComponents.length === 0) {
                panelLoader.setSourceComponent(noComponentsVehicleSummaryComponent)
            } else {
                panelLoader.setSource("qrc:/qml/QGroundControl/VehicleSetup/VehicleSummary.qml")
            }
        } else if (QGroundControl.multiVehicleManager.parameterReadyVehicleAvailable) {
            panelLoader.setSourceComponent(missingParametersVehicleSummaryComponent)
        } else {
            panelLoader.setSourceComponent(disconnectedVehicleAndParamsSummaryComponent)
        }
    }

    function showPanel(specialName, qmlSource) {
        if (mainWindow.allowViewSwitch()) {
            _selectedSpecial = specialName
            _selectedComponentIndex = -1
            _selectedSectionIndex = -1
            panelLoader.setSource(qmlSource)
        }
    }

    function _navigateToComponent(compIndex, sectionIndex) {
        if (!mainWindow.allowViewSwitch()) return
        if (!_fullParameterVehicleAvailable) return

        var components = _activeVehicle.autopilotPlugin.vehicleComponents
        if (compIndex < 0 || compIndex >= components.length) return
        var vehicleComponent = components[compIndex]

        _selectedSpecial = ""

        // If component opts in and root was clicked, auto-select first section
        if (sectionIndex < 0 && vehicleComponent.showFirstSectionOnRootClick && vehicleComponent.sectionIds.length > 0) {
            sectionIndex = 0
        }
        _selectedSectionIndex = sectionIndex

        var autopilotPlugin = _activeVehicle.autopilotPlugin
        var prereq = autopilotPlugin.prerequisiteSetup(vehicleComponent)
        if (prereq !== "") {
            // Selection state still updates so the tree expands and highlights
            // normally; only the panel area shows the prerequisite message
            _selectedComponentIndex = compIndex
            _showingPrereqMessage = true
            _messagePanelText = qsTr("%1 setup must be completed prior to %2 setup.").arg(prereq).arg(vehicleComponent.name)
            panelLoader.setSourceComponent(messagePanelComponent)
            return
        }

        if (_selectedComponentIndex !== compIndex || _showingPrereqMessage) {
            _selectedComponentIndex = compIndex
            _showingPrereqMessage = false
            panelLoader.setSource(vehicleComponent.setupSource, vehicleComponent)
        }

        // Apply section filter
        if (panelLoader.item && typeof panelLoader.item.sectionIdFilter !== "undefined") {
            panelLoader.item.sectionIdFilter = _sectionId(compIndex, sectionIndex)
        }
    }

    function showParametersPanel() {
        if (mainWindow.allowViewSwitch()) {
            _selectedSpecial = "parameters"
            _selectedComponentIndex = -1
            _selectedSectionIndex = -1
            if (_fullParameterVehicleAvailable) {
                if (_flightLayout) {
                    panelLoader.setSource("qrc:/qml/QGroundControl/FlightBigScreen/pages/ParametersPage.qml")
                } else {
                    panelLoader.setSourceComponent(standardParametersComponent)
                }
            } else {
                // Keep the entry reachable while the link is still downloading
                // parameters, when the vehicle is disconnected, or when the
                // operator skipped the download in flight.  Losing the whole
                // entry made the feature look missing instead of pending.
                panelLoader.setSourceComponent(parametersUnavailableComponent)
            }
        }
    }

    function showVehicleComponentPanel(vehicleComponent) {
        if (!mainWindow.allowViewSwitch()) return
        if (!_fullParameterVehicleAvailable) return

        var components = _activeVehicle.autopilotPlugin.vehicleComponents
        for (var i = 0; i < components.length; i++) {
            if (components[i] === vehicleComponent) {
                _navigateToComponent(i, -1)
                return
            }
        }
    }

    function _showInitialPanel() {
        if (_flightNavigation) {
            _navigateToComponent(0, -1)
        } else {
            _showSummaryPanel()
        }
    }

    Component.onCompleted: _showInitialPanel()

    Connections {
        target: QGroundControl.corePlugin
        function onShowAdvancedUIChanged(showAdvancedUI) {
            if (!showAdvancedUI && _selectedSpecial !== "parameters") {
                _showSummaryPanel()
            }
        }
    }

    Connections {
        target: QGroundControl.multiVehicleManager
        function onParameterReadyVehicleAvailableChanged(parametersReady) {
            if (_selectedSpecial === "parameters") {
                showParametersPanel()
            } else if (_selectedSpecial !== "firmware" && _selectedSpecial !== "flightFirmware") {
                _showInitialPanel()
            }
        }
    }

    Connections {
        target: panelLoader
        function onLoaded() {
            if (panelLoader.item && typeof panelLoader.item.sectionIdFilter !== "undefined") {
                panelLoader.item.sectionIdFilter = _sectionId(_selectedComponentIndex, _selectedSectionIndex)
            }
        }
    }

    Component {
        id: noComponentsVehicleSummaryComponent
        Rectangle {
            color: qgcPal.windowShade
            QGCLabel {
                anchors.margins:        _defaultTextWidth * 2
                anchors.fill:           parent
                verticalAlignment:      Text.AlignVCenter
                horizontalAlignment:    Text.AlignHCenter
                wrapMode:               Text.WordWrap
                font.pointSize:         ScreenTools.subtitleFontPointSize
                text:                   qsTr("%1 does not currently support configuration of your vehicle. ").arg(QGroundControl.appName) +
                                        "If your vehicle is already configured you can still Fly."
            }
        }
    }

    Component {
        id: disconnectedVehicleAndParamsSummaryComponent
        Rectangle {
            id: disconnectedRect
            color: qgcPal.windowShade
            Column {
                anchors.centerIn:   parent
                spacing:            ScreenTools.defaultFontPixelHeight
                QGCLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width:              disconnectedRect.width - _defaultTextWidth * 4
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode:           Text.WordWrap
                    font.pointSize:     ScreenTools.titleFontPointSize
                    text:               !_activeVehicle
                                            ? qsTr("Vehicle configuration pages will display after you connect your vehicle and parameters have been downloaded.")
                                            : (_activeVehicle.parameterManager.parameterDownloadSkipped
                                                ? qsTr("Parameter download was skipped because the vehicle is flying. Configuration pages will be available after parameters are downloaded.")
                                                : qsTr("Waiting for vehicle parameters to download…"))
                }
                QGCButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text:       qsTr("Download Parameters")
                    visible:    _activeVehicle && _activeVehicle.parameterManager.parameterDownloadSkipped
                    enabled:    _activeVehicle && _activeVehicle.parameterManager.parameterDownloadSkipped && _activeVehicle.parameterManager.loadProgress === 0
                    onClicked:  _activeVehicle.parameterManager.refreshAllParameters()
                }
            }
        }
    }

    Component {
        id: missingParametersVehicleSummaryComponent

        Rectangle {
            color: qgcPal.windowShade

            QGCLabel {
                anchors.margins:        _defaultTextWidth * 2
                anchors.fill:           parent
                verticalAlignment:      Text.AlignVCenter
                horizontalAlignment:    Text.AlignHCenter
                wrapMode:               Text.WordWrap
                font.pointSize:         ScreenTools.subtitleFontPointSize
                text:                   qsTr("Vehicle did not return the full parameter list. ") +
                                        qsTr("As a result, the configuration pages are not available.")
            }
        }
    }

    Component {
        id: standardParametersComponent

        ParameterEditor { }
    }

    Component {
        id: parametersUnavailableComponent

        Rectangle {
            objectName: "vehicleConfig_parametersUnavailable"
            color:      qgcPal.windowShade

            ColumnLayout {
                anchors.centerIn:   parent
                width:              Math.min(parent.width - _defaultTextWidth * 2,
                                            _defaultTextWidth * 36)
                spacing:            ScreenTools.defaultFontPixelHeight

                QGCLabel {
                    Layout.fillWidth:   true
                    wrapMode:           Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    font.pointSize:     ScreenTools.subtitleFontPointSize
                    text: {
                        if (!_activeVehicle) {
                            return qsTr("参数页已保留。连接载具后会自动下载参数，也可以在这里手动重新下载。")
                        }
                        if (!QGroundControl.multiVehicleManager.parameterReadyVehicleAvailable) {
                            return _activeVehicle.parameterManager.parameterDownloadSkipped
                                    ? qsTr("飞行中跳过了参数下载。降落后点击“下载参数”即可在线调参。")
                                    : qsTr("正在等待载具返回参数列表…")
                        }
                        return qsTr("载具返回的参数列表不完整。点击“下载参数”重试。")
                    }
                }

                QGCButton {
                    Layout.alignment:   Qt.AlignHCenter
                    text:               qsTr("下载参数")
                    visible:            _activeVehicle !== null
                    enabled:            _activeVehicle !== null &&
                                        _activeVehicle.parameterManager.loadProgress === 0
                    onClicked: {
                        if (_activeVehicle) {
                            _activeVehicle.parameterManager.refreshAllParameters()
                        }
                    }
                }
            }
        }
    }

    Component {
        id: messagePanelComponent

        Item {
            objectName: "vehicleConfig_messagePanel"

            QGCLabel {
                anchors.margins:        _defaultTextWidth * 2
                anchors.fill:           parent
                verticalAlignment:      Text.AlignVCenter
                horizontalAlignment:    Text.AlignHCenter
                wrapMode:               Text.WordWrap
                font.pointSize:         ScreenTools.subtitleFontPointSize
                text:                   _messagePanelText
            }
        }
    }

    Rectangle {
        id:               flightSidebarBackdrop
        anchors.left:     parent.left
        anchors.top:      parent.top
        anchors.bottom:   parent.bottom
        width:            leftPanel.x + leftPanel.width + _flightSidebarDividerInset
        color:            _flightLayout ? "#061F27" : "#253330"
        visible:          _flightLayout && !_parameterCenterFullPage

        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#041A21" }
            GradientStop { position: 0.7; color: "#06232B" }
            GradientStop { position: 1.0; color: "#07272F" }
        }

        // Static circuit-like texture keeps the navigation rail from reading as a flat block.
        Canvas {
            anchors.fill: parent
            visible:      vehicleConfigView._flightLayout
            opacity:      0.55
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                if (!ctx) return
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = "rgba(18, 168, 182, 0.10)"
                ctx.lineWidth = 1
                const step = Math.max(28, ScreenTools.defaultFontPixelHeight * 1.6)
                for (let y = step; y < height; y += step) {
                    ctx.beginPath()
                    ctx.moveTo(0, y)
                    ctx.lineTo(width, y)
                    ctx.stroke()
                }
                const diagonal = Math.max(24, ScreenTools.defaultFontPixelWidth * 3)
                for (let x = -height; x < width + height; x += diagonal * 2) {
                    ctx.beginPath()
                    ctx.moveTo(x, 0)
                    ctx.lineTo(x + height * 0.45, height)
                    ctx.stroke()
                }
                const glow = ctx.createLinearGradient(0, 0, 0, height)
                glow.addColorStop(0, "rgba(18, 186, 198, 0.10)")
                glow.addColorStop(0.35, "rgba(18, 186, 198, 0.02)")
                glow.addColorStop(1, "rgba(18, 186, 198, 0.06)")
                ctx.fillStyle = glow
                ctx.fillRect(0, 0, width, height)
            }
        }
    }

    ColumnLayout {
        id:                 leftPanel
        objectName:         "vehicleConfig_flightSidebar"
        visible:            !_parameterCenterFullPage
        width:              _flightLayout ? _flightSidebarWidth :
                                Math.max(buttonColumn.implicitWidth + _horizontalMargin, _defaultTextWidth * 22)
        anchors.topMargin:  _flightLayout ? _flightSidebarTopInset : _verticalMargin
        anchors.top:        parent.top
        anchors.bottom:     parent.bottom
        anchors.leftMargin: _flightLayout ? _flightSidebarHorizontalInset : _horizontalMargin
        anchors.left:       parent.left
        anchors.bottomMargin: _flightLayout ? _flightSidebarBottomInset : 0
        spacing:            _flightLayout ? _flightSidebarSpacing : _verticalMargin / 2

        QGCTextField {
            id:                 searchField
            objectName:         "vehicleConfig_searchField"
            Layout.fillWidth:   true
            placeholderText:    qsTr("Search configuration...")
            visible:            _fullParameterVehicleAvailable && !_flightNavigation

            onTextChanged: {
                vehicleConfigView._searchQuery = text
            }
        }

        QGCFlickable {
            objectName:         "vehicleConfig_sidebarFlickable"
            Layout.fillWidth:   true
            Layout.fillHeight:  true
            contentHeight:      buttonColumn.height + _verticalMargin
            flickableDirection:  Flickable.VerticalFlick
            clip:               true

            ColumnLayout {
                id:         buttonColumn
                width:      parent.width
                spacing:    _flightLayout ? _flightSidebarButtonSpacing : 0

                // Summary button
                ConfigButton {
                    flightStyle: _flightLayout
                    id:                 summaryButton
                    objectName:         "vehicleConfig_summary"
                    icon.source:        "/qmlimages/VehicleSummaryIcon.png"
                    checked:            vehicleConfigView._selectedSpecial === "summary"
                    text:               qsTr("Summary")
                    Layout.fillWidth:   true
                    visible:            !_flightNavigation && vehicleConfigView._searchQuery.trim() === ""

                    onClicked: showSummaryPanel()
                }

                // When the component group is empty only this divider shows, not the second one
                SidebarDivider {
                    objectName: "vehicleConfig_summaryDivider"
                    visible:    summaryButton.visible &&
                                (vehicleConfigView._anyComponentVisible() || opticalFlowButton.visible ||
                                 parametersButton.visible || firmwareButton.visible || flightFirmwareButton.visible)
                }

                // Vehicle component tree
                Repeater {
                    id:     componentRepeater
                    model:  _fullParameterVehicleAvailable ? _activeVehicle.autopilotPlugin.vehicleComponents : 0

                    ColumnLayout {
                        id:             compColumn
                        spacing:        0
                        Layout.fillWidth: true

                        required property int index
                        required property var modelData

                        property var    comp:           modelData
                        property string compName:       comp ? comp.name : ""
                        property var    compSectionIds: comp ? comp.sectionIds : []
                        property bool   isSelected:     vehicleConfigView._selectedComponentIndex === index && vehicleConfigView._selectedSpecial === ""
                        property bool   hasSections:    compSectionIds.length > 1
                        property bool   isSearching:    vehicleConfigView._searchQuery.trim() !== ""
                        property bool   matchesSearch:  comp ? vehicleConfigView._componentMatchesSearch(comp) : false
                        property bool   isExpanded:     hasSections && (isSearching ? matchesSearch : vehicleConfigView._isExpanded(index))

                        visible: vehicleConfigView._componentVisible(comp)

                        ConfigButton {
                            flightStyle: _flightLayout
                            Layout.fillWidth:   true
                            objectName:         "vehicleConfig_comp_" + compColumn.compName.replace(/ /g, "")
                            icon.source:        compColumn.comp ? compColumn.comp.iconResource : ""
                            setupComplete:      compColumn.comp ? compColumn.comp.setupComplete : true
                            text:               compColumn.compName
                            expandable:         compColumn.hasSections
                            expanded:           compColumn.isExpanded
                            checked:            compColumn.isSelected && vehicleConfigView._selectedSectionIndex === -1

                            onClicked: {
                                vehicleConfigView._navigateToComponent(compColumn.index, -1)
                                if (compColumn.hasSections) {
                                    if (compColumn.isSelected && compColumn.isExpanded) {
                                        vehicleConfigView._setExpanded(compColumn.index, false)
                                    } else if (!compColumn.isExpanded) {
                                        vehicleConfigView._setExpanded(compColumn.index, true)
                                    }
                                }
                            }

                            onToggleExpand: {
                                if (!mainWindow.allowViewSwitch()) return
                                var expanding = !compColumn.isExpanded
                                vehicleConfigView._setExpanded(compColumn.index, expanding)
                                if (!expanding && compColumn.isSelected) {
                                    vehicleConfigView._navigateToComponent(compColumn.index, -1)
                                }
                            }
                        }

                        // Section sub-items
                        Repeater {
                            model: compColumn.isExpanded ? compColumn.compSectionIds : []

                            Button {
                                id:             sectionBtn
                                objectName:     "vehicleConfig_section_" + modelData.replace(/ /g, "")
                                Layout.fillWidth: true
                                padding:        _flightLayout ? _flightSidebarSectionPadding : ScreenTools.defaultFontPixelWidth * 0.75
                                leftPadding:    _flightLayout ? _flightSidebarSectionLeftPadding : ScreenTools.defaultFontPixelWidth * 3
                                hoverEnabled:   !ScreenTools.isMobile

                                property int sectionIndex: index
                                property bool sectionChecked: compColumn.isSelected && vehicleConfigView._selectedSectionIndex === sectionIndex
                                property bool sectionSetupComplete: {
                                    if (!compColumn.comp) {
                                        return true
                                    }
                                    // Referencing comp.setupComplete re-evaluates this binding whenever a
                                    // setup trigger parameter changes, since sectionSetupComplete() is a
                                    // plain function call which QML cannot otherwise track
                                    void compColumn.comp.setupComplete
                                    return typeof compColumn.comp.sectionSetupComplete === "function"
                                               ? compColumn.comp.sectionSetupComplete(modelData)
                                               : true
                                }
                                property bool sectionMatchesSearch: {
                                    if (!compColumn.isSearching) return true
                                    return vehicleConfigView._sectionMatchesSearch(compColumn.comp, modelData)
                                }
                                property bool sectionContentVisible: {
                                    if (!compColumn.isSelected) return true
                                    if (!panelLoader.item) return true
                                    if (typeof panelLoader.item.sectionVisible !== "function") return true
                                    return panelLoader.item.sectionVisible(modelData)
                                }
                                property color textColor: _flightLayout
                                                          ? (sectionChecked || pressed ? "#F0FFFF" : "#BBD4DA")
                                                          : (sectionChecked || pressed ? qgcPal.buttonHighlightText : qgcPal.buttonText)
                                visible: sectionMatchesSearch && sectionContentVisible

                                background: Rectangle {
                                    color: _flightLayout
                                           ? (sectionBtn.sectionChecked || sectionBtn.pressed ? "#07545E"
                                              : sectionBtn.hovered ? "#0B343D" : "#08262E")
                                           : qgcPal.buttonHighlight
                                    opacity: _flightLayout ? 1
                                             : sectionBtn.sectionChecked || sectionBtn.pressed ? 1
                                             : sectionBtn.enabled && sectionBtn.hovered ? 0.2 : 0
                                    radius: _flightLayout ? 5 : ScreenTools.defaultFontPixelWidth / 2
                                    border.width: _flightLayout ? 1 : 0
                                    border.color: _flightLayout
                                                  ? (sectionBtn.sectionChecked ? "#18DAD4" : "#124E58")
                                                  : "transparent"
                                }

                                contentItem: RowLayout {
                                    spacing: ScreenTools.defaultFontPixelWidth * 0.5

                                    Rectangle {
                                        width:   ScreenTools.defaultFontPixelWidth
                                        height:  width
                                        radius:  width / 2
                                        color:   sectionBtn.sectionSetupComplete ? qgcPal.colorGreen : qgcPal.colorOrange
                                        visible: !sectionBtn.sectionSetupComplete
                                    }

                                    QGCLabel {
                                        text:  vehicleConfigView._sectionDisplayName(compColumn.comp, modelData)
                                        color: sectionBtn.textColor
                                        font.pointSize: ScreenTools.compactBodyFontPointSize
                                        horizontalAlignment: Text.AlignLeft
                                        Layout.fillWidth: true
                                    }
                                }

                                onClicked: {
                                    vehicleConfigView._navigateToComponent(compColumn.index, sectionIndex)
                                }
                            }
                        }
                    }
                }

                // Optical Flow (special)
                ConfigButton {
                    flightStyle: _flightLayout
                    id:                 opticalFlowButton
                    visible:            _activeVehicle ? _activeVehicle.flowImageIndex > 0 : false
                    text:               qsTr("Optical Flow")
                    Layout.fillWidth:   true
                    checked:            vehicleConfigView._selectedSpecial === "opticalflow"
                    onClicked:          showPanel("opticalflow", "qrc:/qml/QGroundControl/VehicleSetup/OpticalFlowSensor.qml")
                }

                SidebarDivider {
                    objectName: "vehicleConfig_componentsDivider"
                    visible:    !_flightLayout && (vehicleConfigView._anyComponentVisible() || opticalFlowButton.visible) &&
                                (parametersButton.visible || firmwareButton.visible || flightFirmwareButton.visible)
                }

                ConfigButton {
                    flightStyle: _flightLayout
                    id:                 parametersButton
                    objectName:         "vehicleConfig_parametersButton"
                    // Without a vehicle there is no parameter set to show; advertising the page
                    // leaves a dead entry and a dangling divider in the sidebar.
                    visible:            _activeVehicle && vehicleConfigView._searchQuery.trim() === ""
                    text:               qsTr("Parameters")
                    Layout.fillWidth:   true
                    icon.source:        "/qmlimages/subMenuButtonImage.png"
                    checked:            vehicleConfigView._selectedSpecial === "parameters"
                    onClicked:          showParametersPanel()
                }

                ConfigButton {
                    flightStyle: _flightLayout
                    id:                 firmwareButton
                    objectName:         "vehicleConfig_firmwareButton"
                    icon.source:        "/qmlimages/FirmwareUpgradeIcon.png"
                    // Flight always uses the SWD page below; a disconnected
                    // vehicle must not advertise the PX4-style firmware page.
                    visible:            !ScreenTools.isMobile && _corePlugin.options.showFirmwareUpgrade &&
                                        _activeVehicle && _activeVehicle.supports.firmwareUpgrade &&
                                        vehicleConfigView._searchQuery.trim() === ""
                    text:               qsTr("Firmware")
                    Layout.fillWidth:   true
                    checked:            vehicleConfigView._selectedSpecial === "firmware"

                    onClicked: showPanel("firmware", "qrc:/qml/QGroundControl/VehicleSetup/FirmwareUpgrade.qml")
                }

                ConfigButton {
                    flightStyle: _flightLayout
                    id:                 flightFirmwareButton
                    objectName:         "vehicleConfig_flightFirmwareButton"
                    icon.source:        "/qmlimages/FirmwareUpgradeIcon.png"
                    visible:            !ScreenTools.isMobile && _corePlugin.options.showFirmwareUpgrade &&
                                        vehicleConfigView._searchQuery.trim() === ""
                    text:               _flightLayout ? qsTr("Firmware") : qsTr("Flight Firmware")
                    Layout.fillWidth:   true
                    checked:            vehicleConfigView._selectedSpecial === "flightFirmware"
                    onClicked:          showPanel("flightFirmware", "qrc:/qml/QGroundControl/FlightBigScreen/pages/FirmwarePage.qml")
                }
            }
        }

        QGCButton {
            objectName: "vehicleConfig_flightReboot"
            Layout.fillWidth: true
            visible: _flightLayout
            enabled: _flightRebootAvailable
            primary: true
            text: qsTr("重启")
            onClicked: {
                const vehicle = _activeVehicle
                QGroundControl.showMessageDialog(vehicleConfigView, qsTr("重启飞控"),
                    qsTr("确认重启当前 Flight 飞控？"), Dialog.Yes | Dialog.Cancel, function() {
                        if (_flightRebootAvailable && _activeVehicle === vehicle)
                            vehicle.rebootVehicle()
                    })
            }
        }
    }

    Rectangle {
        id:                     divider
        anchors.topMargin:      _verticalMargin
        anchors.bottomMargin:   _verticalMargin
        anchors.leftMargin:     _flightLayout ? _flightSidebarDividerInset : _horizontalMargin
        anchors.left:           leftPanel.right
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        width:                  1
        visible:                !_parameterCenterFullPage
        color:                  _flightLayout ? "#0B6873" : qgcPal.windowShade
    }

    Loader {
        id:                     panelLoader
        objectName:             "vehicleConfig_panelLoader"
        anchors.topMargin:      _parameterCenterFullPage ? 0 : _verticalMargin
        anchors.bottomMargin:   _parameterCenterFullPage ? 0 : _verticalMargin
        anchors.leftMargin:     _parameterCenterFullPage ? 0 : _horizontalMargin
        anchors.rightMargin:    _parameterCenterFullPage ? 0 : _horizontalMargin
        anchors.left:           _parameterCenterFullPage ? parent.left : divider.right
        anchors.right:          parent.right
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom

        function setSource(source, vehicleComponent) {
            panelLoader.source = ""
            panelLoader.vehicleComponent = vehicleComponent
            panelLoader.source = source
        }

        function setSourceComponent(sourceComponent, vehicleComponent) {
            panelLoader.sourceComponent = undefined
            panelLoader.vehicleComponent = vehicleComponent
            panelLoader.sourceComponent = sourceComponent
        }

        property var vehicleComponent
    }
}
