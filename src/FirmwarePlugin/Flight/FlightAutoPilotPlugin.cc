#include "FlightAutoPilotPlugin.h"
#include "FlightPlaceholderComponent.h"
#include "FlightRadioComponent.h"
#include "FlightSensorsComponent.h"
#include "FlightVehicleComponent.h"

namespace {
// The Flight configure experience is the full-window big-screen console
// (src/FlightBigScreen). These component entries are kept only so the legacy
// VehicleConfigView component model stays consistent for non-Flight code paths;
// they point at the matching big-screen pages.
constexpr const char *kFlightModesQml =
    "qrc:/qml/QGroundControl/FlightBigScreen/pages/ModesPage.qml";
constexpr const char *kSafetyQml =
    "qrc:/qml/QGroundControl/FlightBigScreen/pages/SafetyPage.qml";
constexpr const char *kTelemetryQml =
    "qrc:/qml/QGroundControl/FlightBigScreen/pages/OverviewPage.qml";
} // namespace

FlightAutoPilotPlugin::FlightAutoPilotPlugin(Vehicle *vehicle, QObject *parent)
    : AutoPilotPlugin(vehicle, parent)
{
}

const QVariantList &FlightAutoPilotPlugin::vehicleComponents()
{
    if (_components.isEmpty()) {
        // Order mirrors the LGroundControl Configure sidebar.
        _sensorsComponent = new FlightSensorsComponent(_vehicle, this, this);
        _components.append(QVariant::fromValue(qobject_cast<VehicleComponent *>(_sensorsComponent)));

        _radioComponent = new FlightRadioComponent(_vehicle, this, this);
        _components.append(QVariant::fromValue(qobject_cast<VehicleComponent *>(_radioComponent)));

        _flightModesComponent = new FlightPlaceholderComponent(
            _vehicle, this, tr("飞行模式"), tr("查看并选择飞行模式。"),
            QStringLiteral("/qmlimages/FlightModesComponentIcon.png"),
            QString::fromLatin1(kFlightModesQml), false, false, this);
        _components.append(QVariant::fromValue(qobject_cast<VehicleComponent *>(_flightModesComponent)));

        _safetyComponent = new FlightPlaceholderComponent(
            _vehicle, this, tr("安全"), tr("围栏、失效保护与解锁检查。"),
            QStringLiteral("/qmlimages/SafetyComponentIcon.png"),
            QString::fromLatin1(kSafetyQml), false, false, this);
        _components.append(QVariant::fromValue(qobject_cast<VehicleComponent *>(_safetyComponent)));

        _telemetryComponent = new FlightPlaceholderComponent(
            _vehicle, this, tr("飞控诊断"),
            tr("只读查看 FMS、导航、传感器、控制器、执行器和系统遥测。"),
            QStringLiteral("/qmlimages/VehicleSummaryIcon.png"),
            QString::fromLatin1(kTelemetryQml), false, false, this);
        _components.append(QVariant::fromValue(qobject_cast<VehicleComponent *>(_telemetryComponent)));

        _flightComponent = new FlightVehicleComponent(_vehicle, this, this);
        _components.append(QVariant::fromValue(qobject_cast<VehicleComponent *>(_flightComponent)));
    }
    return _components;
}
