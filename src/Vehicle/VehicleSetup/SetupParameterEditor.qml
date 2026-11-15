pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Item {
    id: root
    objectName: "parameterCenter_page"

    property var _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property bool _isFlight: _activeVehicle && _activeVehicle.supports.flightConfigurationLayout
    // The firmware plugin exposes only registered SIL-only profiles. The operator binds exactly one
    // tuning profile; this selection does not change the active Vehicle hardware identity.
    readonly property var _modelProfiles: _activeVehicle ? _activeVehicle.vehicleModelProfiles : []
    property int _selectedModelProfileIndex: -1
    readonly property var _selectedModelProfile: _selectedModelProfileIndex >= 0 &&
                                                   _selectedModelProfileIndex < _modelProfiles.length
                                                   ? _modelProfiles[_selectedModelProfileIndex] : null
    readonly property string _selectedModelProfileId: _selectedModelProfile ? _selectedModelProfile.id : ""
    readonly property bool _flightModelAvailable: _selectedModelProfile !== null
    readonly property int _modelParameterCount: _selectedModelProfile && _selectedModelProfile.parameterNames
                                                ? _selectedModelProfile.parameterNames.length : 0

    function _syncModelProfileSelection(resetSelection) {
        // A profile is a tuning authorization context, not a cosmetic model label.
        // Require an explicit operator choice after startup or active-vehicle changes.
        if (_modelProfiles.length === 0 || resetSelection ||
            _selectedModelProfileIndex >= _modelProfiles.length) {
            _selectedModelProfileIndex = -1
        }
    }

    Component.onCompleted: _syncModelProfileSelection(true)

    Connections {
        target: QGroundControl.multiVehicleManager
        function onActiveVehicleChanged() { root._syncModelProfileSelection(true) }
    }

    Connections {
        target: root._activeVehicle
        function onVehicleModelProfilesChanged() { root._syncModelProfileSelection(true) }
    }
    readonly property bool _linkHealthy: _activeVehicle && !_activeVehicle.vehicleLinkManager.communicationLost
    readonly property bool _parametersReady: _activeVehicle && _activeVehicle.parameterManager.parametersReady &&
                                              !_activeVehicle.parameterManager.missingParameters &&
                                              !_activeVehicle.parameterManager.parameterDownloadSkipped
    readonly property bool _pendingWrites: _activeVehicle && _activeVehicle.parameterManager.pendingWrites
    readonly property string _vehicleName: _activeVehicle ? _activeVehicle.vehicleTypeString : qsTr("未连接飞行器")
    readonly property string _vehicleLayout: !_activeVehicle ? qsTr("等待飞行器连接")
                                                : (_activeVehicle.multiRotor
                                                   ? (_activeVehicle.xConfigMotors ? qsTr("X 型多旋翼") : qsTr("多旋翼"))
                                                   : _activeVehicle.fixedWing ? qsTr("固定翼")
                                                   : _activeVehicle.vtol ? qsTr("VTOL") : _vehicleName)

    readonly property color bg: "#04151D"
    readonly property color panel: "#082631"
    readonly property color borderColor: "#087783"
    readonly property color cyan: "#18DDE2"
    readonly property color mainText: "#E8F4F6"
    readonly property color mutedText: "#91ADB6"
    readonly property color green: "#37DF8A"
    readonly property color amber: "#E9B34F"
    readonly property color red: "#EF6D78"
    // Preserve the reference layout on wide displays and progressively reflow below 1280/900 px.
    readonly property bool _mediumLayout: width < 1280
    readonly property bool _narrowLayout: width < 900
    readonly property real gap: Math.max(6, ScreenTools.defaultFontPixelWidth * 0.6)
    property int activeDomain: 0

    onActiveDomainChanged: {
        if (dashboardLoader.item && typeof dashboardLoader.item.syncParameterDomain === "function") {
            dashboardLoader.item.syncParameterDomain()
        }
    }

    Loader {
        id: dashboardLoader
        anchors.fill: parent
        sourceComponent: root._isFlight ? dashboardComponent : legacyEditorComponent
    }

    Component {
        id: legacyEditorComponent
        ParameterEditor { anchors.fill: parent }
    }

    Component {
        id: dashboardComponent
        Item {
            id: dashboardRoot
            objectName: "parameterCenter_dashboard"
            anchors.fill: parent
            property bool parameterDomainAvailable: false
            property string targetValueText: ""
            property var responseSamples: []
            property var parameterChangeMarkers: []
            property var pendingParameterChangeMarkers: []
            // Audit records survive telemetry/profile resets while this page remains open.
            // Only PARAM_VALUE-confirmed writes are recorded; this is not a persistent log.
            property var parameterAuditHistory: []
            property int parameterAuditSequence: 0
            property string parameterChangeSummary: ""
            property string lastControlTimestamp: ""
            property string lastControlBootId: ""
            property string lastControlProfileId: ""
            property bool parameterApplyConfirmed: false
            readonly property int activeWorkflowStep: {
                if (!root._activeVehicle || !root._flightModelAvailable || !modelProfileBound) {
                    return 0
                }
                if (parameterApplyConfirmed) {
                    return 4
                }
                if (root.activeDomain === 7) {
                    return 3
                }
                if (root.activeDomain === 6 || selectedFact) {
                    return 2
                }
                return 1
            }
            readonly property var selectedFact: parameterEditorLoader.item ? parameterEditorLoader.item.selectedFact : null
            readonly property bool controlTelemetryAvailable: {
                const telemetry = root._activeVehicle ? root._activeVehicle.flightTelemetry : null
                return root._linkHealthy && telemetry !== null && telemetry.factExists("controlAvailable") &&
                       telemetry.getFact("controlAvailable").value &&
                       telemetry.familyStale["control"] === false
            }
            property bool responseGapPending: false
            onControlTelemetryAvailableChanged: {
                if (!controlTelemetryAvailable) {
                    responseGapPending = true
                    if (pendingParameterChangeMarkers.length > 0) {
                        markPendingParameterAuditsUncorrelated(qsTr("未关联 · 控制遥测中断"))
                        parameterChangeSummary = qsTr("控制遥测中断，待关联的参数确认已取消标记")
                    }
                }
            }
            readonly property var lastResponseSample: responseSamples.length > 0
                                                       ? responseSamples[responseSamples.length - 1] : null
            readonly property var responseSampleStats: {
                const samples = responseSamples
                if (samples.length === 0) {
                    return null
                }
                let minValue = Number.POSITIVE_INFINITY
                let maxValue = Number.NEGATIVE_INFINITY
                let sum = 0
                for (let i = 0; i < samples.length; i++) {
                    minValue = Math.min(minValue, samples[i].value)
                    maxValue = Math.max(maxValue, samples[i].value)
                    sum += samples[i].value
                }
                return {
                    count: samples.length,
                    min: minValue,
                    max: maxValue,
                    average: sum / samples.length,
                    durationSeconds: Math.max(0, samples[samples.length - 1].time - samples[0].time) / 1000000
                }
            }
            readonly property bool targetValueValid: {
                if (!selectedFact || targetValueText.trim() === "") {
                    return false
                }
                const candidate = Number(targetValueText)
                return Number.isFinite(candidate) &&
                       candidate >= Number(selectedFact.min) &&
                       candidate <= Number(selectedFact.max)
            }
            readonly property var confirmedValue: parameterEditorLoader.item ? parameterEditorLoader.item.confirmedValue : undefined
            readonly property bool tuningBusy: parameterEditorLoader.item ? parameterEditorLoader.item.tuningBusy : false
            readonly property bool modelProfileBound: parameterEditorLoader.item ? parameterEditorLoader.item.modelProfileBound : false
            readonly property string tuningStatus: parameterEditorLoader.item ? parameterEditorLoader.item.tuningStatus : qsTr("请选择参数")
            readonly property string tuningError: parameterEditorLoader.item ? parameterEditorLoader.item.tuningError : ""
            readonly property bool canApplySelectedValue: parameterEditorLoader.item ? parameterEditorLoader.item.canApplySelectedValue : false
            readonly property bool canReadbackSelectedValue: parameterEditorLoader.item ? parameterEditorLoader.item.canReadbackSelectedValue : false
            readonly property bool canRestorePreviousValue: parameterEditorLoader.item ? parameterEditorLoader.item.canRestorePreviousValue : false

            onSelectedFactChanged: {
                targetValueText = selectedFact ? selectedFact.valueString : ""
                parameterApplyConfirmed = false
            }

            function applySelectedValue() {
                return parameterEditorLoader.item
                        ? parameterEditorLoader.item.applySelectedValue(targetValueText) : false
            }
            function refreshSelectedValue() {
                return parameterEditorLoader.item ? parameterEditorLoader.item.refreshSelectedValue() : false
            }
            function restorePreviousValue() {
                return parameterEditorLoader.item ? parameterEditorLoader.item.restorePreviousValue() : false
            }

            function parameterTypeLabel(fact) {
                if (!fact) {
                    return qsTr("—")
                }
                if (fact.typeIsBool) {
                    return qsTr("布尔")
                }
                if (fact.typeIsString) {
                    return qsTr("文本")
                }
                return qsTr("数值")
            }

            function parameterDependencySummary(fact) {
                if (!fact) {
                    return qsTr("—")
                }
                const dependencies = fact.dependencies || []
                if (dependencies.length === 0) {
                    return qsTr("未声明（不推断）")
                }
                const names = []
                for (let i = 0; i < dependencies.length; i++) {
                    const dependency = dependencies[i]
                    if (typeof dependency === "string" && dependency.trim() !== "") {
                        names.push(dependency)
                    } else if (dependency && typeof dependency.name === "string" &&
                               dependency.name.trim() !== "") {
                        names.push(dependency.name)
                    } else {
                        names.push(qsTr("未知依赖项"))
                    }
                }
                return names.join("、")
            }

            function parameterValidationSummary(fact) {
                if (!fact) {
                    return qsTr("—")
                }
                const rules = fact.validationRules || []
                if (rules.length === 0) {
                    return qsTr("未声明（不推断）")
                }
                const types = []
                for (let i = 0; i < rules.length; i++) {
                    const rule = rules[i]
                    types.push(rule && typeof rule.type === "string" && rule.type.trim() !== ""
                               ? rule.type : qsTr("未知规则类型"))
                }
                return types.join("、")
            }

            function parameterSourceKindLabel(fact) {
                if (!fact) {
                    return qsTr("—")
                }
                switch (fact.sourceKind) {
                case "scalar": return qsTr("标量")
                case "vector": return qsTr("向量")
                case "matrix": return qsTr("矩阵")
                case "stored": return qsTr("存储项")
                default: return qsTr("未登记")
                }
            }

            function parameterIncrementLabel(fact) {
                if (!fact) {
                    return qsTr("—")
                }
                const increment = Number(fact.increment)
                return Number.isFinite(increment)
                       ? increment.toFixed(Math.max(0, Math.min(6, fact.decimalPlaces)))
                       : qsTr("未声明")
            }

            function updateParameterAuditRecord(auditId, correlationStatus, controlTimestampUs, controlSolveTimeUs) {
                const history = parameterAuditHistory.slice()
                for (let i = 0; i < history.length; i++) {
                    const existing = history[i]
                    if (existing.id !== auditId) {
                        continue
                    }
                    history[i] = {
                        id: existing.id,
                        timestamp: existing.timestamp,
                        vehicleSystemId: existing.vehicleSystemId,
                        profileId: existing.profileId,
                        profileDisplayName: existing.profileDisplayName,
                        vehicleFamily: existing.vehicleFamily,
                        modelVariants: existing.modelVariants,
                        controlLaw: existing.controlLaw,
                        componentId: existing.componentId,
                        parameterName: existing.parameterName,
                        previousValue: existing.previousValue,
                        confirmedValue: existing.confirmedValue,
                        bootId: existing.bootId,
                        telemetryProfileId: existing.telemetryProfileId,
                        telemetryTimestampUs: existing.telemetryTimestampUs,
                        correlationStatus: correlationStatus,
                        correlatedControlTimestampUs: controlTimestampUs === undefined
                                                     ? existing.correlatedControlTimestampUs : controlTimestampUs,
                        correlatedSolveTimeUs: controlSolveTimeUs === undefined
                                                ? existing.correlatedSolveTimeUs : controlSolveTimeUs
                    }
                    parameterAuditHistory = history
                    return
                }
            }

            function markPendingParameterAuditsUncorrelated(statusText) {
                const pending = pendingParameterChangeMarkers.slice()
                for (let i = 0; i < pending.length; i++) {
                    updateParameterAuditRecord(pending[i].auditId, statusText)
                }
                pendingParameterChangeMarkers = []
            }

            function resetResponseHistory(reason) {
                markPendingParameterAuditsUncorrelated(qsTr("未关联 · 遥测上下文已重置"))
                responseSamples = []
                responseGapPending = false
                parameterChangeMarkers = []
                pendingParameterChangeMarkers = []
                lastControlTimestamp = ""
                lastControlBootId = ""
                lastControlProfileId = ""
                parameterChangeSummary = reason
                responseCanvas.requestPaint()
            }

            function recordParameterWriteConfirmed(componentId, parameterName, previousValue, confirmedValue) {
                parameterApplyConfirmed = true
                const profile = root._selectedModelProfile
                const now = Date.now()
                parameterAuditSequence += 1
                const auditId = String(now) + "-" + String(parameterAuditSequence)
                const auditRecord = {
                    id: auditId,
                    timestamp: now,
                    vehicleSystemId: root._activeVehicle ? root._activeVehicle.id : -1,
                    profileId: root._selectedModelProfileId,
                    profileDisplayName: profile && profile.displayName ? profile.displayName : root._selectedModelProfileId,
                    vehicleFamily: profile && profile.vehicleFamily ? profile.vehicleFamily : qsTr("未登记"),
                    modelVariants: profile && profile.modelVariants ? profile.modelVariants.join(", ") : qsTr("未登记"),
                    controlLaw: profile && profile.controlLaw ? profile.controlLaw : qsTr("未登记"),
                    componentId: componentId,
                    parameterName: parameterName,
                    previousValue: String(previousValue),
                    confirmedValue: String(confirmedValue),
                    bootId: lastControlBootId,
                    telemetryProfileId: lastControlProfileId,
                    telemetryTimestampUs: lastControlTimestamp,
                    correlationStatus: qsTr("等待首帧控制遥测"),
                    correlatedControlTimestampUs: 0,
                    correlatedSolveTimeUs: 0
                }
                parameterAuditHistory = [auditRecord].concat(parameterAuditHistory).slice(0, 40)

                if (!controlTelemetryAvailable || responseGapPending ||
                    lastControlBootId === "" || lastControlTimestamp === "" || lastControlProfileId === "") {
                    updateParameterAuditRecord(auditId, qsTr("未关联 · 缺少遥测基线"))
                    parameterChangeSummary =
                        qsTr("参数 %1：%2 → %3 已收到 PARAM_VALUE 确认；缺少同一启动会话的遥测基线，未标记曲线")
                            .arg(parameterName).arg(String(previousValue)).arg(String(confirmedValue))
                    return
                }

                const pending = pendingParameterChangeMarkers.slice()
                pending.push({
                    auditId: auditId,
                    componentId: componentId,
                    name: parameterName,
                    previousValue: String(previousValue),
                    value: String(confirmedValue),
                    bootId: lastControlBootId,
                    profileId: lastControlProfileId,
                    afterTimestamp: Number(lastControlTimestamp)
                })
                if (pending.length > 16) {
                    const dropped = pending.shift()
                    updateParameterAuditRecord(dropped.auditId, qsTr("未关联 · 遥测等待队列已满"))
                }
                pendingParameterChangeMarkers = pending
                parameterChangeSummary = qsTr("参数 %1：%2 → %3 已收到飞控确认，等待同一启动会话与控制配置的下一帧控制遥测")
                                             .arg(parameterName).arg(String(previousValue)).arg(String(confirmedValue))
            }

            function captureControlSample() {
                if (!controlTelemetryAvailable || !root._parametersReady || !modelProfileBound) {
                    return
                }

                const telemetry = root._activeVehicle ? root._activeVehicle.flightTelemetry : null
                if (!telemetry || !telemetry.factExists("controlAvailable") ||
                    !telemetry.factExists("controlTimeBootUs") ||
                    !telemetry.factExists("controlBootId") ||
                    !telemetry.factExists("controlProfileId") ||
                    !telemetry.factExists("controlSolveTimeUs")) {
                    return
                }

                const timestamp = Number(telemetry.getFact("controlTimeBootUs").value)
                const timestampText = String(timestamp)
                const bootIdText = telemetry.getFact("controlBootId").valueString
                const profileIdText = telemetry.getFact("controlProfileId").valueString
                if (!Number.isSafeInteger(timestamp) || timestamp <= 0 ||
                    bootIdText === "" || profileIdText === "") {
                    return
                }

                const sameSession = bootIdText === lastControlBootId && profileIdText === lastControlProfileId
                if (sameSession && timestampText === lastControlTimestamp) {
                    return
                }
                const sessionChanged =
                    (dashboardRoot.lastControlBootId !== "" &&
                     bootIdText !== dashboardRoot.lastControlBootId) ||
                    (dashboardRoot.lastControlProfileId !== "" &&
                     profileIdText !== dashboardRoot.lastControlProfileId) ||
                    (dashboardRoot.lastControlTimestamp !== "" &&
                     timestamp <= Number(dashboardRoot.lastControlTimestamp))
                if (sessionChanged) {
                    const hadParameterMarkers = dashboardRoot.parameterChangeMarkers.length > 0 ||
                                                 dashboardRoot.pendingParameterChangeMarkers.length > 0
                    dashboardRoot.markPendingParameterAuditsUncorrelated(
                        qsTr("未关联 · 飞控启动/控制配置/时间轴变化"))
                    dashboardRoot.responseSamples = []
                    dashboardRoot.parameterChangeMarkers = []
                    dashboardRoot.pendingParameterChangeMarkers = []
                    dashboardRoot.lastControlTimestamp = ""
                    if (hadParameterMarkers) {
                        dashboardRoot.parameterChangeSummary =
                            qsTr("飞控启动会话、控制配置或时间戳发生变化，已清空旧参数确认标记")
                    }
                }
                const solveTimeUs = Number(telemetry.getFact("controlSolveTimeUs").value)
                if (!Number.isFinite(solveTimeUs) || solveTimeUs < 0) {
                    return
                }

                const samples = dashboardRoot.responseSamples.slice()
                samples.push({ time: timestamp, value: solveTimeUs, gapBefore: responseGapPending })
                responseGapPending = false
                if (samples.length > 120) {
                    samples.shift()
                }

                const pending = dashboardRoot.pendingParameterChangeMarkers.slice()
                const waiting = []
                const correlated = []
                for (let i = 0; i < pending.length; i++) {
                    const marker = pending[i]
                    if (marker.bootId !== bootIdText || marker.profileId !== profileIdText) {
                        continue
                    }
                    if (timestamp > marker.afterTimestamp) {
                        correlated.push({
                            auditId: marker.auditId,
                            time: timestamp,
                            name: marker.name,
                            previousValue: marker.previousValue,
                            value: marker.value,
                            componentId: marker.componentId,
                            solveTimeUs: solveTimeUs
                        })
                    } else {
                        waiting.push(marker)
                    }
                }
                dashboardRoot.pendingParameterChangeMarkers = waiting
                if (correlated.length > 0) {
                    const markers = dashboardRoot.parameterChangeMarkers.concat(correlated)
                    dashboardRoot.parameterChangeMarkers = markers.slice(-16)
                    for (let i = 0; i < correlated.length; i++) {
                        dashboardRoot.updateParameterAuditRecord(
                            correlated[i].auditId,
                            qsTr("已关联 · 确认后的首帧控制遥测"),
                            correlated[i].time,
                            correlated[i].solveTimeUs)
                    }
                    const latestMarker = correlated[correlated.length - 1]
                    dashboardRoot.parameterChangeSummary =
                        qsTr("参数 %1：%2 → %3 已确认；标记对应确认后的首帧控制遥测（非因果结论）")
                            .arg(latestMarker.name).arg(latestMarker.previousValue).arg(latestMarker.value)
                }

                if (samples.length > 0) {
                    const firstTimestamp = samples[0].time
                    dashboardRoot.parameterChangeMarkers =
                        dashboardRoot.parameterChangeMarkers.filter(marker => marker.time >= firstTimestamp)
                }
                dashboardRoot.responseSamples = samples
                dashboardRoot.lastControlTimestamp = timestampText
                dashboardRoot.lastControlBootId = bootIdText
                dashboardRoot.lastControlProfileId = profileIdText
                responseCanvas.requestPaint()
            }

            Connections {
                target: root._activeVehicle ? root._activeVehicle.flightTelemetry : null
                function onControlStatusUpdated() {
                    dashboardRoot.captureControlSample()
                }
            }

            function domainCategoryName(domainIndex) {
                if (!root._flightModelAvailable) {
                    return "__NO_PARAMETER_DOMAIN__"
                }
                switch (domainIndex) {
                case 0: return "VEHICLE_MODEL"
                case 1: return "FMS"
                case 2: return "CONTROL"
                case 3: return "INS"
                case 4: return "PLANT"
                case 5: return "ACTUATOR"
                case 6: return "__NO_PARAMETER_DOMAIN__"
                case 7: return "SIMULATION"
                default: return ""
                }
            }

            function syncParameterDomain() {
                parameterDomainAvailable = false
                if (parameterEditorLoader.item) {
                    if (!parameterEditorLoader.item.modelProfileBound) {
                        parameterEditorLoader.item.selectCategoryByName("__NO_PARAMETER_DOMAIN__")
                        return
                    }
                    const categoryName = domainCategoryName(root.activeDomain)
                    const hasCategory = categoryName !== "" && parameterEditorLoader.item.hasCategory(categoryName)
                    parameterEditorLoader.item.selectCategoryByName(categoryName)
                    parameterDomainAvailable = hasCategory
                }
            }

            Rectangle { anchors.fill: parent; color: root.bg }

            Flickable {
                id: dashboardScroll
                anchors.fill: parent
                clip: true
                contentWidth: width
                contentHeight: dashboardLayout.height + root.gap * 2
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height
                ScrollBar.vertical: ScrollBar {
                    policy: dashboardScroll.contentHeight > dashboardScroll.height
                            ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                }

                ColumnLayout {
                    id: dashboardLayout
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: root.gap
                    height: root._mediumLayout
                            ? implicitHeight
                            : Math.max(dashboardScroll.height - root.gap * 2, 680)
                    spacing: root.gap

        // Single active aircraft binding and five-step flow.
        GridLayout {
            Layout.fillWidth: true
            columns: root._narrowLayout ? 1 : 2
            columnSpacing: root.gap
            rowSpacing: root.gap
            Layout.preferredHeight: root._narrowLayout
                                  ? Math.max(202, ScreenTools.defaultFontPixelHeight * 14)
                                  : Math.max(66, ScreenTools.defaultFontPixelHeight * 6.2)

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: root._narrowLayout ? -1 : Math.max(290, root.width * 0.31)
                Layout.preferredHeight: root._narrowLayout ? 76 : -1
                Layout.fillHeight: true
                radius: 7
                color: root.panel
                border.color: root.cyan
                border.width: 1
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: root.gap
                    spacing: root.gap
                    Rectangle {
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 42
                        radius: 8
                        color: "#0A4550"
                        border.color: "#137F89"
                        QGCLabel {
                            anchors.centerIn: parent
                            text: "UAV"
                            color: root.cyan
                            font.pointSize: ScreenTools.subtitleFontPointSize
                            font.weight: ScreenTools.strongFontWeight
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        QGCLabel {
                            text: qsTr("当前飞行器（唯一绑定）")
                            color: root.mainText
                            font.pointSize: ScreenTools.bodyEmphasisFontPointSize
                            font.weight: ScreenTools.strongFontWeight
                        }
                        QGCLabel {
                            text: qsTr("Active Aircraft · Single Binding")
                            color: root.mutedText
                            font.pointSize: ScreenTools.captionFontPointSize
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: 5
                            color: "#06202A"
                            border.color: "#0B6975"
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 9
                                anchors.rightMargin: 8
                                QGCLabel {
                                    Layout.fillWidth: true
                                    text: root._activeVehicle ? root._vehicleName + " · " + root._vehicleLayout : qsTr("尚未绑定飞行器")
                                    color: root._activeVehicle ? root.mainText : root.mutedText
                                    font.pointSize: ScreenTools.bodyFontPointSize
                                    elide: Text.ElideRight
                                }
                                ComboBox {
                                    id: modelProfileSelector
                                    objectName: "parameterCenter_modelSelector"
                                    Layout.preferredWidth: Math.min(178, Math.max(120, root.width * 0.32))
                                    Layout.preferredHeight: 30
                                    model: root._modelProfiles
                                    textRole: "displayName"
                                    currentIndex: root._selectedModelProfileIndex
                                    // Selects one registered parameter-tuning profile; does not change the Vehicle hardware type.
                                    enabled: root._modelProfiles.length > 0 && !root._pendingWrites &&
                                             !dashboardRoot.tuningBusy
                                    onActivated: index => {
                                        root._selectedModelProfileIndex = index
                                        dashboardRoot.parameterApplyConfirmed = false
                                        if (dashboardLoader.item &&
                                            typeof dashboardLoader.item.resetResponseHistory === "function") {
                                            dashboardLoader.item.resetResponseHistory(
                                                qsTr("机型调参上下文已切换，已清空遥测与参数确认标记"))
                                        }
                                        if (dashboardLoader.item &&
                                            typeof dashboardLoader.item.syncParameterDomain === "function") {
                                            dashboardLoader.item.syncParameterDomain()
                                        }
                                    }
                                    font.pointSize: ScreenTools.captionFontPointSize
                                    contentItem: QGCLabel {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 26
                                        text: root._selectedModelProfile ? (parameterEditorLoader.status !== Loader.Ready ? modelProfileSelector.currentText : (dashboardRoot.modelProfileBound ? modelProfileSelector.currentText : qsTr("机型配置校验失败"))) : (root._modelProfiles.length > 0 ? qsTr("请选择机型配置") : qsTr("未登记可调机型"))
                                        color: root._selectedModelProfile && (parameterEditorLoader.status !== Loader.Ready || dashboardRoot.modelProfileBound) ? root.cyan : (root._selectedModelProfile ? root.red : root.mutedText)
                                        font.pointSize: ScreenTools.captionFontPointSize
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                    }
                                    background: Rectangle {
                                        radius: 5
                                        color: "#06202A"
                                        border.width: 1
                                        border.color: root._selectedModelProfile && (parameterEditorLoader.status !== Loader.Ready || dashboardRoot.modelProfileBound) ? root.cyan : (root._selectedModelProfile ? root.red : "#16424C")
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: root._narrowLayout ? Math.max(110, ScreenTools.defaultFontPixelHeight * 7) : -1
                Layout.fillHeight: true
                radius: 7
                color: root.panel
                border.color: "#0B5964"
                border.width: 1
                GridLayout {
                    objectName: "parameterCenter_workflow"
                    anchors.fill: parent
                    anchors.margins: root.gap
                    columns: root._narrowLayout ? 3 : 5
                    rowSpacing: root.gap
                    columnSpacing: root.gap
                    uniformCellWidths: true
                    uniformCellHeights: true
                    Repeater {
                        model: [
                            { n: "1", title: qsTr("选择机型"), sub: qsTr("绑定当前飞行器") },
                            { n: "2", title: qsTr("选择参数域"), sub: qsTr("选择需要调优的模块") },
                            { n: "3", title: qsTr("在线调参"), sub: qsTr("实时调节与效果评估") },
                            { n: "4", title: qsTr("仿真验证"), sub: qsTr("仿真与稳定性验证") },
                            { n: "5", title: qsTr("应用与保存"), sub: qsTr("写入并回读确认") }
                        ]
                        delegate: Rectangle {
                            id: workflowStep
                            required property int index
                            required property var modelData
                            readonly property bool stepReady: index === 0 ||
                                (dashboardRoot.modelProfileBound &&
                                 (index === 1 || (index === 2 && dashboardRoot.selectedFact) ||
                                  (index === 4 && dashboardRoot.canApplySelectedValue)))
                            readonly property bool stepComplete: (index === 0 && dashboardRoot.modelProfileBound) ||
                                (index === 1 && !!dashboardRoot.selectedFact) ||
                                (index === 4 && dashboardRoot.parameterApplyConfirmed)
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 5
                            color: index === dashboardRoot.activeWorkflowStep
                                   ? "#0A4652"
                                   : stepComplete ? "#082F31" : "#071F29"
                            border.width: index === dashboardRoot.activeWorkflowStep ? 1.5 : 1
                            border.color: index === dashboardRoot.activeWorkflowStep
                                          ? root.cyan
                                          : stepComplete ? root.green : "#16424C"
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 5
                                spacing: 5
                                Rectangle {
                                    Layout.preferredWidth: 25
                                    Layout.preferredHeight: 25
                                    radius: 13
                                    color: workflowStep.index === dashboardRoot.activeWorkflowStep
                                           ? root.cyan
                                           : workflowStep.stepComplete ? root.green : "#24424D"
                                    QGCLabel {
                                        anchors.centerIn: parent
                                        text: workflowStep.modelData.n
                                        color: workflowStep.index === dashboardRoot.activeWorkflowStep || workflowStep.stepComplete ? "#04232A" : "#B6C9CE"
                                        font.pointSize: ScreenTools.bodyFontPointSize
                                        font.weight: ScreenTools.strongFontWeight
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    QGCLabel {
                                        Layout.fillWidth: true
                                        text: workflowStep.modelData.title
                                        color: workflowStep.index === dashboardRoot.activeWorkflowStep
                                               ? root.mainText
                                               : workflowStep.stepComplete ? root.green : root.mutedText
                                        font.pointSize: ScreenTools.bodyEmphasisFontPointSize
                                        font.weight: workflowStep.index === dashboardRoot.activeWorkflowStep
                                                      ? ScreenTools.strongFontWeight : ScreenTools.emphasisFontWeight
                                        elide: Text.ElideRight
                                    }
                                    QGCLabel {
                                        Layout.fillWidth: true
                                        text: workflowStep.modelData.sub
                                        visible: !root._narrowLayout
                                        color: root.mutedText
                                        font.pointSize: ScreenTools.microFontPointSize
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: workflowStep.stepReady
                                onClicked: {
                                    if (workflowStep.index === 0) {
                                        root.activeDomain = 0
                                    } else if (workflowStep.index === 1) {
                                        root.activeDomain = 2
                                    } else if (workflowStep.index === 2 || workflowStep.index === 4) {
                                        const cardY = tuningPanel.mapToItem(dashboardScroll.contentItem, 0, 0).y
                                        dashboardScroll.contentY = Math.min(cardY, Math.max(0, dashboardScroll.contentHeight - dashboardScroll.height))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        GridLayout {
            id: workArea
            columns: root._narrowLayout ? 1 : 2
            columnSpacing: root.gap
            rowSpacing: root.gap
            Layout.fillWidth: true
            Layout.fillHeight: !root._mediumLayout
            Layout.preferredHeight: root._mediumLayout ? dashboardContent.implicitHeight : -1

            // Eight parameter domains.
            Rectangle {
                visible: !root._narrowLayout
                Layout.preferredWidth: Math.max(150, Math.min(190, root.width * 0.12))
                Layout.fillHeight: true
                radius: 7
                color: root.panel
                border.color: "#0B5964"
                border.width: 1
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 7
                    spacing: 5
                    QGCLabel {
                        text: qsTr("参数域")
                        color: root.mainText
                        font.pointSize: ScreenTools.bodyEmphasisFontPointSize
                        font.weight: ScreenTools.strongFontWeight
                    }
                    QGCLabel { text: qsTr("Parameter Domain"); color: root.mutedText; font.pointSize: ScreenTools.captionFontPointSize }
                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#14505B" }
                    Repeater {
                        model: [
                            { title: qsTr("飞行器与模型"), sub: qsTr("Aircraft & Model") },
                            { title: qsTr("FMS 任务参数"), sub: qsTr("FMS Mission Params") },
                            { title: qsTr("CONTROL 控制器"), sub: qsTr("Control Parameters") },
                            { title: qsTr("INS 导航参数"), sub: qsTr("INS Parameters") },
                            { title: qsTr("Plant 动力学模型"), sub: qsTr("Plant Dynamic Model") },
                            { title: qsTr("执行器配置"), sub: qsTr("Actuator Configuration") },
                            { title: qsTr("在线调参"), sub: qsTr("Online Tuning") },
                            { title: qsTr("仿真与验证"), sub: qsTr("Simulation & Validation") }
                        ]
                        delegate: Rectangle {
                            id: domainCard
                            required property int index
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(47, ScreenTools.defaultFontPixelHeight * 4.5)
                            radius: 5
                            color: root.activeDomain === index ? "#0A4652" : "transparent"
                            border.width: root.activeDomain === index ? 1 : 0
                            border.color: root.cyan
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 7
                                anchors.rightMargin: 4
                                spacing: 6
                                Rectangle {
                                    Layout.preferredWidth: 24
                                    Layout.preferredHeight: 24
                                    radius: 5
                                    color: root.activeDomain === domainCard.index ? "#0C6570" : "#10313C"
                                    QGCLabel {
                                        anchors.centerIn: parent
                                        text: (domainCard.index + 1).toString()
                                        color: root.activeDomain === domainCard.index ? root.cyan : root.mutedText
                                        font.pointSize: ScreenTools.captionFontPointSize
                                        font.weight: ScreenTools.strongFontWeight
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    QGCLabel {
                                        Layout.fillWidth: true
                                        text: domainCard.modelData.title
                                        color: root.activeDomain === domainCard.index ? root.mainText : "#C4D6DA"
                                        font.pointSize: ScreenTools.bodyFontPointSize
                                        elide: Text.ElideRight
                                    }
                                    QGCLabel {
                                        Layout.fillWidth: true
                                        text: domainCard.modelData.sub
                                        color: root.mutedText
                                        font.pointSize: ScreenTools.microFontPointSize
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                            MouseArea { anchors.fill: parent; onClicked: root.activeDomain = domainCard.index }
                        }
                    }
                    Item { Layout.fillHeight: true }
                    QGCLabel {
                        Layout.fillWidth: true
                        text: !root._activeVehicle ? qsTr("等待飞行器连接")
                              : root._modelProfiles.length === 0 ? qsTr("当前固件未登记可调机型")
                              : !root._flightModelAvailable ? qsTr("等待操作者选择机型配置")
                              : !root._parametersReady ? qsTr("等待参数列表完整下载")
                              : parameterEditorLoader.status !== Loader.Ready ? qsTr("正在校验参数清单")
                              : dashboardRoot.modelProfileBound ? qsTr("已按机型白名单过滤")
                              : qsTr("参数映射校验失败，编辑已锁定")
                        color: root.mutedText
                        font.pointSize: ScreenTools.microFontPointSize
                        wrapMode: Text.WordWrap
                    }
                }
            }

            ColumnLayout {
                id: dashboardContent
                Layout.fillWidth: true
                Layout.fillHeight: !root._mediumLayout
                Layout.preferredHeight: root._mediumLayout ? implicitHeight : -1
                spacing: root.gap

                ComboBox {
                    id: compactDomainSelector
                    objectName: "parameterCenter_domainSelector"
                    visible: root._narrowLayout
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    model: [
                        qsTr("飞行器与模型"),
                        qsTr("FMS 任务参数"),
                        qsTr("CONTROL 控制器"),
                        qsTr("INS 导航参数"),
                        qsTr("Plant 动力学模型"),
                        qsTr("执行器配置"),
                        qsTr("在线调参"),
                        qsTr("仿真与验证")
                    ]
                    currentIndex: root.activeDomain
                    onActivated: index => root.activeDomain = index
                    background: Rectangle {
                        radius: 5
                        color: root.panel
                        border.color: root.cyan
                    }
                }

                // Upper dashboard row.
                GridLayout {
                    columns: root._narrowLayout ? 1 : root._mediumLayout ? 2 : 3
                    columnSpacing: root.gap
                    rowSpacing: root.gap
                    Layout.fillWidth: true
                    Layout.preferredHeight: root._narrowLayout ? 650
                                           : root._mediumLayout ? 430
                                           : Math.max(200, workArea.height * 0.36)

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredWidth: root.width * 0.34
                        Layout.preferredHeight: root._narrowLayout ? 220
                                                : root._mediumLayout ? 210
                                                : Math.max(200, workArea.height * 0.36)
                        Layout.fillHeight: true
                        radius: 7
                        color: root.panel
                        border.color: root.borderColor
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: root.gap
                            spacing: 5
                            RowLayout {
                                Layout.fillWidth: true
                                QGCLabel {
                                    text: qsTr("当前飞行器数字孪生")
                                    color: root.mainText
                                    font.pointSize: ScreenTools.subtitleFontPointSize
                                    font.weight: ScreenTools.strongFontWeight
                                }
                                Item { Layout.fillWidth: true }
                                QGCLabel { text: "DIGITAL TWIN"; color: root.cyan; font.pointSize: ScreenTools.microFontPointSize }
                            }
                            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#14505B" }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 8
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 5
                                    color: "#06202A"
                                    border.color: "#10434E"
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        source: root._activeVehicle ? root._activeVehicle.vehicleImageOpaque : ""
                                        fillMode: Image.PreserveAspectFit
                                        visible: root._activeVehicle && root._activeVehicle.vehicleImageOpaque !== ""
                                    }
                                    QGCLabel {
                                        anchors.centerIn: parent
                                        visible: !root._activeVehicle || root._activeVehicle.vehicleImageOpaque === ""
                                        text: qsTr("等待机型轮廓资源")
                                        color: root.mutedText
                                        font.pointSize: ScreenTools.captionFontPointSize
                                    }
                                }
                                ColumnLayout {
                                    Layout.preferredWidth: Math.max(145, parent.width * 0.42)
                                    Layout.fillHeight: true
                                    spacing: 4
                                    QGCLabel {
                                        Layout.fillWidth: true
                                        text: root._vehicleLayout
                                        color: root.mainText
                                        font.pointSize: ScreenTools.bodyEmphasisFontPointSize
                                        font.weight: ScreenTools.strongFontWeight
                                        elide: Text.ElideRight
                                    }
                                    Repeater {
                                        model: [
                                            { k: qsTr("飞行器类型"), v: root._activeVehicle ? root._vehicleName : qsTr("未连接") },
                                            { k: qsTr("电机数量"), v: root._activeVehicle ? root._activeVehicle.motorCount.toString() : "—" },
                                            { k: qsTr("构型"), v: root._activeVehicle ? (root._activeVehicle.xConfigMotors ? "X" : qsTr("未标注")) : "—" },
                                            { k: qsTr("质量 / 轴距"), v: qsTr("未提供") },
                                            { k: qsTr("最大推力"), v: qsTr("未提供") }
                                        ]
                                        delegate: RowLayout {
                                            id: modelSpecRow
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 3
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: modelSpecRow.modelData.k
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                elide: Text.ElideRight
                                            }
                                            QGCLabel {
                                                text: modelSpecRow.modelData.v
                                                color: root.mainText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                font.family: ScreenTools.fixedFontFamily
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredWidth: root.width * 0.37
                        Layout.preferredHeight: root._narrowLayout ? 220
                                                : root._mediumLayout ? 210
                                                : Math.max(200, workArea.height * 0.36)
                        Layout.fillHeight: true
                        radius: 7
                        color: root.panel
                        border.color: root.borderColor
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: root.gap
                            spacing: 5
                            RowLayout {
                                Layout.fillWidth: true
                                QGCLabel {
                                    text: qsTr("飞控系统架构（当前机型）")
                                    color: root.mainText
                                    font.pointSize: ScreenTools.subtitleFontPointSize
                                    font.weight: ScreenTools.strongFontWeight
                                }
                                Item { Layout.fillWidth: true }
                                QGCLabel { text: "ARCHITECTURE"; color: root.cyan; font.pointSize: ScreenTools.microFontPointSize }
                            }
                            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#14505B" }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 2
                                Repeater {
                                    model: [
                                        { t: "FMS", s: qsTr("任务管理") },
                                        { t: "MPC", s: qsTr("位置 / 速度外环") },
                                        { t: qsTr("姿态 PID"), s: qsTr("姿态控制") },
                                        { t: qsTr("角速度 PID"), s: qsTr("角速度控制") },
                                        { t: qsTr("执行器"), s: qsTr("电机 / 舵机") }
                                    ]
                                    delegate: RowLayout {
                                        id: architectureRow
                                        required property int index
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 58
                                            radius: 5
                                            color: "#06202A"
                                            border.color: "#0E8390"
                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 3
                                                spacing: 2
                                                QGCLabel {
                                                    Layout.fillWidth: true
                                                    text: architectureRow.modelData.t
                                                    color: root.cyan
                                                    font.pointSize: ScreenTools.bodyFontPointSize
                                                    font.weight: ScreenTools.strongFontWeight
                                                    horizontalAlignment: Text.AlignHCenter
                                                    elide: Text.ElideRight
                                                }
                                                QGCLabel {
                                                    Layout.fillWidth: true
                                                    text: architectureRow.modelData.s
                                                    color: root.mutedText
                                                    font.pointSize: ScreenTools.microFontPointSize
                                                    horizontalAlignment: Text.AlignHCenter
                                                    wrapMode: Text.WordWrap
                                                }
                                            }
                                        }
                                        QGCLabel {
                                            visible: architectureRow.index !== 4
                                            text: "›"
                                            color: root.cyan
                                            font.pointSize: ScreenTools.titleFontPointSize
                                        }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignHCenter
                                spacing: root.gap
                                Rectangle {
                                    Layout.preferredWidth: 120
                                    Layout.preferredHeight: 36
                                    radius: 5
                                    color: "#082E39"
                                    border.color: "#0E8390"
                                    QGCLabel {
                                        anchors.centerIn: parent
                                        text: "INS · " + qsTr("导航与状态估计")
                                        color: root.mainText
                                        font.pointSize: ScreenTools.captionFontPointSize
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 140
                                    Layout.preferredHeight: 36
                                    radius: 5
                                    color: "#082E39"
                                    border.color: "#0E8390"
                                    QGCLabel {
                                        anchors.centerIn: parent
                                        text: "PLANT · " + qsTr("飞行器动力学模型")
                                        color: root.mainText
                                        font.pointSize: ScreenTools.captionFontPointSize
                                    }
                                }
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                text: qsTr("架构关系示意；最终能力以固件实现与参数映射为准")
                                color: root.mutedText
                                font.pointSize: ScreenTools.microFontPointSize
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: Math.max(225, root.width * 0.22)
                        Layout.columnSpan: root._mediumLayout && !root._narrowLayout ? 2 : 1
                        Layout.preferredHeight: root._narrowLayout ? 190
                                                : root._mediumLayout ? 180
                                                : Math.max(200, workArea.height * 0.36)
                        Layout.fillHeight: true
                        radius: 7
                        color: root.panel
                        border.color: root.borderColor
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: root.gap
                            spacing: 5
                            QGCLabel {
                                text: qsTr("参数健康度")
                                color: root.mainText
                                font.pointSize: ScreenTools.subtitleFontPointSize
                                font.weight: ScreenTools.strongFontWeight
                            }
                            QGCLabel { text: qsTr("PARAMETER HEALTH · 实时状态检查"); color: root.mutedText; font.pointSize: ScreenTools.microFontPointSize }
                            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#14505B" }
                            Repeater {
                                model: [
                                    { t: qsTr("通信链路"), d: root._linkHealthy ? qsTr("正常") : qsTr("未连接 / 丢失"), s: root._linkHealthy ? 1 : 0 },
                                    { t: qsTr("参数完整性"), d: root._parametersReady ? qsTr("参数已就绪") : qsTr("未就绪 / 不完整"), s: root._parametersReady ? 1 : 0 },
                                    { t: qsTr("写入队列"), d: root._pendingWrites ? qsTr("存在待确认写入") : qsTr("无待写入"), s: root._pendingWrites ? 2 : 1 },
                                    { t: qsTr("机型参数映射"),
                                      d: !root._flightModelAvailable
                                         ? (root._modelProfiles.length > 0 ? qsTr("等待操作者选择机型配置") : qsTr("未登记可调机型"))
                                         : !root._parametersReady
                                           ? qsTr("等待参数列表完整下载")
                                           : parameterEditorLoader.status !== Loader.Ready
                                             ? qsTr("正在校验飞控参数清单")
                                             : dashboardRoot.modelProfileBound
                                               ? qsTr("校验通过 · %1 项").arg(root._modelParameterCount)
                                               : qsTr("校验失败 · 参数编辑已锁定"),
                                      s: !root._flightModelAvailable ? 2
                                         : !root._parametersReady ? 2
                                           : parameterEditorLoader.status !== Loader.Ready ? 2
                                             : dashboardRoot.modelProfileBound ? 1 : 0 }
                                ]
                                delegate: RowLayout {
                                    id: healthCheckRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 7
                                    Rectangle {
                                        Layout.preferredWidth: 9
                                        Layout.preferredHeight: 9
                                        radius: 5
                                        color: healthCheckRow.modelData.s === 1 ? root.green : healthCheckRow.modelData.s === 2 ? root.amber : root.red
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        QGCLabel { Layout.fillWidth: true; text: healthCheckRow.modelData.t; color: root.mainText; font.pointSize: ScreenTools.bodyFontPointSize }
                                        QGCLabel { Layout.fillWidth: true; text: healthCheckRow.modelData.d; color: root.mutedText; font.pointSize: ScreenTools.microFontPointSize; elide: Text.ElideRight }
                                    }
                                }
                            }
                            Item { Layout.fillHeight: true }
                            QGCLabel {
                                Layout.fillWidth: true
                                text: qsTr("不生成未经规则计算的综合评分")
                                color: root.mutedText
                                font.pointSize: ScreenTools.microFontPointSize
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }

                // Lower row: native Fact editor, guarded SIL single-parameter tuning, and data-gated response analysis.
                GridLayout {
                    columns: root._narrowLayout ? 1 : root._mediumLayout ? 2 : 3
                    columnSpacing: root.gap
                    rowSpacing: root.gap
                    Layout.fillWidth: true
                    Layout.fillHeight: !root._mediumLayout
                    Layout.preferredHeight: root._narrowLayout ? 1240
                                           : root._mediumLayout ? 810 : -1

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredWidth: root.width * 0.42
                        Layout.columnSpan: root._mediumLayout && !root._narrowLayout ? 2 : 1
                        Layout.preferredHeight: root._narrowLayout ? 430
                                                : root._mediumLayout ? 400
                                                : Math.max(320, workArea.height * 0.64)
                        Layout.fillHeight: true
                        radius: 7
                        color: root.panel
                        border.color: root.borderColor
                        clip: true
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 3
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30
                                QGCLabel {
                                    text: qsTr("参数调校表")
                                    color: root.mainText
                                    font.pointSize: ScreenTools.subtitleFontPointSize
                                    font.weight: ScreenTools.strongFontWeight
                                }
                                Item { Layout.fillWidth: true }
                                QGCLabel { text: "FACT / PARAMETER MANAGER"; color: root.cyan; font.pointSize: ScreenTools.microFontPointSize }
                            }
                            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#14505B" }
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Loader {
                                    id: parameterEditorLoader
                                    anchors.fill: parent
                                    active: root._parametersReady && root._flightModelAvailable
                                    sourceComponent: parameterEditorComponent
                                    onLoaded: dashboardRoot.syncParameterDomain()
                                }

                                Component {
                                    id: parameterEditorComponent
                                    ParameterEditor {
                                        externalCategoryNavigation: true
                                        parameterCenterSafeMode: true
                                        selectedModelProfileId: root._selectedModelProfileId
                                        enabled: root._flightModelAvailable && root._linkHealthy && root._parametersReady &&
                                                 dashboardRoot.modelProfileBound && dashboardRoot.parameterDomainAvailable &&
                                                 !dashboardRoot.tuningBusy
                                    }
                                }

                                Connections {
                                    target: QGroundControl.multiVehicleManager
                                    function onActiveVehicleChanged(vehicle) {
                                        root._syncModelProfileSelection(true)
                                        dashboardRoot.parameterApplyConfirmed = false
                                        // ParameterEditorController captures activeVehicle at construction.
                                        dashboardRoot.parameterDomainAvailable = false
                                        dashboardRoot.resetResponseHistory(
                                            qsTr("飞行器已切换，已清空遥测与参数确认标记"))
                                        parameterEditorLoader.sourceComponent = undefined
                                        parameterEditorLoader.sourceComponent = parameterEditorComponent
                                    }
                                }

                                Connections {
                                    target: root._activeVehicle
                                    function onVehicleModelProfilesChanged() {
                                        root._syncModelProfileSelection(true)
                                        dashboardRoot.parameterApplyConfirmed = false
                                        dashboardRoot.resetResponseHistory(
                                            qsTr("机型配置注册表已更新，已清空遥测与参数确认标记"))
                                        dashboardRoot.syncParameterDomain()
                                    }
                                }

                                Connections {
                                    target: parameterEditorLoader.item
                                    function onModelProfileBoundChanged() {
                                        dashboardRoot.syncParameterDomain()
                                    }
                                    function onParameterWriteConfirmed(componentId, parameterName, previousValue, confirmedValue) {
                                        dashboardRoot.recordParameterWriteConfirmed(componentId, parameterName, previousValue, confirmedValue)
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    visible: root._parametersReady && root._linkHealthy &&
                                             (!root._flightModelAvailable ||
                                              (parameterEditorLoader.status === Loader.Ready &&
                                               parameterEditorLoader.item &&
                                               !dashboardRoot.parameterDomainAvailable))
                                    color: "#E606202A"
                                    border.width: 1
                                    border.color: "#14505B"
                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        width: Math.min(parent.width - 24, 360)
                                        spacing: 7
                                        QGCLabel {
                                            Layout.fillWidth: true
                                            text: root.activeDomain === 6
                                                  ? qsTr("在线调参尚未开放")
                                                  : !root._flightModelAvailable
                                                    ? (root._modelProfiles.length > 0
                                                       ? qsTr("请先选择机型配置")
                                                       : qsTr("未匹配到已注册机型"))
                                                    : !dashboardRoot.modelProfileBound
                                                      ? qsTr("机型参数清单校验失败")
                                                      : qsTr("当前参数域暂无参数")
                                            color: root.mainText
                                            font.pointSize: ScreenTools.subtitleFontPointSize
                                            font.weight: ScreenTools.strongFontWeight
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                        QGCLabel {
                                            Layout.fillWidth: true
                                            text: root.activeDomain === 6
                                                  ? qsTr("当前固件尚未声明可在线调参的参数策略。仅开放已登记的 SIL 单参数闭环；试探与批量写入保持关闭。")
                                                  : !root._flightModelAvailable
                                                    ? (root._modelProfiles.length > 0
                                                       ? qsTr("检测到已登记的调参配置，请先由操作者明确选择。未选择前参数编辑保持锁定。")
                                                       : qsTr("当前 Flight 固件未匹配到已登记的机型配置。参数编辑保持锁定，避免将仿真参数用于实机。"))
                                                    : !dashboardRoot.modelProfileBound
                                                      ? (dashboardRoot.tuningError !== ""
                                                         ? dashboardRoot.tuningError
                                                         : qsTr("注册参数清单与飞控实际下载的参数列表不一致。参数编辑保持锁定，请检查固件和元数据版本。"))
                                                      : qsTr("当前 Flight 固件元数据没有登记该参数域。不会用其他域参数或示例数据填充。")
                                            color: root.mutedText
                                            font.pointSize: ScreenTools.captionFontPointSize
                                            wrapMode: Text.WordWrap
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    visible: root._parametersReady && !root._linkHealthy
                                    color: "#E606202A"
                                    border.width: 1
                                    border.color: "#14505B"
                                    QGCLabel {
                                        anchors.centerIn: parent
                                        text: qsTr("通信链路异常：参数编辑已锁定")
                                        color: root.amber
                                        font.pointSize: ScreenTools.bodyEmphasisFontPointSize
                                        font.weight: ScreenTools.strongFontWeight
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    visible: !root._parametersReady
                                    color: "#E606202A"
                                    border.width: 1
                                    border.color: "#14505B"
                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        width: Math.min(parent.width - 24, 360)
                                        spacing: 7
                                        QGCLabel {
                                            Layout.fillWidth: true
                                            text: qsTr("等待参数下载完成")
                                            color: root.mainText
                                            font.pointSize: ScreenTools.subtitleFontPointSize
                                            font.weight: ScreenTools.strongFontWeight
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                        QGCLabel {
                                            Layout.fillWidth: true
                                            text: qsTr("参数列表未完整或尚未就绪，编辑入口保持关闭。")
                                            color: root.mutedText
                                            font.pointSize: ScreenTools.captionFontPointSize
                                            wrapMode: Text.WordWrap
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        id: tuningPanel
                        Layout.fillWidth: true
                        Layout.preferredWidth: root.width * 0.29
                        Layout.preferredHeight: root._narrowLayout ? 500
                                                : root._mediumLayout ? 460
                                                : Math.max(420, workArea.height * 0.64)
                        Layout.fillHeight: true
                        radius: 7
                        color: root.panel
                        border.color: root.borderColor
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: root.gap
                            spacing: 5
                            RowLayout {
                                Layout.fillWidth: true
                                QGCLabel {
                                    text: qsTr("参数详情与在线调参")
                                    color: root.mainText
                                    font.pointSize: ScreenTools.subtitleFontPointSize
                                    font.weight: ScreenTools.strongFontWeight
                                }
                                Item { Layout.fillWidth: true }
                                QGCLabel {
                                    text: "PARAMETER DETAIL"
                                    color: root.cyan
                                    font.pointSize: ScreenTools.microFontPointSize
                                }
                            }
                            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#14505B" }
                            QGCLabel { text: qsTr("调参模式"); color: root.mutedText; font.pointSize: ScreenTools.captionFontPointSize }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Repeater {
                                    model: [
                                        { title: qsTr("实时在线"), enabled: true },
                                        { title: qsTr("试探调参"), enabled: false },
                                        { title: qsTr("批量调参"), enabled: false }
                                    ]
                                    delegate: Rectangle {
                                        id: tuningModeBadge
                                        required property int index
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 36
                                        radius: 5
                                        color: index === 0 ? "#0A4652" : "#061F29"
                                        border.color: index === 0 ? root.cyan : "#16424C"
                                        opacity: modelData.enabled ? 1.0 : 0.42
                                        QGCLabel {
                                            anchors.centerIn: parent
                                            text: tuningModeBadge.modelData.title
                                            color: tuningModeBadge.index === 0 ? root.mainText : root.mutedText
                                            font.pointSize: ScreenTools.captionFontPointSize
                                        }
                                    }
                                }
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                text: qsTr("SIL ONLY · 仅限解除锁定、未飞行状态")
                                color: root.amber
                                font.pointSize: ScreenTools.microFontPointSize
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: 190
                                radius: 5
                                color: "#06202A"
                                border.color: "#10434E"
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: root.gap
                                    spacing: 5

                                    Flickable {
                                        id: parameterDetailsScroll
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.minimumHeight: 150
                                        clip: true
                                        contentWidth: width
                                        contentHeight: parameterDetailsColumn.implicitHeight
                                        boundsBehavior: Flickable.StopAtBounds
                                        ScrollBar.vertical: ScrollBar {
                                            policy: parameterDetailsScroll.contentHeight > parameterDetailsScroll.height
                                                    ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                                        }

                                        ColumnLayout {
                                            id: parameterDetailsColumn
                                            width: parameterDetailsScroll.width
                                            spacing: 5

                                            QGCLabel {
                                                text: qsTr("当前选中参数")
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: dashboardRoot.selectedFact
                                                      ? dashboardRoot.selectedFact.name + " · " + dashboardRoot.selectedFact.shortDescription
                                                      : qsTr("请先在左侧参数表中选择参数")
                                                color: root.mainText
                                                font.pointSize: ScreenTools.bodyEmphasisFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: dashboardRoot.selectedFact
                                                      ? (dashboardRoot.selectedFact.longDescription !== ""
                                                         ? dashboardRoot.selectedFact.longDescription
                                                         : dashboardRoot.selectedFact.shortDescription)
                                                      : qsTr("选择参数后显示固件提供的详细说明")
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: dashboardRoot.selectedFact
                                                      ? qsTr("参数域 / 分组：%1 · %2")
                                                        .arg(dashboardRoot.selectedFact.category)
                                                        .arg(dashboardRoot.selectedFact.group || qsTr("未分组"))
                                                      : qsTr("参数域 / 分组：—")
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: dashboardRoot.selectedFact
                                                      ? qsTr("数据类型：%1 · 默认值：%2 %3")
                                                        .arg(dashboardRoot.parameterTypeLabel(dashboardRoot.selectedFact))
                                                        .arg(dashboardRoot.selectedFact.defaultValueAvailable
                                                             ? dashboardRoot.selectedFact.defaultValueString : qsTr("未声明"))
                                                        .arg(dashboardRoot.selectedFact.units)
                                                      : qsTr("数据类型 / 默认值：—")
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: dashboardRoot.selectedFact
                                                      ? qsTr("当前飞控确认值：%1 %2")
                                                        .arg(dashboardRoot.confirmedValue !== undefined &&
                                                             dashboardRoot.confirmedValue !== null &&
                                                             Number.isFinite(Number(dashboardRoot.confirmedValue))
                                                             ? Number(dashboardRoot.confirmedValue).toFixed(dashboardRoot.selectedFact.decimalPlaces)
                                                             : qsTr("等待回传"))
                                                        .arg(dashboardRoot.selectedFact.units)
                                                      : qsTr("当前飞控确认值：—")
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: dashboardRoot.selectedFact
                                                      ? qsTr("允许范围：%1 – %2 %3")
                                                        .arg(dashboardRoot.selectedFact.minString)
                                                        .arg(dashboardRoot.selectedFact.maxString)
                                                        .arg(dashboardRoot.selectedFact.units)
                                                      : qsTr("允许范围：—")
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: dashboardRoot.selectedFact
                                                      ? qsTr("调整步长：%1 %2")
                                                        .arg(dashboardRoot.parameterIncrementLabel(dashboardRoot.selectedFact))
                                                        .arg(dashboardRoot.selectedFact.units)
                                                      : qsTr("调整步长：—")
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: !dashboardRoot.selectedFact
                                                      ? qsTr("生效要求：—")
                                                      : !dashboardRoot.selectedFact.vehicleRebootRequiredKnown
                                                        ? qsTr("生效要求：固件未声明，请查阅固件说明")
                                                        : dashboardRoot.selectedFact.vehicleRebootRequired
                                                          ? qsTr("生效要求：应用后需要重启飞控")
                                                          : qsTr("生效要求：无需重启飞控")
                                                color: dashboardRoot.selectedFact &&
                                                       (!dashboardRoot.selectedFact.vehicleRebootRequiredKnown ||
                                                        dashboardRoot.selectedFact.vehicleRebootRequired)
                                                       ? root.amber : root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: !dashboardRoot.selectedFact
                                                      ? qsTr("适用范围 / 控制架构：—")
                                                      : qsTr("适用：%1 · %2 · %3")
                                                        .arg(dashboardRoot.selectedFact.vehicleFamily)
                                                        .arg(dashboardRoot.selectedFact.modelVariants.join(", "))
                                                        .arg(dashboardRoot.selectedFact.controlLaw)
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: !dashboardRoot.selectedFact
                                                      ? qsTr("配置来源：—")
                                                      : qsTr("配置来源：%1 · %2 · %3")
                                                        .arg(dashboardRoot.selectedFact.sourceFile || qsTr("未登记"))
                                                        .arg(dashboardRoot.selectedFact.sourcePath || qsTr("未登记"))
                                                        .arg(dashboardRoot.parameterSourceKindLabel(dashboardRoot.selectedFact))
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: !dashboardRoot.selectedFact
                                                      ? qsTr("调参策略：—")
                                                      : dashboardRoot.selectedFact.tuningPolicy === "READ_ONLY"
                                                        ? qsTr("调参策略：只读")
                                                        : dashboardRoot.selectedFact.tuningPolicy === "GROUND_ADJUSTABLE"
                                                          ? qsTr("调参策略：地面可调 · 仅解除锁定后")
                                                          : dashboardRoot.selectedFact.tuningPolicy === "ONLINE_ADJUSTABLE"
                                                            ? qsTr("调参策略：在线可调 · 需固件授权")
                                                            : dashboardRoot.selectedFact.tuningPolicy === "FLIGHT_RESTRICTED"
                                                              ? qsTr("调参策略：飞行中受限")
                                                              : qsTr("调参策略：未声明")
                                                color: dashboardRoot.selectedFact &&
                                                       dashboardRoot.selectedFact.tuningPolicy === "GROUND_ADJUSTABLE"
                                                       ? root.green : root.amber
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: !dashboardRoot.selectedFact
                                                      ? qsTr("更新策略：—")
                                                      : dashboardRoot.selectedFact.updatePolicy === "IMMEDIATE"
                                                        ? qsTr("更新策略：即时生效")
                                                        : dashboardRoot.selectedFact.updatePolicy === "FIRMWARE_CONFIRMATION"
                                                          ? qsTr("更新策略：等待飞控确认")
                                                          : dashboardRoot.selectedFact.updatePolicy === "REBOOT_REQUIRED"
                                                            ? qsTr("更新策略：飞控确认后需重启")
                                                            : dashboardRoot.selectedFact.updatePolicy === "OFFLINE_ONLY"
                                                              ? qsTr("更新策略：仅离线修改")
                                                              : qsTr("更新策略：未声明")
                                                color: dashboardRoot.selectedFact &&
                                                       dashboardRoot.selectedFact.updatePolicy !== "FIRMWARE_CONFIRMATION"
                                                       ? root.amber : root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: !dashboardRoot.selectedFact
                                                      ? qsTr("参数权限：—")
                                                      : dashboardRoot.selectedFact.readOnly ||
                                                        dashboardRoot.selectedFact.tuningPolicy === "READ_ONLY"
                                                        ? qsTr("参数权限：只读 · 允许查看和回读")
                                                        : dashboardRoot.selectedFact.writeOnly
                                                          ? qsTr("参数权限：只写 · 禁止在线调参")
                                                          : dashboardRoot.selectedFact.tuningPolicy === "GROUND_ADJUSTABLE"
                                                            ? qsTr("参数权限：地面调参 · SIL 专用")
                                                            : qsTr("参数权限：受限策略 · 禁止在线写入")
                                                color: !dashboardRoot.selectedFact ? root.mutedText
                                                       : dashboardRoot.selectedFact.readOnly ||
                                                         dashboardRoot.selectedFact.writeOnly ||
                                                         dashboardRoot.selectedFact.tuningPolicy !== "GROUND_ADJUSTABLE"
                                                         ? root.amber : root.green
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: qsTr("显式依赖：%1").arg(
                                                          dashboardRoot.parameterDependencySummary(dashboardRoot.selectedFact))
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                text: qsTr("已登记校验规则类型：%1").arg(
                                                          dashboardRoot.parameterValidationSummary(dashboardRoot.selectedFact))
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.captionFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                    }
                                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#16424C" }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        QGCLabel { text: qsTr("目标值"); color: root.mutedText; font.pointSize: ScreenTools.captionFontPointSize }
                                        Item { Layout.fillWidth: true }
                                        TextField {
                                            Layout.preferredWidth: 116
                                            Layout.preferredHeight: 32
                                            enabled: dashboardRoot.canApplySelectedValue
                                            text: dashboardRoot.targetValueText
                                            placeholderText: qsTr("目标值")
                                            selectByMouse: true
                                            inputMethodHints: Qt.ImhFormattedNumbersOnly
                                            color: root.mainText
                                            font.pointSize: ScreenTools.bodyFontPointSize
                                            onTextEdited: dashboardRoot.targetValueText = text
                                            background: Rectangle {
                                                radius: 4
                                                color: "#04151D"
                                                border.color: root.borderColor
                                            }
                                        }
                                    }
                                    QGCLabel {
                                        Layout.fillWidth: true
                                        text: !dashboardRoot.selectedFact
                                              ? qsTr("请先选择参数")
                                              : dashboardRoot.targetValueText.trim() === ""
                                                ? qsTr("请输入目标值")
                                                : dashboardRoot.targetValueValid
                                                  ? qsTr("目标值符合参数元数据范围")
                                                  : qsTr("目标值格式无效或超出允许范围")
                                        color: !dashboardRoot.selectedFact || dashboardRoot.targetValueText.trim() === ""
                                               ? root.mutedText
                                               : dashboardRoot.targetValueValid ? root.green : root.red
                                        font.pointSize: ScreenTools.microFontPointSize
                                    }
                                    QGCLabel {
                                        Layout.fillWidth: true
                                        text: dashboardRoot.tuningError !== ""
                                              ? dashboardRoot.tuningError : dashboardRoot.tuningStatus
                                        color: dashboardRoot.tuningError !== "" ? root.red : root.amber
                                        font.pointSize: ScreenTools.microFontPointSize
                                        wrapMode: Text.WordWrap
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        QGCButton {
                                            Layout.fillWidth: true
                                            objectName: "parameterCenter_apply"
                                            text: qsTr("应用到飞控")
                                            enabled: dashboardRoot.canApplySelectedValue && dashboardRoot.targetValueValid
                                            onClicked: dashboardRoot.applySelectedValue()
                                        }
                                        QGCButton {
                                            Layout.fillWidth: true
                                            text: qsTr("回读验证")
                                            enabled: dashboardRoot.canReadbackSelectedValue
                                            onClicked: dashboardRoot.refreshSelectedValue()
                                        }
                                        QGCButton {
                                            Layout.fillWidth: true
                                            text: qsTr("恢复上一次")
                                            enabled: dashboardRoot.canRestorePreviousValue
                                            onClicked: dashboardRoot.restorePreviousValue()
                                        }
                                    }
                                }
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                text: qsTr("单参数写入复用 Fact / ParameterManager；试探调参与批量调参仍保持关闭")
                                color: root.mutedText
                                font.pointSize: ScreenTools.microFontPointSize
                                wrapMode: Text.WordWrap
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredWidth: root.width * 0.29
                        Layout.preferredHeight: root._narrowLayout ? 590
                                                : root._mediumLayout ? 550
                                                : Math.max(480, workArea.height * 0.72)
                        Layout.fillHeight: true
                        radius: 7
                        color: root.panel
                        border.color: root.borderColor
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: root.gap
                            spacing: 5
                            RowLayout {
                                Layout.fillWidth: true
                                QGCLabel { text: qsTr("响应与验证"); color: root.mainText; font.pointSize: ScreenTools.subtitleFontPointSize; font.weight: ScreenTools.strongFontWeight }
                                Item { Layout.fillWidth: true }
                                QGCLabel { text: "RESPONSE"; color: root.cyan; font.pointSize: ScreenTools.microFontPointSize }
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                text: dashboardRoot.lastResponseSample
                                      ? qsTr("控制求解耗时 · %1 μs · %2 · %3 点")
                                        .arg(dashboardRoot.lastResponseSample.value.toFixed(0))
                                        .arg(dashboardRoot.controlTelemetryAvailable ? qsTr("实时遥测") : qsTr("遥测中断 · 历史样本"))
                                        .arg(dashboardRoot.responseSamples.length)
                                      : qsTr("控制求解耗时 · 等待 FCU_CONTROL_STATUS 实测数据")
                                color: dashboardRoot.controlTelemetryAvailable ? root.cyan : root.amber
                                font.pointSize: ScreenTools.microFontPointSize
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                text: dashboardRoot.responseSampleStats
                                      ? qsTr("最小 %1 · 平均 %2 · 峰值 %3 μs · 时间窗 %4 s")
                                        .arg(dashboardRoot.responseSampleStats.min.toFixed(0))
                                        .arg(dashboardRoot.responseSampleStats.average.toFixed(0))
                                        .arg(dashboardRoot.responseSampleStats.max.toFixed(0))
                                        .arg(dashboardRoot.responseSampleStats.durationSeconds.toFixed(1))
                                      : qsTr("等待有效样本 · 横轴使用 FCU 启动时间")
                                color: root.mutedText
                                font.pointSize: ScreenTools.microFontPointSize
                                wrapMode: Text.WordWrap
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                text: qsTr("仿真接口：尚未接入 Flight SIL 启停与参数注入；当前仅展示已连接飞控的实测遥测")
                                color: root.amber
                                font.pointSize: ScreenTools.microFontPointSize
                                wrapMode: Text.WordWrap
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                visible: dashboardRoot.parameterChangeSummary !== ""
                                text: dashboardRoot.parameterChangeSummary
                                color: root.amber
                                font.pointSize: ScreenTools.microFontPointSize
                                wrapMode: Text.WordWrap
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: 120
                                radius: 5
                                color: "#061F29"
                                border.color: "#10434E"
                                Canvas {
                                    id: responseCanvas
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    onPaint: {
                                        const ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        ctx.strokeStyle = "#173F4A"
                                        ctx.lineWidth = 1
                                        for (let i = 0; i <= 5; i++) {
                                            const y = Math.round((height - 1) * i / 5)
                                            ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(width, y); ctx.stroke()
                                        }
                                        for (let i = 0; i <= 6; i++) {
                                            const x = Math.round((width - 1) * i / 6)
                                            ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, height); ctx.stroke()
                                        }

                                        const samples = dashboardRoot.responseSamples
                                        if (samples.length < 2) {
                                            return
                                        }
                                        let minValue = Number.POSITIVE_INFINITY
                                        let maxValue = Number.NEGATIVE_INFINITY
                                        for (let i = 0; i < samples.length; i++) {
                                            minValue = Math.min(minValue, samples[i].value)
                                            maxValue = Math.max(maxValue, samples[i].value)
                                        }
                                        const rawValueRange = maxValue - minValue
                                        const valuePadding = rawValueRange > 0
                                                             ? rawValueRange * 0.05
                                                             : Math.max(1, Math.abs(minValue) * 0.05)
                                        const plotMinValue = minValue - valuePadding
                                        const valueRange = Math.max(1, rawValueRange + 2 * valuePadding)
                                        const firstTime = samples[0].time
                                        const timeSpan = Math.max(1, samples[samples.length - 1].time - firstTime)
                                        const points = []
                                        for (let i = 0; i < samples.length; i++) {
                                            points.push({
                                                x: (width - 1) * (samples[i].time - firstTime) / timeSpan,
                                                y: (height - 1) -
                                                   ((samples[i].value - plotMinValue) / valueRange) * (height - 1)
                                            })
                                        }

                                        // FCU time is the horizontal axis; gaps over the 3 s freshness window
                                        // are left open instead of being compressed into adjacent samples.
                                        const maxContinuousGapUs = 3000000
                                        ctx.strokeStyle = "#18DDE2"
                                        ctx.fillStyle = "#18DDE2"
                                        ctx.lineWidth = 2
                                        ctx.beginPath()
                                        for (let i = 0; i < points.length; i++) {
                                            if (i === 0 || samples[i].gapBefore ||
                                                samples[i].time - samples[i - 1].time > maxContinuousGapUs) {
                                                ctx.moveTo(points[i].x, points[i].y)
                                            } else {
                                                ctx.lineTo(points[i].x, points[i].y)
                                            }
                                        }
                                        ctx.stroke()

                                        // Keep isolated real samples visible on both sides of a gap.
                                        for (let i = 0; i < points.length; i++) {
                                            ctx.beginPath()
                                            ctx.arc(points[i].x, points[i].y, 2, 0, Math.PI * 2)
                                            ctx.fill()
                                        }

                                        // Amber ticks mark the first control frame after a confirmed PARAM_VALUE.
                                        // This is temporal association, not proof of causal parameter response.
                                        ctx.fillStyle = "#E8BD67"
                                        const markers = dashboardRoot.parameterChangeMarkers
                                        for (let i = 0; i < markers.length; i++) {
                                            if (markers[i].time < firstTime || markers[i].time > samples[samples.length - 1].time) {
                                                continue
                                            }
                                            const x = (width - 1) * (markers[i].time - firstTime) / timeSpan
                                            for (let y = 0; y < height; y += 8) {
                                                ctx.fillRect(x, y, 1, Math.min(4, height - y))
                                            }
                                        }
                                    }
                                    onWidthChanged: requestPaint()
                                    onHeightChanged: requestPaint()
                                }
                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 3
                                    visible: dashboardRoot.responseSamples.length < 2
                                    QGCLabel {
                                        text: dashboardRoot.responseSamples.length === 0
                                              ? qsTr("暂无实测响应数据")
                                              : qsTr("正在积累实测样本")
                                        color: root.mainText
                                        font.pointSize: ScreenTools.bodyEmphasisFontPointSize
                                        font.weight: ScreenTools.strongFontWeight
                                    }
                                    QGCLabel {
                                        text: dashboardRoot.responseSamples.length === 0
                                              ? qsTr("等待有效 FCU_CONTROL_STATUS 控制求解耗时")
                                              : qsTr("已收到 1 个样本，至少需要 2 个有效样本绘制趋势")
                                        color: root.mutedText
                                        font.pointSize: ScreenTools.captionFontPointSize
                                    }
                                }
                            }
                            Rectangle {
                                objectName: "parameterCenterAuditHistory"
                                Layout.fillWidth: true
                                Layout.preferredHeight: 150
                                radius: 5
                                color: "#06202A"
                                border.color: "#14515D"
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 7
                                    spacing: 3
                                    RowLayout {
                                        Layout.fillWidth: true
                                        QGCLabel {
                                            text: qsTr("参数变更审计")
                                            color: root.mainText
                                            font.pointSize: ScreenTools.captionFontPointSize
                                            font.weight: ScreenTools.strongFontWeight
                                        }
                                        Item { Layout.fillWidth: true }
                                        QGCLabel {
                                            text: qsTr("本次会话 · %1 条").arg(dashboardRoot.parameterAuditHistory.length)
                                            color: root.cyan
                                            font.pointSize: ScreenTools.microFontPointSize
                                        }
                                    }
                                    Flickable {
                                        id: parameterAuditHistoryScroll
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: true
                                        contentWidth: width
                                        contentHeight: parameterAuditHistoryColumn.implicitHeight
                                        boundsBehavior: Flickable.StopAtBounds
                                        ScrollBar.vertical: ScrollBar {
                                            policy: parameterAuditHistoryScroll.contentHeight > parameterAuditHistoryScroll.height
                                                    ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                                        }
                                        ColumnLayout {
                                            id: parameterAuditHistoryColumn
                                            width: parameterAuditHistoryScroll.width
                                            spacing: 3
                                            Repeater {
                                                model: dashboardRoot.parameterAuditHistory
                                                delegate: Rectangle {
                                                    id: auditRow
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 34
                                                    radius: 3
                                                    color: "#082B33"
                                                    ColumnLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 5
                                                        anchors.rightMargin: 5
                                                        anchors.topMargin: 2
                                                        anchors.bottomMargin: 2
                                                        spacing: 0
                                                        RowLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 5
                                                            QGCLabel {
                                                                Layout.preferredWidth: 96
                                                                text: new Date(auditRow.modelData.timestamp).toLocaleString()
                                                                color: root.mutedText
                                                                font.pointSize: ScreenTools.microFontPointSize
                                                            }
                                                            QGCLabel {
                                                                Layout.fillWidth: true
                                                                text: auditRow.modelData.parameterName
                                                                color: root.mainText
                                                                font.pointSize: ScreenTools.captionFontPointSize
                                                                elide: Text.ElideRight
                                                            }
                                                            QGCLabel {
                                                                text: auditRow.modelData.previousValue + " → " + auditRow.modelData.confirmedValue
                                                                color: root.cyan
                                                                font.pointSize: ScreenTools.captionFontPointSize
                                                            }
                                                        }
                                                        RowLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 5
                                                            QGCLabel {
                                                                Layout.fillWidth: true
                                                                text: qsTr("SYS %1 / COMP %2 · %3 · %4")
                                                                      .arg(auditRow.modelData.vehicleSystemId)
                                                                      .arg(auditRow.modelData.componentId)
                                                                      .arg(auditRow.modelData.profileDisplayName)
                                                                      .arg(auditRow.modelData.modelVariants)
                                                                color: root.mutedText
                                                                font.pointSize: ScreenTools.microFontPointSize
                                                                elide: Text.ElideRight
                                                            }
                                                            QGCLabel {
                                                                text: auditRow.modelData.correlationStatus
                                                                color: auditRow.modelData.correlationStatus.indexOf(qsTr("已关联")) === 0
                                                                       ? root.green : root.amber
                                                                font.pointSize: ScreenTools.microFontPointSize
                                                                elide: Text.ElideRight
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                            QGCLabel {
                                                Layout.fillWidth: true
                                                visible: dashboardRoot.parameterAuditHistory.length === 0
                                                text: qsTr("尚无飞控确认的参数变更；未确认或失败的写入不会进入审计记录")
                                                color: root.mutedText
                                                font.pointSize: ScreenTools.microFontPointSize
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 88
                                spacing: 5
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 5
                                    color: "#06202A"
                                    border.color: "#10434E"
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        spacing: 3
                                        QGCLabel { text: qsTr("影响分析"); color: root.mainText; font.pointSize: ScreenTools.captionFontPointSize; font.weight: ScreenTools.strongFontWeight }
                                        QGCLabel {
                                            Layout.fillWidth: true
                                            text: !dashboardRoot.selectedFact
                                                  ? qsTr("选择参数后显示已登记的依赖关系")
                                                  : dashboardRoot.selectedFact.dependencies.length === 0
                                                    ? qsTr("该参数未声明依赖关系；不按名称或分组推断影响")
                                                    : qsTr("显式依赖：%1").arg(
                                                        dashboardRoot.parameterDependencySummary(dashboardRoot.selectedFact))
                                            color: root.mutedText
                                            font.pointSize: ScreenTools.microFontPointSize
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 3
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 5
                                    color: "#101F35"
                                    border.color: "#6553A6"
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        spacing: 3
                                        QGCLabel { text: qsTr("AI 调参建议"); color: "#C8B8FF"; font.pointSize: ScreenTools.captionFontPointSize; font.weight: ScreenTools.strongFontWeight }
                                        QGCLabel { Layout.fillWidth: true; text: qsTr("数据不足，暂不建议。不会自动写入飞控。"); color: root.mutedText; font.pointSize: ScreenTools.microFontPointSize; wrapMode: Text.WordWrap }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Live status footer.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root._narrowLayout ? 82 : Math.max(42, ScreenTools.defaultFontPixelHeight * 4.2)
            radius: 7
            color: "#061C26"
            border.color: "#0B5964"
            GridLayout {
                anchors.fill: parent
                anchors.margins: root.gap
                columns: root._narrowLayout ? 2 : 5
                columnSpacing: root.gap
                rowSpacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        Layout.preferredWidth: 9
                        Layout.preferredHeight: 9
                        radius: 5
                        color: root._linkHealthy ? root.green : root.red
                    }
                    QGCLabel {
                        text: root._linkHealthy ? qsTr("已连接") : qsTr("未连接 / 通信丢失")
                        color: root._linkHealthy ? root.green : root.red
                        font.pointSize: ScreenTools.bodyFontPointSize
                        font.weight: ScreenTools.strongFontWeight
                    }
                }
                QGCLabel {
                    Layout.fillWidth: true
                    text: qsTr("当前飞行器：%1").arg(root._activeVehicle ? root._vehicleName : qsTr("无"))
                    color: root.mainText
                    font.pointSize: ScreenTools.captionFontPointSize
                    elide: Text.ElideRight
                }
                QGCLabel {
                    Layout.fillWidth: true
                    text: root._parametersReady ? qsTr("参数：已就绪") : qsTr("参数：未就绪")
                    color: root._parametersReady ? root.green : root.amber
                    font.pointSize: ScreenTools.captionFontPointSize
                }
                QGCLabel {
                    Layout.fillWidth: true
                    text: root._flightModelAvailable
                          ? qsTr("Flight 参数元数据：%1 项").arg(root._modelParameterCount)
                          : qsTr("Flight 参数元数据：未登记")
                    color: root.mutedText
                    font.pointSize: ScreenTools.captionFontPointSize
                    elide: Text.ElideRight
                }
                QGCLabel {
                    Layout.fillWidth: true
                    text: root._pendingWrites ? qsTr("同步状态：等待写入确认") : qsTr("同步状态：无待写入")
                    color: root._pendingWrites ? root.amber : root.green
                    font.pointSize: ScreenTools.captionFontPointSize
                    elide: Text.ElideRight
                }
            }
        }
                }
            }
        }
    }
}
