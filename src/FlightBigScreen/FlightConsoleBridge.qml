pragma Singleton

import QtQuick

/// Bridge that lets the big-screen console reach objects owned by `MainWindow`
/// without relying on the `mainWindow` id, which is not visible from a Loader
/// component context.
///
/// `MainWindow.qml` sets both properties once the Fly view (and therefore the
/// plan/master controller) exists. Everything is read-only usage from the
/// console side; no control authority is created here.
QtObject {
    id: bridge

    /// The application window (`mainWindow`), used to return to the Fly view.
    property var appWindow: null

    /// The big-screen console root (`FlightBigScreen.qml`), used by page-level
    /// sub-navigation (for example the 参数中心 page) to call `selectPage()`.
    property var bigScreen: null

    /// `FlyView`'s MissionController: exposes visualItems, currentMissionIndex,
    /// progressPct, missionTotalDistance and missionTime to QML.
    property var missionController: null
}
