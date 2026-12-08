import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Button {
    id:             control
    padding:        flightStyle ? Math.max(10, ScreenTools.defaultFontPixelWidth) : ScreenTools.defaultFontPixelWidth * 0.75
    hoverEnabled:   !ScreenTools.isMobile
    autoExclusive:  true
    icon.color:     textColor

    property bool flightStyle: false
    property color textColor: flightStyle
                               ? (checked || pressed ? "#F0FFFF" : hovered ? "#D8EEF2" : "#C2D9DE")
                               : (checked || pressed ? qgcPal.buttonHighlightText : qgcPal.buttonText)
    property bool expandable: false
    property bool expanded:   false

    signal toggleExpand()

    QGCPalette {
        id:                 qgcPal
        colorGroupEnabled:  control.enabled
    }

    background: Rectangle {
        id: buttonBackground
        color: flightStyle
               ? (checked || pressed ? "#073F49" : hovered ? "#0A2C35" : "#08222B")
               : qgcPal.buttonHighlight
        opacity: flightStyle ? 1 : checked || pressed ? 1 : enabled && hovered ? .2 : 0
        radius: flightStyle ? 6 : ScreenTools.defaultFontPixelWidth / 2
        border.width: flightStyle ? 1 : 0
        border.color: flightStyle
                      ? (checked || pressed ? "#18DAD4" : hovered ? "#166A76" : "#0D414D")
                      : "transparent"

        Gradient {
            id: checkedGradient
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#0C6873" }
            GradientStop { position: 0.55; color: "#094852" }
            GradientStop { position: 1.0; color: "#063039" }
        }

        gradient: flightStyle && (checked || pressed) ? checkedGradient : null

        // Cyan selection accent bar, matching the reference navigation tiles.
        Rectangle {
            visible: flightStyle && (checked || pressed)
            anchors.left:           parent.left
            anchors.leftMargin:     Math.max(2, ScreenTools.defaultFontPixelWidth * 0.2)
            anchors.verticalCenter: parent.verticalCenter
            width:                  Math.max(2, ScreenTools.defaultFontPixelWidth * 0.24)
            height:                 parent.height - Math.max(8, ScreenTools.defaultFontPixelHeight * 0.5)
            radius:                 width / 2
            color:                  "#18DAD4"
        }
    }

    contentItem: RowLayout {
        spacing: Math.max(6, ScreenTools.defaultFontPixelWidth * 0.7)

        // Icon plate: a compact rounded tile keeps the reference "icon + label" cadence.
        Rectangle {
            Layout.preferredWidth:  flightStyle ? ScreenTools.defaultFontPixelHeight * 1.65
                                                : ScreenTools.defaultFontPixelHeight
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment:       Qt.AlignVCenter
            radius:                 flightStyle ? 5 : 0
            color:                  flightStyle
                                    ? (control.checked || control.pressed ? "rgba(24, 218, 212, 0.16)"
                                       : control.hovered ? "#0B3742" : "#0A303A")
                                    : "transparent"
            border.width:           flightStyle ? 1 : 0
            border.color:           flightStyle
                                    ? (control.checked || control.pressed ? "rgba(24, 218, 212, 0.55)" : "#0F4A56")
                                    : "transparent"

            QGCColoredImage {
                anchors.centerIn: parent
                width:  Math.min(parent.width - 6, ScreenTools.defaultFontPixelHeight * 0.95)
                height: width
                source: control.icon.source
                color:  control.icon.color
                sourceSize.height: height
                fillMode: Image.PreserveAspectFit
            }
        }

        QGCLabel {
            id:                     displayText
            Layout.fillWidth:       true
            text:                   control.text
            color:                  control.textColor
            font.pointSize:         ScreenTools.bodyFontPointSize
            font.weight:            flightStyle && (control.checked || control.pressed)
                                    ? ScreenTools.strongFontWeight : Font.Normal
            horizontalAlignment:    QGCLabel.AlignLeft
            elide:                  Text.ElideRight
        }

        QGCColoredImage {
            visible:    control.expandable
            source:     "/InstrumentValueIcons/cheveron-right.svg"
            color:      control.textColor
            width:      ScreenTools.defaultFontPixelHeight * 0.75
            height:     width
            rotation:   control.expanded ? 90 : 0

            MouseArea {
                anchors.fill: parent
                anchors.margins: -ScreenTools.defaultFontPixelWidth
                onClicked: control.toggleExpand()
            }
        }
    }
}
