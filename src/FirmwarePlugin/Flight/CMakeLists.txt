target_sources(${CMAKE_PROJECT_NAME}
    PRIVATE
        FlightAutoPilotPlugin.cc
        FlightAutoPilotPlugin.h
        FlightFirmwarePlugin.cc
        FlightFirmwarePlugin.h
        FlightTelemetryFactGroup.cc
        FlightTelemetryFactGroup.h
        FlightFirmwarePluginFactory.cc
        FlightFirmwarePluginFactory.h
        FlightParameterMetaData.cc
        FlightParameterMetaData.h
        FlightPlaceholderComponent.cc
        FlightPlaceholderComponent.h
        FlightRadioComponent.cc
        FlightRadioComponent.h
        FlightRcMonitor.cc
        FlightRcMonitor.h
        FlightSensorsComponent.cc
        FlightSensorsComponent.h
        FlightVehicleComponent.cc
        FlightVehicleComponent.h
)

qt_add_resources(${CMAKE_PROJECT_NAME} flight_parameter_metadata
    PREFIX "/FirmwarePlugin/Flight"
    FILES
        FlightParameterFactMetaData.json
        FlightVehicleModelCatalog.json
)

qt_add_resources(${CMAKE_PROJECT_NAME} flight_configure_pages
    PREFIX "/qml/QGroundControl/FirmwarePlugin/Flight"
    FILES
        FlightPlaceholder.qml
        FlightSummary.qml
)

qt_add_resources(${CMAKE_PROJECT_NAME} flight_section_icons
    PREFIX "/qmlimages"
    FILES
        FlightStorageIcon.png
)

# Isometric digital-twin render generated from the Flight vehicle model by
# tools/render_quad_twin.py. URL: /qmlimages/Airframe/QuadRotorX_iso.png
set_source_files_properties("${CMAKE_SOURCE_DIR}/resources/qmlimages/Airframe/QuadRotorX_iso.png"
    PROPERTIES QT_RESOURCE_ALIAS "QuadRotorX_iso.png")
qt_add_resources(${CMAKE_PROJECT_NAME} flight_airframe_twin
    PREFIX "/qmlimages/Airframe"
    FILES
        "${CMAKE_SOURCE_DIR}/resources/qmlimages/Airframe/QuadRotorX_iso.png"
)

