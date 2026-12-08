import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// Standard big-screen card: gradient body, 1 px cyan border, header strip with
/// icon + Chinese title + optional right-hand status slot.
Item {
    id: panel

    property string title: ""
    property string subtitle: ""
    property string iconSource: ""
    property color iconColor: BigScreenTheme.accent
    property color accentColor: BigScreenTheme.border
    property bool showHeader: true
    property real headerHeight: BigScreenTheme.panelHeaderHeight
    property real bodyInset: 10
    property real radius: BigScreenTheme.panelRadius
    /// Extra item shown at the right edge of the header row.
    property alias headerTrailing: trailingSlot.data
    /// Card body. Children should anchor to their parent.
    default property alias content: contentArea.data

    Rectangle {
        anchors.fill: parent
        radius: panel.radius
        antialiasing: true
        border.width: 1
        border.color: panel.accentColor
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
        height: panel.showHeader ? panel.headerHeight : 0
        visible: panel.showHeader
        radius: panel.radius
        antialiasing: true
        gradient: Gradient {
            GradientStop { position: 0.0; color: BigScreenTheme.panelHeaderTop }
            GradientStop { position: 1.0; color: BigScreenTheme.panelHeaderBottom }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            spacing: 7

            QGCColoredImage {
                Layout.preferredWidth: BigScreenTheme.panelHeaderIcon
                Layout.preferredHeight: BigScreenTheme.panelHeaderIcon
                Layout.alignment: Qt.AlignVCenter
                visible: panel.iconSource !== ""
                source: panel.iconSource
                color: panel.iconColor
                sourceSize.height: 18
                fillMode: Image.PreserveAspectFit
            }

            QGCLabel {
                text: panel.title
                color: BigScreenTheme.textHeader
                typographyRole: "title"
                font.weight: ScreenTools.strongFontWeight
            }

            QGCLabel {
                Layout.alignment: Qt.AlignVCenter
                visible: panel.subtitle !== ""
                text: panel.subtitle
                color: BigScreenTheme.textWeak
                typographyRole: "micro"
            }

            Item { Layout.fillWidth: true }

            RowLayout {
                id: trailingSlot
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
            }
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
        id: contentArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: panel.bodyInset
        anchors.rightMargin: panel.bodyInset
        anchors.topMargin: panel.showHeader ? 7 : panel.bodyInset
        anchors.bottomMargin: panel.bodyInset
    }
}
