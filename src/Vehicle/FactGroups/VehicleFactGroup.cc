#include "VehicleFactGroup.h"
#include "Vehicle.h"
#include "QGCMath.h"

#include <cmath>

#include <QtGui/QQuaternion>
#include <QtGui/QVector3D>

VehicleFactGroup::VehicleFactGroup(QObject *parent)
    : FactGroup(100, QStringLiteral(":/json/Vehicle/VehicleFact.json"), parent)
{
    _addFact(&_rollFact);
    _addFact(&_pitchFact);
    _addFact(&_headingFact);
    _addFact(&_magneticHeadingFact);
    _addFact(&_rollRateFact);
    _addFact(&_pitchRateFact);
    _addFact(&_yawRateFact);
    _addFact(&_groundSpeedFact);
    _addFact(&_airSpeedFact);
    _addFact(&_airSpeedSetpointFact);
    _addFact(&_climbRateFact);
    _addFact(&_altitudeRelativeFact);
    _addFact(&_altitudeAMSLFact);
    _addFact(&_altitudeAboveTerrFact);
    _addFact(&_altitudeTuningFact);
    _addFact(&_altitudeTuningSetpointFact);
    _addFact(&_xTrackErrorFact);
    _addFact(&_rangeFinderDistFact);
    _addFact(&_flightDistanceFact);
    _addFact(&_flightTimeFact);
    _addFact(&_distanceToHomeFact);
    _addFact(&_timeToHomeFact);
    _addFact(&_missionItemIndexFact);
    _addFact(&_headingToNextWPFact);
    _addFact(&_distanceToNextWPFact);
    _addFact(&_headingToHomeFact);
    _addFact(&_headingFromHomeFact);
    _addFact(&_headingFromGCSFact);
    _addFact(&_distanceToGCSFact);
    _addFact(&_hobbsFact);
    _addFact(&_throttlePctFact);
    _addFact(&_imuTempFact);
    _addFact(&_rcRSSIFact);

    for (Fact *fact : {heading(), magneticHeading(), groundSpeed(), airSpeed(), climbRate(), altitudeRelative(), altitudeAMSL()}) {
        fact->setRawValue(qQNaN());
    }

    _headingTimeout.setSingleShot(true);
    _headingTimeout.setInterval(3000);
    connect(&_headingTimeout, &QTimer::timeout, this, [this] { heading()->setRawValue(qQNaN()); });

    _magneticHeadingTimeout.setSingleShot(true);
    _magneticHeadingTimeout.setInterval(1500);
    connect(&_magneticHeadingTimeout, &QTimer::timeout, this, [this] { magneticHeading()->setRawValue(qQNaN()); });

    _hobbsFact.setRawValue(QStringLiteral("––––:––:––"));
    // Match the legacy sentinel so QML `rcRSSI > 0 && rcRSSI <= 100` checks read "unavailable"
    // until the first RC_CHANNELS message arrives.
    _rcRSSIFact.setRawValue(255);
}

void VehicleFactGroup::updateRCRSSI(uint8_t rssi)
{
    // 0 <= rssi <= 100 is the valid range; 255 (or anything > 100) means "unknown".
    if (rssi > 100) {
        if (_rcRSSIFact.rawValue().toUInt() != 255) {
            _rcRSSIFact.setRawValue(255);
        }
        return;
    }

    // Initialize the filter lazily so the first sample is taken verbatim.
    if (_rcRSSIStore == 255.0) {
        _rcRSSIStore = static_cast<double>(rssi);
    }

    // Low-pass filter to damp RSSI jitter.
    _rcRSSIStore = (_rcRSSIStore * 0.9) + (static_cast<double>(rssi) * 0.1);
    uint8_t filteredRSSI = static_cast<uint8_t>(std::ceil(_rcRSSIStore));
    if (_rcRSSIStore < 0.1) {
        filteredRSSI = 0;
    }

    if (_rcRSSIFact.rawValue().toUInt() != filteredRSSI) {
        _rcRSSIFact.setRawValue(filteredRSSI);
    }
}

void VehicleFactGroup::handleMessage(Vehicle *vehicle, const mavlink_message_t &message)
{
    switch (message.msgid) {
    case MAVLINK_MSG_ID_ATTITUDE:
        _handleAttitude(vehicle, message);
        break;
    case MAVLINK_MSG_ID_ATTITUDE_QUATERNION:
        _handleAttitudeQuaternion(vehicle, message);
        break;
    case MAVLINK_MSG_ID_ALTITUDE:
        _handleAltitude(vehicle, message);
        break;
    case MAVLINK_MSG_ID_VFR_HUD:
        _handleVfrHud(message);
        break;
    case MAVLINK_MSG_ID_NAV_CONTROLLER_OUTPUT:
        _handleNavControllerOutput(message);
        break;
    case MAVLINK_MSG_ID_RAW_IMU:
        _handleRawImuTemp(message);
        break;
    case MAVLINK_MSG_ID_HIGHRES_IMU:
        _handleHighresImu(vehicle, message);
        break;
    case MAVLINK_MSG_ID_RANGEFINDER:
        _handleRangefinder(message);
        break;
    default:
        break;
    }
}

void VehicleFactGroup::_handleAttitudeWorker(Vehicle *vehicle, double rollRadians, double pitchRadians, double yawRadians)
{
    double rollDegrees = QGC::limitAngleToPMPIf(rollRadians);
    double pitchDegrees = QGC::limitAngleToPMPIf(pitchRadians);
    double yawDegrees = QGC::limitAngleToPMPIf(yawRadians);

    rollDegrees = qRadiansToDegrees(rollDegrees);
    pitchDegrees = qRadiansToDegrees(pitchDegrees);
    yawDegrees = qRadiansToDegrees(yawDegrees);

    if (yawDegrees < 0.0) {
        yawDegrees += 360.0;
    }
    // truncate to integer so widget never displays 360
    yawDegrees = trunc(yawDegrees);

    roll()->setRawValue(rollDegrees);
    pitch()->setRawValue(pitchDegrees);
    heading()->setRawValue(yawDegrees);
    if (vehicle->firmwareType() == MAV_AUTOPILOT_GENERIC) {
        _headingTimeout.start();
    }
}

void VehicleFactGroup::_handleAttitude(Vehicle *vehicle, const mavlink_message_t &message)
{
    if ((message.sysid != vehicle->id()) || (message.compid != vehicle->compId())) {
        return;
    }

    if (_receivingAttitudeQuaternion) {
        return;
    }

    mavlink_attitude_t attitude{};
    mavlink_msg_attitude_decode(&message, &attitude);

    _updateMagneticTilt(attitude.roll, attitude.pitch);
    _handleAttitudeWorker(vehicle, attitude.roll, attitude.pitch, attitude.yaw);

    _setTelemetryAvailable(true);
}

void VehicleFactGroup::_handleAltitude(Vehicle *vehicle, const mavlink_message_t &message)
{
    if ((message.sysid != vehicle->id()) || (message.compid != vehicle->compId())) {
        return;
    }

    mavlink_altitude_t altitude{};
    mavlink_msg_altitude_decode(&message, &altitude);

    // Data from ALTITUDE message takes precedence over gps messages
    _altitudeMessageAvailable = true;
    altitudeRelative()->setRawValue(altitude.altitude_relative);
    const bool hasAmsl = std::isfinite(altitude.altitude_amsl);
    if (hasAmsl || _altitudeAmslMessageAvailable) {
        altitudeAMSL()->setRawValue(altitude.altitude_amsl);
    }
    _altitudeAmslMessageAvailable = hasAmsl;

    _setTelemetryAvailable(true);
}

void VehicleFactGroup::_handleAttitudeQuaternion(Vehicle *vehicle, const mavlink_message_t &message)
{
    // only accept the attitude message from the vehicle's flight controller
    if ((message.sysid != vehicle->id()) || (message.compid != vehicle->compId())) {
        return;
    }

    _receivingAttitudeQuaternion = true;

    mavlink_attitude_quaternion_t attitudeQuaternion{};
    mavlink_msg_attitude_quaternion_decode(&message, &attitudeQuaternion);

    QQuaternion quat(attitudeQuaternion.q1, attitudeQuaternion.q2, attitudeQuaternion.q3, attitudeQuaternion.q4);
    QVector3D rates(attitudeQuaternion.rollspeed, attitudeQuaternion.pitchspeed, attitudeQuaternion.yawspeed);
    QQuaternion repr_offset(attitudeQuaternion.repr_offset_q[0], attitudeQuaternion.repr_offset_q[1], attitudeQuaternion.repr_offset_q[2], attitudeQuaternion.repr_offset_q[3]);

    float attRoll, attPitch, attYaw;
    float q[] = { quat.scalar(), quat.x(), quat.y(), quat.z() };
    mavlink_quaternion_to_euler(q, &attRoll, &attPitch, &attYaw);
    if (qAbs(quat.lengthSquared() - 1.0f) < 0.01f) {
        _updateMagneticTilt(attRoll, attPitch);
    } else {
        _updateMagneticTilt(qQNaN(), qQNaN());
    }

    // if repr_offset is valid, rotate attitude and rates
    if (repr_offset.length() >= 0.5f) {
        quat *= repr_offset;
        rates = repr_offset * rates;
        const float displayQ[] = { quat.scalar(), quat.x(), quat.y(), quat.z() };
        mavlink_quaternion_to_euler(displayQ, &attRoll, &attPitch, &attYaw);
    }

    _handleAttitudeWorker(vehicle, attRoll, attPitch, attYaw);

    rollRate()->setRawValue(qRadiansToDegrees(rates[0]));
    pitchRate()->setRawValue(qRadiansToDegrees(rates[1]));
    yawRate()->setRawValue(qRadiansToDegrees(rates[2]));

    _setTelemetryAvailable(true);
}

void VehicleFactGroup::_handleNavControllerOutput(const mavlink_message_t &message)
{
    mavlink_nav_controller_output_t navControllerOutput{};
    mavlink_msg_nav_controller_output_decode(&message, &navControllerOutput);

    altitudeTuningSetpoint()->setRawValue(_altitudeTuningFact.rawValue().toDouble() - navControllerOutput.alt_error);
    xTrackError()->setRawValue(navControllerOutput.xtrack_error);
    airSpeedSetpoint()->setRawValue(_airSpeedFact.rawValue().toDouble() - navControllerOutput.aspd_error);
    distanceToNextWP()->setRawValue(navControllerOutput.wp_dist);

    _setTelemetryAvailable(true);
}

void VehicleFactGroup::_handleVfrHud(const mavlink_message_t &message)
{
    mavlink_vfr_hud_t vfrHud{};
    mavlink_msg_vfr_hud_decode(&message, &vfrHud);

    airSpeed()->setRawValue(std::isfinite(vfrHud.airspeed) && vfrHud.airspeed >= 0 ? vfrHud.airspeed : qQNaN());
    groundSpeed()->setRawValue(std::isfinite(vfrHud.groundspeed) && vfrHud.groundspeed >= 0 ? vfrHud.groundspeed : qQNaN());
    climbRate()->setRawValue(std::isfinite(vfrHud.climb) ? vfrHud.climb : qQNaN());
    throttlePct()->setRawValue(static_cast<int16_t>(vfrHud.throttle));
    if (qIsNaN(_altitudeTuningOffset)) {
        _altitudeTuningOffset = vfrHud.alt;
    }
    altitudeTuning()->setRawValue(vfrHud.alt - _altitudeTuningOffset);
    const double distance = _distanceToHomeFact.rawValue().toDouble();
    timeToHome()->setRawValue(std::isfinite(vfrHud.groundspeed) && vfrHud.groundspeed > 0.5f &&
                              std::isfinite(distance) ? distance / vfrHud.groundspeed : qQNaN());

    _setTelemetryAvailable(true);
}

void VehicleFactGroup::_updateMagneticTilt(double rollRadians, double pitchRadians)
{
    if (!std::isfinite(rollRadians) || !std::isfinite(pitchRadians)) {
        _magneticTiltAge.invalidate();
        _magneticHeadingTimeout.stop();
        magneticHeading()->setRawValue(qQNaN());
        return;
    }
    _magneticRoll = rollRadians;
    _magneticPitch = pitchRadians;
    _magneticTiltAge.start();
}

void VehicleFactGroup::_handleHighresImu(Vehicle *vehicle, const mavlink_message_t &message)
{
    if (!vehicle || message.sysid != vehicle->id() || message.compid != vehicle->compId()) {
        return;
    }

    mavlink_highres_imu_t imu{};
    mavlink_msg_highres_imu_decode(&message, &imu);
    constexpr uint16_t magneticAxes = HIGHRES_IMU_UPDATED_XMAG | HIGHRES_IMU_UPDATED_YMAG | HIGHRES_IMU_UPDATED_ZMAG;
    if (imu.id != 0 || (imu.fields_updated & magneticAxes) != magneticAxes) {
        return;
    }

    constexpr int maximumTiltAgeMs = 500;
    if (!_magneticTiltAge.isValid() || _magneticTiltAge.hasExpired(maximumTiltAgeMs)) {
        return;
    }

    // Level the measured body-FRD field using the physical roll and pitch.
    const double sinRoll = std::sin(_magneticRoll);
    const double cosRoll = std::cos(_magneticRoll);
    const double cosPitch = std::cos(_magneticPitch);
    const double forward = cosPitch * imu.xmag + std::sin(_magneticPitch) * (sinRoll * imu.ymag + cosRoll * imu.zmag);
    const double right = cosRoll * imu.ymag - sinRoll * imu.zmag;
    constexpr double minimumHorizontalFieldGauss = 0.01;
    const double horizontalField = std::hypot(forward, right);
    if (!std::isfinite(horizontalField) || horizontalField < minimumHorizontalFieldGauss ||
        cosPitch < std::cos(qDegreesToRadians(89.0))) {
        _magneticHeadingTimeout.stop();
        magneticHeading()->setRawValue(qQNaN());
        return;
    }

    const double azimuth = qRadiansToDegrees(std::atan2(-right, forward));
    magneticHeading()->setRawValue(azimuth < 0.0 ? azimuth + 360.0 : azimuth);
    _magneticHeadingTimeout.start();
}

void VehicleFactGroup::_handleRawImuTemp(const mavlink_message_t &message)
{
    mavlink_raw_imu_t imuRaw{};
    mavlink_msg_raw_imu_decode(&message, &imuRaw);

    imuTemp()->setRawValue((imuRaw.temperature == 0) ? 0 : (imuRaw.temperature * 0.01));

    _setTelemetryAvailable(true);
}

void VehicleFactGroup::_handleRangefinder(const mavlink_message_t &message)
{
    mavlink_rangefinder_t rangefinder{};
    mavlink_msg_rangefinder_decode(&message, &rangefinder);

    rangeFinderDist()->setRawValue(qIsNaN(rangefinder.distance) ? 0 : rangefinder.distance);

    _setTelemetryAvailable(true);
}
