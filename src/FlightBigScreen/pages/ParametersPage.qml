pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// 参数中心 —— 大屏独立模块页（系统维护模块已按需求移除，仅保留本页）。
///
/// 页面区 1440 x 881（常驻侧栏右侧、顶栏下方），坐标均为页面坐标：左右边距 16、
/// 栏距 14，内容止于 y=780，不进入外壳底部的霓虹波页脚；卡头 40、圆角 10、内边距 10；
/// 表头/行高 48、按钮高 40。
/// 全部参数、当前值、默认值、范围与写入结果都来自真实 Fact / ParameterManager，
/// 写入统一走 ParameterEditorController 的机型注册校验与 PARAM_VALUE 回读确认链路。
Item {
    id: root
    objectName: "bigScreen_parametersPage"

    property int moduleIndex: 0
    property int pageIndex: 0

    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: _vehicle ? _vehicle.flightTelemetry : null
    readonly property var _linkManager: _vehicle ? _vehicle.vehicleLinkManager : null
    readonly property bool _connected: _vehicle !== null && _linkManager !== null &&
                                       !_linkManager.communicationLost
    readonly property bool _parametersReady: _vehicle !== null && _vehicle.parameterManager &&
                                             _vehicle.parameterManager.parametersReady &&
                                             !_vehicle.parameterManager.missingParameters &&
                                             !_vehicle.parameterManager.parameterDownloadSkipped

    // ---------------------------------------------------------------- backend
    ParameterEditorController {
        id: controller
        onParameterWriteConfirmed: function(componentId, parameterName, previousValue, confirmedValue) {
            root._onWriteConfirmed(parameterName)
        }
    }

    /// Read-only counter controller: how many parameters differ from firmware defaults.
    ParameterEditorController {
        id: statsController
    }

    // --------------------------------------------------------------- UI state
    property int _filterIndex: 0
    property string _searchText: ""
    property int _selectedGroupIndex: 0
    property var _groups: []
    property var _staged: ({})
    property int _stagedVersion: 0
    property bool _showSelectedOnly: false
    property int _writtenCount: 0
    property string _stageError: ""

    // Batch write state machine: one guarded backend write at a time.
    property var _writeQueue: []
    property int _writeCursor: -1
    property string _writeName: ""
    property bool _writeWaiting: false
    property bool readbackAfterWrite: true

    readonly property var _stagedNames: Object.keys(_staged)
    readonly property int _stagedCount: _stagedNames.length
    readonly property int _stagedSelectedCount: {
        let count = 0
        const names = _stagedNames
        for (let index = 0; index < names.length; ++index) {
            const entry = _staged[names[index]]
            if (entry && entry.selected && entry.status === "staged") ++count
        }
        return count
    }
    readonly property int _visibleStagedCount: {
        let count = 0
        const names = _stagedNames
        for (let index = 0; index < names.length; ++index) {
            const entry = _staged[names[index]]
            if (!entry) continue
            if (root._showSelectedOnly && !entry.selected) continue
            ++count
        }
        return count
    }
    readonly property int _modifiedCount: statsController.parameters !== null &&
                                          statsController.parameters !== undefined
                                          ? statsController.parameters.rowCount : 0
    readonly property var _selectedGroupEntry: _groups.length > 0 && _selectedGroupIndex >= 0 &&
                                               _selectedGroupIndex < _groups.length
                                               ? _groups[_selectedGroupIndex] : null
    readonly property string _selectedGroupName: _selectedGroupEntry ? _selectedGroupEntry.name : ""
    readonly property string _selectedCategoryName: _selectedGroupEntry ? _selectedGroupEntry.categoryName : ""
    readonly property var _selectedGroupFacts: _selectedGroupEntry ? _selectedGroupEntry.facts : null
    readonly property int _groupParameterCount: _selectedGroupFacts && _selectedGroupFacts.rowCount !== undefined
                                                ? _selectedGroupFacts.rowCount : 0
    readonly property int _totalParameterCount: {
        let total = 0
        for (let index = 0; index < _groups.length; ++index) total += _groups[index].count
        return total
    }
    readonly property var _selectedFact: controller.selectedFact
    /// 收藏参数名（后端收藏集合的快照绑定，星标/页签依赖它重新求值）。
    readonly property var _favoriteNames: controller.favoriteParameterNames

    // ------------------------------------------------------------- lifecycle
    Component.onCompleted: {
        root._syncModelProfile()
        statsController.showModifiedOnly = true
        root._rebuildGroups()
    }

    Connections {
        target: QGroundControl.multiVehicleManager
        function onActiveVehicleChanged() {
            root._staged = ({})
            root._stagedVersion++
            root._writtenCount = 0
            root._writeQueue = []
            root._writeCursor = -1
            root._writeWaiting = false
            root._syncModelProfile()
            root._rebuildGroups()
        }
    }

    Connections {
        target: root._vehicle
        function onVehicleModelProfilesChanged() { root._syncModelProfile() }
    }

    Connections {
        target: controller
        function onParametersChanged() { root._rebuildGroups() }
        function onCurrentGroupChanged() { root._syncGroupSelection() }
        function onTuningStateChanged() { root._onTuningStateChanged() }
    }

    Timer {
        id: rebuildTimer
        interval: 400
        repeat: false
        onTriggered: {
            root._rebuildGroups()
            statsController.showModifiedOnly = false
            statsController.showModifiedOnly = true
        }
    }

    /// Parameter download completes asynchronously after the page loads; refresh the
    /// real category list and modified-counter a few times while startup settles.
    property int _refreshTicks: 0
    Timer {
        interval: 700
        repeat: true
        running: true
        onTriggered: {
            root._refreshTicks++
            if (root._vehicle) {
                root._syncModelProfile()
                root._rebuildGroups()
                statsController.showModifiedOnly = false
                statsController.showModifiedOnly = true
            }
            if (root._refreshTicks >= 8) stop()
        }
    }

    function _syncModelProfile() {
        if (!root._vehicle) return
        const profiles = root._vehicle.vehicleModelProfiles
        if (!profiles || profiles.length !== 1 || !profiles[0].id) return
        const profileId = profiles[0].id
        if (!controller.modelProfileBound) controller.setSelectedModelProfileId(profileId)
        if (!statsController.modelProfileBound) statsController.setSelectedModelProfileId(profileId)
    }

    /// Flattens the real FactMetaData categories/groups into the left category list.
    function _rebuildGroups() {
        rebuildTimer.stop()
        const categories = controller.categories
        if (!categories || categories.count === 0) {
            root._groups = []
            return
        }
        const result = []
        for (let categoryIndex = 0; categoryIndex < categories.count; ++categoryIndex) {
            const category = categories.get(categoryIndex)
            if (!category || !category.groups) continue
            for (let groupIndex = 0; groupIndex < category.groups.count; ++groupIndex) {
                const group = category.groups.get(groupIndex)
                if (!group) continue
                result.push({
                    name: group.name,
                    categoryName: category.name,
                    categoryIndex: categoryIndex,
                    groupIndex: groupIndex,
                    facts: group.facts,
                    count: group.facts ? group.facts.rowCount : 0,
                    icon: root._groupIcon(category.name, group.name)
                })
            }
        }
        root._groups = result
        // Parameter facts arrive asynchronously: the controller keeps _currentCategory /
        // _currentGroup null until an explicit selection, which would leave the table model
        // empty while the category counts are already populated. Bind the first real group
        // once the categories exist so the table always shows real Fact rows.
        const categoriesModel = controller.categories
        const filtering = controller.searchText !== "" || controller.showModifiedOnly ||
                          controller.showFavoritesOnly
        if (categoriesModel && categoriesModel.count > 0 && controller.currentCategory === null &&
                !filtering) {
            const firstCategory = categoriesModel.get(0)
            controller.currentCategory = firstCategory
            if (firstCategory && firstCategory.groups && firstCategory.groups.count > 0) {
                controller.currentGroup = firstCategory.groups.get(0)
            }
        }
        root._syncGroupSelection()
    }

    function _syncGroupSelection() {
        const categories = controller.categories
        if (!categories || categories.count === 0) return
        let categoryIndex = 0
        let groupIndex = 0
        if (controller.currentCategory) {
            for (let index = 0; index < categories.count; ++index) {
                if (categories.get(index) === controller.currentCategory) {
                    categoryIndex = index
                    break
                }
            }
        }
        const category = categories.get(categoryIndex)
        if (category && category.groups && controller.currentGroup) {
            for (let index = 0; index < category.groups.count; ++index) {
                if (category.groups.get(index) === controller.currentGroup) {
                    groupIndex = index
                    break
                }
            }
        }
        for (let index = 0; index < root._groups.length; ++index) {
            if (root._groups[index].categoryIndex === categoryIndex &&
                    root._groups[index].groupIndex === groupIndex) {
                root._selectedGroupIndex = index
                return
            }
        }
    }

    function _selectGroup(index) {
        if (index < 0 || index >= root._groups.length) return
        const entry = root._groups[index]
        const categories = controller.categories
        const category = categories ? categories.get(entry.categoryIndex) : null
        if (category) {
            controller.searchText = ""
            controller.showModifiedOnly = false
            controller.showFavoritesOnly = false
            controller.currentCategory = category
            if (category.groups && entry.groupIndex < category.groups.count) {
                controller.currentGroup = category.groups.get(entry.groupIndex)
            }
        }
        root._selectedGroupIndex = index
        root._filterIndex = 0
    }

    function _groupIcon(categoryName, groupName) {
        if (groupName.indexOf("MPC") >= 0) return "/InstrumentValueIcons/chart-bar.svg"
        if (groupName.indexOf("姿态") >= 0) return "/InstrumentValueIcons/tuning.svg"
        if (groupName.indexOf("位置") >= 0) return "/InstrumentValueIcons/target.svg"
        if (groupName.indexOf("SO3") >= 0) return "/InstrumentValueIcons/adjust.svg"
        if (groupName.indexOf("机体") >= 0) return "/InstrumentValueIcons/drone.svg"
        if (groupName.indexOf("仿真") >= 0) return "/InstrumentValueIcons/computer-desktop.svg"
        switch (categoryName) {
        case "CONTROL": return "/InstrumentValueIcons/tuning.svg"
        case "SIMULATION": return "/InstrumentValueIcons/computer-desktop.svg"
        case "VEHICLE_MODEL": return "/InstrumentValueIcons/drone.svg"
        default: return "/InstrumentValueIcons/dashboard.svg"
        }
    }

    // --------------------------------------------------------------- filters
    function _applyFilter(index) {
        if (root._filterIndex === index) return
        root._filterIndex = index
        controller.searchText = root._searchText
        controller.showModifiedOnly = (index === 1)
        controller.showFavoritesOnly = (index === 2)
    }

    function _onSearchChanged(text) {
        root._searchText = text
        controller.searchText = text
        controller.showModifiedOnly = (root._filterIndex === 1)
        controller.showFavoritesOnly = (root._filterIndex === 2)
    }

    // --------------------------------------------------------------- staging
    function _clone(value) {
        const copy = {}
        for (const key in value) {
            if (Object.prototype.hasOwnProperty.call(value, key)) copy[key] = value[key]
        }
        return copy
    }

    function _stageValue(fact, valueText) {
        if (!fact) return
        const validationError = fact.validate(String(valueText), false)
        if (validationError !== "") {
            root._stageError = validationError
            return
        }
        const numericValue = Number(valueText)
        if (!isFinite(numericValue)) {
            root._stageError = qsTr("请输入有效数值")
            return
        }
        root._stageError = ""
        const staged = root._clone(root._staged)
        const previous = staged[fact.name] ? staged[fact.name].oldValue : fact.value
        const previousText = staged[fact.name] ? staged[fact.name].oldText : fact.valueString
        const decimals = Math.max(2, Number(fact.decimalPlaces))
        staged[fact.name] = {
            fact: fact,
            name: fact.name,
            sequence: root._stagedNames.length + 1,
            oldValue: previous,
            oldText: previousText,
            newValue: numericValue,
            newText: numericValue.toFixed(decimals),
            status: "staged",
            selected: true,
            error: ""
        }
        root._staged = staged
        root._stagedVersion++
    }

    function _stepStaged(fact, direction) {
        if (!fact) return
        const entry = root._staged[fact.name]
        const current = entry ? Number(entry.newValue) : Number(fact.value)
        let increment = Number(fact.increment)
        if (!isFinite(increment) || increment <= 0) increment = 0.01
        root._stageValue(fact, String(current + direction * increment))
    }

    function _resetStaged(fact) {
        if (!fact || !root._staged[fact.name]) return
        const staged = root._clone(root._staged)
        delete staged[fact.name]
        root._staged = staged
        root._stagedVersion++
    }

    function _toggleAllStaged(selected) {
        const names = root._stagedNames
        const staged = root._clone(root._staged)
        for (let index = 0; index < names.length; ++index) {
            const entry = staged[names[index]]
            if (entry && entry.status === "staged") {
                staged[names[index]] = root._clone(entry)
                staged[names[index]].selected = selected
            }
        }
        root._staged = staged
        root._stagedVersion++
    }

    function _toggleStagedSelected(name, selected) {
        const entry = root._staged[name]
        if (!entry || entry.status !== "staged") return
        const nextSelected = (selected === undefined) ? !entry.selected : selected
        const staged = root._clone(root._staged)
        staged[name] = root._clone(entry)
        staged[name].selected = nextSelected
        root._staged = staged
        root._stagedVersion++
    }

    function _rowStatusText(fact) {
        const entry = root._staged[fact.name]
        if (!entry) return qsTr("一致")
        switch (entry.status) {
        case "staged": return qsTr("待写入")
        case "writing": return qsTr("写入中")
        case "written": return qsTr("已写入")
        case "failed": return qsTr("写入失败")
        default: return qsTr("一致")
        }
    }

    function _rowStatusColor(fact) {
        const entry = root._staged[fact.name]
        if (!entry) return BigScreenTheme.green
        switch (entry.status) {
        case "staged": return BigScreenTheme.amber
        case "writing": return BigScreenTheme.blue
        case "written": return BigScreenTheme.green
        case "failed": return BigScreenTheme.red
        default: return BigScreenTheme.green
        }
    }

    function _rowValueText(fact) {
        const entry = root._staged[fact.name]
        return entry ? String(entry.newValue) : fact.valueString
    }

    /// 「变化量」列：暂存值与固件当前值之差（正值琥珀、负值绿色），未暂存显示空。
    function _deltaValue(fact) {
        const entry = root._staged[fact.name]
        if (!entry) return NaN
        const delta = Number(entry.newValue) - Number(fact.value)
        return Number.isFinite(delta) ? delta : NaN
    }

    function _deltaText(fact) {
        const delta = root._deltaValue(fact)
        if (!Number.isFinite(delta) || Math.abs(delta) < 1e-9) return ""
        const decimals = Math.max(2, Number(fact.decimalPlaces))
        return (delta > 0 ? "+" : "") + delta.toFixed(decimals)
    }

    function _deltaColor(fact) {
        const delta = root._deltaValue(fact)
        if (!Number.isFinite(delta) || Math.abs(delta) < 1e-9) return BigScreenTheme.textWeak
        return delta > 0 ? BigScreenTheme.amber : BigScreenTheme.green
    }

    function _compactNumber(value) {
        const number = Number(value)
        if (!isFinite(number)) return String(value)
        if (Number.isInteger(number)) return String(number)
        return String(Number(number.toPrecision(6)))
    }

    function _rangeText(fact) {
        if (!fact) return qsTr("未提供")
        if (fact.minIsDefaultForType && fact.maxIsDefaultForType) return qsTr("未提供")
        return root._compactNumber(fact.min) + " \u2013 " + root._compactNumber(fact.max)
    }

    // ---------------------------------------------------------- batch writes
    function _canWrite() {
        return root._connected && root._parametersReady && root._stagedSelectedCount > 0 &&
               !root._writeWaiting && !controller.tuningBusy
    }

    function _startWrite() {
        if (root._writeWaiting) return
        const queue = []
        const names = root._stagedNames
        for (let index = 0; index < names.length; ++index) {
            const entry = root._staged[names[index]]
            if (entry && entry.status === "staged" && entry.selected) queue.push(entry.name)
        }
        if (queue.length === 0) return
        root._writeQueue = queue
        root._writeCursor = 0
        root._advanceWrite()
    }

    function _markWriteStatus(name, status, errorText) {
        const staged = root._clone(root._staged)
        const entry = staged[name]
        if (!entry) return
        staged[name] = root._clone(entry)
        staged[name].status = status
        staged[name].error = errorText ? errorText : ""
        root._staged = staged
        root._stagedVersion++
    }

    function _advanceWrite() {
        if (root._writeCursor >= root._writeQueue.length) {
            root._writeCursor = -1
            root._writeName = ""
            root._writeWaiting = false
            return
        }
        const name = root._writeQueue[root._writeCursor]
        const entry = root._staged[name]
        if (!entry) {
            root._writeCursor++
            root._advanceWrite()
            return
        }
        root._writeName = name
        controller.selectParameterFact(entry.fact)
        if (!controller.canApplySelectedValue) {
            const reason = controller.tuningError !== "" ? controller.tuningError : controller.tuningStatus
            root._markWriteStatus(name, "failed", reason)
            root._writeName = ""
            root._writeCursor++
            Qt.callLater(root._advanceWrite)
            return
        }
        root._writeWaiting = true
        root._markWriteStatus(name, "writing", "")
        const started = controller.applySelectedValue(entry.newValue)
        if (!started) {
            const reason = controller.tuningError !== "" ? controller.tuningError : controller.tuningStatus
            root._markWriteStatus(name, "failed", reason)
            root._writeWaiting = false
            root._writeName = ""
            root._writeCursor++
            Qt.callLater(root._advanceWrite)
        }
    }

    function _onWriteConfirmed(parameterName) {
        if (!root._staged[parameterName]) return
        root._markWriteStatus(parameterName, "written", "")
        root._writtenCount++
        if (root.readbackAfterWrite && root._staged[parameterName] &&
                root._staged[parameterName].fact) {
            controller.refreshSelectedValue()
        }
        if (root._writeWaiting) {
            root._writeWaiting = false
            root._writeName = ""
            root._writeCursor++
            Qt.callLater(root._advanceWrite)
        }
    }

    function _onTuningStateChanged() {
        if (!root._writeWaiting) return
        if (controller.tuningBusy) return
        const name = root._writeName
        if (name === "" || !root._staged[name]) return
        if (root._staged[name].status !== "writing") return
        const reason = controller.tuningError !== "" ? controller.tuningError : controller.tuningStatus
        root._writeWaiting = false
        root._markWriteStatus(name, "failed", reason)
        root._writeName = ""
        root._writeCursor++
        Qt.callLater(root._advanceWrite)
    }

    function _readParameters() {
        if (root._vehicle && root._vehicle.parameterManager) {
            root._vehicle.parameterManager.refreshAllParameters()
        }
    }

    function _applyLoadedConfiguration(file) {
        if (controller.buildDiffFromFile(file)) {
            const count = controller.diffSendableCount
            QGroundControl.showMessageDialog(root, qsTr("加载参数配置"),
                qsTr("已解析 %1 项可下发的参数差异，是否立即写入飞控？").arg(count),
                Dialog.Yes | Dialog.Cancel, function() {
                    controller.sendDiff()
                })
        }
    }

    // ------------------------------------------------------- file operations
    QGCFileDialog {
        id: saveParameterDialog
        title: qsTr("保存参数配置文件")
        folder: QGroundControl.settingsManager.appSettings.parameterSavePath
        nameFilters: [ qsTr("参数文件 (*.%1)").arg(QGroundControl.settingsManager.appSettings.parameterFileExtension),
                       qsTr("全部文件 (*)") ]
        onAcceptedForSave: function(file) {
            controller.saveToFile(file)
            close()
        }
    }

    QGCFileDialog {
        id: loadParameterDialog
        title: qsTr("加载参数配置文件")
        folder: QGroundControl.settingsManager.appSettings.parameterSavePath
        nameFilters: [ qsTr("参数文件 (*.%1)").arg(QGroundControl.settingsManager.appSettings.parameterFileExtension),
                       qsTr("全部文件 (*)") ]
        onAcceptedForLoad: function(file) {
            root._applyLoadedConfiguration(file)
            close()
        }
    }

    // ------------------------------------------------------------ components
    component CardFrame: Rectangle {
        property real headerHeight: BigScreenTheme.panelHeaderHeight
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
            height: Math.min(parent.height, parent.headerHeight)
            visible: height > 0
            radius: parent.radius
            gradient: Gradient {
                GradientStop { position: 0.0; color: BigScreenTheme.panelHeaderTop }
                GradientStop { position: 1.0; color: BigScreenTheme.panelHeaderBottom }
            }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: Math.min(parent.height, parent.headerHeight)
            visible: parent.headerHeight > 0
            height: 1
            color: BigScreenTheme.borderSoft
        }
    }

    component CardHeading: Row {
        id: heading
        property string iconSource: ""
        property string titleText: ""
        property color iconColor: BigScreenTheme.accent
        spacing: 8

        QGCColoredImage {
            width: 20
            height: 20
            anchors.verticalCenter: parent.verticalCenter
            visible: heading.iconSource !== ""
            source: heading.iconSource
            color: heading.iconColor
            sourceSize.height: 20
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

    component TableCheckBox: Rectangle {
        id: checkBox
        property bool checked: false
        property bool interactive: true
        signal clicked()

        width: 17
        height: 17
        radius: 3
        color: checkBox.checked ? BigScreenTheme.accent : "transparent"
        border.width: 1
        border.color: checkBox.checked ? BigScreenTheme.accentBright : BigScreenTheme.textWeak
        QGCLabel {
            anchors.centerIn: parent
            visible: checkBox.checked
            text: "\u2713"
            color: BigScreenTheme.textOnAccent
            typographyRole: "micro"
            font.weight: ScreenTools.strongFontWeight
        }
        MouseArea {
            anchors.fill: parent
            enabled: checkBox.interactive
            cursorShape: Qt.PointingHandCursor
            onClicked: checkBox.clicked()
        }
    }

    component ActionButton: Rectangle {
        id: actionButton
        property string label: ""
        property string iconSource: ""
        property bool enabledState: true
        signal clicked()

        radius: 6
        border.width: 1
        border.color: actionButton.enabledState ? Qt.rgba(0.09, 0.42, 0.48, 0.9)
                                               : BigScreenTheme.borderSoft
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: actionButton.enabledState ? BigScreenTheme.ghostTop : BigScreenTheme.controlDisabled }
            GradientStop { position: 1.0; color: actionButton.enabledState ? BigScreenTheme.ghostBottom : BigScreenTheme.controlDisabled }
        }

        Row {
            anchors.centerIn: parent
            spacing: 8
            QGCColoredImage {
                width: 18
                height: 18
                anchors.verticalCenter: parent.verticalCenter
                source: actionButton.iconSource
                color: actionButton.enabledState ? BigScreenTheme.text : BigScreenTheme.textDisabled
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }
            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: actionButton.label
                color: actionButton.enabledState ? BigScreenTheme.text : BigScreenTheme.textDisabled
                typographyRole: "body"
                font.weight: ScreenTools.emphasisFontWeight
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: actionButton.enabledState
            cursorShape: Qt.PointingHandCursor
            onClicked: actionButton.clicked()
        }
    }

    // ============================================================ page layout

    // -------------------------------------------------------- 左侧参数分类卡
    CardFrame {
        x: 16
        y: 16
        width: 212
        height: 404
    }
    CardHeading {
        x: 30
        y: 25
        iconSource: "/InstrumentValueIcons/tuning.svg"
        titleText: qsTr("参数分类")
    }

    ListView {
        id: groupList
        x: 26
        y: 76
        width: 192
        height: 332
        clip: true
        interactive: contentHeight > height
        model: root._groups
        spacing: 10.8

        delegate: Rectangle {
            id: groupRow
            required property int index
            required property var modelData
            width: groupList.width
            height: 34
            radius: 5
            color: root._selectedGroupIndex === index ? "transparent"
                  : groupMouse.containsMouse ? BigScreenTheme.stateFill(BigScreenTheme.accent, 0.08)
                                            : "transparent"
            border.width: root._selectedGroupIndex === index ? 1 : 0
            border.color: BigScreenTheme.borderAccent

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                visible: root._selectedGroupIndex === groupRow.index
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0.10, 0.60, 0.66, 0.85) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.04, 0.30, 0.35, 0.55) }
                }
            }

            QGCColoredImage {
                x: 12
                width: 18
                height: 18
                anchors.verticalCenter: parent.verticalCenter
                source: groupRow.modelData.icon
                color: root._selectedGroupIndex === groupRow.index ? BigScreenTheme.accentBright
                                                                    : BigScreenTheme.accent
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }
            QGCLabel {
                x: 38
                width: 116
                anchors.verticalCenter: parent.verticalCenter
                text: groupRow.modelData.name
                color: root._selectedGroupIndex === groupRow.index ? BigScreenTheme.textBright : BigScreenTheme.text
                typographyRole: "body"
                font.weight: root._selectedGroupIndex === groupRow.index ? ScreenTools.strongFontWeight
                                                                          : ScreenTools.emphasisFontWeight
                elide: Text.ElideRight
            }
            QGCLabel {
                x: 160
                anchors.verticalCenter: parent.verticalCenter
                text: "(" + groupRow.modelData.count + ")"
                color: root._selectedGroupIndex === groupRow.index ? BigScreenTheme.textBright : BigScreenTheme.textSecondary
                typographyRole: "caption"
                font.family: ScreenTools.fixedFontFamily
            }

            MouseArea {
                id: groupMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root._selectGroup(groupRow.index)
            }
        }
    }

    QGCLabel {
        x: 26
        y: 226
        width: 192
        visible: root._groups.length === 0
        horizontalAlignment: Text.AlignHCenter
        text: root._connected ? qsTr("参数尚未就绪") : qsTr("未连接飞行器")
        color: BigScreenTheme.textWeak
        typographyRole: "caption"
    }

    // -------------------------------------------------------- 左侧当前统计卡
    CardFrame {
        x: 16
        y: 434
        width: 212
        height: 212
    }
    CardHeading {
        x: 30
        y: 443
        iconSource: ""
        titleText: qsTr("当前统计")
    }

    Repeater {
        model: [
            { icon: "/InstrumentValueIcons/bookmark-outline.svg", label: qsTr("全部参数"),
              value: root._totalParameterCount, warn: false },
            { icon: "/InstrumentValueIcons/edit-pencil.svg", label: qsTr("已修改"),
              value: root._connected ? root._modifiedCount : qsTr("未提供"), warn: true },
            { icon: "/InstrumentValueIcons/arrow-simple-up.svg", label: qsTr("待写入"),
              value: root._stagedCount, warn: false },
            { icon: "/InstrumentValueIcons/checkmark.svg", label: qsTr("已写入"),
              value: root._writtenCount, warn: false }
        ]

        Item {
            id: statRow
            required property var modelData
            required property int index
            x: 26
            y: 490 + index * 37
            width: 192
            height: 34

            QGCColoredImage {
                x: 4
                width: 18
                height: 18
                anchors.verticalCenter: parent.verticalCenter
                source: statRow.modelData.icon
                color: statRow.modelData.warn ? BigScreenTheme.amber : BigScreenTheme.accent
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }
            QGCLabel {
                x: 32
                anchors.verticalCenter: parent.verticalCenter
                text: statRow.modelData.label + "："
                color: BigScreenTheme.text
                typographyRole: "body"
            }
            QGCLabel {
                x: 132
                width: 50
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: String(statRow.modelData.value)
                color: statRow.modelData.warn ? BigScreenTheme.amber : BigScreenTheme.text
                typographyRole: "body-emphasis"
                font.family: ScreenTools.fixedFontFamily
            }
        }
    }

    // ------------------------------------------------------------ 中间主卡
    CardFrame {
        x: 242
        y: 16
        width: 848
        height: 630
    }
    CardHeading {
        x: 256
        y: 25
        iconSource: "/InstrumentValueIcons/tuning.svg"
        titleText: qsTr("参数列表")
    }
    QGCLabel {
        x: 1075 - implicitWidth
        y: 26
        text: root._selectedGroupName !== "" ? qsTr("当前分类：%1").arg(root._selectedGroupName)
                                             : qsTr("参数中心")
        color: BigScreenTheme.textWeak
        typographyRole: "micro"
    }

    // 搜索框
    Rectangle {
        x: 252
        y: 66
        width: 300
        height: 40
        radius: 20
        color: Qt.rgba(0.02, 0.10, 0.13, 0.9)
        border.width: 1
        border.color: BigScreenTheme.borderSoft

        QGCColoredImage {
            x: 14
            width: 18
            height: 18
            anchors.verticalCenter: parent.verticalCenter
            source: "/InstrumentValueIcons/search.svg"
            color: BigScreenTheme.textSecondary
            sourceSize.height: 18
            fillMode: Image.PreserveAspectFit
        }
        QGCTextField {
            x: 44
            width: parent.width - 56
            height: parent.height
            anchors.verticalCenter: parent.verticalCenter
            flat: true
            color: BigScreenTheme.text
            placeholderText: qsTr("搜索参数（名称/描述）")
            placeholderTextColor: BigScreenTheme.textWeak
            onTextChanged: root._onSearchChanged(text)
        }
    }

    // 过滤页签
    Row {
        x: 1080 - implicitWidth
        y: 67
        height: 40
        spacing: 8

        Repeater {
            model: [
                { title: qsTr("全部"), count: root._groupParameterCount },
                { title: qsTr("已修改"), count: root._connected ? root._modifiedCount : 0 },
                { title: qsTr("收藏"), count: controller.favoriteParameterNames.length }
            ]

            Rectangle {
                id: filterTab
                required property var modelData
                required property int index
                width: filterTabContent.implicitWidth + 26
                height: 40
                radius: 20
                color: root._filterIndex === index ? "transparent"
                     : filterTabMouse.containsMouse ? Qt.rgba(0.05, 0.22, 0.27, 0.85)
                                                    : Qt.rgba(0.02, 0.10, 0.13, 0.85)
                border.width: 1
                border.color: root._filterIndex === index ? BigScreenTheme.accent
                                                          : Qt.rgba(0.09, 0.33, 0.39, 0.8)

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: root._filterIndex === filterTab.index
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: BigScreenTheme.primaryTop }
                        GradientStop { position: 1.0; color: BigScreenTheme.primaryBottom }
                    }
                }
                Row {
                    id: filterTabContent
                    anchors.centerIn: parent
                    spacing: 6
                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: filterTab.index === 1
                        text: "\u25CF"
                        color: root._filterIndex === filterTab.index ? "#08343B" : BigScreenTheme.amber
                        typographyRole: "micro"
                    }
                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: filterTab.modelData.title + " (" + filterTab.modelData.count + ")"
                        color: root._filterIndex === filterTab.index ? "#052C33" : BigScreenTheme.text
                        typographyRole: "body"
                        font.weight: root._filterIndex === filterTab.index ? ScreenTools.strongFontWeight
                                                                           : ScreenTools.regularFontWeight
                    }
                }
                MouseArea {
                    id: filterTabMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._applyFilter(filterTab.index)
                }
            }
        }
    }

    // 表头
    Rectangle {
        x: 252
        y: 116
        width: 820
        height: 48
        radius: 4
        color: Qt.rgba(0.01, 0.07, 0.10, 0.9)

        QGCLabel {
            x: 8
            width: 18
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
            text: "\u2605"
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }

        QGCLabel {
            x: 28
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("参数名称")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
        QGCLabel {
            x: 162
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("参数描述")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
        QGCLabel {
            x: 292
            width: 70
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("当前值")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
        QGCLabel {
            x: 368
            width: 70
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("调整值")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
        QGCLabel {
            x: 444
            width: 62
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("变化量")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
        QGCLabel {
            x: 512
            width: 68
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("默认值")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
        QGCLabel {
            x: 586
            width: 118
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("范围")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
        QGCLabel {
            x: 712
            width: 88
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("状态")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
    }

    // 参数表格
    ListView {
        id: parameterTable
        x: 252
        y: 164
        width: 820
        height: 466
        clip: true
        model: controller.parameters
        spacing: 0

        delegate: Item {
            id: parameterRow
            required property int index
            required property var fact
            width: parameterTable.width
            height: 48

            readonly property bool selected: root._selectedFact !== null &&
                                             root._selectedFact !== undefined &&
                                             root._selectedFact.name === parameterRow.fact.name
            readonly property bool staged: root._staged[parameterRow.fact.name] !== undefined

            Rectangle {
                anchors.fill: parent
                color: parameterRow.selected ? Qt.rgba(0.05, 0.30, 0.35, 0.55)
                                            : (parameterRow.index % 2 === 0 ? Qt.rgba(0.02, 0.13, 0.17, 0.55)
                                                                            : Qt.rgba(0.01, 0.08, 0.11, 0.45))
            }
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 3
                color: parameterRow.staged ? BigScreenTheme.amber : "transparent"
            }
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: BigScreenTheme.divider
            }

            // 行悬停反馈：与 Modes / Radio 列表的行 hover 语言一致。
            Rectangle {
                anchors.fill: parent
                visible: parameterRowMouse.containsMouse && !parameterRow.selected
                color: BigScreenTheme.stateFill(BigScreenTheme.accent, 0.06)
            }

            // 收藏星标：后端 ParameterEditorController 已实现收藏持久化，
            // 这里补上效果图要求的行首星标入口（点星标切换、收藏页签过滤）。
            Item {
                x: 6
                width: 18
                height: 18
                anchors.verticalCenter: parent.verticalCenter

                QGCLabel {
                    anchors.centerIn: parent
                    text: root._favoriteNames.indexOf(parameterRow.fact.name) >= 0 ? "\u2605" : "\u2606"
                    color: root._favoriteNames.indexOf(parameterRow.fact.name) >= 0
                           ? BigScreenTheme.amber : BigScreenTheme.textWeak
                    typographyRole: "body-emphasis"
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: controller.toggleFavorite(parameterRow.fact.name)
                }
            }

            QGCLabel {
                x: 28
                width: 126
                anchors.verticalCenter: parent.verticalCenter
                text: parameterRow.fact.name
                color: parameterRow.fact.readOnly ? BigScreenTheme.textSecondary : BigScreenTheme.accent
                typographyRole: "body"
                font.family: ScreenTools.fixedFontFamily
                elide: Text.ElideRight
            }
            QGCLabel {
                x: 162
                width: 124
                anchors.verticalCenter: parent.verticalCenter
                text: parameterRow.fact.shortDescription !== "" ? parameterRow.fact.shortDescription
                                                                 : qsTr("未提供")
                color: BigScreenTheme.text
                typographyRole: "body"
                elide: Text.ElideRight
            }
            QGCLabel {
                x: 292
                width: 70
                horizontalAlignment: Text.AlignRight
                anchors.verticalCenter: parent.verticalCenter
                text: parameterRow.fact.valueString
                color: root._staged[parameterRow.fact.name] !== undefined ? BigScreenTheme.textSecondary
                                                                          : BigScreenTheme.text
                typographyRole: "body"
                font.family: ScreenTools.fixedFontFamily
            }

            // 调整值输入框（SpinBox 外观）
            Rectangle {
                x: 368
                width: 70
                height: 34
                anchors.verticalCenter: parent.verticalCenter
                radius: 4
                color: Qt.rgba(0.02, 0.11, 0.15, 0.9)
                border.width: 1
                border.color: parameterRow.staged ? BigScreenTheme.amber : BigScreenTheme.accentDim
                TextInput {
                    id: adjustInput
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 18
                    horizontalAlignment: TextInput.AlignHCenter
                    verticalAlignment: TextInput.AlignVCenter
                    color: BigScreenTheme.text
                    selectionColor: BigScreenTheme.accent
                    selectedTextColor: BigScreenTheme.textOnAccent
                    font.family: ScreenTools.fixedFontFamily
                    font.pointSize: ScreenTools.bodyFontPointSize
                    text: root._rowValueText(parameterRow.fact)
                    selectByMouse: true
                    onEditingFinished: root._stageValue(parameterRow.fact, text)
                    onActiveFocusChanged: {
                        if (!activeFocus) root._stageValue(parameterRow.fact, text)
                    }
                }
                Column {
                    x: parent.width - 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: -2
                    QGCColoredImage {
                        width: 13
                        height: 9
                        source: "/InstrumentValueIcons/cheveron-up.svg"
                        color: BigScreenTheme.textSecondary
                        sourceSize.height: 9
                        fillMode: Image.PreserveAspectFit
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._stepStaged(parameterRow.fact, 1)
                        }
                    }
                    QGCColoredImage {
                        width: 13
                        height: 9
                        source: "/InstrumentValueIcons/cheveron-down.svg"
                        color: BigScreenTheme.textSecondary
                        sourceSize.height: 9
                        fillMode: Image.PreserveAspectFit
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._stepStaged(parameterRow.fact, -1)
                        }
                    }
                }
            }

            QGCLabel {
                x: 444
                width: 62
                horizontalAlignment: Text.AlignRight
                anchors.verticalCenter: parent.verticalCenter
                text: root._deltaText(parameterRow.fact)
                color: root._deltaColor(parameterRow.fact)
                typographyRole: "body"
                font.family: ScreenTools.fixedFontFamily
            }
            QGCLabel {
                x: 512
                width: 68
                horizontalAlignment: Text.AlignRight
                anchors.verticalCenter: parent.verticalCenter
                text: parameterRow.fact.defaultValueAvailable ? parameterRow.fact.defaultValueString
                                                              : qsTr("未提供")
                color: BigScreenTheme.text
                typographyRole: "body"
                font.family: ScreenTools.fixedFontFamily
            }
            QGCLabel {
                x: 586
                width: 118
                horizontalAlignment: Text.AlignRight
                anchors.verticalCenter: parent.verticalCenter
                text: root._rangeText(parameterRow.fact)
                color: BigScreenTheme.textSecondary
                typographyRole: "body"
                font.family: ScreenTools.fixedFontFamily
                elide: Text.ElideRight
            }

            Item {
                x: 712
                width: 88
                height: 30
                anchors.verticalCenter: parent.verticalCenter

                BsChip {
                    anchors.centerIn: parent
                    width: 80
                    visible: parameterRow.staged
                    text: root._rowStatusText(parameterRow.fact)
                    chipColor: root._rowStatusColor(parameterRow.fact)
                }
                QGCColoredImage {
                    anchors.centerIn: parent
                    visible: !parameterRow.staged
                    width: 20
                    height: 20
                    source: "/InstrumentValueIcons/checkmark.svg"
                    color: BigScreenTheme.green
                    sourceSize.height: 20
                    fillMode: Image.PreserveAspectFit
                }
            }

            MouseArea {
                id: parameterRowMouse
                anchors.fill: parent
                z: -1
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: controller.selectParameterFact(parameterRow.fact)
            }
        }
    }

    QGCLabel {
        x: 252
        y: 389
        width: 820
        visible: parameterTable.count === 0
        horizontalAlignment: Text.AlignHCenter
        text: !root._connected ? qsTr("未连接飞行器：参数未上报")
              : !root._parametersReady ? qsTr("飞控参数列表尚未完整就绪")
              : qsTr("当前筛选条件下没有参数")
        color: BigScreenTheme.textWeak
        typographyRole: "caption"
    }

    Rectangle {
        x: 1076
        y: 176
        width: 4
        height: 466
        radius: 2
        color: Qt.rgba(0.10, 0.42, 0.48, 0.45)
        visible: parameterTable.contentHeight > parameterTable.height
        Rectangle {
            width: parent.width
            height: Math.max(40, parameterTable.visibleArea.heightRatio * parent.height)
            radius: parent.radius
            y: parameterTable.visibleArea.yPosition * parent.height
            color: BigScreenTheme.accentDim
        }
    }

    // ------------------------------------------------------- 右侧修改清单卡
    CardFrame {
        x: 1104
        y: 16
        width: 320
        height: 308
    }
    CardHeading {
        x: 1118
        y: 25
        iconSource: "/InstrumentValueIcons/view-list.svg"
        titleText: qsTr("修改清单 (%1)").arg(root._stagedCount)
    }
    Item {
        x: 1114
        y: 62
        width: 300
        height: 30

        TableCheckBox {
            x: 0
            anchors.verticalCenter: parent.verticalCenter
            checked: root._stagedCount > 0 && root._stagedSelectedCount === root._stagedCount
            interactive: root._stagedCount > 0
            onClicked: root._toggleAllStaged(root._stagedSelectedCount !== root._stagedCount)
        }
        QGCLabel {
            x: 26
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("全选")
            color: selectAllMouse.containsMouse ? BigScreenTheme.accentBright : BigScreenTheme.text
            typographyRole: "body"
            MouseArea {
                id: selectAllMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root._toggleAllStaged(true)
            }
        }
        QGCLabel {
            x: 86
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("取消选择")
            color: clearAllMouse.containsMouse ? BigScreenTheme.accentBright : BigScreenTheme.text
            typographyRole: "body"
            MouseArea {
                id: clearAllMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root._toggleAllStaged(false)
            }
        }
        QGCLabel {
            x: 182
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("仅显示勾选 (%1)").arg(root._stagedSelectedCount)
            color: root._showSelectedOnly ? BigScreenTheme.accent
                  : selectedOnlyMouse.containsMouse ? BigScreenTheme.accentBright
                                                    : BigScreenTheme.textSecondary
            typographyRole: "body"
            MouseArea {
                id: selectedOnlyMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root._showSelectedOnly = !root._showSelectedOnly
            }
        }
    }

    Rectangle {
        x: 1114
        y: 96
        width: 300
        height: 28
        radius: 4
        color: Qt.rgba(0.01, 0.07, 0.10, 0.9)

        QGCLabel {
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "#"
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
        }
        QGCLabel {
            x: 36
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("参数名称")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
        QGCLabel {
            x: 142
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("原值 \u2192 新值")
            color: BigScreenTheme.textWeak
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
    }

    Item {
        x: 1114
        y: 128
        width: 300
        height: 184
        clip: true

        Column {
            id: stagedColumn
            width: parent.width
            spacing: 4

            Repeater {
                model: {
                    const names = root._stagedNames
                    const result = []
                    for (let index = 0; index < names.length; ++index) {
                        const entry = root._staged[names[index]]
                        if (!entry) continue
                        if (root._showSelectedOnly && !entry.selected) continue
                        result.push(entry)
                    }
                    return result
                }

                Item {
                    id: stagedRowItem
                    required property var modelData
                    required property int index
                    width: stagedColumn.width
                    height: 38

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: stagedRowItem.modelData.status === "failed" ? Qt.rgba(0.95, 0.36, 0.36, 0.10)
                                                                           : Qt.rgba(0.02, 0.12, 0.15, 0.5)
                    }
                    TableCheckBox {
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        checked: stagedRowItem.modelData.selected
                        interactive: stagedRowItem.modelData.status === "staged"
                        onClicked: root._toggleStagedSelected(stagedRowItem.modelData.name,
                                                              !stagedRowItem.modelData.selected)
                    }
                    QGCLabel {
                        x: 30
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(stagedRowItem.index + 1)
                        color: BigScreenTheme.textWeak
                        typographyRole: "caption"
                    }
                    QGCLabel {
                        x: 48
                        width: 88
                        anchors.verticalCenter: parent.verticalCenter
                        text: stagedRowItem.modelData.name
                        color: BigScreenTheme.accent
                        typographyRole: "caption"
                        font.family: ScreenTools.fixedFontFamily
                        elide: Text.ElideRight
                    }
                    QGCLabel {
                        x: 142
                        width: 150
                        anchors.verticalCenter: parent.verticalCenter
                        text: stagedRowItem.modelData.oldText + " \u2192 " + stagedRowItem.modelData.newText
                        color: BigScreenTheme.text
                        typographyRole: "caption"
                        font.family: ScreenTools.fixedFontFamily
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    QGCLabel {
        x: 1114
        y: 134
        width: 300
        visible: root._visibleStagedCount === 0
        horizontalAlignment: Text.AlignHCenter
        text: qsTr("暂无修改")
        color: BigScreenTheme.textWeak
        typographyRole: "caption"
    }

    // ------------------------------------------------------- 右侧参数说明卡
    CardFrame {
        x: 1104
        y: 338
        width: 320
        height: 170
    }
    CardHeading {
        x: 1118
        y: 347
        iconSource: "/InstrumentValueIcons/document-add.svg"
        titleText: qsTr("参数说明")
    }
    QGCColoredImage {
        x: 1392
        y: 351
        width: 20
        height: 20
        source: "/InstrumentValueIcons/cheveron-up.svg"
        color: BigScreenTheme.textSecondary
        sourceSize.height: 20
        fillMode: Image.PreserveAspectFit
    }
    Rectangle {
        x: 1114
        y: 388
        width: 300
        height: 1
        color: BigScreenTheme.divider
    }
    QGCLabel {
        x: 1114
        y: 399
        width: 300
        text: root._selectedFact
              ? (root._selectedFact.name + "（" + (root._selectedFact.shortDescription !== ""
                                                   ? root._selectedFact.shortDescription : qsTr("未提供")) + "）")
              : qsTr("未选择参数")
        color: BigScreenTheme.text
        typographyRole: "subtitle"
        font.weight: ScreenTools.emphasisFontWeight
        elide: Text.ElideRight
    }
    QGCLabel {
        x: 1114
        y: 427
        width: 300
        text: root._selectedFact
              ? (root._selectedFact.longDescription !== "" ? root._selectedFact.longDescription
                                                           : qsTr("说明：飞控参数元数据未提供详细说明。"))
              : qsTr("说明：请选择参数查看说明。")
        color: BigScreenTheme.textSecondary
        typographyRole: "body"
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        elide: Text.ElideRight
        lineHeight: 1.35
    }

    // ------------------------------------------------------- 右侧状态说明卡
    CardFrame {
        x: 1104
        y: 522
        width: 320
        height: 124
    }
    CardHeading {
        x: 1118
        y: 531
        iconSource: "/InstrumentValueIcons/information-outline.svg"
        titleText: qsTr("状态说明")
    }
    Row {
        x: 1114
        y: 584
        spacing: 6
        Repeater {
            model: [
                { icon: "/InstrumentValueIcons/checkmark.svg", label: qsTr("一致"), tone: BigScreenTheme.green },
                { icon: "/InstrumentValueIcons/exclamation-outline.svg", label: qsTr("待写入"), tone: BigScreenTheme.amber },
                { icon: "/InstrumentValueIcons/refresh.svg", label: qsTr("写入中"), tone: BigScreenTheme.blue },
                { icon: "/InstrumentValueIcons/close.svg", label: qsTr("写入失败"), tone: BigScreenTheme.red }
            ]
            Rectangle {
                id: legendBlock
                required property var modelData
                width: 70
                height: 40
                radius: 5
                color: Qt.rgba(legendBlock.modelData.tone.r, legendBlock.modelData.tone.g,
                               legendBlock.modelData.tone.b, 0.10)
                border.width: 1
                border.color: Qt.rgba(legendBlock.modelData.tone.r, legendBlock.modelData.tone.g,
                                      legendBlock.modelData.tone.b, 0.35)

                QGCColoredImage {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 5
                    width: 14
                    height: 14
                    source: legendBlock.modelData.icon
                    color: legendBlock.modelData.tone
                    sourceSize.height: 14
                    fillMode: Image.PreserveAspectFit
                }
                QGCLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 22
                    text: legendBlock.modelData.label
                    color: legendBlock.modelData.tone
                    typographyRole: "micro"
                    font.weight: ScreenTools.emphasisFontWeight
                }
            }
        }
    }

    // ----------------------------------------------------------- 底部操作条
    CardFrame {
        id: actionBarCard
        x: 16
        y: 660
        width: 1408
        height: 56
        headerHeight: 0
    }

    ActionButton {
        x: 26
        y: 668
        width: 150
        height: 40
        iconSource: "/InstrumentValueIcons/refresh.svg"
        label: qsTr("读取参数")
        enabledState: root._connected
        onClicked: root._readParameters()
    }

    // 主操作：写入飞控（所有已修改参数自动进入待写入集合）
    Rectangle {
        x: 196
        y: 668
        width: 160
        height: 40
        radius: 6
        border.width: 1
        border.color: root._canWrite() ? BigScreenTheme.accentBright : BigScreenTheme.borderSoft
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: root._canWrite() ? BigScreenTheme.primaryTop : BigScreenTheme.controlDisabled }
            GradientStop { position: 1.0; color: root._canWrite() ? BigScreenTheme.primaryBottom : BigScreenTheme.controlDisabled }
        }
        Row {
            anchors.centerIn: parent
            spacing: 7
            QGCColoredImage {
                width: 18
                height: 18
                anchors.verticalCenter: parent.verticalCenter
                source: "/InstrumentValueIcons/arrow-simple-up.svg"
                color: root._canWrite() ? BigScreenTheme.textOnAccent : BigScreenTheme.textDisabled
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }
            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("写入飞控(%1)").arg(root._stagedCount)
                color: root._canWrite() ? BigScreenTheme.textOnAccent : BigScreenTheme.textDisabled
                typographyRole: "body"
                font.weight: ScreenTools.strongFontWeight
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: root._canWrite()
            cursorShape: Qt.PointingHandCursor
            onClicked: root._startWrite()
        }
    }

    ActionButton {
        x: 376
        y: 668
        width: 140
        height: 40
        iconSource: "/InstrumentValueIcons/save-disk.svg"
        label: qsTr("保存配置")
        enabledState: root._parametersReady
        onClicked: saveParameterDialog.openForSave()
    }
    ActionButton {
        x: 536
        y: 668
        width: 140
        height: 40
        iconSource: "/InstrumentValueIcons/folder.svg"
        label: qsTr("加载配置")
        enabledState: root._parametersReady
        onClicked: loadParameterDialog.openForLoad()
    }
    ActionButton {
        x: 696
        y: 668
        width: 140
        height: 40
        iconSource: "/InstrumentValueIcons/document.svg"
        label: qsTr("导出配置")
        enabledState: root._parametersReady
        onClicked: saveParameterDialog.openForSave()
    }
    ActionButton {
        x: 856
        y: 668
        width: 140
        height: 40
        iconSource: "/InstrumentValueIcons/refresh.svg"
        label: qsTr("修复默认")
        enabledState: root._parametersReady && !root._writeWaiting
        onClicked: {
            QGroundControl.showMessageDialog(root, qsTr("恢复固件默认值"),
                qsTr("将全部参数恢复为飞控固件默认值，是否继续？"),
                Dialog.Reset | Dialog.Cancel, function() { controller.resetAllToDefaults() })
        }
    }

    Rectangle {
        x: 1022
        y: 668
        width: 1
        height: 40
        color: BigScreenTheme.divider
    }

    QGCLabel {
        x: 1036
        y: 678
        text: qsTr("写入后回读校验")
        color: BigScreenTheme.text
        typographyRole: "body"
    }
    BsToggle {
        x: 1150
        y: 679
        checked: root.readbackAfterWrite
        enabled: root._connected
        tone: BigScreenTheme.green
        onToggled: root.readbackAfterWrite = checked
    }
    QGCLabel {
        x: 1135
        y: 678
        text: root.readbackAfterWrite ? qsTr("开") : qsTr("关")
        color: root.readbackAfterWrite ? BigScreenTheme.green : BigScreenTheme.textWeak
        typographyRole: "caption"
        font.weight: ScreenTools.strongFontWeight
    }

    // --------------------------------------------------------------- 提示条
    Rectangle {
        id: hintBar
        x: 16
        y: 728
        width: 1408
        height: 52
        radius: BigScreenTheme.panelRadius
        color: Qt.rgba(0.01, 0.06, 0.09, 0.55)
        border.width: 1
        border.color: BigScreenTheme.borderSoft
    }
    Row {
        anchors.centerIn: hintBar
        spacing: 10
        QGCColoredImage {
            width: 20
            height: 20
            anchors.verticalCenter: parent.verticalCenter
            source: "/InstrumentValueIcons/information-outline.svg"
            color: BigScreenTheme.textSecondary
            sourceSize.height: 20
            fillMode: Image.PreserveAspectFit
        }
        QGCLabel {
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (root._stageError !== "") return qsTr("参数校验未通过：%1").arg(root._stageError)
                if (root._writeWaiting) return qsTr("正在写入：%1").arg(root._writeName)
                if (root._writeQueue.length > 0 && root._writeCursor < 0 && controller.tuningError !== "")
                    return qsTr("写入状态：%1").arg(controller.tuningError)
                if (!root._connected) return qsTr("提示：未连接飞行器，参数读取与写入已锁定。")
                return qsTr("提示：当前修改 %1 项，点击“写入飞控”将批量下发勾选的参数，并自动回读校验，确认参数已生效。")
                       .arg(root._stagedCount)
            }
            color: root._stageError !== "" || controller.tuningError !== "" ? BigScreenTheme.amber
                                                                            : BigScreenTheme.text
            typographyRole: "body"
        }
    }
}
