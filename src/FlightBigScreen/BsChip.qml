import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// Pill-shaped status badge used across the console (state text + colour).
Rectangle {
    id: chip

    property string text: ""
    property color chipColor: BigScreenTheme.green
    property string iconSource: ""
    property bool strong: false
    property real horizontalPadding: 10
    property real verticalPadding: 4

    implicitWidth: chipRow.implicitWidth + 2 * horizontalPadding
    implicitHeight: Math.max(22, chipRow.implicitHeight + 2 * verticalPadding)
    radius: height / 2
    antialiasing: true
    color: strong ? Qt.rgba(chipColor.r, chipColor.g, chipColor.b, 0.92)
                  : Qt.rgba(chipColor.r, chipColor.g, chipColor.b, 0.13)
    border.width: 1
    border.color: Qt.rgba(chipColor.r, chipColor.g, chipColor.b, strong ? 1.0 : 0.55)

    RowLayout {
        id: chipRow
        anchors.centerIn: parent
        spacing: 5

        QGCColoredImage {
            Layout.preferredWidth: 12
            Layout.preferredHeight: 12
            visible: chip.iconSource !== ""
            source: chip.iconSource
            color: chip.strong ? BigScreenTheme.textOnAccent : chip.chipColor
            sourceSize.height: 12
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            text: chip.text
            color: chip.strong ? BigScreenTheme.textOnAccent : chip.chipColor
            typographyRole: "caption"
            font.weight: ScreenTools.strongFontWeight
        }
    }
}
