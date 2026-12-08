# ============================================================================
# Flight 大屏（全屏控制台）
# ============================================================================

qt_add_library(FlightBigScreenModule STATIC)

set_source_files_properties(BigScreenTheme.qml FlightConsoleBridge.qml FlightMissionSummary.qml FlightLinkSummary.qml
    PROPERTIES
        QT_QML_SINGLETON_TYPE TRUE
)

qt_add_qml_module(FlightBigScreenModule
    URI QGroundControl.FlightBigScreen
    VERSION 1.0
    RESOURCE_PREFIX /qml
    QML_FILES
        BigScreenTheme.qml
        FlightConsoleBridge.qml
        FlightLinkSummary.qml
        FlightMissionSummary.qml
        BsBar.qml
        BsButton.qml
        BsChip.qml
        BsPanel.qml
        BsToggle.qml
        FlightBigScreen.qml
        pages/DevicePage.qml
        pages/FirmwarePage.qml
        pages/ModesPage.qml
        pages/OverviewPage.qml
        pages/ParametersPage.qml
        pages/RadioPage.qml
        pages/SafetyPage.qml
        pages/SensorCalibrationPage.qml
    NO_PLUGIN
)

qt_add_resources(${CMAKE_PROJECT_NAME} flight_big_screen_images
    PREFIX "/qmlimages/BigScreen"
    BASE "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen"
    FILES
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/brand_logo.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/gimbal_camera.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/hero_drone.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/log_drone_badge.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/map_base.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/sensor_hero_accel.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/sensor_hero_baro.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/sensor_hero_gyro.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/sensor_hero_mag.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/tip_drone.png"
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/BigScreen/wave_strip_keyed.png"
)
