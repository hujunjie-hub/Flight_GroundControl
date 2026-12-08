pragma Singleton

import QtQuick

import QGroundControl
import QGroundControl.Controls

/// Visual tokens for the Flight big-screen console (1672 x 941 design canvas).
///
/// The reference artwork fixes the palette, panel anatomy and metric scale. All
/// live values still come from Vehicle / FlightTelemetry facts; this singleton is
/// colour and geometry only.
Item {
    id: theme

    // ---------------------------------------------------------------- palette
    readonly property color pageDeep: "#041219"
    readonly property color pageBase: "#061820"
    readonly property color pageGlow: "#04323C"
    readonly property color topBar: "#041A21"
    readonly property color topBarLine: "#014A57"
    readonly property color navBase: "#071C25"
    readonly property color navLine: "#01434F"
    readonly property color navActiveTop: "#12A8B0"
    readonly property color navActiveBottom: "#0A6E78"

    readonly property color panelTop: "#001F28"
    readonly property color panelBottom: "#00161E"
    readonly property color panelInner: "#001B24"
    readonly property color panelHeaderTop: "#0A2A34"
    readonly property color panelHeaderBottom: "#092630"
    readonly property color border: "#0C4652"
    readonly property color borderSoft: "#012F39"
    readonly property color borderAccent: "#16D9E0"
    readonly property color divider: "#01333D"
    readonly property color rowAlt: "#00212A"
    readonly property color track: "#013641"

    readonly property color accent: "#23E0E6"
    readonly property color accentBright: "#7CF8FF"
    readonly property color accentDim: "#128D97"
    readonly property color green: "#3FE08F"
    readonly property color amber: "#F3B33F"
    readonly property color red: "#F25C5C"
    readonly property color purple: "#B47CFF"
    readonly property color blue: "#52A9FF"
    readonly property color orange: "#FF9B3D"

    readonly property color text: "#E3F6FA"
    readonly property color textSecondary: "#A9CDD6"
    readonly property color textWeak: "#7CA7B1"
    readonly property color textDisabled: "#4E7681"
    readonly property color textHeader: "#C9F2F8"
    /// Brightest label colour; every page uses it instead of local near-white variants.
    readonly property color textBright: "#F2FDFF"
    /// Text / icons drawn on a filled accent surface.
    readonly property color textOnAccent: "#04161D"

    // --------------------------------------------------------------- geometry
    readonly property real designWidth: 1672
    readonly property real designHeight: 941
    readonly property real topBarHeight: 60
    readonly property real navWidth: 180
    readonly property real navWidthWide: 232
    readonly property real contentInset: 18
    readonly property real panelRadius: 10
    readonly property real smallRadius: 6
    readonly property real panelHeaderHeight: 40
    readonly property real panelHeaderIcon: 18

    // Shared page frame. Every page is hosted in the same 1440 px wide area to the
    // right of the side navigation and uses the same outer margin and gutter, so the
    // card edges line up across pages.
    readonly property real pageWidth: 1440
    readonly property real pageMargin: 16
    readonly property real gutter: 14
    /// Fixed header above a preparation sub-page (module title + page tabs).
    readonly property real moduleHeaderHeight: 54
    /// Design height of the page area: overview / device / parameters sit directly below the
    /// top bar, the preparation sub-pages below the module header. A taller-than-16:9 window
    /// hands pages extra height on top of these; pages compare their own height with them.
    readonly property real pageHeight: designHeight - topBarHeight
    readonly property real preparePageHeight: pageHeight - moduleHeaderHeight
    /// The canvas keeps the 941 px design height and grows only by the window's
    /// real extra height (bounded below), so a 16:10 / 5:3 window is filled by
    /// letting the page area get taller instead of stretching the whole canvas.
    readonly property real maxExtraHeight: designHeight * 0.25

    // Card border used by the overview / preparation cards (one step brighter than
    // the default panel border so that cards read as separate surfaces).
    readonly property color cardBorder: "#16464F"

    // Shared control surfaces and action gradients. Pages used to carry their own
    // near-duplicate literals for these; keeping them here makes every page agree.
    readonly property color controlDisabled: "#08252E"
    readonly property color rowActive: "#082832"
    readonly property color ghostTop: "#072932"
    readonly property color ghostBottom: "#051F27"
    readonly property color ghostHoverTop: "#0C3D48"
    readonly property color ghostHoverBottom: "#0A3540"
    readonly property color primaryTop: "#1EC7D0"
    readonly property color primaryBottom: "#0A6E7C"
    readonly property color innerPanelTop: "#0B3B45"
    readonly property color innerPanelBottom: "#072730"

    // Panel background gradient used by every card.
    component PanelGradient: Gradient {
        GradientStop { position: 0.0; color: theme.panelTop }
        GradientStop { position: 1.0; color: theme.panelBottom }
    }

    component PanelHeaderGradient: Gradient {
        GradientStop { position: 0.0; color: theme.panelHeaderTop }
        GradientStop { position: 1.0; color: theme.panelHeaderBottom }
    }

    /// Status colour for a semantic state name used across the console.
    function stateColor(state) {
        switch (state) {
        case "ok":
        case "ready":
        case "normal":
        case "connected":
            return theme.green
        case "warn":
        case "warning":
        case "attention":
            return theme.amber
        case "error":
        case "fault":
        case "lost":
            return theme.red
        case "info":
        case "active":
            return theme.accent
        case "busy":
            return theme.blue
        case "idle":
            return theme.textWeak
        default:
            return theme.textSecondary
        }
    }

    /// Subtle translucent fill derived from a state colour (chips, badges).
    function stateFill(colorValue, alpha) {
        return Qt.rgba(colorValue.r, colorValue.g, colorValue.b, alpha === undefined ? 0.12 : alpha)
    }
}
