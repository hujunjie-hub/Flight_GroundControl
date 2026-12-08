import QtQuick

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// Thin rounded progress / level bar used for sampling progress and capacities.
Item {
    id: bar

    property real value: 0          ///< 0.0 .. 1.0
    property color fillColor: BigScreenTheme.accent
    property color trackColor: BigScreenTheme.track
    property real barHeight: 8
    property bool glow: true

    implicitHeight: barHeight

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        antialiasing: true
        color: bar.trackColor
        border.width: 1
        border.color: Qt.rgba(0.09, 0.35, 0.41, 0.6)

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(0, Math.min(1, bar.value)) * parent.width
            radius: parent.radius
            antialiasing: true
            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(bar.fillColor.r, bar.fillColor.g, bar.fillColor.b, 0.55) }
                GradientStop { position: 1.0; color: bar.fillColor }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -2
                radius: parent.radius
                antialiasing: true
                visible: bar.glow
                color: "transparent"
                border.width: 3
                border.color: Qt.rgba(bar.fillColor.r, bar.fillColor.g, bar.fillColor.b, 0.18)
            }
        }
    }
}
