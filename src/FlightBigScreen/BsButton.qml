import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import QGroundControl.FlightBigScreen

/// Console action button: cyan outline (primary), dark ghost or red danger.
Button {
    id: control

    property string iconSource: ""
    property string label: ""
    property color tone: BigScreenTheme.accent
    property bool primary: false
    property bool danger: false
    property bool compact: false
    property real radius: BigScreenTheme.smallRadius

    implicitWidth: Math.max(compact ? 74 : 96, contentRow.implicitWidth + (compact ? 20 : 30))
    implicitHeight: compact ? 28 : 34
    hoverEnabled: true
    focusPolicy: Qt.NoFocus

    contentItem: RowLayout {
        id: contentRow
        spacing: 7
        anchors.centerIn: parent

        QGCColoredImage {
            Layout.preferredWidth: control.compact ? 13 : 15
            Layout.preferredHeight: control.compact ? 13 : 15
            visible: control.iconSource !== ""
            source: control.iconSource
            color: control._foreground
            sourceSize.height: 16
            fillMode: Image.PreserveAspectFit
        }

        QGCLabel {
            text: control.label
            color: control._foreground
            typographyRole: control.compact ? "caption" : "body"
            font.weight: ScreenTools.emphasisFontWeight
        }
    }

    readonly property color _foreground: {
        if (control.danger) return control.enabled ? "#FFD9D9" : BigScreenTheme.textDisabled
        if (control.primary) return BigScreenTheme.textOnAccent
        return control.enabled ? BigScreenTheme.text : BigScreenTheme.textDisabled
    }

    readonly property color _tone: control.danger ? BigScreenTheme.red : control.tone

    background: Rectangle {
        radius: control.radius
        antialiasing: true
        border.width: 1
        border.color: {
            if (!control.enabled) return BigScreenTheme.borderSoft
            if (control.primary) return control._tone
            return Qt.rgba(control._tone.r, control._tone.g, control._tone.b,
                           control.hovered ? 0.85 : 0.45)
        }
        Behavior on border.color { ColorAnimation { duration: 120 } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0.0
                color: {
                    if (!control.enabled) return BigScreenTheme.controlDisabled
                    if (control.primary) return Qt.rgba(control._tone.r, control._tone.g, control._tone.b, 0.95)
                    return control.hovered ? BigScreenTheme.ghostHoverTop : BigScreenTheme.ghostTop
                }
            }
            GradientStop {
                position: 1.0
                color: {
                    if (!control.enabled) return BigScreenTheme.controlDisabled
                    if (control.primary) return Qt.rgba(control._tone.r * 0.72, control._tone.g * 0.72, control._tone.b * 0.72, 0.95)
                    return control.hovered ? BigScreenTheme.ghostHoverBottom : BigScreenTheme.ghostBottom
                }
            }
        }

        // 悬停 / 按下反馈：叠一层极淡的高光，按下时更亮，松开后平滑回落。
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            antialiasing: true
            color: "#FFFFFF"
            opacity: control.enabled ? (control.pressed ? 0.12 : control.hovered ? 0.05 : 0.0) : 0.0
            Behavior on opacity { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
        }
    }
}
