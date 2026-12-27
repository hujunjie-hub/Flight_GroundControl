pragma Singleton

import QtQuick

/// Bridge that lets the big-screen console reach objects owned by `MainWindow`
/// without relying on the `mainWindow` id, which is not visible from a Loader
/// component context.
///
/// `MainWindow.qml` sets the window and the loaded console instance.
QtObject {
    /// The application window (`mainWindow`), used to return to the Fly view.
    property var appWindow: null

    /// Active console root for link freshness updates.
    property var bigScreen: null
}
