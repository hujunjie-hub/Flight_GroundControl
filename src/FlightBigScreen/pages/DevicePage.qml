import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// 设备与数据 · 云台与存储控制台（大屏最终确认效果图 04_设备与数据）。
///
/// 页面区 1440 x 881（常驻侧栏右侧、顶栏下方），本页内所有坐标均为页面坐标：外边距
/// 16、栏距 14，内容止于 y=773，不进入外壳底部的霓虹波页脚。云台数据来自 Gimbal，
/// 存储数据来自 FlightTelemetry 的 FCU_STORAGE_STATUS Facts；固件未上报的字段显示「未提供」。
Item {
    id: root
    objectName: "bigScreen_devicePage"

    property int moduleIndex: 0
    property int pageIndex: 0

    // ----------------------------------------------------------------- 数据源
    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: _vehicle ? _vehicle.flightTelemetry : null
    readonly property var _linkManager: _vehicle ? _vehicle.vehicleLinkManager : null
    readonly property bool _communicationLost: _linkManager ? _linkManager.communicationLost : true
    readonly property bool _vehicleLive: _vehicle !== null && !_communicationLost

    // -------------------------------------------------------------------- 云台
    readonly property var _gimbalController: _vehicle ? _vehicle.gimbalController : null
    readonly property var _gimbals: _gimbalController ? _gimbalController.gimbals : null
    readonly property var _activeGimbal: _gimbalController ? _gimbalController.activeGimbal : null
    readonly property int _gimbalCount: _gimbals ? _gimbals.count : 0
    property int _freshnessTick: 0

    Timer {
        // QElapsedTimer 年龄不会自行发信号，用节拍驱动重新求值。
        interval: 400
        repeat: true
        running: true
        onTriggered: root._freshnessTick++
    }

    readonly property bool _managerStatusFresh: {
        _freshnessTick
        const age = Number(_activeGimbal ? _activeGimbal.managerStatusAgeMs : -1)
        return age >= 0 && age <= 6500
    }

    readonly property bool _attitudeStatusFresh: {
        _freshnessTick
        const age = Number(_activeGimbal ? _activeGimbal.attitudeStatusAgeMs : -1)
        return age >= 0 && age <= 3500
    }

    readonly property bool _hasControl: _activeGimbal ? _activeGimbal.gimbalHaveControl : false
    readonly property bool _otherHasControl: _activeGimbal ? _activeGimbal.gimbalOthersHaveControl : false
    readonly property bool _ownershipStatusValid: _activeGimbal ? _activeGimbal.ownershipStatusValid : false
    readonly property bool _gimbalPresent: _gimbalCount > 0
    readonly property bool _controlReady: _gimbalPresent && _vehicleLive && _managerStatusFresh
                                          && _attitudeStatusFresh && _ownershipStatusValid
                                          && _hasControl && !_otherHasControl
    readonly property bool _axesReady: !!_activeGimbal && _activeGimbal.supportsPitchAxis
                                       && _activeGimbal.supportsYawAxis
    readonly property bool _yawLockReady: !!_activeGimbal && _activeGimbal.supportsYawLock
    readonly property bool _retractReady: !!_activeGimbal && _activeGimbal.supportsRetract

    readonly property string _activeDeviceTitle: {
        if (!_activeGimbal)
            return _gimbalPresent ? qsTr("未选择云台") : qsTr("未发现云台设备")
        return qsTr("设备 %1").arg(_activeGimbal.deviceId.rawValue)
    }

    readonly property string _connectionText: {
        if (!_vehicleLive)
            return qsTr("未连接")
        if (!_gimbalPresent)
            return qsTr("未发现")
        return _managerStatusFresh ? qsTr("已连接") : qsTr("数据超时")
    }

    readonly property color _connectionColor: {
        if (!_vehicleLive)
            return BigScreenTheme.textWeak
        if (!_gimbalPresent)
            return BigScreenTheme.amber
        return _managerStatusFresh ? BigScreenTheme.green : BigScreenTheme.amber
    }

    readonly property string _controlPermissionText: {
        if (!_gimbalPresent)
            return qsTr("未获取")
        if (_communicationLost)
            return qsTr("通信中断")
        if (_otherHasControl)
            return qsTr("其他端占用")
        if (_hasControl)
            return qsTr("已获取")
        return qsTr("未获取")
    }

    readonly property color _controlPermissionColor: {
        if (_hasControl && !_otherHasControl)
            return BigScreenTheme.green
        if (_otherHasControl)
            return BigScreenTheme.amber
        return BigScreenTheme.textWeak
    }

    function _gimbalAttitudeText(fact) {
        if (!_activeGimbal)
            return qsTr("未提供")
        if (!_vehicleLive)
            return qsTr("未连接")
        if (!_attitudeStatusFresh)
            return qsTr("未上报")
        const value = fact ? Number(fact.rawValue) : NaN
        return Number.isFinite(value) ? value.toFixed(1) + "°" : qsTr("未提供")
    }

    function _gimbalYawFact() {
        const gimbal = _activeGimbal
        if (!gimbal)
            return null
        return gimbal.yawLock ? gimbal.absoluteYaw : gimbal.bodyYaw
    }

    function _gimbalRateText(value) {
        if (!_activeGimbal)
            return qsTr("未提供")
        if (!_vehicleLive)
            return qsTr("未连接")
        if (!_attitudeStatusFresh)
            return qsTr("未上报")
        const rate = Number(value)
        return Number.isFinite(rate) ? rate.toFixed(2) : qsTr("未提供")
    }

    function _refreshGimbalDevices() {
        if (!_vehicle || _communicationLost)
            return
        const managerCompid = _activeGimbal ? Number(_activeGimbal.managerCompid.rawValue) : 1
        _vehicle.sendCommand(managerCompid, 512, false, 280, 0, 0, 0, 0, 0, 0)
    }

    function _refreshStorageStatus() {
        if (!_vehicle || _communicationLost)
            return
        // Flight 固件按周期（约 1 Hz）轮转推送 FCU_STORAGE_STATUS，
        // 且 REQUEST_MESSAGE(512) 只接受 148/245，请求 43006 只会得到 DENIED。
        // 所以这里不发无效命令，只刷新本地的接收年龄判定。
        _freshnessTick++
    }

    function _selectGimbal(gimbal) {
        if (!_gimbalController || !gimbal)
            return
        _gimbalController.activeGimbal = gimbal
    }

    function _centerGimbal() {
        if (!_controlReady || !_gimbalController)
            return
        _gimbalController.centerGimbal()
    }

    /// Gimbal manager ownership: the firmware/gimbal only accepts axis commands while
    /// this ground station is the primary controller (MAV_CMD_DO_GIMBAL_MANAGER_CONFIGURE).
    /// Without an explicit acquire entry the whole control row was permanently disabled.
    function _toggleGimbalControl() {
        if (!_gimbalController || !_activeGimbal)
            return
        if (_hasControl)
            _gimbalController.releaseGimbalControl()
        else
            _gimbalController.acquireGimbalControl()
    }

    function _toggleYawLock() {
        if (!_controlReady || !_gimbalController || !_activeGimbal)
            return
        _gimbalController.setGimbalYawLock(!_activeGimbal.yawLock)
    }

    function _setRetract(value) {
        if (!_controlReady || !_gimbalController)
            return
        _gimbalController.setGimbalRetract(value)
    }

    // ------------------------------------------------------ 云台手动目标控制
    // 后端 GimbalController 早已提供 sendPitchAbsoluteYaw/sendGimbalRate，但大屏没有入口。
    // 这里补齐「俯仰/偏航目标 + 发送 + 速率归零」，并严格受控制权（_controlReady）门控。
    readonly property real _gimbalPitchActual: {
        const fact = _activeGimbal ? _activeGimbal.absolutePitch : null
        return fact ? Number(fact.rawValue) : NaN
    }
    readonly property real _gimbalYawActual: {
        const fact = _activeGimbal ? _activeGimbal.absoluteYaw : null
        return fact ? Number(fact.rawValue) : NaN
    }
    property real _gimbalPitchTarget: 0
    property real _gimbalYawTarget: 0
    property bool _gimbalTargetInitialized: false
    readonly property string _gimbalPitchDisplayText: {
        if (!_controlReady)
            return "--"
        return (_gimbalTargetInitialized ? _gimbalPitchTarget
                                         : (Number.isFinite(_gimbalPitchActual) ? _gimbalPitchActual : 0)).toFixed(0) + "°"
    }
    readonly property string _gimbalYawDisplayText: {
        if (!_controlReady)
            return "--"
        return (_gimbalTargetInitialized ? _gimbalYawTarget
                                         : (Number.isFinite(_gimbalYawActual) ? _gimbalYawActual : 0)).toFixed(0) + "°"
    }

    /// 取得控制权后第一次操作时，把目标对齐到当前实际姿态（避免从 0° 突然跳变）。
    function _ensureGimbalTarget() {
        if (_gimbalTargetInitialized || !_controlReady)
            return
        _gimbalPitchTarget = Number.isFinite(_gimbalPitchActual) ? _gimbalPitchActual : 0
        _gimbalYawTarget = Number.isFinite(_gimbalYawActual) ? _gimbalYawActual : 0
        _gimbalTargetInitialized = true
    }

    function _nudgeGimbalPitch(delta) {
        _ensureGimbalTarget()
        if (!_gimbalTargetInitialized)
            return
        _gimbalPitchTarget = Math.max(-90, Math.min(30, _gimbalPitchTarget + delta))
    }

    function _nudgeGimbalYaw(delta) {
        _ensureGimbalTarget()
        if (!_gimbalTargetInitialized)
            return
        _gimbalYawTarget = Math.max(-180, Math.min(180, _gimbalYawTarget + delta))
    }

    function _sendGimbalTarget() {
        _ensureGimbalTarget()
        if (!_gimbalTargetInitialized || !_controlReady || !_gimbalController)
            return
        _gimbalController.sendPitchAbsoluteYaw(_gimbalPitchTarget, _gimbalYawTarget)
    }

    function _stopGimbalRate() {
        if (!_controlReady || !_gimbalController)
            return
        _gimbalController.sendGimbalRate(0, 0)
    }

    // -------------------------------------------------------------------- 存储
    readonly property var _receiveAges: _telemetry && _telemetry.familyReceiveAgeMs
                                        ? _telemetry.familyReceiveAgeMs : ({})
    readonly property bool _storageAvailable: Boolean(_telemetryFactValue("storageAvailable"))
    readonly property real _storageAgeMs: {
        _freshnessTick
        const age = Number(_receiveAges.storage)
        return Number.isFinite(age) ? age : -1
    }
    readonly property bool _storageFresh: _vehicleLive && _storageAvailable && _storageAgeMs >= 0
                                          && _storageAgeMs <= 5500
    function _telemetryFactValue(name) {
        if (!_telemetry || !_telemetry.factExists(name))
            return null
        const fact = _telemetry.getFact(name)
        return fact ? fact.rawValue : null
    }

    function _validBit(bit) {
        const mask = Number(_telemetryFactValue("storageValidityMask"))
        return Number.isFinite(mask) && (mask & (1 << bit)) !== 0
    }

    function _storageStatusText() {
        if (!_vehicleLive)
            return qsTr("未连接")
        if (!_storageAvailable || _storageAgeMs < 0)
            return qsTr("等待遥测")
        if (_storageAgeMs > 5500)
            return qsTr("数据超时")
        return qsTr("已接收")
    }

    function _storageStateText(factName, bit) {
        if (!_storageFresh)
            return _storageStatusText()
        if (!_validBit(bit))
            return qsTr("未上报")
        const state = Number(_telemetryFactValue(factName))
        if (!Number.isFinite(state))
            return qsTr("未上报")
        switch (state) {
        case 0: return qsTr("未知")
        case 1: return qsTr("就绪")
        case 2: return qsTr("降级")
        case 3: return qsTr("不可用")
        default: return qsTr("未知")
        }
    }

    function _storageWritableText(factName, bit, readyText) {
        if (!_storageFresh)
            return _storageStatusText()
        if (!_validBit(bit))
            return qsTr("未上报")
        const state = Number(_telemetryFactValue(factName))
        if (state === 1)
            return readyText
        return _storageStateText(factName, bit)
    }

    function _storageStateColor(factName, bit, readyText) {
        if (!_vehicleLive)
            return BigScreenTheme.textWeak
        if (!_storageFresh)
            return _storageStatusText() === qsTr("数据超时") ? BigScreenTheme.amber
                                                             : BigScreenTheme.textWeak
        if (!_validBit(bit))
            return BigScreenTheme.textWeak
        const state = Number(_telemetryFactValue(factName))
        if (state === 1)
            return BigScreenTheme.green
        if (state === 2)
            return BigScreenTheme.amber
        if (state === 3)
            return BigScreenTheme.red
        return BigScreenTheme.textWeak
    }

    function _freshnessText() {
        if (!_vehicleLive)
            return qsTr("未连接")
        if (!_storageAvailable || _storageAgeMs < 0)
            return qsTr("等待遥测")
        return _storageAgeMs > 5500 ? qsTr("数据超时") : qsTr("正常")
    }

    /// 卡片表头的第二个胶囊表达的是「FCU_STORAGE_STATUS 是否新鲜」，不是存储介质健康度。
    /// 明确写成「遥测正常 / 遥测超时」，避免与同排的「可写 / 不可用」状态被读成同一维度。
    function _freshnessChipText() {
        const text = _freshnessText()
        if (text === qsTr("正常"))
            return qsTr("遥测正常")
        if (text === qsTr("数据超时"))
            return qsTr("遥测超时")
        return text
    }

    function _freshnessColor() {
        const text = _freshnessText()
        if (text === qsTr("正常"))
            return BigScreenTheme.green
        if (text === qsTr("数据超时") || text === qsTr("等待遥测"))
            return BigScreenTheme.amber
        return BigScreenTheme.textWeak
    }

    function _freeSpaceText() {
        if (!_storageFresh)
            return _storageStatusText()
        if (!_validBit(2))
            return qsTr("未提供")
        const value = Number(_telemetryFactValue("storageFreeKib"))
        if (!Number.isFinite(value) || value < 0)
            return qsTr("未提供")
        if (value >= 1048576)
            return (value / 1048576).toFixed(2) + " GiB"
        if (value >= 1024)
            return (value / 1024).toFixed(2) + " MiB"
        return value.toFixed(0) + " KiB"
    }

    function _capacityText() {
        // 固件只上报剩余空间，未提供总容量与已用容量，不计算使用率。
        if (!_vehicleLive)
            return qsTr("未连接")
        if (!_storageFresh)
            return qsTr("未上报")
        return qsTr("未提供")
    }

    function _storageHealthText(factName, bit) {
        if (!_vehicleLive)
            return qsTr("未连接")
        if (!_storageFresh)
            return _storageStatusText()
        if (!_validBit(bit))
            return qsTr("未上报")
        const state = Number(_telemetryFactValue(factName))
        if (state === 1)
            return qsTr("良好")
        if (state === 2)
            return qsTr("降级")
        if (state === 3)
            return qsTr("不可用")
        return qsTr("未知")
    }

    function _storageHealthColor(factName, bit) {
        const text = _storageHealthText(factName, bit)
        if (text === qsTr("良好"))
            return BigScreenTheme.green
        if (text === qsTr("降级") || text === qsTr("数据超时") || text === qsTr("等待遥测"))
            return BigScreenTheme.amber
        if (text === qsTr("不可用"))
            return BigScreenTheme.red
        return BigScreenTheme.textWeak
    }

    function _settingsGenerationText() {
        if (!_storageFresh)
            return _storageStatusText()
        const value = Number(_telemetryFactValue("storageSettingsGeneration"))
        return Number.isFinite(value) && value >= 0 ? qsTr("代次 %1").arg(value) : qsTr("未上报")
    }

    function _configSdText() {
        if (!_vehicleLive)
            return qsTr("SD 卡: 未连接")
        if (!_storageFresh)
            return qsTr("SD 卡: ") + _storageStatusText()
        return qsTr("SD 卡: 剩余 %1（%2）")
                .arg(_freeSpaceText())
                .arg(_storageWritableText("sdState", 0, qsTr("可写")))
    }

    function _configNorText() {
        if (!_vehicleLive)
            return qsTr("NOR 闪存: 未连接")
        if (!_storageFresh)
            return qsTr("NOR 闪存: ") + _storageStatusText()
        return qsTr("NOR 闪存: %1（%2）")
                .arg(_storageStateText("norState", 1))
                .arg(qsTr("只读"))
    }

    function _dropCountText(factName) {
        if (!_storageFresh)
            return _storageStatusText()
        const value = Number(_telemetryFactValue(factName))
        return Number.isFinite(value) && value >= 0 ? String(value) : qsTr("未上报")
    }

    function _validityMaskText() {
        if (!_storageFresh)
            return qsTr("未上报")
        const mask = Number(_telemetryFactValue("storageValidityMask"))
        if (!Number.isFinite(mask))
            return qsTr("未上报")
        let text = mask.toString(16).toUpperCase()
        while (text.length < 4)
            text = "0" + text
        return "0x" + text
    }

    function _uptimeText() {
        if (!_storageFresh)
            return _storageStatusText()
        const raw = _telemetryFactValue("storageTimeBootUs")
        if (raw === null || raw === undefined)
            return qsTr("未上报")
        const timeBootUs = Number(raw)
        if (!Number.isFinite(timeBootUs) || timeBootUs < 0)
            return qsTr("未上报")
        const totalSeconds = Math.floor(timeBootUs / 1000000)
        const twoDigits = value => value < 10 ? "0" + value : "" + value
        return twoDigits(Math.floor(totalSeconds / 3600)) + ":"
                + twoDigits(Math.floor((totalSeconds % 3600) / 60)) + ":"
                + twoDigits(totalSeconds % 60)
    }

    function _receiveDelayText() {
        if (!_storageFresh)
            return _storageStatusText()
        return Math.round(_storageAgeMs) + qsTr(" 毫秒")
    }

    function _resourceValidBit(bit) {
        const mask = Number(_telemetryFactValue("resourceValidityMask"))
        return Number.isFinite(mask) && (mask & (1 << bit)) !== 0
    }

    /// 通信任务栈余量（FCU_RESOURCE_STATUS 实测，validity bit2）。
    function _stackFreeText() {
        if (!_vehicleLive)
            return qsTr("未连接")
        if (!_resourceValidBit(2))
            return qsTr("未提供")
        const value = Number(_telemetryFactValue("resourceStackFreeBytes"))
        return Number.isFinite(value) && value >= 0 ? (value / 1024).toFixed(1) + " KiB"
                                                   : qsTr("未提供")
    }

    /// 系统堆空闲（validity bit4），作为栈余量下方的补充说明。
    function _heapFreeText() {
        if (!_resourceValidBit(4))
            return ""
        const value = Number(_telemetryFactValue("resourceAxiFreeBytes"))
        return Number.isFinite(value) && value >= 0
               ? qsTr("堆空闲 %1 KiB").arg((value / 1024).toFixed(0)) : ""
    }

    function _syncStatusText() {
        if (!_vehicleLive)
            return qsTr("未连接")
        if (!_storageAvailable || _storageAgeMs < 0)
            return qsTr("未收到")
        return _storageAgeMs > 5500 ? qsTr("数据超时") : qsTr("已同步")
    }

    function _syncStatusColor() {
        const text = _syncStatusText()
        if (text === qsTr("已同步"))
            return BigScreenTheme.green
        if (text === qsTr("数据超时"))
            return BigScreenTheme.amber
        return BigScreenTheme.textWeak
    }

    function _timeQualityText() {
        const raw = _telemetryFactValue("timeQuality")
        if (raw === null || raw === undefined)
            return ""
        switch (Number(raw)) {
        case 0: return qsTr("本地时间")
        case 1: return qsTr("校时中")
        case 2: return qsTr("已锁定")
        case 3: return qsTr("保持")
        case 4: return qsTr("降级")
        case 5: return qsTr("无效")
        default: return ""
        }
    }

    function _syncTimeText() {
        // Firmware timeline only: prefer FCU_TIME_STATUS UTC when the firmware
        // reports a valid UTC estimate, otherwise show the FCU boot time of the
        // storage frame. The ground-station wall clock is never substituted here.
        const utcUs = _telemetryFactValue("timeStatusUnixTimeUs")
        const utcValidRaw = _telemetryFactValue("utcValid")
        const utcValid = utcValidRaw === null || utcValidRaw === undefined
                        ? true : (utcValidRaw === true || Number(utcValidRaw) === 1)
        const quality = _timeQualityText()
        if (utcValid && utcUs !== null && utcUs !== undefined) {
            const value = Number(utcUs)
            if (Number.isFinite(value) && value > 0)
                return Qt.formatDateTime(new Date(value / 1000), "yyyy-MM-dd HH:mm:ss 'UTC'")
                       + (quality !== "" ? " · " + quality : "")
        }
        if (!_storageFresh)
            return _storageStatusText()
        return qsTr("FCU 运行 %1").arg(_uptimeText())
    }

    // ---------------------------------------------------------------- 布局常量
    readonly property real _diagX: 16
    readonly property real _diagY: 588

    // ============================================================== 云台设备卡片
    Card {
        id: gimbalCard
        x: 16
        y: 16
        width: 866
        height: 550
        title: qsTr("云台设备")
        subtitle: qsTr("（无人机载云台管理）")
        iconSource: "/InstrumentValueIcons/video-camera.svg"
        titleRole: "hero"
        headerTrailingComponent: Component {
            Row {
                spacing: 12

                BsChip {
                    y: (parent.height - height) / 2
                    text: qsTr("已发现设备: %1").arg(root._gimbalCount)
                    chipColor: root._gimbalPresent ? BigScreenTheme.green
                                                   : BigScreenTheme.textWeak
                }

                GimbalButton {
                    width: 108
                    height: 30
                    label: root._hasControl ? qsTr("释放控制") : qsTr("获取控制")
                    iconSource: root._hasControl ? "/InstrumentValueIcons/lock-closed.svg"
                                                 : "/InstrumentValueIcons/link.svg"
                    enabled: root._gimbalPresent && root._managerStatusFresh
                             && !root._otherHasControl
                    onClicked: root._toggleGimbalControl()
                }

                RefreshButton {
                    width: 30
                    height: 30
                    onClicked: root._refreshGimbalDevices()
                }
            }
        }

        // 设备列表列分隔线
        Rectangle {
            x: 190
            y: 40
            width: 1
            height: gimbalCard.height - 40 - 12
            color: BigScreenTheme.divider
        }

        QGCLabel {
            x: 14
            y: 58
            height: 34
            verticalAlignment: Text.AlignVCenter
            text: qsTr("设备列表")
            color: BigScreenTheme.textHeader
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }

        Repeater {
            model: root._gimbals ? root._gimbals : 0

            delegate: Item {
                id: deviceRow

                required property int index
                required property var object
                property var gimbal: object
                property int freshness: root._freshnessTick
                readonly property real managerAge: {
                    freshness
                    const age = Number(gimbal ? gimbal.managerStatusAgeMs : -1)
                    return Number.isFinite(age) ? age : -1
                }
                readonly property bool online: managerAge >= 0 && managerAge <= 6500
                readonly property bool active: gimbal === root._activeGimbal

                x: 9
                y: 118 + index * 64
                width: 172
                height: 56

                // Selected highlight follows the RadioPage channel list exactly.
                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: deviceRow.active ? "transparent" : BigScreenTheme.rowActive
                    border.width: 1
                    border.color: deviceRow.active ? BigScreenTheme.accent
                                                   : Qt.rgba(0.09, 0.35, 0.41, 0.8)
                }

                // Hover feedback matches the other console lists (Modes / Radio / Parameters).
                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    visible: deviceRowMouse.containsMouse && !deviceRow.active
                    color: BigScreenTheme.stateFill(BigScreenTheme.accent, 0.08)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    visible: deviceRow.active
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: BigScreenTheme.navActiveTop }
                        GradientStop { position: 1.0; color: BigScreenTheme.navActiveBottom }
                    }
                }

                QGCColoredImage {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    source: deviceRow.active ? "/InstrumentValueIcons/video-camera.svg"
                                             : "/InstrumentValueIcons/camera.svg"
                    color: deviceRow.active ? BigScreenTheme.textBright : BigScreenTheme.textSecondary
                    sourceSize.height: 26
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    x: 44
                    y: 7
                    text: qsTr("设备 %1").arg(deviceRow.gimbal ? deviceRow.gimbal.deviceId.rawValue : "--")
                    color: deviceRow.active ? BigScreenTheme.textBright : BigScreenTheme.text
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.strongFontWeight
                }

                Row {
                    x: 44
                    y: 32
                    spacing: 6

                    Rectangle {
                        width: 8
                        height: 8
                        radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        color: deviceRow.online ? BigScreenTheme.green : BigScreenTheme.textWeak
                    }

                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: deviceRow.online ? qsTr("在线") : qsTr("离线")
                        color: deviceRow.active ? BigScreenTheme.textBright
                                                : (deviceRow.online ? BigScreenTheme.green
                                                                   : BigScreenTheme.textWeak)
                        typographyRole: "caption"
                    }
                }

                MouseArea {
                    id: deviceRowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._selectGimbal(deviceRow.gimbal)
                }
            }
        }

        QGCColoredImage {
            visible: root._gimbalCount === 0
            x: 81
            y: 148
            width: 28
            height: 28
            source: "/InstrumentValueIcons/video-camera.svg"
            color: BigScreenTheme.textWeak
            opacity: 0.55
            sourceSize.height: 28
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            visible: root._gimbalCount === 0
            x: 9
            y: 184
            width: 172
            height: 26
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: qsTr("暂无设备")
            color: BigScreenTheme.textWeak
            typographyRole: "subtitle"
        }

        // ------------------------------------------------------ 当前设备标题行
        Row {
            id: activeDeviceTitleRow
            x: 206
            y: 74
            height: 36
            spacing: 14

            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: root._activeDeviceTitle
                color: BigScreenTheme.text
                typographyRole: "hero"
                font.weight: ScreenTools.strongFontWeight
            }

            BsChip {
                y: (parent.height - height) / 2
                text: root._connectionText
                chipColor: root._connectionColor
                iconSource: root._gimbalPresent ? "/InstrumentValueIcons/checkmark.svg" : ""
            }
        }

        QGCLabel {
            visible: root._gimbalPresent
            x: 206
            y: 112
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: qsTr("控制权限: ")
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        QGCLabel {
            visible: root._gimbalPresent
            x: 298
            y: 112
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root._controlPermissionText
            color: root._controlPermissionColor
            typographyRole: "subtitle"
            font.weight: ScreenTools.emphasisFontWeight
        }

        QGCLabel {
            visible: root._gimbalPresent
            x: 400
            y: 112
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: qsTr("设备能力: ")
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        Row {
            visible: root._gimbalPresent
            x: 496
            y: 112
            height: 26
            spacing: 20

            Repeater {
                model: [
                    { label: qsTr("回中"), supported: root._axesReady },
                    { label: qsTr("锁定"), supported: root._yawLockReady },
                    { label: qsTr("收起"), supported: root._retractReady },
                    { label: qsTr("展开"), supported: root._retractReady }
                ]

                delegate: Row {
                    required property var modelData
                    spacing: 5
                    anchors.verticalCenter: parent.verticalCenter

                    QGCColoredImage {
                        width: 16
                        height: 16
                        anchors.verticalCenter: parent.verticalCenter
                        source: modelData.supported ? "/InstrumentValueIcons/checkmark.svg"
                                                    : "/InstrumentValueIcons/minus-outline.svg"
                        color: modelData.supported ? BigScreenTheme.green : BigScreenTheme.textWeak
                        sourceSize.height: 16
                        fillMode: Image.PreserveAspectFit
                    }

                    QGCLabel {
                        text: modelData.label
                        color: modelData.supported ? BigScreenTheme.text : BigScreenTheme.textWeak
                        typographyRole: "body"
                    }
                }
            }
        }

        // ------------------------------------------------------- 云台相机插图
        // 与总览页主视觉同一取景框语言：描边圆角框 + 上下边缘向卡体渐隐，图片矩形边界不外露。
        Rectangle {
            id: gimbalIllustration

            // 有设备时保持参考图的小取景框；无设备时放大为中心空态主视觉。
            x: root._gimbalPresent ? 206 : 276
            y: root._gimbalPresent ? 194 : 140
            width: root._gimbalPresent ? 210 : 280
            height: root._gimbalPresent ? 206 : 280
            radius: 8
            color: "#02141B"
            border.width: 1
            border.color: BigScreenTheme.borderSoft
            clip: true

            Image {
                anchors.fill: parent
                source: "/qmlimages/BigScreen/gimbal_camera.png"
                fillMode: Image.PreserveAspectFit
                smooth: true
                opacity: root._gimbalPresent ? 1.0 : 0.35
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 26
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#001C24" }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 26
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: "#00181F" }
                }
            }
        }

        QGCLabel {
            visible: !root._gimbalPresent
            x: 206
            y: 116
            width: 400
            horizontalAlignment: Text.AlignLeft
            text: qsTr("等待云台设备接入")
            color: BigScreenTheme.amber
            typographyRole: "body"
        }

        // ----------------------------------------------------------- 云台姿态列
        QGCLabel {
            visible: root._gimbalPresent
            x: 432
            y: 164
            height: 28
            verticalAlignment: Text.AlignVCenter
            text: qsTr("云台姿态 (°)")
            color: BigScreenTheme.text
            typographyRole: "title"
            font.weight: ScreenTools.emphasisFontWeight
        }

        Repeater {
            model: [
                { icon: "/InstrumentValueIcons/target.svg", label: qsTr("横滚"),
                  value: root._gimbalAttitudeText(root._activeGimbal ? root._activeGimbal.absoluteRoll : null) },
                { icon: "/InstrumentValueIcons/arrow-simple-up.svg", label: qsTr("俯仰"),
                  value: root._gimbalAttitudeText(root._activeGimbal ? root._activeGimbal.absolutePitch : null) },
                { icon: "/InstrumentValueIcons/explore.svg", label: qsTr("航向"),
                  value: root._gimbalAttitudeText(root._gimbalYawFact()) }
            ]

            delegate: Item {
                required property int index
                required property var modelData
                visible: root._gimbalPresent
                x: 426
                y: 208 + index * 61
                width: 196
                height: 55

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: Qt.rgba(0.02, 0.16, 0.20, 0.6)
                    border.width: 1
                    border.color: Qt.rgba(0.09, 0.35, 0.41, 0.55)
                }

                QGCColoredImage {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    source: modelData.icon
                    color: BigScreenTheme.accent
                    sourceSize.height: 18
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    x: 32
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    color: BigScreenTheme.text
                    typographyRole: "subtitle"
                }

                QGCLabel {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.value
                    color: modelData.value === qsTr("未提供") || modelData.value === qsTr("未上报")
                           ? BigScreenTheme.textWeak : BigScreenTheme.text
                    typographyRole: "title"
                }
            }
        }

        Rectangle {
            visible: root._gimbalPresent
            x: 629
            y: 166
            width: 1
            height: 216
            color: BigScreenTheme.divider
        }

        QGCLabel {
            visible: root._gimbalPresent
            x: 642
            y: 164
            height: 28
            verticalAlignment: Text.AlignVCenter
            text: qsTr("角速度 (°/秒)")
            color: BigScreenTheme.text
            typographyRole: "title"
            font.weight: ScreenTools.emphasisFontWeight
        }

        Repeater {
            model: [
                { icon: "/InstrumentValueIcons/target.svg", label: qsTr("横滚角速度"),
                  value: qsTr("未提供") },
                { icon: "/InstrumentValueIcons/arrow-simple-up.svg", label: qsTr("俯仰角速度"),
                  value: root._gimbalRateText(root._activeGimbal ? root._activeGimbal.pitchRate : NaN) },
                { icon: "/InstrumentValueIcons/explore.svg", label: qsTr("航向角速度"),
                  value: root._gimbalRateText(root._activeGimbal ? root._activeGimbal.yawRate : NaN) }
            ]

            delegate: Item {
                required property int index
                required property var modelData
                visible: root._gimbalPresent
                x: 636
                y: 208 + index * 61
                width: 196
                height: 55

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: Qt.rgba(0.02, 0.16, 0.20, 0.6)
                    border.width: 1
                    border.color: Qt.rgba(0.09, 0.35, 0.41, 0.55)
                }

                QGCColoredImage {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    source: modelData.icon
                    color: BigScreenTheme.accent
                    sourceSize.height: 18
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    x: 32
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    color: BigScreenTheme.text
                    typographyRole: "subtitle"
                }

                QGCLabel {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.value
                    color: modelData.value === qsTr("未提供") || modelData.value === qsTr("未上报")
                           ? BigScreenTheme.textWeak : BigScreenTheme.text
                    typographyRole: "title"
                }
            }
        }

        // 无云台时用一块简洁的说明替代两张「未提供」指标网格，避免右侧出现大片空洞。
        Column {
            visible: !root._gimbalPresent
            x: 598
            y: 150
            width: 250
            spacing: 10

            Row {
                spacing: 8

                QGCColoredImage {
                    width: 20
                    height: 20
                    source: "/InstrumentValueIcons/video-camera.svg"
                    color: BigScreenTheme.textWeak
                    sourceSize.height: 20
                    fillMode: Image.PreserveAspectFit
                    anchors.verticalCenter: parent.verticalCenter
                }

                QGCLabel {
                    text: qsTr("等待云台设备接入")
                    color: BigScreenTheme.textSecondary
                    typographyRole: "title"
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            QGCLabel {
                width: parent.width
                text: qsTr("固件发现云台后，这里会显示姿态、角速度与轴向能力。")
                color: BigScreenTheme.textWeak
                typographyRole: "body"
                wrapMode: Text.WordWrap
            }

            Item { width: 1; height: 2 }

            QGCLabel {
                text: qsTr("设备能力")
                color: BigScreenTheme.textWeak
                typographyRole: "caption"
            }

            Repeater {
                model: [qsTr("姿态 / 角速度遥测"), qsTr("回中 / 锁定"), qsTr("收起 / 展开")]

                Row {
                    required property var modelData
                    spacing: 8

                    QGCColoredImage {
                        width: 14
                        height: 14
                        source: "/InstrumentValueIcons/minus-outline.svg"
                        color: BigScreenTheme.textDisabled
                        sourceSize.height: 14
                        fillMode: Image.PreserveAspectFit
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    QGCLabel {
                        text: modelData
                        color: BigScreenTheme.textWeak
                        typographyRole: "caption"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }

        // ------------------------------------------------------------- 控制按钮
        GimbalButton {
            x: 206
            y: 432
            width: 150
            height: 57
            label: qsTr("回中")
            iconSource: "/InstrumentValueIcons/target.svg"
            enabled: root._controlReady
            onClicked: root._centerGimbal()
        }
        GimbalButton {
            x: 368
            y: 432
            width: 150
            height: 57
            label: qsTr("锁定")
            iconSource: "/InstrumentValueIcons/lock-closed.svg"
            enabled: root._controlReady
            onClicked: root._toggleYawLock()
        }
        GimbalButton {
            x: 530
            y: 432
            width: 150
            height: 57
            label: qsTr("收起")
            iconSource: "/InstrumentValueIcons/arrow-outline-up.svg"
            enabled: root._controlReady && root._retractReady
            onClicked: root._setRetract(true)
        }
        GimbalButton {
            x: 692
            y: 432
            width: 150
            height: 57
            label: qsTr("展开")
            iconSource: "/InstrumentValueIcons/arrow-outline-down.svg"
            enabled: root._controlReady && root._retractReady
            onClicked: root._setRetract(false)
        }

        // -------------------------------------------------- 手动目标控制行
        QGCLabel {
            x: 206
            y: 501
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: qsTr("俯仰目标")
            color: BigScreenTheme.textSecondary
            typographyRole: "caption"
        }
        BsButton {
            x: 268
            y: 500
            width: 26
            height: 26
            compact: true
            label: qsTr("−")
            enabled: root._controlReady
            onClicked: root._nudgeGimbalPitch(-5)
        }
        QGCLabel {
            x: 298
            y: 501
            width: 50
            height: 26
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root._gimbalPitchDisplayText
            color: root._controlReady ? BigScreenTheme.text : BigScreenTheme.textDisabled
            typographyRole: "body-emphasis"
            font.family: ScreenTools.fixedFontFamily
        }
        BsButton {
            x: 352
            y: 500
            width: 26
            height: 26
            compact: true
            label: qsTr("+")
            enabled: root._controlReady
            onClicked: root._nudgeGimbalPitch(5)
        }
        QGCLabel {
            x: 392
            y: 501
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: qsTr("偏航目标")
            color: BigScreenTheme.textSecondary
            typographyRole: "caption"
        }
        BsButton {
            x: 454
            y: 500
            width: 26
            height: 26
            compact: true
            label: qsTr("−")
            enabled: root._controlReady
            onClicked: root._nudgeGimbalYaw(-5)
        }
        QGCLabel {
            x: 484
            y: 501
            width: 54
            height: 26
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root._gimbalYawDisplayText
            color: root._controlReady ? BigScreenTheme.text : BigScreenTheme.textDisabled
            typographyRole: "body-emphasis"
            font.family: ScreenTools.fixedFontFamily
        }
        BsButton {
            x: 542
            y: 500
            width: 26
            height: 26
            compact: true
            label: qsTr("+")
            enabled: root._controlReady
            onClicked: root._nudgeGimbalYaw(5)
        }
        BsButton {
            x: 596
            y: 498
            width: 96
            height: 28
            compact: true
            label: qsTr("发送目标")
            enabled: root._controlReady
            onClicked: root._sendGimbalTarget()
        }
        BsButton {
            x: 702
            y: 498
            width: 96
            height: 28
            compact: true
            label: qsTr("速率归零")
            enabled: root._controlReady
            onClicked: root._stopGimbalRate()
        }
    }

    // ================================================================ 板载存储卡片
    Card {
        id: storageCard
        x: 896
        y: 16
        width: 528
        height: 550
        title: qsTr("板载存储")
        iconSource: "/InstrumentValueIcons/hard-drive.svg"
        titleRole: "hero"
        headerTrailingComponent: Component {
            RefreshButton {
                width: 30
                height: 30
                onClicked: root._refreshStorageStatus()
            }
        }

        // ------------------------------------------------------------ SD 卡存储
        Card {
            x: 6
            y: 52
            width: 516
            height: 239
            title: qsTr("SD 卡存储")
            subtitle: qsTr("（任务数据与日志）")
            iconSource: "/InstrumentValueIcons/document.svg"
            headerTrailingComponent: Component {
                Row {
                    spacing: 8

                    BsChip {
                        text: root._storageWritableText("sdState", 0, qsTr("可写"))
                        chipColor: root._storageStateColor("sdState", 0, qsTr("可写"))
                    }

                    BsChip {
                        text: root._freshnessChipText()
                        chipColor: root._freshnessColor()
                        iconSource: "/InstrumentValueIcons/link.svg"
                    }
                }
            }

            StorageRing {
                x: 22
                y: 84
                width: 96
                height: 96
                ratio: 0
                centerLabel: qsTr("已用")
                centerValue: qsTr("未提供")
            }

            Repeater {
                model: [
                    { label: qsTr("总容量"), value: root._capacityText() },
                    { label: qsTr("已用容量"), value: root._capacityText() },
                    { label: qsTr("剩余容量"), value: root._freeSpaceText() }
                ]

                delegate: Row {
                    required property int index
                    required property var modelData
                    x: 128
                    y: 58 + index * 42
                    height: 24
                    spacing: 10

                    QGCLabel {
                        width: 82
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label + ":"
                        color: BigScreenTheme.textSecondary
                        typographyRole: "subtitle"
                    }

                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.value
                        color: modelData.value === qsTr("未提供") || modelData.value === qsTr("未上报")
                               ? BigScreenTheme.textWeak : BigScreenTheme.text
                        typographyRole: "subtitle"
                    }
                }
            }

            Rectangle {
                x: 300
                y: 58
                width: 1
                height: 128
                color: BigScreenTheme.divider
            }

            Repeater {
                model: [
                    { icon: "/InstrumentValueIcons/hard-drive.svg", label: qsTr("已挂载"),
                      value: root._storageWritableText("sdState", 0, qsTr("是")),
                      valueColor: root._storageStateColor("sdState", 0, qsTr("是")) },
                    { icon: "/InstrumentValueIcons/document.svg", label: qsTr("日志记录"),
                      value: qsTr("未提供"), valueColor: BigScreenTheme.textWeak },
                    { icon: "/InstrumentValueIcons/layers.svg", label: qsTr("数据缓存"),
                      value: qsTr("未提供"), valueColor: BigScreenTheme.textWeak },
                    { icon: "/InstrumentValueIcons/chart-bar.svg", label: qsTr("写入速率"),
                      value: qsTr("未提供"), valueColor: BigScreenTheme.textWeak },
                    { icon: "/InstrumentValueIcons/shield.svg", label: qsTr("健康状态"),
                      value: root._storageHealthText("sdState", 0),
                      valueColor: root._storageHealthColor("sdState", 0) }
                ]

                delegate: Row {
                    required property int index
                    required property var modelData
                    x: 312
                    y: 51 + index * 30
                    height: 26
                    spacing: 8

                    QGCColoredImage {
                        width: 16
                        height: 16
                        anchors.verticalCenter: parent.verticalCenter
                        source: modelData.icon
                        color: modelData.valueColor
                        sourceSize.height: 16
                        fillMode: Image.PreserveAspectFit
                    }

                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label + ":"
                        color: BigScreenTheme.textSecondary
                        typographyRole: "subtitle"
                    }

                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.value
                        color: modelData.valueColor
                        typographyRole: "subtitle"
                    }
                }
            }

            Item {
                x: 10
                y: 199
                width: 496
                height: 32

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: Qt.rgba(0.02, 0.14, 0.17, 0.55)
                    border.width: 1
                    border.color: Qt.rgba(0.09, 0.35, 0.41, 0.7)
                }

                QGCColoredImage {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: "/InstrumentValueIcons/document.svg"
                    color: BigScreenTheme.accent
                    sourceSize.height: 16
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    x: 38
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("遥测状态: ")
                    color: BigScreenTheme.textSecondary
                    typographyRole: "subtitle"
                }

                QGCLabel {
                    x: 120
                    anchors.verticalCenter: parent.verticalCenter
                    text: root._freshnessText()
                    color: root._freshnessColor()
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.emphasisFontWeight
                }

                Rectangle {
                    x: 204
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 18
                    color: BigScreenTheme.divider
                }

                QGCLabel {
                    x: 218
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("最近存储帧时间: ")
                    color: BigScreenTheme.textSecondary
                    typographyRole: "subtitle"
                }

                QGCLabel {
                    x: 332
                    anchors.verticalCenter: parent.verticalCenter
                    text: root._syncTimeText()
                    color: BigScreenTheme.text
                    typographyRole: "subtitle"
                }
            }
        }

        // ------------------------------------------------------------ NOR 闪存
        Card {
            x: 6
            y: 312
            width: 516
            height: 166
            title: qsTr("NOR 闪存")
            subtitle: qsTr("（系统与关键配置）")
            iconSource: "/InstrumentValueIcons/plugin.svg"
            headerTrailingComponent: Component {
                Row {
                    spacing: 8

                    BsChip {
                        // NOR 正常时是设计上的只读介质；不可用时必须直接写「不可用」，
                        // 不能把红色错误状态挂在「只读」这个正常属性上。
                        text: root._storageWritableText("norState", 1, qsTr("只读"))
                        chipColor: root._storageStateColor("norState", 1, qsTr("只读"))
                    }

                    BsChip {
                        text: root._freshnessChipText()
                        chipColor: root._freshnessColor()
                        iconSource: "/InstrumentValueIcons/link.svg"
                    }
                }
            }

            StorageRing {
                x: 22
                y: 47
                width: 96
                height: 96
                ratio: 0
                centerLabel: qsTr("已用")
                centerValue: qsTr("未提供")
            }

            Repeater {
                model: [
                    { label: qsTr("总容量"), value: root._capacityText() },
                    { label: qsTr("已用容量"), value: root._capacityText() },
                    { label: qsTr("剩余容量"), value: root._capacityText() }
                ]

                delegate: Row {
                    required property int index
                    required property var modelData
                    x: 128
                    y: 54 + index * 35
                    height: 22
                    spacing: 10

                    QGCLabel {
                        width: 82
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label + ":"
                        color: BigScreenTheme.textSecondary
                        typographyRole: "subtitle"
                    }

                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.value
                        color: modelData.value === qsTr("未提供") || modelData.value === qsTr("未上报")
                               ? BigScreenTheme.textWeak : BigScreenTheme.text
                        typographyRole: "subtitle"
                    }
                }
            }

            Rectangle {
                x: 300
                y: 56
                width: 1
                height: 92
                color: BigScreenTheme.divider
            }

            Repeater {
                model: [
                    { icon: "/InstrumentValueIcons/hard-drive.svg", label: qsTr("已挂载"),
                      value: root._storageWritableText("norState", 1, qsTr("是")),
                      valueColor: root._storageStateColor("norState", 1, qsTr("是")) },
                    { icon: "/InstrumentValueIcons/document.svg", label: qsTr("记录状态"),
                      value: qsTr("未提供"), valueColor: BigScreenTheme.textWeak },
                    { icon: "/InstrumentValueIcons/cog.svg", label: qsTr("系统配置"),
                      value: root._settingsGenerationText(), valueColor: BigScreenTheme.textSecondary },
                    { icon: "/InstrumentValueIcons/shield.svg", label: qsTr("健康状态"),
                      value: root._storageHealthText("norState", 1),
                      valueColor: root._storageHealthColor("norState", 1) }
                ]

                delegate: Row {
                    required property int index
                    required property var modelData
                    x: 312
                    y: 51 + index * 25
                    height: 23
                    spacing: 8

                    QGCColoredImage {
                        width: 16
                        height: 16
                        anchors.verticalCenter: parent.verticalCenter
                        source: modelData.icon
                        color: modelData.valueColor
                        sourceSize.height: 16
                        fillMode: Image.PreserveAspectFit
                    }

                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label + ":"
                        color: BigScreenTheme.textSecondary
                        typographyRole: "subtitle"
                    }

                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.value
                        color: modelData.valueColor
                        typographyRole: "subtitle"
                    }
                }
            }
        }

        // ------------------------------------------------------------ 存储职责
        Item {
            x: 10
            y: 492
            width: 496
            height: 32

            Rectangle {
                anchors.fill: parent
                radius: 6
                color: Qt.rgba(0.02, 0.14, 0.17, 0.55)
                border.width: 1
                border.color: Qt.rgba(0.09, 0.35, 0.41, 0.7)
            }

            QGCColoredImage {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                source: "/InstrumentValueIcons/hard-drive.svg"
                color: BigScreenTheme.accent
                sourceSize.height: 16
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                x: 38
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("存储职责: ")
                color: BigScreenTheme.textHeader
                typographyRole: "subtitle"
                font.weight: ScreenTools.emphasisFontWeight
            }

            QGCLabel {
                x: 124
                width: 360
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: qsTr("存放系统固件、启动配置、关键参数与安全日志")
                color: BigScreenTheme.text
                typographyRole: "subtitle"
            }
        }
    }

    // ======================================================== 存储诊断与数据有效性
    Card {
        id: diagnosticsCard
        x: root._diagX
        y: root._diagY
        width: 1408
        height: 183
        title: qsTr("存储诊断与数据有效性")
        iconSource: "/InstrumentValueIcons/chart-bar.svg"

        // 存储配置块：与其他 7 个数据块共用同一图标列与数值行基线。
        Item {
            x: 6
            y: 50
            width: 196
            height: 124

            QGCColoredImage {
                x: 6
                y: 12
                width: 18
                height: 18
                source: "/InstrumentValueIcons/layers.svg"
                color: BigScreenTheme.accent
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                x: 32
                y: 12
                height: 22
                verticalAlignment: Text.AlignVCenter
                text: qsTr("存储配置")
                color: BigScreenTheme.text
                typographyRole: "title"
                font.weight: ScreenTools.emphasisFontWeight
            }

            Rectangle {
                x: 0
                y: 44
                width: 184
                height: 74
                radius: 6
                color: Qt.rgba(0.02, 0.14, 0.17, 0.5)
                border.width: 1
                border.color: Qt.rgba(0.09, 0.35, 0.41, 0.7)
            }

            QGCLabel {
                x: 14
                y: 54
                width: 156
                elide: Text.ElideRight
                text: root._configSdText()
                color: BigScreenTheme.textSecondary
                typographyRole: "subtitle"
            }

            QGCLabel {
                x: 14
                y: 82
                width: 156
                elide: Text.ElideRight
                text: root._configNorText()
                color: BigScreenTheme.textSecondary
                typographyRole: "subtitle"
            }
        }

        // 其余 7 个数据块
        Repeater {
            model: [
                { x: 202, width: 172, icon: "/InstrumentValueIcons/document.svg",
                  label: qsTr("日志丢包数"), value: root._dropCountText("storageLogDrops"),
                  valueColor: BigScreenTheme.text, detail: "" },
                { x: 374, width: 172, icon: "/InstrumentValueIcons/exclamation-outline.svg",
                  label: qsTr("关键事件丢失数"), value: root._dropCountText("storageCriticalEventDrops"),
                  valueColor: BigScreenTheme.text, detail: "" },
                { x: 546, width: 172, icon: "/InstrumentValueIcons/layers.svg",
                  label: qsTr("通信任务栈余量"), value: root._stackFreeText(),
                  valueColor: BigScreenTheme.text, detail: root._heapFreeText() },
                { x: 718, width: 172, icon: "/InstrumentValueIcons/time.svg",
                  label: qsTr("飞控运行时间"), value: root._uptimeText(),
                  valueColor: BigScreenTheme.text, detail: "" },
                { x: 890, width: 172, icon: "/InstrumentValueIcons/radar.svg",
                  label: qsTr("地面站接收时延"), value: root._receiveDelayText(),
                  valueColor: BigScreenTheme.text, detail: "" },
                { x: 1062, width: 172, icon: "/InstrumentValueIcons/layers.svg",
                  label: qsTr("有效位掩码"), value: root._validityMaskText(),
                  valueColor: BigScreenTheme.text, detail: "" },
                { x: 1234, width: 172, icon: "/InstrumentValueIcons/reload.svg",
                  label: qsTr("最近同步状态"), value: root._syncStatusText(),
                  valueColor: root._syncStatusColor(), detail: root._syncTimeText() }
            ]

            delegate: Item {
                required property int index
                required property var modelData
                x: modelData.x
                y: 50
                width: modelData.width
                height: 124

                QGCColoredImage {
                    x: 6
                    y: 12
                    width: 18
                    height: 18
                    source: modelData.icon
                    color: BigScreenTheme.accent
                    sourceSize.height: 18
                    fillMode: Image.PreserveAspectFit
                }

                QGCLabel {
                    x: 28
                    y: 12
                    height: 22
                    verticalAlignment: Text.AlignVCenter
                    text: modelData.label
                    color: BigScreenTheme.text
                    typographyRole: "title"
                    font.weight: ScreenTools.emphasisFontWeight
                }

                QGCLabel {
                    x: 0
                    y: 54
                    width: parent.width
                    height: 30
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    text: modelData.value
                    color: modelData.valueColor
                    typographyRole: "hero"
                    font.weight: ScreenTools.strongFontWeight
                }

                QGCLabel {
                    visible: modelData.detail !== ""
                    x: 0
                    y: 86
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    text: modelData.detail
                    color: BigScreenTheme.textSecondary
                    typographyRole: "body"
                }
            }
        }

        Repeater {
            model: [196, 368, 540, 712, 884, 1056, 1228]

            delegate: Rectangle {
                required property int modelData
                x: modelData
                y: 58
                width: 1
                height: 108
                color: BigScreenTheme.divider
            }
        }
    }

    // ================================================================ 局部组件
    component Card: Item {
        id: card

        property string title: ""
        property string subtitle: ""
        property string iconSource: ""
        property string titleRole: "title"
        // Every console card shares the BsPanel header anatomy: 40 px strip,
        // 22 px icon column, 10 px body inset and 10 px corner radius.
        property real headerHeight: BigScreenTheme.panelHeaderHeight
        property Component headerTrailingComponent: null
        default property alias content: body.data

        implicitWidth: 200
        implicitHeight: 100

        Rectangle {
            anchors.fill: parent
            radius: BigScreenTheme.panelRadius
            border.width: 1
            border.color: BigScreenTheme.border
            gradient: Gradient {
                GradientStop { position: 0.0; color: BigScreenTheme.panelTop }
                GradientStop { position: 1.0; color: BigScreenTheme.panelBottom }
            }
        }

        Item {
            id: header
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: Math.min(card.height, card.headerHeight)

            Rectangle {
                anchors.fill: parent
                radius: BigScreenTheme.panelRadius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: BigScreenTheme.panelHeaderTop }
                    GradientStop { position: 1.0; color: BigScreenTheme.panelHeaderBottom }
                }
            }

            QGCColoredImage {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 22
                height: 22
                visible: card.iconSource !== ""
                source: card.iconSource
                color: BigScreenTheme.accent
                sourceSize.height: 22
                fillMode: Image.PreserveAspectFit
            }

            Rectangle {
                x: 47
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 22
                visible: card.iconSource !== ""
                color: Qt.rgba(0.09, 0.55, 0.60, 0.45)
            }

            QGCLabel {
                id: titleLabel
                x: card.iconSource !== "" ? 58 : 16
                anchors.verticalCenter: parent.verticalCenter
                text: card.title
                color: BigScreenTheme.textHeader
                typographyRole: card.titleRole
                font.weight: ScreenTools.strongFontWeight
            }

            QGCLabel {
                visible: card.subtitle !== ""
                x: titleLabel.x + titleLabel.implicitWidth + 8
                anchors.verticalCenter: parent.verticalCenter
                text: card.subtitle
                color: BigScreenTheme.textSecondary
                typographyRole: "body"
            }

            Loader {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: card.headerTrailingComponent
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

    component RefreshButton: Item {
        id: refreshButton

        signal clicked()

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Qt.rgba(0.03, 0.17, 0.21, 0.75)
            border.width: 1
            border.color: Qt.rgba(0.09, 0.55, 0.60, 0.85)
        }

        QGCColoredImage {
            anchors.centerIn: parent
            width: 16
            height: 16
            source: "/InstrumentValueIcons/refresh.svg"
            color: BigScreenTheme.accent
            sourceSize.height: 16
            fillMode: Image.PreserveAspectFit
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: refreshButton.clicked()
        }
    }

    component GimbalButton: Item {
        id: gimbalButton

        property string label: ""
        property string iconSource: ""
        signal clicked()

        Rectangle {
            anchors.fill: parent
            radius: 6
            gradient: Gradient {
                GradientStop { position: 0.0; color: gimbalButton.enabled ? "#0A3540" : BigScreenTheme.controlDisabled }
                GradientStop { position: 1.0; color: gimbalButton.enabled ? "#062028" : BigScreenTheme.controlDisabled }
            }
            border.width: 1
            border.color: gimbalButton.enabled ? Qt.rgba(0.22, 0.85, 0.90, 0.85)
                                               : BigScreenTheme.borderSoft
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: 10

            QGCColoredImage {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                source: gimbalButton.iconSource
                color: gimbalButton.enabled ? BigScreenTheme.textHeader
                                            : BigScreenTheme.textDisabled
                sourceSize.height: 22
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                text: gimbalButton.label
                color: gimbalButton.enabled ? BigScreenTheme.text : BigScreenTheme.textDisabled
                typographyRole: "metric"
                font.weight: ScreenTools.emphasisFontWeight
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: gimbalButton.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: gimbalButton.clicked()
        }
    }

    component StorageRing: Item {
        id: storageRing

        property real ratio: 0
        property string centerLabel: ""
        property string centerValue: ""
        property color tone: BigScreenTheme.accent

        Canvas {
            anchors.fill: parent
            Component.onCompleted: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                const cx = width / 2
                const cy = height / 2
                const radius = Math.min(width, height) / 2 - 7

                ctx.lineWidth = 7
                ctx.strokeStyle = "rgba(35, 224, 230, 0.16)"
                ctx.beginPath()
                ctx.arc(cx, cy, radius, 0, Math.PI * 2)
                ctx.stroke()

                const ratioValue = Math.max(0, Math.min(1, storageRing.ratio))
                if (ratioValue > 0.001) {
                    ctx.strokeStyle = storageRing.tone
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.arc(cx, cy, radius, -Math.PI / 2, -Math.PI / 2 + ratioValue * Math.PI * 2)
                    ctx.stroke()
                } else {
                    ctx.strokeStyle = "rgba(63, 224, 143, 0.55)"
                    ctx.lineWidth = 3
                    ctx.beginPath()
                    ctx.arc(cx, cy, radius, -Math.PI / 2 - 0.16, -Math.PI / 2 + 0.16)
                    ctx.stroke()
                }
            }
        }

        QGCLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height / 2 - 30
            text: storageRing.centerLabel
            color: BigScreenTheme.textSecondary
            typographyRole: "body"
        }

        QGCLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height / 2 - 8
            text: storageRing.centerValue
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
        }
    }
}
