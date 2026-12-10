pragma Singleton

import QtQuick

import QGroundControl

/// Read-only FCU link summary for the console.
///
/// The Flight firmware marks RSSI / link-quality / packet-loss fields valid only
/// when the matching `validity_mask` bit is set (VALIDITY_RSSI_VALID = bit 8,
/// VALIDITY_LQ_VALID = bit 9, VALIDITY_LOSS_VALID = bit 10). A cleared bit means
/// "not provided" and must never be rendered as a zero value.
QtObject {
    id: summary

    readonly property var _vehicle: QGroundControl.multiVehicleManager.activeVehicle
    readonly property var _telemetry: _vehicle ? _vehicle.flightTelemetry : null
    readonly property bool _connected: !!_vehicle && !!_vehicle.vehicleLinkManager &&
                                       !_vehicle.vehicleLinkManager.communicationLost
    property int _ageTick: 0
    readonly property Timer _ageTimer: Timer {
        interval: 500
        repeat: true
        running: summary._connected && summary._telemetry !== null
        onTriggered: summary._ageTick++
    }

    readonly property var _statuses: {
        summary._ageTick
        return summary._connected && summary._telemetry ? summary._telemetry.linkStatuses : []
    }

    function _statusForKind(kind) {
        for (const status of summary._statuses) {
            if (status.linkKind === kind && status.receiveAgeMs >= 0 && status.receiveAgeMs <= 5500)
                return status
        }
        return null
    }

    readonly property var primaryStatus: summary._statusForKind(2)
    readonly property var rcStatus: summary._statusForKind(1)

    readonly property bool hasStatus: primaryStatus !== null
    readonly property int instanceCount: _statuses ? _statuses.length : 0

    // --------------------------------------------------- validity gating
    readonly property bool qualityValid: {
        if (!primaryStatus || primaryStatus.validityMask === undefined) return false
        return (Number(primaryStatus.validityMask) & (1 << 9)) !== 0
    }
    readonly property bool rssiValid: {
        if (!primaryStatus || primaryStatus.validityMask === undefined) return false
        return (Number(primaryStatus.validityMask) & (1 << 8)) !== 0
    }
    readonly property bool lossValid: {
        if (!primaryStatus || primaryStatus.validityMask === undefined) return false
        return (Number(primaryStatus.validityMask) & (1 << 10)) !== 0
    }

    // ---------------------------------------------------------- values
    readonly property int qualityPermille: qualityValid ? Number(primaryStatus.linkQualityPermille) : -1
    readonly property int rssiDbm: rssiValid ? Number(primaryStatus.rssiDbm) : 0
    readonly property int packetLossPpm: lossValid ? Number(primaryStatus.packetLossPpm) : -1

    readonly property string qualityText: (qualityPermille >= 0 && qualityPermille <= 1000)
        ? Math.round(qualityPermille / 10) + "%" : qsTr("未提供")
    readonly property string rssiText: rssiValid ? (rssiDbm + " dBm") : qsTr("未提供")
    readonly property string lossText: (packetLossPpm >= 0)
        ? (packetLossPpm / 10000).toFixed(2) + "%" : qsTr("未提供")

    /// 0..1 level for bar graphics; negative when not provided.
    readonly property real qualityLevel: (qualityPermille >= 0 && qualityPermille <= 1000)
        ? qualityPermille / 1000 : -1
}
