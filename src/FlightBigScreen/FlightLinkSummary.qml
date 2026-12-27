pragma Singleton

import QtQuick

import QGroundControl
import QGroundControl.FlightBigScreen

/// Read-only FCU receiver link summary for the console.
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
        running: !!FlightConsoleBridge.bigScreen && summary._connected && summary._telemetry !== null
        onTriggered: summary._ageTick++
    }

    readonly property var rcStatus: {
        summary._ageTick
        if (!summary._connected || !summary._telemetry)
            return null
        for (const status of summary._telemetry.linkStatuses) {
            if (status.linkKind === 1 && status.receiveAgeMs >= 0 && status.receiveAgeMs <= 5500)
                return status
        }
        return null
    }
}
