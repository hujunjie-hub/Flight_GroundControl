import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// 飞行模式设置 —— 大屏飞行准备模块第三页。
///
/// 版式按 1672 x 941 最终确认效果图逐块复刻（本页内容区原点 = 外壳 (232,114)，
/// 页面尺寸 1440 x 827），全部控件使用页面内绝对坐标。
///
/// 数据来源（不编造遥测）：
///   * Vehicle.flightMode —— 当前飞行模式（飞控上报）；
///   * FlightTelemetry.flightMode Fact —— 模式码（仅遥测新鲜时展示）；
///   * FlightRadioComponent.rcMonitor —— 模式通道实时 PWM；
///   * FlightTelemetry.firmwareParameters —— 固件参数 RC_MODE_CH / RC_MODE_1..6
///     （模式开关通道与六档模式映射），PWM 分段阈值与 task_rc.c 固件逻辑一致；
///     区间方案可增删，RC_MODE_n 按固件档位中心点采样区间模式；
///   * 参数写入：RC_MODE_CH / RC_MODE_1..6 先在本页暂存，确认后经 ParameterManager 的
///     PARAM_SET 重试与 PARAM_VALUE 回读链路下发；仅参数就绪且未解锁时允许写入。
/// 切换平滑/防抖时间、保持高度、切换前检查等固件未参数化的项显示「未提供」。
Item {
    id: root

    objectName: "bigScreen_modesPage"

    property int moduleIndex: 0
    property int pageIndex: 0

    // ---------------------------------------------------------------- 数据源
    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: _vehicle ? _vehicle.flightTelemetry : null
    readonly property bool _connected: root._vehicle !== null
    readonly property bool _linkLost: root._vehicle && root._vehicle.vehicleLinkManager
                                     ? root._vehicle.vehicleLinkManager.communicationLost : true

    readonly property var _radioComponent: {
        const autopilot = root._vehicle ? root._vehicle.autopilotPlugin : null
        if (!autopilot)
            return null
        const components = autopilot.vehicleComponents
        if (!components || components.length === undefined)
            return null
        for (let index = 0; index < components.length; ++index) {
            const component = components[index]
            if (component && component.rcMonitor !== undefined && component.rcMonitor !== null)
                return component
        }
        return null
    }
    readonly property var _rcMonitor: root._radioComponent ? root._radioComponent.rcMonitor : null
    readonly property int _channelCount: root._rcMonitor ? root._rcMonitor.channelCount : 0

    // ---------------------------------------------------------- 参数写入通道
    readonly property var _parameterManager: root._vehicle ? root._vehicle.parameterManager : null
    readonly property bool _parametersReady: root._parameterManager !== null &&
                                             root._parameterManager.parametersReady &&
                                             !root._parameterManager.missingParameters &&
                                             !root._parameterManager.parameterDownloadSkipped
    readonly property bool _armed: root._vehicle ? root._vehicle.armed : false

    FactPanelController {
        id: parameterController
    }

    function _parameterFact(name) {
        if (!root._parametersReady || !root._vehicle || !parameterController.vehicle ||
                parameterController.vehicle.id !== root._vehicle.id)
            return null
        if (!parameterController.parameterExists(-1, name))
            return null
        return parameterController.getParameterFact(-1, name, false)
    }

    function _channelValue(channelIndex) {
        if (!root._rcMonitor || channelIndex < 0 || channelIndex >= root._channelCount)
            return -1
        const value = Number(root._rcMonitor.channels[channelIndex])
        return (value >= 800 && value <= 2200) ? value : -1
    }

    function _telemetryValue(name) {
        const telemetry = root._telemetry
        if (!telemetry || !telemetry.factExists(name))
            return null
        const fact = telemetry.getFact(name)
        if (!fact)
            return null
        const value = Number(fact.rawValue)
        return Number.isFinite(value) ? value : null
    }

    /// 固件参数快照（RC_MODE_CH / RC_MODE_n）：飞行模式开关通道与六档映射的真实值。
    readonly property var _firmwareParameters: _telemetry ? _telemetry.firmwareParameters : null
    function _firmwareValue(name) {
        const parameters = root._firmwareParameters
        if (!parameters || parameters[name] === undefined || parameters[name] === null)
            return null
        const value = Number(parameters[name])
        return Number.isFinite(value) ? value : null
    }
    /// 单个 RC_MODE_n 的固件值（0..4），参数未上报时返回 -1。
    function _firmwareMode(slot) {
        const value = root._firmwareValue("RC_MODE_" + (slot + 1))
        return value === null ? -1 : Math.round(value)
    }
    /// RC_MODE_CH：0 未启用，5..16 为模式开关通道。
    readonly property int _modeChannel: {
        const value = root._firmwareValue("RC_MODE_CH")
        return value !== null && value >= 5 && value <= 16 ? value : 0
    }
    readonly property string _modeChannelText: root._modeChannel > 0
                                                 ? qsTr("CH%1").arg(root._modeChannel) : qsTr("未启用")
    readonly property var _channelOptions: {
        const options = [{ value: 0, label: qsTr("未启用"), icon: "" }]
        for (let channel = 5; channel <= 16; ++channel)
            options.push({ value: channel, label: "CH" + channel, icon: "" })
        return options
    }
    readonly property var _modeOptions: [
        { value: 0, label: qsTr("保持当前"), icon: "/InstrumentValueIcons/time.svg" },
        { value: 1, label: qsTr("角速度"), icon: "/InstrumentValueIcons/gimbal-2.svg" },
        { value: 2, label: qsTr("姿态"), icon: "/InstrumentValueIcons/target.svg" },
        { value: 3, label: qsTr("定高"), icon: "/InstrumentValueIcons/arrow-thin-up.svg" },
        { value: 4, label: qsTr("定点"), icon: "/InstrumentValueIcons/target.svg" }
    ]
    /// 固件模式码 → 名称（RC_MODE_n：0 保持当前，1 角速度，2 姿态，3 定高，4 定点）。
    function _modeLabel(value) {
        switch (value) {
        case 1: return qsTr("角速度")
        case 2: return qsTr("姿态")
        case 3: return qsTr("定高")
        case 4: return qsTr("定点")
        default: return qsTr("保持当前")
        }
    }
    function _modeIcon(value) {
        switch (value) {
        case 1: return "/InstrumentValueIcons/gimbal-2.svg"
        case 2: return "/InstrumentValueIcons/target.svg"
        case 3: return "/InstrumentValueIcons/arrow-thin-up.svg"
        case 4: return "/InstrumentValueIcons/target.svg"
        default: return "/InstrumentValueIcons/time.svg"
        }
    }
    /// 固件模式开关分段的 PWM 边界（task_rc.c comm_rc_mapped_mode 的 6 档阈值）。
    readonly property var _modeBoundsUs: [1000, 1231, 1361, 1491, 1621, 1750, 2000]

    // ------------------------------------------------------- 本地暂存与写入
    // 所有修改先落在 _staged*，点「应用并保存」后才写入飞控。
    property int _stagedChannel: 0
    property int _lastChannel: 5
    property var _stagedModes: [0, 0, 0, 0, 0, 0]
    property string _writeStatus: ""
    property var _writeQueue: []
    property int _writeCursor: -1
    property var _writeEntry: null
    property var _writeFact: null
    property bool _writeActive: false
    property int _writeFailedCount: 0

    readonly property var _pendingChanges: root._collectPendingChanges()
    readonly property bool _dirty: root._pendingChanges.length > 0
    readonly property bool _canWrite: root._connected && !root._linkLost && root._parametersReady &&
                                      !root._armed && !root._writeActive && root._dirty

    function _syncStagedFromFirmware(force) {
        if (root._writeActive)
            return
        if (!force && root._dirty)
            return
        const modes = []
        for (let slot = 0; slot < 6; ++slot) {
            const value = root._firmwareMode(slot)
            modes.push(value >= 0 ? value : 0)
        }
        root._stagedModes = modes
        root._planRows = root._planFromModes(modes)
        root._selectedPlanRow = -1
        root._stagedChannel = root._modeChannel
    }

    function _setStagedChannel(value) {
        const channel = Number(value)
        root._stagedChannel = channel >= 5 && channel <= 16 ? channel : 0
        if (root._stagedChannel > 0)
            root._lastChannel = root._stagedChannel
        root._writeStatus = ""
    }

    function _setStagedMode(slot, value) {
        const row = root._planRowAtCenter(slot)
        if (row >= 0)
            root._setPlanMode(row, value)
    }

    function _swapStagedModes(first, second) {
        root._swapPlanModes(root._planRowAtCenter(first), root._planRowAtCenter(second))
    }

    function _collectPendingChanges() {
        const changes = []
        if (root._stagedChannel !== root._modeChannel && root._parameterFact("RC_MODE_CH"))
            changes.push({ name: "RC_MODE_CH", value: root._stagedChannel, previous: root._modeChannel })
        for (let slot = 0; slot < 6; ++slot) {
            const name = "RC_MODE_" + (slot + 1)
            const firmware = root._firmwareMode(slot)
            const staged = root._stagedModes[slot]
            if (firmware >= 0 && staged !== firmware && root._parameterFact(name))
                changes.push({ name: name, value: staged, previous: firmware })
        }
        return changes
    }

    function _parameterValueLabel(name, value) {
        if (name === "RC_MODE_CH")
            return value === 0 ? qsTr("未启用") : qsTr("CH%1").arg(value)
        return root._modeLabel(value)
    }

    function _applyChanges() {
        if (!root._canWrite)
            return
        const changes = root._pendingChanges
        if (changes.length === 0) {
            root._writeStatus = qsTr("没有需要写入的修改")
            return
        }
        const lines = []
        for (let index = 0; index < changes.length; ++index) {
            const change = changes[index]
            lines.push(change.name + "：" + root._parameterValueLabel(change.name, change.previous)
                       + " → " + root._parameterValueLabel(change.name, change.value))
        }
        QGroundControl.showMessageDialog(root, qsTr("应用飞行模式配置"),
            qsTr("将向飞控写入 %1 项参数：\n%2").arg(changes.length).arg(lines.join("\n")),
            Dialog.Yes | Dialog.Cancel, function() { root._startWrite(changes) })
    }

    function _startWrite(changes) {
        if (!root._connected || root._armed || root._writeActive) {
            root._writeStatus = root._armed ? qsTr("飞行中禁止修改飞行模式配置") : qsTr("飞控未连接")
            return
        }
        // 启用模式开关时最后写 RC_MODE_CH，避免在映射尚未生效前就打开开关；
        // 关闭时先写 RC_MODE_CH，立即停用开关。
        const channelChanges = changes.filter(function(change) { return change.name === "RC_MODE_CH" })
        const modeChanges = changes.filter(function(change) { return change.name !== "RC_MODE_CH" })
        const ordered = channelChanges.length > 0 && channelChanges[0].value === 0
                        ? channelChanges.concat(modeChanges)
                        : modeChanges.concat(channelChanges)
        root._writeQueue = ordered
        root._writeCursor = 0
        root._writeFailedCount = 0
        root._writeStatus = qsTr("正在写入…")
        root._writeActive = true
        root._advanceWrite()
    }

    function _advanceWrite() {
        if (!root._writeActive)
            return
        if (root._writeCursor >= root._writeQueue.length) {
            root._finishWrite()
            return
        }
        const entry = root._writeQueue[root._writeCursor]
        const fact = root._parameterFact(entry.name)
        if (!fact) {
            root._writeFailedCount++
            root._writeCursor++
            Qt.callLater(root._advanceWrite)
            return
        }
        root._writeEntry = entry
        root._writeFact = fact
        writeTimeout.restart()
        fact.rawValue = entry.value
    }

    function _onWriteFactUpdated(rawValue) {
        if (!root._writeActive || !root._writeEntry)
            return
        const expected = Number(root._writeEntry.value)
        const received = Number(rawValue)
        root._completeWrite(Number.isFinite(received) && Math.abs(received - expected) < 0.0001)
    }

    function _completeWrite(success) {
        writeTimeout.stop()
        if (!root._writeEntry)
            return
        if (!success)
            root._writeFailedCount++
        root._writeFact = null
        root._writeEntry = null
        root._writeCursor++
        Qt.callLater(root._advanceWrite)
    }

    function _finishWrite() {
        const written = root._writeQueue.length - root._writeFailedCount
        root._writeActive = false
        root._writeCursor = -1
        root._writeQueue = []
        if (root._writeFailedCount === 0) {
            root._writeStatus = qsTr("已写入飞控 %1 项参数").arg(written)
            root._syncStagedFromFirmware(true)
        } else {
            root._writeStatus = qsTr("写入失败 %1 项，请检查飞控状态").arg(root._writeFailedCount)
        }
    }

    function _restoreDefaults() {
        root._stagedChannel = 0
        root._planRows = root._planFromModes([0, 0, 0, 0, 0, 0])
        root._selectedPlanRow = -1
        root._recomputeStagedModes()
        root._writeStatus = qsTr("已载入默认值，点击「应用并保存」写入飞控")
    }

    function _modesEqual(first, second) {
        for (let index = 0; index < 6; ++index) {
            if (first[index] !== second[index])
                return false
        }
        return true
    }

    readonly property string _activeScheme: {
        if (root._modesEqual(root._stagedModes, [2, 2, 3, 3, 4, 4]))
            return "three"
        if (root._modesEqual(root._stagedModes, [1, 2, 2, 3, 3, 4]))
            return "four"
        return "custom"
    }

    function _applyPreset(kind) {
        if (kind === "three")
            root._planRows = root._planFromModes([2, 2, 3, 3, 4, 4])
        else if (kind === "four")
            root._planRows = root._planFromModes([1, 2, 2, 3, 3, 4])
        else
            return
        root._selectedPlanRow = -1
        root._recomputeStagedModes()
        root._writeStatus = ""
    }

    function _importScheme(file) {
        const text = QGCFileDialogController.readTextFile(file)
        let scheme = null
        try {
            scheme = JSON.parse(text)
        } catch (error) {
            scheme = null
        }
        if (!scheme || !Array.isArray(scheme.modes) || scheme.modes.length !== 6) {
            QGroundControl.showMessageDialog(root, qsTr("导入方案"),
                qsTr("文件格式无效：需要包含 6 个模式的 JSON 方案文件。"))
            return
        }
        const channel = Number(scheme.modeChannel)
        if (!(channel === 0 || (channel >= 5 && channel <= 16))) {
            QGroundControl.showMessageDialog(root, qsTr("导入方案"),
                qsTr("模式通道无效：应为 0（未启用）或 5–16。"))
            return
        }
        const modes = []
        for (let index = 0; index < 6; ++index) {
            const value = Number(scheme.modes[index])
            if (!Number.isInteger(value) || value < 0 || value > 4) {
                QGroundControl.showMessageDialog(root, qsTr("导入方案"),
                    qsTr("模式值无效：第 %1 档应为 0–4。").arg(index + 1))
                return
            }
            modes.push(value)
        }
        root._stagedChannel = channel
        root._planRows = root._planFromModes(modes)
        root._selectedPlanRow = -1
        root._recomputeStagedModes()
        root._writeStatus = qsTr("已导入方案：%1").arg(file)
    }

    function _exportScheme(file) {
        const scheme = {
            schema: 1,
            modeChannel: root._stagedChannel,
            modes: root._stagedModes.slice()
        }
        const written = QGCFileDialogController.writeTextFile(file, JSON.stringify(scheme, null, 2))
        root._writeStatus = written ? qsTr("方案已导出：%1").arg(file)
                                    : qsTr("方案导出失败：%1").arg(file)
    }

    readonly property string _statusText: {
        if (root._writeActive) {
            const name = root._writeEntry ? root._writeEntry.name : ""
            return qsTr("正在写入 %1（%2/%3）").arg(name)
                    .arg(Math.min(root._writeCursor + 1, root._writeQueue.length))
                    .arg(root._writeQueue.length)
        }
        if (!root._connected)
            return qsTr("未连接飞控")
        if (root._linkLost)
            return qsTr("通信中断")
        if (!root._parametersReady)
            return qsTr("参数列表尚未就绪")
        if (root._armed)
            return qsTr("飞行中禁止修改飞行模式配置")
        if (root._dirty)
            return qsTr("%1 项修改未保存").arg(root._pendingChanges.length)
        return root._writeStatus !== "" ? root._writeStatus : qsTr("配置已与飞控同步")
    }
    readonly property color _statusColor: {
        if (root._writeActive)
            return BigScreenTheme.blue
        if (!root._connected || root._linkLost)
            return BigScreenTheme.red
        if (root._armed || root._dirty)
            return BigScreenTheme.amber
        return BigScreenTheme.green
    }

    /// 模式通道的实时 PWM（通道索引 = RC_MODE_CH - 1）。
    readonly property int _modeChannelValue: root._modeChannel > 0
                                              ? root._channelValue(root._modeChannel - 1) : -1
    readonly property bool _modeChannelValid: root._modeChannelValue >= 0
    readonly property real _modeChannelFraction: root._modeChannelValid
                                                 ? Math.max(0, Math.min(1, (root._modeChannelValue - 1000) / 1000))
                                                 : 0
    readonly property string _modeChannelValueText: root._modeChannel <= 0 ? qsTr("未启用")
                                                    : root._modeChannelValid
                                                      ? root._modeChannelValue.toString() : qsTr("未上报")
    readonly property string _modeChannelPercentText: root._modeChannel <= 0 ? qsTr("--")
                                                      : root._modeChannelValid
                                                        ? Math.round(root._modeChannelFraction * 100) + "%"
                                                        : qsTr("未上报")

    readonly property string _flightModeText: {
        if (!root._connected)
            return qsTr("未连接")
        if (root._linkLost)
            return qsTr("通信中断")
        const mode = root._vehicle.flightMode
        return mode && mode.length > 0 ? mode : qsTr("未上报")
    }
    readonly property string _flightModeCodeText: {
        const code = root._telemetryValue("flightMode")
        return code === null ? qsTr("模式码未上报") : qsTr("模式码 %1").arg(code)
    }

    /// 当前模式显示图标（依据飞控模式名关键字，取不到时用目标图标）。
    readonly property string _flightModeIcon: {
        const mode = root._flightModeText
        if (mode.indexOf(qsTr("手动")) >= 0 || mode.indexOf("Manual") >= 0 || mode.indexOf("Stabilize") >= 0)
            return "/InstrumentValueIcons/hand-stop.svg"
        if (mode.indexOf(qsTr("航迹")) >= 0 || mode.indexOf("Mission") >= 0 || mode.indexOf("Auto") >= 0)
            return "/InstrumentValueIcons/map.svg"
        if (mode.indexOf(qsTr("返航")) >= 0 || mode.indexOf("Return") >= 0)
            return "/InstrumentValueIcons/home.svg"
        if (mode.indexOf(qsTr("定点")) >= 0 || mode.indexOf("Position") >= 0 || mode.indexOf("Hold") >= 0)
            return "/InstrumentValueIcons/target.svg"
        return "/InstrumentValueIcons/target.svg"
    }

    /// 当前 PWM 按固件阈值落入的六档序号（0–5），无数据或未启用返回 -1。
    readonly property int _activeSegmentIndex: {
        if (!root._modeChannelValid)
            return -1
        for (let slot = 0; slot < 6; ++slot) {
            if (root._modeChannelValue < root._modeBoundsUs[slot + 1])
                return slot
        }
        return 5
    }

    /// 当前模式对应的输入区间（固件阈值 + 已生效的 RC_MODE_n 映射）。
    readonly property string _flightModeRangeText: {
        if (!root._connected)
            return qsTr("未连接飞控")
        if (root._modeChannel <= 0)
            return qsTr("固件参数 RC_MODE_CH = 0（模式开关未启用）")
        if (root._activeSegmentIndex < 0)
            return qsTr("等待 RC_MODE_CH 通道输入")
        const slot = root._activeSegmentIndex
        const start = root._modeBoundsUs[slot]
        const end = root._modeBoundsUs[slot + 1] - 1
        const percentStart = Math.round((start - 1000) / 10)
        const percentEnd = Math.round((end - 1000) / 10)
        const mode = root._firmwareMode(slot)
        const modeText = mode >= 0 ? root._modeLabel(mode) : root._unprovided
        return qsTr("输入范围：%1 – %2 μs（%3% – %4%）· %5")
                .arg(start).arg(end).arg(percentStart).arg(percentEnd).arg(modeText)
    }

    // ------------------------------------------------------- 区间方案（可增删）
    // 固件只提供 6 档固定 PWM 阈值（RC_MODE_1..6）。这里的区间列表是可编辑方案：
    // 每行持有一段 PWM 范围与一个飞行模式，RC_MODE_n 取该档中心点落入区间的模式。
    property var _planRows: []
    property int _selectedPlanRow: -1
    readonly property int _planMaxRows: 8
    readonly property int _planRowCount: root._planRows.length

    function _modeTone(value) {
        switch (value) {
        case 1: return BigScreenTheme.purple
        case 2: return BigScreenTheme.blue
        case 3: return BigScreenTheme.green
        case 4: return BigScreenTheme.accent
        default: return BigScreenTheme.textWeak
        }
    }

    /// 由 6 个固件档位模式构造默认区间方案（范围 = 固件阈值）。
    function _planFromModes(modes) {
        const rows = []
        for (let slot = 0; slot < 6; ++slot) {
            rows.push({
                startUs: root._modeBoundsUs[slot],
                endUs: root._modeBoundsUs[slot + 1] - 1,
                mode: modes && slot < modes.length ? Number(modes[slot]) : 0
            })
        }
        return rows
    }

    /// 方案 → 6 档固件参数：每个档位按其中心点采样区间模式。
    function _recomputeStagedModes() {
        const modes = []
        for (let slot = 0; slot < 6; ++slot) {
            const center = (root._modeBoundsUs[slot] + root._modeBoundsUs[slot + 1]) / 2
            let mode = 0
            for (let row = 0; row < root._planRows.length; ++row) {
                const entry = root._planRows[row]
                if (center >= entry.startUs && center <= entry.endUs) {
                    mode = entry.mode
                    break
                }
            }
            modes.push(mode)
        }
        root._stagedModes = modes
    }

    /// 第 slot 档中心点所在的方案行，找不到返回 -1。
    function _planRowAtCenter(slot) {
        if (slot < 0 || slot >= 6)
            return -1
        const center = (root._modeBoundsUs[slot] + root._modeBoundsUs[slot + 1]) / 2
        for (let row = 0; row < root._planRows.length; ++row) {
            const entry = root._planRows[row]
            if (center >= entry.startUs && center <= entry.endUs)
                return row
        }
        return -1
    }

    function _setPlanMode(row, value) {
        if (row < 0 || row >= root._planRows.length)
            return
        const rows = root._planRows.slice()
        rows[row] = { startUs: rows[row].startUs, endUs: rows[row].endUs, mode: Number(value) }
        root._planRows = rows
        root._recomputeStagedModes()
        root._writeStatus = ""
    }

    /// 拆分最宽（或选中）区间，新增一行。
    function _addIntervalRow() {
        if (root._planRows.length >= root._planMaxRows)
            return
        const rows = root._planRows.slice()
        let target = root._selectedPlanRow
        if (target < 0 || target >= rows.length)
            target = 0
        for (let index = 1; index < rows.length; ++index) {
            if (rows[index].endUs - rows[index].startUs > rows[target].endUs - rows[target].startUs)
                target = index
        }
        const entry = rows[target]
        if (entry.endUs - entry.startUs < 10)
            return
        const middle = Math.round((entry.startUs + entry.endUs) / 2)
        rows[target] = { startUs: entry.startUs, endUs: middle, mode: entry.mode }
        rows.splice(target + 1, 0, { startUs: middle + 1, endUs: entry.endUs, mode: entry.mode })
        root._planRows = rows
        root._selectedPlanRow = target + 1
        root._recomputeStagedModes()
        root._writeStatus = qsTr("已添加区间：%1 μs – %2 μs").arg(middle + 1).arg(entry.endUs)
    }

    /// 删除一行，范围并入相邻区间。
    function _removeIntervalRow(row) {
        if (root._planRows.length <= 1 || row < 0 || row >= root._planRows.length)
            return
        const rows = root._planRows.slice()
        if (row > 0)
            rows[row - 1] = { startUs: rows[row - 1].startUs, endUs: rows[row].endUs, mode: rows[row - 1].mode }
        else
            rows[1] = { startUs: rows[0].startUs, endUs: rows[1].endUs, mode: rows[1].mode }
        rows.splice(row, 1)
        root._planRows = rows
        root._selectedPlanRow = Math.min(row, rows.length - 1)
        root._recomputeStagedModes()
        root._writeStatus = qsTr("已删除区间，范围已并入相邻区间")
    }

    /// 交换两行对应的模式。
    function _swapPlanModes(first, second) {
        if (first < 0 || second < 0 || first >= root._planRows.length || second >= root._planRows.length)
            return
        const rows = root._planRows.slice()
        const swap = rows[first].mode
        rows[first] = { startUs: rows[first].startUs, endUs: rows[first].endUs, mode: rows[second].mode }
        rows[second] = { startUs: rows[second].startUs, endUs: rows[second].endUs, mode: swap }
        root._planRows = rows
        root._recomputeStagedModes()
        root._writeStatus = ""
    }

    /// 底部概览条：每个区间的宽度与模式色。
    readonly property var _planBarSegments: {
        const segments = []
        for (let row = 0; row < root._planRows.length; ++row) {
            const entry = root._planRows[row]
            segments.push({
                fractionStart: (entry.startUs - 1000) / 1000,
                fractionEnd: (entry.endUs + 1 - 1000) / 1000,
                tone: root._modeTone(entry.mode),
                name: root._modeLabel(entry.mode)
            })
        }
        return segments
    }

    function _planSummaryText() {
        const count = root._planRows.length
        if (!root._connected)
            return qsTr("%1 个区间 · 未连接飞控，方案仅本地暂存").arg(count)
        if (root._modeChannel <= 0)
            return qsTr("%1 个区间 · 模式开关未启用（RC_MODE_CH = 0）").arg(count)
        if (root._modeChannelValid)
            return qsTr("%1 个区间 · 当前输入 %2 μs（%3%）")
                    .arg(count).arg(root._modeChannelValue)
                    .arg(Math.round(root._modeChannelFraction * 100))
        return qsTr("%1 个区间 · 等待模式通道输入").arg(count)
    }

    /// 区间配置表：每行一段 PWM 范围 + 模式，并标注覆盖的固件档位。
    readonly property var _intervalRows: {
        const rows = []
        for (let row = 0; row < root._planRows.length; ++row) {
            const entry = root._planRows[row]
            const slots = []
            for (let slot = 0; slot < 6; ++slot) {
                const center = (root._modeBoundsUs[slot] + root._modeBoundsUs[slot + 1]) / 2
                if (center >= entry.startUs && center <= entry.endUs)
                    slots.push(slot + 1)
            }
            const firmware = slots.length > 0 ? root._firmwareMode(slots[0] - 1) : -1
            const modified = firmware >= 0 && entry.mode !== firmware
            rows.push({
                index: row + 1,
                start: entry.startUs,
                end: entry.endUs,
                percentStart: Math.round((entry.startUs - 1000) / 10),
                percentEnd: Math.round((entry.endUs - 1000) / 10),
                mode: entry.mode,
                modified: modified,
                selected: row === root._selectedPlanRow,
                mapped: slots.length > 0,
                slotsText: slots.length > 0 ? qsTr("档 %1").arg(slots.join(" / "))
                                           : qsTr("未映射"),
                name: root._modeLabel(entry.mode),
                icon: root._modeIcon(entry.mode),
                tone: modified ? BigScreenTheme.amber : root._modeTone(entry.mode)
            })
        }
        return rows
    }

    readonly property string _writeNote: qsTr("固件未提供该配置项")
    readonly property string _unprovided: qsTr("未提供")
    /// 与共享 BsButton 完全一致的禁用态底色。
    readonly property color _disabledFill: BigScreenTheme.controlDisabled

    // ------------------------------------------------------------- 下拉菜单
    property var _menuOptions: []
    property var _menuCurrent: null
    property var _menuCallback: null
    property real _menuX: 0
    property real _menuY: 0
    property real _menuAnchorWidth: 180

    function _openMenu(anchor, options, current, callback) {
        if (!anchor || !options || options.length === 0)
            return
        const origin = anchor.mapToItem(root, 0, anchor.height + 4)
        root._menuOptions = options
        root._menuCurrent = current
        root._menuCallback = callback
        root._menuAnchorWidth = anchor.width
        root._menuX = origin.x
        root._menuY = origin.y
        optionPopup.open()
    }

    // ------------------------------------------------------- 写入与状态监听
    Connections {
        target: root._telemetry
        function onFirmwareParametersChanged() { root._syncStagedFromFirmware(false) }
    }

    Connections {
        target: root._writeFact
        function onVehicleUpdated(rawValue) { root._onWriteFactUpdated(rawValue) }
    }

    Connections {
        target: QGroundControl.multiVehicleManager
        function onActiveVehicleChanged() {
            writeTimeout.stop()
            root._writeQueue = []
            root._writeCursor = -1
            root._writeEntry = null
            root._writeFact = null
            root._writeActive = false
            root._writeFailedCount = 0
            root._writeStatus = ""
            root._syncStagedFromFirmware(true)
        }
    }

    Timer {
        id: writeTimeout
        interval: 5000
        repeat: false
        onTriggered: root._completeWrite(false)
    }

    Component.onCompleted: root._syncStagedFromFirmware(true)

    Popup {
        id: optionPopup
        objectName: "bigScreen_modesOptionPopup"
        width: Math.max(160, root._menuAnchorWidth)
        height: root._menuOptions.length * 32 + 8
        x: Math.max(4, Math.min(root.width - width - 4, root._menuX))
        y: Math.max(4, Math.min(root.height - height - 4, root._menuY))
        padding: 4
        modal: false
        dim: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: 8
            color: "#041C24"
            border.width: 1
            border.color: BigScreenTheme.borderAccent
        }

        Column {
            anchors.fill: parent

            Repeater {
                model: root._menuOptions

                Rectangle {
                    id: optionRow
                    required property var modelData
                    objectName: "bigScreen_modesOption_" + optionRow.modelData.value
                    width: parent.width
                    height: 32
                    radius: 5
                    color: root._menuCurrent === optionRow.modelData.value
                           ? Qt.rgba(0.14, 0.88, 0.90, 0.18)
                           : (optionMouse.containsMouse ? Qt.rgba(0.14, 0.88, 0.90, 0.10) : "transparent")

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        QGCColoredImage {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 15
                            height: 15
                            visible: optionRow.modelData.icon !== undefined && optionRow.modelData.icon !== ""
                            source: optionRow.modelData.icon !== undefined ? optionRow.modelData.icon : ""
                            color: BigScreenTheme.accent
                            sourceSize.height: 15
                            fillMode: Image.PreserveAspectFit
                        }

                        QGCLabel {
                            anchors.verticalCenter: parent.verticalCenter
                            text: optionRow.modelData.label
                            color: BigScreenTheme.text
                            typographyRole: "body"
                        }
                    }

                    MouseArea {
                        id: optionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const callback = root._menuCallback
                            optionPopup.close()
                            if (callback)
                                callback(optionRow.modelData.value)
                        }
                    }
                }
            }
        }
    }

    QGCFileDialog {
        id: importSchemeDialog
        title: qsTr("导入飞行模式方案")
        folder: QGroundControl.settingsManager.appSettings.settingsSavePath
        nameFilters: [ qsTr("飞行模式方案 (*.json)"), qsTr("全部文件 (*)") ]
        onAcceptedForLoad: function(file) {
            root._importScheme(file)
            close()
        }
    }

    QGCFileDialog {
        id: exportSchemeDialog
        title: qsTr("导出飞行模式方案")
        folder: QGroundControl.settingsManager.appSettings.settingsSavePath
        nameFilters: [ qsTr("飞行模式方案 (*.json)"), qsTr("全部文件 (*)") ]
        defaultSuffix: "json"
        onAcceptedForSave: function(file) {
            root._exportScheme(file)
            close()
        }
    }

    // ------------------------------------------------ Canvas 大字号文本组件
    /// Canvas 文本：效果图中的大号数值/模式名超过 typographyRole 上限，
    /// 用 Canvas 以 ScreenTools.defaultFontPixelHeight 等比换算的像素字号绘制，
    /// 字体继承 ScreenTools.normalFontFamily 以保证中文正常渲染。
    component CanvasText: Item {
        id: canvasText

        property string text: ""
        property color tone: BigScreenTheme.text
        property bool bold: true
        property string align: "left"
        property real fontScale: 3.0

        readonly property int pixelSize: Math.max(10, Math.round(ScreenTools.defaultFontPixelHeight * canvasText.fontScale))

        Canvas {
            id: canvasTextDraw
            anchors.fill: parent

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.clearRect(0, 0, width, height)
                // 自适应字号：模式名（可能为英文长名）必须完整落在画布内，
                // 避免大屏上出现被裁切的模式文字。
                let fontSize = canvasText.pixelSize
                const fontFor = function(size) {
                    return (canvasText.bold ? "bold " : "") + size
                           + "px \"" + ScreenTools.normalFontFamily + "\""
                }
                ctx.font = fontFor(fontSize)
                while (fontSize > 10 && ctx.measureText(canvasText.text).width > width - 4) {
                    fontSize -= 1
                    ctx.font = fontFor(fontSize)
                }
                ctx.fillStyle = canvasText.tone.toString()
                ctx.textBaseline = "middle"
                ctx.textAlign = canvasText.align
                const x = canvasText.align === "center" ? width / 2
                        : canvasText.align === "right" ? width : 0
                ctx.fillText(canvasText.text, x, height / 2)
            }

            Connections {
                target: canvasText
                function onTextChanged() { canvasTextDraw.requestPaint() }
                function onToneChanged() { canvasTextDraw.requestPaint() }
                function onPixelSizeChanged() { canvasTextDraw.requestPaint() }
            }

            Component.onCompleted: requestPaint()
        }
    }

    /// Canvas 大号数值 + 小号单位（如「1520 μs」）。
    component MetricCanvas: Item {
        id: metricCanvas

        property string valueText: ""
        property string unitText: ""
        property color tone: BigScreenTheme.green
        property real fontScale: 3.2

        readonly property int pixelSize: Math.max(10, Math.round(ScreenTools.defaultFontPixelHeight * metricCanvas.fontScale))
        readonly property int unitSize: Math.max(8, Math.round(metricCanvas.pixelSize * 0.55))

        Canvas {
            id: metricDraw
            anchors.fill: parent

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.clearRect(0, 0, width, height)
                ctx.textBaseline = "middle"
                ctx.textAlign = "left"
                ctx.fillStyle = metricCanvas.tone.toString()
                ctx.font = "bold " + metricCanvas.pixelSize
                           + "px \"" + ScreenTools.normalFontFamily + "\""
                const valueWidth = ctx.measureText(metricCanvas.valueText).width
                ctx.fillText(metricCanvas.valueText, 0, height / 2)
                if (metricCanvas.unitText !== "") {
                    ctx.font = metricCanvas.unitSize
                               + "px \"" + ScreenTools.normalFontFamily + "\""
                    ctx.fillText(metricCanvas.unitText, valueWidth + 6, height / 2 + metricCanvas.pixelSize * 0.16)
                }
            }

            Connections {
                target: metricCanvas
                function onValueTextChanged() { metricDraw.requestPaint() }
                function onUnitTextChanged() { metricDraw.requestPaint() }
                function onToneChanged() { metricDraw.requestPaint() }
                function onPixelSizeChanged() { metricDraw.requestPaint() }
            }

            Component.onCompleted: requestPaint()
        }
    }

    // ------------------------------------------------------------- 通用组件
    /// 标准卡片：渐变底 + 1px 青色描边 + 渐变标题条。
    component Card: Item {
        id: card

        property string title: ""
        property bool showHeader: true
        property string headerTrailing: ""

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

        Rectangle {
            id: header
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

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: BigScreenTheme.borderSoft
            }
        }

        QGCLabel {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: header.verticalCenter
            text: card.title
            color: BigScreenTheme.textHeader
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }

        QGCLabel {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: header.verticalCenter
            visible: card.headerTrailing !== ""
            text: card.headerTrailing
            color: BigScreenTheme.textWeak
            typographyRole: "micro"
        }
    }

    /// 动作按钮：图标 + 文字，可填充 / 描边；operable 为 false 时保持只读并显示 Tooltip。
    component ActionButton: Rectangle {
        id: actionButton

        property string label: ""
        property string subLabel: ""
        property string iconSource: ""
        property color tone: BigScreenTheme.accent
        property bool filled: false
        property bool operable: false
        property string hint: ""

        signal clicked()

        readonly property bool _off: !actionButton.operable

        radius: 8
        color: actionButton._off ? root._disabledFill
             : actionButton.filled ? Qt.rgba(actionButton.tone.r, actionButton.tone.g, actionButton.tone.b, 0.92)
                                   : Qt.rgba(actionButton.tone.r, actionButton.tone.g, actionButton.tone.b, 0.10)
        border.width: 1
        border.color: actionButton._off ? BigScreenTheme.borderSoft
                    : actionButton.filled ? Qt.rgba(actionButton.tone.r, actionButton.tone.g,
                                                    actionButton.tone.b, 0.95)
                                          : Qt.rgba(actionButton.tone.r, actionButton.tone.g,
                                                    actionButton.tone.b, 0.55)

        RowLayout {
            anchors.centerIn: parent
            spacing: 8

            QGCColoredImage {
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                visible: actionButton.iconSource !== ""
                source: actionButton.iconSource
                color: actionButton._off ? BigScreenTheme.textDisabled
                     : actionButton.filled ? BigScreenTheme.textOnAccent : actionButton.tone
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }

            Column {
                spacing: 2

                QGCLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: actionButton.label
                    color: actionButton._off ? BigScreenTheme.textDisabled
                         : actionButton.filled ? BigScreenTheme.textOnAccent : BigScreenTheme.text
                    typographyRole: "subtitle"
                    font.weight: ScreenTools.strongFontWeight
                }

                QGCLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: actionButton.subLabel !== ""
                    text: actionButton.subLabel
                    color: actionButton._off ? BigScreenTheme.textDisabled
                         : actionButton.filled ? "#04321F" : BigScreenTheme.textWeak
                    typographyRole: "body-emphasis"
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: actionButton.operable ? Qt.PointingHandCursor : Qt.ArrowCursor

            ToolTip.visible: actionButton.hint !== "" && containsMouse
            ToolTip.text: actionButton.hint
            ToolTip.delay: 400

            onClicked: {
                if (actionButton.operable)
                    actionButton.clicked()
            }
        }
    }

    /// 只读下拉（开关类型）。
    component ReadonlyDropdown: Rectangle {
        id: readonlyDropdown

        property string text: ""
        property string iconSource: ""
        property color tone: BigScreenTheme.accent
        property bool tinted: true
        property string hint: root._writeNote

        implicitHeight: 33
        radius: 6
        color: readonlyDropdown.tinted
               ? Qt.rgba(readonlyDropdown.tone.r, readonlyDropdown.tone.g, readonlyDropdown.tone.b, 0.12)
               : BigScreenTheme.rowActive
        border.width: 1
        border.color: readonlyDropdown.tinted
                      ? Qt.rgba(readonlyDropdown.tone.r, readonlyDropdown.tone.g, readonlyDropdown.tone.b, 0.55)
                      : BigScreenTheme.borderSoft

        RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7

            QGCColoredImage {
                Layout.preferredWidth: 15
                Layout.preferredHeight: 15
                visible: readonlyDropdown.iconSource !== ""
                source: readonlyDropdown.iconSource
                color: readonlyDropdown.tone
                sourceSize.height: 15
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                Layout.fillWidth: true
                text: readonlyDropdown.text
                color: BigScreenTheme.text
                typographyRole: "subtitle"
                elide: Text.ElideRight
            }

            QGCColoredImage {
                Layout.preferredWidth: 12
                Layout.preferredHeight: 12
                source: "/InstrumentValueIcons/cheveron-down.svg"
                color: readonlyDropdown.tone
                sourceSize.height: 12
                fillMode: Image.PreserveAspectFit
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            ToolTip.visible: readonlyDropdown.hint !== "" && containsMouse
            ToolTip.text: readonlyDropdown.hint
            ToolTip.delay: 400
        }
    }

    /// 可编辑下拉（控制通道 / 六档模式映射）：点击弹出选项菜单。
    component Dropdown: Rectangle {
        id: dropdown

        property string text: ""
        property string iconSource: ""
        property color tone: BigScreenTheme.accent
        property bool tinted: true
        property bool interactive: true
        property string hint: ""
        property var options: []
        property var currentValue: null

        signal picked(var value)

        implicitHeight: 33
        radius: 6
        color: !dropdown.interactive ? "#08252E"
               : dropdown.tinted ? Qt.rgba(dropdown.tone.r, dropdown.tone.g, dropdown.tone.b, 0.12)
                                 : "#082832"
        border.width: 1
        border.color: !dropdown.interactive ? BigScreenTheme.borderSoft
                      : dropdown.tinted ? Qt.rgba(dropdown.tone.r, dropdown.tone.g, dropdown.tone.b, 0.55)
                                        : BigScreenTheme.borderSoft

        RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7

            QGCColoredImage {
                Layout.preferredWidth: 15
                Layout.preferredHeight: 15
                visible: dropdown.iconSource !== ""
                source: dropdown.iconSource
                color: dropdown.tone
                sourceSize.height: 15
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                Layout.fillWidth: true
                text: dropdown.text
                color: dropdown.interactive ? BigScreenTheme.text : BigScreenTheme.textSecondary
                typographyRole: "subtitle"
                elide: Text.ElideRight
            }

            QGCColoredImage {
                Layout.preferredWidth: 12
                Layout.preferredHeight: 12
                source: "/InstrumentValueIcons/cheveron-down.svg"
                color: dropdown.interactive ? dropdown.tone : BigScreenTheme.textDisabled
                sourceSize.height: 12
                fillMode: Image.PreserveAspectFit
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: dropdown.interactive
            cursorShape: dropdown.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor

            ToolTip.visible: dropdown.hint !== "" && containsMouse
            ToolTip.text: dropdown.hint
            ToolTip.delay: 400

            onClicked: root._openMenu(dropdown, dropdown.options, dropdown.currentValue,
                                      function(value) { dropdown.picked(value) })
        }
    }

    /// 区间数值输入胶囊（起止值 + 上下箭头）。
    component RangeInput: Rectangle {
        id: rangeInput

        property string startText: ""
        property string endText: ""

        implicitHeight: 33
        radius: 6
        color: BigScreenTheme.rowActive
        border.width: 1
        border.color: BigScreenTheme.borderSoft

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9

            QGCLabel {
                text: rangeInput.startText
                color: BigScreenTheme.text
                typographyRole: "subtitle"
            }

            QGCLabel {
                text: "–"
                color: BigScreenTheme.textWeak
                typographyRole: "subtitle"
            }

            QGCLabel {
                text: rangeInput.endText
                color: BigScreenTheme.text
                typographyRole: "subtitle"
            }
        }

        Column {
            anchors.right: parent.right
            anchors.rightMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            QGCColoredImage {
                width: 11
                height: 10
                source: "/InstrumentValueIcons/cheveron-up.svg"
                color: BigScreenTheme.textWeak
                sourceSize.height: 10
                fillMode: Image.PreserveAspectFit
            }

            QGCColoredImage {
                width: 11
                height: 10
                source: "/InstrumentValueIcons/cheveron-down.svg"
                color: BigScreenTheme.textWeak
                sourceSize.height: 10
                fillMode: Image.PreserveAspectFit
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            ToolTip.visible: containsMouse
            ToolTip.text: qsTr("PWM 阈值由固件六档逻辑固定，不可修改")
            ToolTip.delay: 400
        }
    }

    /// 数值参数输入（毫秒 / 复选框同行）；固件未提供对应参数时保持只读。
    /// 行内图标按钮：悬停显示底衬与提示，active 为 false 时置灰且不可点。
    component RowIcon: Item {
        id: rowIcon

        property string iconSource: ""
        property color tone: BigScreenTheme.textWeak
        property bool active: true
        property string tip: ""

        signal clicked()

        width: 24
        height: 24

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: rowIconMouse.containsMouse && rowIcon.active
                   ? BigScreenTheme.stateFill(rowIcon.tone, 0.16) : "transparent"
        }

        QGCColoredImage {
            anchors.centerIn: parent
            width: 16
            height: 16
            source: rowIcon.iconSource
            color: rowIcon.active ? rowIcon.tone : BigScreenTheme.textDisabled
            sourceSize.height: 16
            fillMode: Image.PreserveAspectFit
        }

        MouseArea {
            id: rowIconMouse
            anchors.fill: parent
            enabled: rowIcon.active
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            ToolTip.visible: containsMouse && rowIcon.tip !== ""
            ToolTip.text: rowIcon.tip
            ToolTip.delay: 400

            onClicked: rowIcon.clicked()
        }
    }

    component ValueInput: Rectangle {
        id: valueInput

        property string valueText: ""
        property string unitText: ""
        property string hint: qsTr("固件未提供该参数")

        implicitHeight: 34
        radius: 6
        color: BigScreenTheme.rowActive
        border.width: 1
        border.color: BigScreenTheme.borderSoft

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            QGCLabel {
                text: valueInput.valueText
                color: BigScreenTheme.text
                typographyRole: "subtitle"
            }

            QGCLabel {
                visible: valueInput.unitText !== ""
                text: valueInput.unitText
                color: BigScreenTheme.textWeak
                typographyRole: "body-emphasis"
            }
        }

        Column {
            anchors.right: parent.right
            anchors.rightMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            QGCColoredImage {
                width: 11
                height: 10
                source: "/InstrumentValueIcons/cheveron-up.svg"
                color: BigScreenTheme.textWeak
                sourceSize.height: 10
                fillMode: Image.PreserveAspectFit
            }

            QGCColoredImage {
                width: 11
                height: 10
                source: "/InstrumentValueIcons/cheveron-down.svg"
                color: BigScreenTheme.textWeak
                sourceSize.height: 10
                fillMode: Image.PreserveAspectFit
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            ToolTip.visible: containsMouse
            ToolTip.text: valueInput.hint
            ToolTip.delay: 400
        }
    }

    /// 自定义复选框（只读）。
    component CheckBoxSquare: Item {
        id: checkBox

        property bool checked: false
        property string hint: root._writeNote

        implicitWidth: 26
        implicitHeight: 26

        Rectangle {
            anchors.fill: parent
            radius: 5
            color: checkBox.checked ? BigScreenTheme.green : "transparent"
            border.width: 1
            border.color: checkBox.checked ? BigScreenTheme.green : Qt.rgba(0.35, 0.62, 0.68, 0.8)

            QGCColoredImage {
                anchors.centerIn: parent
                visible: checkBox.checked
                width: 16
                height: 16
                source: "/InstrumentValueIcons/checkmark.svg"
                color: BigScreenTheme.textOnAccent
                sourceSize.height: 16
                fillMode: Image.PreserveAspectFit
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            ToolTip.visible: checkBox.hint !== "" && containsMouse
            ToolTip.text: checkBox.hint
            ToolTip.delay: 400
        }
    }

    /// 可交互开关：checked 完全由页面状态驱动，不在内部改写绑定。
    component ModeSwitch: Item {
        id: modeSwitch

        property bool checked: false
        property bool interactive: true
        property color tone: BigScreenTheme.green
        property string hint: ""

        signal toggled()

        implicitWidth: 48
        implicitHeight: 26
        opacity: modeSwitch.interactive ? 1.0 : 0.55

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: modeSwitch.checked ? Qt.rgba(modeSwitch.tone.r, modeSwitch.tone.g, modeSwitch.tone.b, 0.35)
                                     : "#0A2C35"
            border.width: 1
            border.color: modeSwitch.checked ? modeSwitch.tone : Qt.rgba(0.30, 0.50, 0.55, 0.85)

            Rectangle {
                width: parent.height - 6
                height: width
                radius: width / 2
                y: 3
                x: modeSwitch.checked ? parent.width - width - 3 : 3
                color: modeSwitch.checked ? modeSwitch.tone : "#4B6D76"

                Behavior on x { NumberAnimation { duration: 120 } }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: modeSwitch.interactive
            hoverEnabled: true
            cursorShape: modeSwitch.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor

            ToolTip.visible: modeSwitch.hint !== "" && containsMouse
            ToolTip.text: modeSwitch.hint
            ToolTip.delay: 400

            onClicked: {
                if (modeSwitch.interactive)
                    modeSwitch.toggled()
            }
        }
    }

    // =====================================================================
    // 右上：通道实时输入
    // =====================================================================
    Card {
        id: liveChannelCard
        x: 953
        y: 5
        width: 471
        height: 194
        title: qsTr("通道实时输入")

        Rectangle {
            x: 367
            y: 5
            width: 84
            height: 30
            radius: 15
            color: Qt.rgba(0.14, 0.63, 0.82, 0.85)
            border.width: 1
            border.color: BigScreenTheme.accent

            QGCLabel {
                anchors.centerIn: parent
                text: root._modeChannelText
                color: BigScreenTheme.textBright
                typographyRole: "subtitle"
                font.weight: ScreenTools.strongFontWeight
            }
        }

        QGCLabel {
            x: 86
            y: 67
            text: qsTr("当前输入")
            color: BigScreenTheme.textSecondary
            typographyRole: "subtitle"
        }

        MetricCanvas {
            x: 174
            y: 52
            width: 150
            height: 50
            valueText: root._modeChannelValueText
            unitText: root._modeChannelValid ? qsTr("μs") : ""
            tone: root._modeChannelValid ? BigScreenTheme.green : BigScreenTheme.textDisabled
            fontScale: 2.2
        }

        CanvasText {
            x: 336
            y: 55
            width: 120
            height: 42
            text: root._modeChannelPercentText
            tone: root._modeChannelValid ? BigScreenTheme.text : BigScreenTheme.textDisabled
            fontScale: 2.05
        }

        // 1000–2000 µs 渐变刻度条 + 滑点
        Item {
            x: 43
            y: 108
            width: 385
            height: 20

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: BigScreenTheme.accent }
                    GradientStop { position: 0.45; color: "#33E6C6" }
                    GradientStop { position: 1.0; color: BigScreenTheme.green }
                }
            }

            Rectangle {
                width: 16
                height: 16
                radius: 8
                y: 2
                x: 0
                color: BigScreenTheme.textBright
                border.width: 1
                border.color: BigScreenTheme.accent
            }

            Rectangle {
                width: 1
                height: 10
                y: 18
                x: 7
                color: Qt.rgba(0.78, 0.98, 1.0, 0.8)
            }

            Rectangle {
                width: 16
                height: 16
                radius: 8
                y: 2
                x: parent.width - width
                color: BigScreenTheme.textBright
                border.width: 1
                border.color: BigScreenTheme.green
            }

            Rectangle {
                width: 1
                height: 10
                y: 18
                x: parent.width - 9
                color: Qt.rgba(0.78, 0.98, 1.0, 0.8)
            }

            Rectangle {
                width: 10
                height: 10
                radius: 5
                y: 5
                x: parent.width / 2 - width / 2
                color: BigScreenTheme.textBright
            }

            Rectangle {
                width: 1
                height: 10
                y: 18
                x: parent.width / 2 - 0.5
                color: Qt.rgba(0.78, 0.98, 1.0, 0.8)
            }

            Item {
                width: 16
                height: 16
                y: 2
                x: Math.max(0, Math.min(parent.width - width,
                                        root._modeChannelFraction * parent.width - width / 2))
                visible: root._modeChannelValid

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: BigScreenTheme.textBright
                    border.width: 2
                    border.color: BigScreenTheme.accentBright
                }
            }

            Rectangle {
                visible: root._modeChannelValid
                width: 2
                height: 14
                y: 22
                x: Math.max(0, Math.min(parent.width - width,
                                        root._modeChannelFraction * parent.width - width / 2))
                color: BigScreenTheme.accentBright
            }
        }

        // 刻度标签
        Repeater {
            model: [
                { center: 61, top: "1000 μs", bottom: "(0%)" },
                { center: 252, top: "1500 μs", bottom: "(50%)" },
                { center: 422, top: "2000 μs", bottom: "(100%)" }
            ]

            Item {
                required property var modelData

                width: 110
                height: 46
                x: modelData.center - width / 2
                y: 140

                QGCLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.top
                    color: BigScreenTheme.text
                    typographyRole: "subtitle"
                }

                QGCLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 21
                    text: modelData.bottom
                    color: BigScreenTheme.textSecondary
                    typographyRole: "subtitle"
                }
            }
        }
    }

    // =====================================================================
    // 右中：当前飞行模式
    // =====================================================================
    Card {
        id: currentModeCard
        x: 953
        y: 214
        width: 471
        height: 168
        title: qsTr("当前飞行模式")

        Rectangle {
            id: currentModePanel
            x: 4
            y: 48
            width: 462
            height: 118
            radius: 8
            border.width: 1
            border.color: BigScreenTheme.green
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(0.05, 0.25, 0.12, 0.9) }
                GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.35, 0.14, 0.35) }
            }

            QGCColoredImage {
                x: 47
                y: 23
                width: 34
                height: 34
                source: root._flightModeIcon
                color: BigScreenTheme.green
                sourceSize.height: 34
                fillMode: Image.PreserveAspectFit
            }

            // 大号模式名：与左侧图标同一垂直中线，避免与下方输入范围重叠。
            CanvasText {
                x: 99
                y: 12
                width: 210
                height: 52
                text: root._flightModeText
                tone: BigScreenTheme.green
                fontScale: 2.0
            }

            // 生效状态胶囊：统一使用 BsChip，颜色跟随链路状态。
            BsChip {
                anchors.right: parent.right
                anchors.rightMargin: 22
                y: 28
                text: root._connected && !root._linkLost ? qsTr("实时生效") : qsTr("未生效")
                chipColor: root._connected && !root._linkLost ? BigScreenTheme.green
                                                              : BigScreenTheme.red
                iconSource: root._connected && !root._linkLost
                            ? "/InstrumentValueIcons/checkmark.svg"
                            : "/InstrumentValueIcons/exclamation-outline.svg"
                strong: true
                horizontalPadding: 12
                verticalPadding: 4
            }

            // 输入范围说明：与效果图一致，放在深色底衬上，避免压在模式名上。
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 84
                width: rangeLabel.implicitWidth + 30
                height: 22
                radius: 5
                color: Qt.rgba(0.01, 0.09, 0.11, 0.72)

                QGCLabel {
                    id: rangeLabel
                    anchors.centerIn: parent
                    text: root._flightModeRangeText
                    color: BigScreenTheme.textSecondary
                    typographyRole: "body-emphasis"
                }
            }
        }
    }

    // =====================================================================
    // 右下：模式切换参数与保护
    // =====================================================================
    Card {
        id: switchParamCard
        x: 953
        y: 397
        width: 471
        height: 263
        title: qsTr("模式切换参数与保护")

        QGCColoredImage {
            x: 8
            y: 66
            width: 20
            height: 20
            source: "/InstrumentValueIcons/timer.svg"
            color: BigScreenTheme.textSecondary
            sourceSize.height: 20
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            x: 37
            y: 62
            text: qsTr("切换平滑时间")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        ValueInput {
            x: 310
            y: 59
            width: 122
            height: 34
            valueText: root._unprovided
            unitText: ""
            hint: qsTr("固件未提供模式切换平滑时间参数")
        }

        QGCColoredImage {
            x: 8
            y: 118
            width: 20
            height: 20
            source: "/InstrumentValueIcons/shield.svg"
            color: BigScreenTheme.textSecondary
            sourceSize.height: 20
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            x: 37
            y: 111
            text: qsTr("切换防抖（稳定时间）")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        ValueInput {
            x: 310
            y: 111
            width: 122
            height: 34
            valueText: root._unprovided
            unitText: ""
            hint: qsTr("固件未提供模式切换防抖时间参数")
        }

        CheckBoxSquare {
            x: 8
            y: 168
            checked: false
            hint: qsTr("固件未提供切换时保持高度的策略参数")
        }

        QGCLabel {
            x: 46
            y: 172
            text: qsTr("切换时保持当前高度")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        CheckBoxSquare {
            x: 8
            y: 213
            checked: false
            hint: qsTr("固件未提供切换前姿态 / 解锁 / 传感器检查的策略参数")
        }

        QGCLabel {
            x: 46
            y: 217
            text: qsTr("切换前安全检查（姿态 / 解锁 / 传感器健康）")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }
    }

    // =====================================================================
    // 左上：飞行模式控制源
    // =====================================================================
    Card {
        id: sourceCard
        x: 16
        y: 5
        width: 909
        height: 114
        title: qsTr("飞行模式控制源")

        QGCLabel {
            x: 22
            y: 61
            text: qsTr("控制通道")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        Dropdown {
            id: channelDropdown
            objectName: "bigScreen_modesChannelDropdown"
            x: 120
            y: 56
            width: 138
            height: 35
            text: root._stagedChannel > 0 ? qsTr("CH%1").arg(root._stagedChannel) : qsTr("未启用")
            options: root._channelOptions
            currentValue: root._stagedChannel
            interactive: root._parameterFact("RC_MODE_CH") !== null
            hint: root._parametersReady ? qsTr("选择飞行模式开关通道（RC_MODE_CH）")
                                        : qsTr("等待飞控参数列表就绪")
            onPicked: function(value) { root._setStagedChannel(value) }
        }

        QGCLabel {
            x: 296
            y: 61
            text: qsTr("开关类型")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        ReadonlyDropdown {
            x: 391
            y: 56
            width: 160
            height: 35
            text: qsTr("固件六档")
            hint: qsTr("固件按 6 档 PWM 阈值映射 RC_MODE_1..6，档位区间固定")
        }

        QGCLabel {
            x: 682
            y: 61
            text: qsTr("启用飞行模式切换")
            color: BigScreenTheme.text
            typographyRole: "subtitle"
        }

        ModeSwitch {
            objectName: "bigScreen_modesEnableSwitch"
            x: 841
            y: 61
            checked: root._stagedChannel > 0
            interactive: root._parameterFact("RC_MODE_CH") !== null
            hint: root._stagedChannel > 0 ? qsTr("关闭后写入 RC_MODE_CH = 0")
                                         : qsTr("开启后启用模式开关（RC_MODE_CH）")
            onToggled: root._setStagedChannel(root._stagedChannel > 0 ? 0 : root._lastChannel)
        }
    }

    // =====================================================================
    // 左二：飞行模式区间配置（可增删）
    // =====================================================================
    Card {
        id: intervalCard
        x: 16
        y: 131
        width: 909
        height: 525
        title: qsTr("飞行模式区间配置")

        ActionButton {
            objectName: "bigScreen_modesAddInterval"
            x: 632
            y: 1
            width: 124
            height: 38
            label: qsTr("添加区间")
            iconSource: "/InstrumentValueIcons/add-solid.svg"
            tone: BigScreenTheme.accent
            filled: true
            operable: root._planRows.length < root._planMaxRows
            hint: root._planRows.length < root._planMaxRows
                  ? qsTr("拆分最宽区间，新增一行（%1/%2）").arg(root._planRows.length).arg(root._planMaxRows)
                  : qsTr("已达 %1 行上限，先删除区间").arg(root._planMaxRows)
            onClicked: root._addIntervalRow()
        }

        ActionButton {
            objectName: "bigScreen_modesResetDefaults"
            x: 769
            y: 1
            width: 121
            height: 38
            label: qsTr("重置默认")
            iconSource: "/InstrumentValueIcons/refresh.svg"
            tone: BigScreenTheme.accent
            operable: true
            hint: qsTr("将区间方案恢复为固件六档默认值（保持当前）并暂存")
            onClicked: root._restoreDefaults()
        }

        // ------------------------------------------------------------ 表头
        QGCLabel {
            x: 25
            y: 55
            text: "#"
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
        }
        QGCLabel {
            x: 92
            y: 55
            width: 172
            text: qsTr("输入范围（μs）")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
            horizontalAlignment: Text.AlignHCenter
        }
        QGCLabel {
            x: 282
            y: 55
            width: 160
            text: qsTr("输入范围（%）")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
            horizontalAlignment: Text.AlignHCenter
        }
        QGCLabel {
            x: 466
            y: 55
            width: 220
            text: qsTr("对应飞行模式")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
            horizontalAlignment: Text.AlignHCenter
        }
        QGCLabel {
            x: 700
            y: 55
            width: 84
            text: qsTr("固件档位")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
            horizontalAlignment: Text.AlignHCenter
        }
        QGCLabel {
            x: 790
            y: 55
            width: 100
            text: qsTr("操作")
            color: BigScreenTheme.textWeak
            typographyRole: "body-emphasis"
            horizontalAlignment: Text.AlignHCenter
        }

        // ------------------------------------------------------------ 区间行
        Repeater {
            model: root._intervalRows

            Item {
                id: intervalRow
                required property var modelData
                required property int index

                y: 82 + index * 40
                width: 880
                height: 36

                Rectangle {
                    id: rowBackground
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    height: 36
                    radius: 8
                    color: intervalRow.modelData.selected
                           ? BigScreenTheme.stateFill(BigScreenTheme.accent, 0.16)
                           : rowHover.containsMouse
                             ? BigScreenTheme.stateFill(BigScreenTheme.accent, 0.07)
                             : intervalRow.index % 2 === 0 ? Qt.rgba(0.03, 0.16, 0.20, 0.55) : "transparent"
                    border.width: intervalRow.modelData.selected ? 1 : 0
                    border.color: BigScreenTheme.stateFill(BigScreenTheme.accent, 0.5)

                    MouseArea {
                        id: rowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._selectedPlanRow = intervalRow.index
                    }
                }

                QGCLabel {
                    x: 25
                    anchors.verticalCenter: parent.verticalCenter
                    text: intervalRow.modelData.index
                    color: intervalRow.modelData.selected ? BigScreenTheme.accentBright
                                                         : BigScreenTheme.textSecondary
                    typographyRole: "subtitle"
                    font.weight: intervalRow.modelData.selected ? ScreenTools.strongFontWeight : Font.Normal
                }

                Rectangle {
                    x: 56
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    radius: 7
                    color: Qt.rgba(intervalRow.modelData.tone.r, intervalRow.modelData.tone.g,
                                   intervalRow.modelData.tone.b, 0.22)
                    border.width: 1
                    border.color: Qt.rgba(intervalRow.modelData.tone.r, intervalRow.modelData.tone.g,
                                          intervalRow.modelData.tone.b, 0.8)

                    QGCColoredImage {
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        source: intervalRow.modelData.icon
                        color: intervalRow.modelData.tone
                        sourceSize.height: 14
                        fillMode: Image.PreserveAspectFit
                    }
                }

                RangeInput {
                    x: 92
                    anchors.verticalCenter: parent.verticalCenter
                    width: 172
                    startText: intervalRow.modelData.start
                    endText: intervalRow.modelData.end
                }

                RangeInput {
                    x: 282
                    anchors.verticalCenter: parent.verticalCenter
                    width: 160
                    startText: intervalRow.modelData.percentStart
                    endText: intervalRow.modelData.percentEnd
                }

                QGCLabel {
                    x: 449
                    anchors.verticalCenter: parent.verticalCenter
                    text: "%"
                    color: BigScreenTheme.textSecondary
                    typographyRole: "subtitle"
                }

                Dropdown {
                    objectName: "bigScreen_modesPlanDropdown_%1".arg(intervalRow.index + 1)
                    x: 466
                    anchors.verticalCenter: parent.verticalCenter
                    width: 220
                    text: intervalRow.modelData.name
                    iconSource: intervalRow.modelData.icon
                    tone: intervalRow.modelData.tone
                    tinted: false
                    options: root._modeOptions
                    currentValue: intervalRow.modelData.mode
                    interactive: root._parametersReady
                    hint: root._parametersReady
                          ? qsTr("设置第 %1 行区间对应的飞行模式").arg(intervalRow.index + 1)
                          : qsTr("等待飞控参数列表就绪")
                    onPicked: function(value) { root._setPlanMode(intervalRow.index, value) }
                }

                Rectangle {
                    x: 700
                    anchors.verticalCenter: parent.verticalCenter
                    width: 84
                    height: 22
                    radius: 11
                    color: intervalRow.modelData.mapped
                           ? BigScreenTheme.stateFill(intervalRow.modelData.tone, 0.14)
                           : BigScreenTheme.stateFill(BigScreenTheme.textWeak, 0.08)
                    border.width: 1
                    border.color: intervalRow.modelData.mapped
                                  ? BigScreenTheme.stateFill(intervalRow.modelData.tone, 0.45)
                                  : BigScreenTheme.stateFill(BigScreenTheme.textWeak, 0.25)

                    QGCLabel {
                        anchors.centerIn: parent
                        text: intervalRow.modelData.slotsText
                        color: intervalRow.modelData.mapped ? BigScreenTheme.text
                                                            : BigScreenTheme.textDisabled
                        typographyRole: "micro"
                    }
                }

                Row {
                    x: 790
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    RowIcon {
                        iconSource: "/InstrumentValueIcons/arrow-thin-up.svg"
                        tone: BigScreenTheme.textWeak
                        active: intervalRow.index > 0
                        tip: qsTr("与上一行交换模式")
                        onClicked: root._swapPlanModes(intervalRow.index, intervalRow.index - 1)
                    }

                    RowIcon {
                        iconSource: "/InstrumentValueIcons/arrow-thin-down.svg"
                        tone: BigScreenTheme.textWeak
                        active: intervalRow.index < root._planRows.length - 1
                        tip: qsTr("与下一行交换模式")
                        onClicked: root._swapPlanModes(intervalRow.index, intervalRow.index + 1)
                    }

                    RowIcon {
                        iconSource: "/InstrumentValueIcons/trash.svg"
                        tone: BigScreenTheme.red
                        active: root._planRows.length > 1
                        tip: root._planRows.length > 1
                             ? qsTr("删除该区间（范围并入相邻区间）")
                             : qsTr("至少保留一个区间")
                        onClicked: root._removeIntervalRow(intervalRow.index)
                    }
                }
            }
        }

        // ------------------------------------------------------------ 底部概览
        Rectangle {
            x: 12
            y: 452
            width: 880
            height: 1
            color: BigScreenTheme.borderSoft
        }

        Item {
            x: 25
            y: 470
            width: 850
            height: 14

            Row {
                id: planBar
                anchors.fill: parent
                spacing: 2

                Repeater {
                    model: root._planBarSegments

                    Rectangle {
                        required property var modelData

                        width: Math.max(4, (planBar.width - 2 * (root._planRows.length - 1))
                                          * (modelData.fractionEnd - modelData.fractionStart))
                        height: parent.height
                        radius: 3
                        color: Qt.rgba(modelData.tone.r, modelData.tone.g, modelData.tone.b, 0.30)
                        border.width: 1
                        border.color: Qt.rgba(modelData.tone.r, modelData.tone.g, modelData.tone.b, 0.75)
                    }
                }
            }

            Rectangle {
                visible: root._modeChannelValid
                width: 2
                height: 22
                y: -4
                x: Math.max(0, Math.min(parent.width - width, parent.width * root._modeChannelFraction - width / 2))
                color: BigScreenTheme.textBright

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 8
                    height: 8
                    radius: 4
                    y: -7
                    color: BigScreenTheme.textBright
                }
            }
        }

        QGCLabel {
            x: 25
            y: 494
            width: 850
            text: root._planSummaryText()
            color: BigScreenTheme.textWeak
            typographyRole: "micro"
            elide: Text.ElideRight
        }
    }

    // =====================================================================
    // 左下：模式方案
    // =====================================================================
    Card {
        id: schemeCard
        x: 16
        y: 675
        width: 1022
        height: 122
        showHeader: false

        QGCColoredImage {
            x: 3
            anchors.verticalCenter: parent.verticalCenter
            width: 24
            height: 24
            source: "/InstrumentValueIcons/layers.svg"
            color: BigScreenTheme.accent
            sourceSize.height: 24
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            x: 26
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("模式方案")
            color: BigScreenTheme.textHeader
            typographyRole: "title"
            font.weight: ScreenTools.strongFontWeight
        }

        ActionButton {
            objectName: "bigScreen_modesSchemeCustom"
            x: 137
            y: 37
            width: 177
            height: 48
            label: qsTr("自定义方案")
            subLabel: qsTr("（自由选择模式与范围）")
            iconSource: "/InstrumentValueIcons/checkmark.svg"
            tone: BigScreenTheme.accent
            filled: root._activeScheme === "custom"
            operable: true
            hint: qsTr("直接编辑下方区间映射即可自定义方案")
            onClicked: root._writeStatus = qsTr("直接编辑区间映射即可自定义方案")
        }

        ActionButton {
            objectName: "bigScreen_modesSchemeThree"
            x: 329
            y: 37
            width: 169
            height: 48
            label: qsTr("标准三挡")
            subLabel: qsTr("（姿态 / 定高 / 定点）")
            tone: BigScreenTheme.accent
            filled: root._activeScheme === "three"
            operable: true
            hint: qsTr("三挡方案：姿态 / 定高 / 定点")
            onClicked: root._applyPreset("three")
        }

        ActionButton {
            objectName: "bigScreen_modesSchemeFour"
            x: 512
            y: 37
            width: 169
            height: 48
            label: qsTr("四挡扩展")
            subLabel: qsTr("（角速度 / 姿态 / 定高 / 定点）")
            tone: BigScreenTheme.accent
            filled: root._activeScheme === "four"
            operable: true
            hint: qsTr("四挡方案：角速度 / 姿态 / 定高 / 定点")
            onClicked: root._applyPreset("four")
        }

        ActionButton {
            objectName: "bigScreen_modesSchemeImport"
            x: 746
            y: 41
            width: 125
            height: 40
            label: qsTr("导入方案")
            iconSource: "/InstrumentValueIcons/folder-outline.svg"
            tone: BigScreenTheme.accent
            operable: true
            hint: qsTr("从 JSON 文件载入方案（仅暂存，不写入飞控）")
            onClicked: importSchemeDialog.openForLoad()
        }

        ActionButton {
            objectName: "bigScreen_modesSchemeExport"
            x: 870
            y: 41
            width: 107
            height: 40
            label: qsTr("导出方案")
            iconSource: "/InstrumentValueIcons/cloud-upload.svg"
            tone: BigScreenTheme.accent
            operable: true
            hint: qsTr("将当前暂存方案导出为 JSON 文件")
            onClicked: exportSchemeDialog.openForSave()
        }
    }

    // =====================================================================
    // 右下：应用并保存 / 恢复默认
    // =====================================================================
    Card {
        id: actionCard
        x: 1063
        y: 675
        width: 361
        height: 122
        showHeader: false

        ActionButton {
            objectName: "bigScreen_modesApply"
            x: 13
            y: 41
            width: 167
            height: 41
            label: qsTr("应用并保存")
            iconSource: "/InstrumentValueIcons/checkmark.svg"
            tone: BigScreenTheme.green
            filled: true
            operable: root._canWrite
            hint: root._armed ? qsTr("飞行中禁止修改飞行模式配置")
                  : !root._connected ? qsTr("未连接飞控")
                  : !root._parametersReady ? qsTr("等待飞控参数列表就绪")
                  : root._dirty ? qsTr("向飞控写入 %1 项修改").arg(root._pendingChanges.length)
                                : qsTr("没有需要写入的修改")
            onClicked: root._applyChanges()
        }

        ActionButton {
            objectName: "bigScreen_modesRestore"
            x: 191
            y: 41
            width: 148
            height: 41
            label: qsTr("恢复默认")
            iconSource: "/InstrumentValueIcons/refresh.svg"
            tone: BigScreenTheme.accent
            operable: root._parametersReady
            hint: qsTr("载入默认值并暂存，需再次点击「应用并保存」")
            onClicked: root._restoreDefaults()
        }

        QGCLabel {
            objectName: "bigScreen_modesStatus"
            x: 13
            y: 92
            width: 335
            horizontalAlignment: Text.AlignHCenter
            text: root._statusText
            color: root._statusColor
            typographyRole: "caption"
            elide: Text.ElideRight
        }
    }
}
