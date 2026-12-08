import QtQuick

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// Console toggle switch (pill track + glowing knob).
Item {
    id: control

    property bool checked: false
    property color tone: BigScreenTheme.green
    property real trackWidth: 36
    property real trackHeight: 18
    signal toggled()

    implicitWidth: trackWidth
    implicitHeight: trackHeight
    opacity: enabled ? 1.0 : 0.45

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        antialiasing: true
        color: control.checked ? Qt.rgba(control.tone.r, control.tone.g, control.tone.b, 0.35)
                               : "#0A2C35"
        border.width: 1
        border.color: control.checked ? control.tone : BigScreenTheme.borderSoft
        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }

        Rectangle {
            width: control.trackHeight - 6
            height: width
            radius: width / 2
            antialiasing: true
            y: 3
            x: control.checked ? parent.width - width - 3 : 3
            color: control.checked ? control.tone : "#4B6D76"

            Behavior on x { NumberAnimation { duration: 120 } }
            Behavior on color { ColorAnimation { duration: 120 } }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: control.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!control.enabled) return
            control.checked = !control.checked
            control.toggled()
        }
    }
}
