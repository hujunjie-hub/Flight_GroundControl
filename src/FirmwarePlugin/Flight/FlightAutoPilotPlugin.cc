#include "FlightAutoPilotPlugin.h"
#include "FlightPlaceholderComponent.h"
#include "FlightRadioComponent.h"
#include "FlightSensorsComponent.h"
#include "FlightVehicleComponent.h"

namespace {
// The vehicle setup view and full-window console share the same Flight pages.
constexpr const char *kFlightModesQml =
    "qrc:/qml/QGroundControl/FlightBigScreen/pages/ModesPage.qml";
constexpr const char *kSafetyQml =
    "qrc:/qml/QGroundControl/FlightBigScreen/pages/SafetyPage.qml";
} // namespace

FlightAutoPilotPlugin::FlightAutoPilotPlugin(Vehicle *vehicle, QObject *parent)
    : AutoPilotPlugin(vehicle, parent)
{
}

const QVariantList &FlightAutoPilotPlugin::vehicleComponents()
{
    if (_components.isEmpty()) {
        _components.append(QVariant::fromValue<VehicleComponent *>(new FlightSensorsComponent(_vehicle, this, this)));

        _components.append(QVariant::fromValue<VehicleComponent *>(new FlightRadioComponent(_vehicle, this, this)));

        auto *flightModes = new FlightPlaceholderComponent(
            _vehicle, this, tr("飞行模式"), tr("查看并选择飞行模式。"),
            QStringLiteral("/qmlimages/FlightModesComponentIcon.png"),
            QString::fromLatin1(kFlightModesQml), this);
        _components.append(QVariant::fromValue<VehicleComponent *>(flightModes));

        auto *safety = new FlightPlaceholderComponent(
            _vehicle, this, tr("安全"), tr("围栏、失效保护与解锁检查。"),
            QStringLiteral("/qmlimages/SafetyComponentIcon.png"),
            QString::fromLatin1(kSafetyQml), this);
        _components.append(QVariant::fromValue<VehicleComponent *>(safety));

        _components.append(QVariant::fromValue<VehicleComponent *>(new FlightVehicleComponent(_vehicle, this, this)));
    }
    return _components;
}
