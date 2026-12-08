pragma Singleton

import QtQuick

import QGroundControl
import QGroundControl.FlightBigScreen

/// Read-only mission/task summary used by the big-screen task cards.
///
/// Plan data comes from `FlyView`'s MissionController (uploaded plan), task
/// execution state comes from the FCU `missionState` telemetry Fact
/// (MISSION_STATE_* enum published by the Flight firmware).
///
/// Notes on the controller semantics:
/// - `visualItems[0]` is the MissionSettingsItem (home), so the waypoint count is
///   `visualItems.count - 1`;
/// - `currentMissionIndex` is a `visualItems` index (Flight firmware does not send
///   home as a mission item, and FlyView maps `MISSION_CURRENT.seq + 1`), therefore
///   its value equals the 1-based waypoint number;
/// - `progressPct` from PlanManager is plan *sync* progress, not flight progress, so
///   the flight progress below is derived from the current waypoint instead.
QtObject {
    id: summary

    readonly property var _controller: FlightConsoleBridge.missionController
    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: _vehicle ? _vehicle.flightTelemetry : null

    // ------------------------------------------------------------------ plan
    readonly property int visualItemCount: (_controller && _controller.visualItems)
                                           ? _controller.visualItems.count : 0
    readonly property int waypointCount: Math.max(0, visualItemCount - 1)
    readonly property bool hasMission: waypointCount > 0
    readonly property int currentIndex: _controller ? _controller.currentMissionIndex : -1
    readonly property real totalDistanceM: (_controller && _controller.missionTotalDistance > 0)
                                           ? _controller.missionTotalDistance : 0
    readonly property real totalTimeS: (_controller && _controller.missionTime > 0)
                                       ? _controller.missionTime : 0

    // ---------------------------------------------------------- FCU state
    readonly property int missionStateValue: {
        if (!_telemetry || !_telemetry.factExists("missionState")) return -1
        const value = Number(_telemetry.getFact("missionState").value)
        return Number.isFinite(value) ? value : -1
    }

    /// MISSION_STATE_* from the Flight firmware contract (middleware/model/fms/fms_contract).
    readonly property string stateText: {
        switch (missionStateValue) {
        case 0: return hasMission ? qsTr("未执行") : qsTr("未规划任务")
        case 1: return qsTr("已装订")
        case 2: return qsTr("执行中")
        case 3: return qsTr("已暂停")
        case 4: return qsTr("已中止")
        case 5: return qsTr("已完成")
        default: return hasMission ? qsTr("未上报") : qsTr("未规划任务")
        }
    }

    readonly property color stateColor: {
        switch (missionStateValue) {
        case 2: return BigScreenTheme.green
        case 3: return BigScreenTheme.amber
        case 4: return BigScreenTheme.red
        case 5: return BigScreenTheme.accent
        case 1: return BigScreenTheme.blue
        default: return BigScreenTheme.textWeak
        }
    }

    // ------------------------------------------------------------- progress
    readonly property int currentWaypointNumber: {
        if (!hasMission) return 0
        return Math.max(1, Math.min(waypointCount, currentIndex))
    }

    /// Waypoint-based flight progress 0..100 (never the plan-sync percentage).
    readonly property real progressPct: {
        if (!hasMission) return 0
        if (missionStateValue === 5) return 100
        if (missionStateValue !== 2 && missionStateValue !== 3) return 0
        return Math.max(0, Math.min(100, 100 * currentWaypointNumber / waypointCount))
    }

    readonly property real remainingPercent: Math.max(0, Math.min(100, 100 - progressPct))
    readonly property real remainingTimeS: totalTimeS * remainingPercent / 100
    readonly property real remainingDistanceM: totalDistanceM * remainingPercent / 100

    // ------------------------------------------------------------- display
    readonly property string typeText: hasMission ? qsTr("航点巡航") : qsTr("未规划任务")
    readonly property string currentWaypointText: hasMission
        ? (currentWaypointNumber + " / " + waypointCount) : qsTr("未规划任务")
    readonly property string nextWaypointText: {
        if (!hasMission) return qsTr("未规划任务")
        if (currentWaypointNumber >= waypointCount) return qsTr("无")
        return ((currentWaypointNumber + 1) + " / " + waypointCount)
    }
    readonly property string distanceText: {
        if (!hasMission) return qsTr("未规划任务")
        return totalDistanceM > 0 ? totalDistanceM.toFixed(0) + " m" : qsTr("未提供")
    }
    readonly property string remainingDistanceText: {
        if (!hasMission) return qsTr("未规划任务")
        return totalDistanceM > 0 ? remainingDistanceM.toFixed(0) + " m" : qsTr("未提供")
    }
    readonly property string remainingTimeText: {
        if (!hasMission) return qsTr("未规划任务")
        if (!(totalTimeS > 0)) return qsTr("未提供")
        const seconds = Math.round(remainingTimeS)
        const minutes = Math.floor(seconds / 60)
        return minutes + ":" + (seconds % 60 < 10 ? "0" : "") + (seconds % 60)
    }

    /// Distance from the vehicle to the next waypoint. `Vehicle.distanceToNextWP` is a
    /// real Fact maintained by MissionController; when the firmware/plan does not provide
    /// it the value is negative and the UI must show「未提供」instead of a fake distance.
    readonly property real nextWaypointDistanceM: {
        if (!hasMission || !_vehicle) return -1
        const fact = _vehicle.distanceToNextWP
        if (!fact) return -1
        const raw = fact.rawValue !== undefined ? Number(fact.rawValue) : Number(fact.value)
        return Number.isFinite(raw) && raw >= 0 ? raw : -1
    }

    readonly property string nextWaypointDistanceText: {
        if (!hasMission) return qsTr("未规划任务")
        if (!(nextWaypointDistanceM >= 0)) return qsTr("未提供")
        return nextWaypointDistanceM < 1000
                ? nextWaypointDistanceM.toFixed(0) + " m"
                : (nextWaypointDistanceM / 1000).toFixed(2) + " km"
    }
}
