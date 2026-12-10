#include "FlightTelemetryFactGroup.h"

#include <QtCore/QByteArray>
#include <QtCore/QVariantMap>
#include <cmath>
#include <limits>

#include "ParameterManager.h"
#include "Vehicle.h"
#include "VehicleLinkManager.h"

FlightTelemetryFactGroup::~FlightTelemetryFactGroup()
{
    // The timer must not fire into a half-destroyed object.
    _staleTimer.stop();
}


FlightTelemetryFactGroup::FlightTelemetryFactGroup(QObject *parent)
    : FactGroup(0, parent)
{
    _receiveClock.start();

    if (auto *vehicle = qobject_cast<Vehicle *>(parent)) {
        _attachParameterManager(vehicle);
        if (vehicle->vehicleLinkManager()) {
            (void) connect(vehicle->vehicleLinkManager(),
                           &VehicleLinkManager::communicationLostChanged,
                           this, [this](bool communicationLost) {
                if (communicationLost) {
                    // A storage sample from before a link outage is no longer current.
                    // Keep its timestamp for diagnostics, but require a new frame before
                    // exposing storage values again after the link recovers.
                    _storageAvailable.setRawValue(false);
                }
            });
        }
    }

    // Single shot: one timer serves every family, armed only for the nearest deadline.
    _staleTimer.setSingleShot(true);
    (void) connect(&_staleTimer, &QTimer::timeout, this, [this]() { _updateStaleDeadline(); });

    for (Fact *fact : {
        &_opTimeBootUs,
        &_opBootId,
        &_opBootIdHex,
        &_opProfileId,
        &_authorityEpoch,
        &_directiveEpoch,
        &_permitEpoch,
        &_requestId,
        &_requestSessionId,
        &_operationReasonCode,
        &_requestSourceId,
        &_armState,
        &_flightMode,
        &_authority,
        &_failsafeLevel,
        &_missionState,
        &_navTimeBootUs,
        &_navBootId,
        &_navProfileId,
        &_navStateEpoch,
        &_originId,
        &_navigationCapabilities,
        &_positionStdM,
        &_velocityStdMps,
        &_headingStdRad,
        &_navigationAgeUs,
        &_navigationReasonCode,
        &_prearmTimeBootUs,
        &_prearmBootId,
        &_prearmEvidenceTimeUs,
        &_prearmProfileId,
        &_prearmCheckEpoch,
        &_prearmModeMask,
        &_prearmReasonCode,
        &_prearmCheckId,
        &_prearmReasonNamespace,
        &_prearmRecoveryCondition,
        &_prearmCheckState,
        &_operationAvailable,
        &_navigationAvailable,
        &_sensorHealthAvailable,
        &_controlAvailable,
        &_actuatorAvailable,
        &_linkAvailable,
        &_storageAvailable,
        &_resourceAvailable,
        &_timeAvailable,
        &_eventAvailable,
        &_prearmAvailable,
        &_rcInputAvailable,
        &_buildInfoAvailable,
        &_sensorTimeBootUs,
        &_sensorBootId,
        &_sensorProfileId,
        &_sensorInstanceId,
        &_sensorPolicyEpoch,
        &_sensorReasonCode,
        &_sensorGapCount,
        &_sensorRejectCount,
        &_sensorHealthState,
        &_sensorAction,
        &_sensorMetricsAvailable,
        &_sensorMetricsValidityMask,
        &_sensorImuAttitudeErrorDeg,
        &_sensorGyroBiasStabilityDps,
        &_sensorMagInterferenceGauss,
        &_sensorBaroDriftMPerMin,
        &_sensorVibrationRmsG,
        &_gnssVisibilityMask,
        &_gnssGpsSats,
        &_gnssBeidouSats,
        &_gnssGalileoSats,
        &_gnssOtherSats,
        &_controlTimeBootUs,
        &_controlBootId,
        &_controlProfileId,
        &_controlSequence,
        &_controlReferenceId,
        &_controlReferenceEpoch,
        &_controllableDofMask,
        &_degradedDofMask,
        &_controlSolveTimeUs,
        &_controlReasonCode,
        &_solverStatus,
        &_actuatorTimeBootUs,
        &_actuatorBootId,
        &_actuatorProfileId,
        &_actuatorControlSequence,
        &_actuatorPermitEpoch,
        &_actuatorAvailableMask,
        &_actuatorSaturatedMask,
        &_actuatorReasonCode,
        &_actuatorOutputPolicyId,
        &_actuatorFeedbackCapability,
        &_linkTimeBootUs,
        &_linkBootId,
        &_linkProfileId,
        &_linkInstanceId,
        &_linkValidityMask,
        &_linkPacketLossPpm,
        &_linkAgeUs,
        &_linkReasonCode,
        &_linkKind,
        &_linkState,
        &_linkRssiDbm,
        &_linkQualityPermille,
        &_storageTimeBootUs,
        &_storageBootId,
        &_storageProfileId,
        &_storageValidityMask,
        &_storageSettingsGeneration,
        &_storageCriticalEventDrops,
        &_storageLogDrops,
        &_storageFreeKib,
        &_storageReasonCode,
        &_sdState,
        &_norState,
        &_resourceTimeBootUs,
        &_resourceBootId,
        &_resourceProfileId,
        &_resourceValidityMask,
        &_resourceTaskId,
        &_resourceWcetUs,
        &_resourceStackFreeBytes,
        &_resourceDeadlineMissCount,
        &_resourceAxiFreeBytes,
        &_resourceCpuLoadPermille,
        &_timeStatusTimeBootUs,
        &_timeStatusBootId,
        &_timeStatusUnixTimeUs,
        &_timeStatusProfileId,
        &_timeEpoch,
        &_sourceMappingEpoch,
        &_eventUncertaintyUs,
        &_utcUncertaintyUs,
        &_timeQuality,
        &_timeDisciplineState,
        &_utcValid,
        &_eventTimeBootUs,
        &_eventBootId,
        &_eventProfileId,
        &_eventId,
        &_eventReasonCode,
        &_eventAuthorityEpoch,
        &_eventDirectiveEpoch,
        &_eventPermitEpoch,
        &_eventSourceId,
        &_eventReasonNamespace,
        &_eventSeverity,
        &_eventSequence,
        &_rcTimeBootUs,
        &_rcBootId,
        &_rcProfileId,
        &_rcValidAxesMask,
        &_rcRollNorm,
        &_rcPitchNorm,
        &_rcYawNorm,
        &_rcThrottleNorm,
        &_rcAgeUs,
        &_rcReceiverFailsafe,
        &_rcLinkState,
        &_buildTimeBootUs,
        &_buildBootId,
        &_buildProfileId,
        &_buildProductRevision,
        &_buildPortRevision,
        &_buildSchemaMajor,
        &_buildSchemaMinor,
        &_buildDigestKind,
        &_firmwareSha256,
        &_coreParametersSha256,
        &_profileSha256,
        &_abiSha256,
        &_sourceCommit,
        &_sourceCommitValid
    }) {
        _addFact(fact);
    }
}

QVariantList FlightTelemetryFactGroup::recentEvents() const
{
    return _recentEvents;
}

QVariantList FlightTelemetryFactGroup::prearmChecks() const
{
    const qint64 nowMs = _receiveClock.elapsed();
    QVariantList checks;
    checks.reserve(_prearmChecksById.size());
    for (auto it = _prearmChecksById.cbegin(); it != _prearmChecksById.cend(); ++it) {
        QVariantMap check = it.value();
        const qint64 receivedAtMs = check.take(QStringLiteral("receiveElapsedMs")).toLongLong();
        check.insert(QStringLiteral("receiveAgeMs"),
                     receivedAtMs < 0 ? -1 : qMax<qint64>(0, nowMs - receivedAtMs));
        checks.append(check);
    }
    return checks;
}

QVariantList FlightTelemetryFactGroup::sensorHealthStatuses() const
{
    const qint64 nowMs = _receiveClock.elapsed();
    QVariantList statuses;
    statuses.reserve(_sensorHealthByInstance.size());
    for (auto it = _sensorHealthByInstance.cbegin(); it != _sensorHealthByInstance.cend(); ++it) {
        QVariantMap status = it.value();
        const qint64 receivedAtMs = status.take(QStringLiteral("receiveElapsedMs")).toLongLong();
        status.insert(QStringLiteral("receiveAgeMs"),
                      receivedAtMs < 0 ? -1 : qMax<qint64>(0, nowMs - receivedAtMs));
        statuses.append(status);
    }
    return statuses;
}

QVariantList FlightTelemetryFactGroup::linkStatuses() const
{
    const qint64 nowMs = _receiveClock.elapsed();
    QVariantList statuses;
    statuses.reserve(_linkStatusesByInstance.size());
    for (auto it = _linkStatusesByInstance.cbegin(); it != _linkStatusesByInstance.cend(); ++it) {
        QVariantMap status = it.value();
        const qint64 receivedAtMs = status.take(QStringLiteral("receiveElapsedMs")).toLongLong();
        status.insert(QStringLiteral("receiveAgeMs"),
                      receivedAtMs < 0 ? -1 : qMax<qint64>(0, nowMs - receivedAtMs));
        statuses.append(status);
    }
    return statuses;
}

QVariantList FlightTelemetryFactGroup::resourceStatuses() const
{
    const qint64 nowMs = _receiveClock.elapsed();
    QVariantList statuses;
    statuses.reserve(_resourceStatusesByTask.size());
    for (auto it = _resourceStatusesByTask.cbegin(); it != _resourceStatusesByTask.cend(); ++it) {
        QVariantMap status = it.value();
        const qint64 receivedAtMs = status.take(QStringLiteral("receiveElapsedMs")).toLongLong();
        status.insert(QStringLiteral("receiveAgeMs"),
                      receivedAtMs < 0 ? -1 : qMax<qint64>(0, nowMs - receivedAtMs));
        statuses.append(status);
    }
    return statuses;
}

QVariantMap FlightTelemetryFactGroup::familyReceiveAgeMs() const
{
    const qint64 nowMs = _receiveClock.elapsed();
    QVariantMap ages;
    for (const QString &family : {
             QStringLiteral("operation"), QStringLiteral("navigation"),
             QStringLiteral("sensorHealth"), QStringLiteral("sensorMetrics"),
             QStringLiteral("control"),
             QStringLiteral("actuator"), QStringLiteral("link"),
             QStringLiteral("storage"), QStringLiteral("resource"),
             QStringLiteral("time"), QStringLiteral("event"),
             QStringLiteral("prearm"), QStringLiteral("rcInput"),
             QStringLiteral("buildInfo")}) {
        const qint64 lastReceiveMs = _lastReceiveElapsedMs.value(family, -1);
        ages.insert(family, lastReceiveMs < 0 ? -1 : qMax<qint64>(0, nowMs - lastReceiveMs));
    }
    return ages;
}

QVariantMap FlightTelemetryFactGroup::familyStale() const
{
    const QVariantMap ages = familyReceiveAgeMs();
    QVariantMap stale;
    for (auto it = ages.cbegin(); it != ages.cend(); ++it) {
        const qint64 ageMs = it.value().toLongLong();
        // Never received counts as stale: the UI must not present "no data" as fresh.
        stale.insert(it.key(), ageMs < 0 || ageMs > _familyStaleThresholdMs);
    }
    return stale;
}

QVariantMap FlightTelemetryFactGroup::firmwareParameters() const
{
    return _firmwareParameters;
}

/// The Flight parameter catalog exposes RC setup, vehicle-model geometry and the
/// live controller tuning subset over the normal parameter protocol. Only the
/// read-only firmware configuration the big screen reflects is mirrored here;
/// calibration results are owned by the calibration commands and are mirrored
/// separately so the big screen can show their confirmed values.
static bool isBigScreenFirmwareParameter(const QString &name)
{
    return name.startsWith(QStringLiteral("RC_")) || name.startsWith(QStringLiteral("CAL_")) ||
           name.startsWith(QStringLiteral("VEH_")) || name.startsWith(QStringLiteral("SAF_"));
}

void FlightTelemetryFactGroup::_attachParameterManager(Vehicle *vehicle)
{
    if (!vehicle || _parameterManager) {
        return;
    }
    ParameterManager *manager = vehicle->parameterManager();
    if (!manager) {
        return;
    }
    _parameterManager = manager;
    _parameterManagerGuard = manager;

    const auto attachKnownParameters = [this]() {
        if (!_parameterManager) {
            return;
        }
        bool added = false;
        const QStringList names = _parameterManager->parameterNames(ParameterManager::defaultComponentId);
        for (const QString &name : names) {
            if (!isBigScreenFirmwareParameter(name) || _firmwareParameterNames.contains(name)) {
                continue;
            }
            if (!_parameterManager->parameterExists(ParameterManager::defaultComponentId, name)) {
                continue;
            }
            if (Fact *fact = _parameterManager->getParameter(ParameterManager::defaultComponentId, name)) {
                (void) connect(fact, &Fact::rawValueChanged, this,
                               [this]() { _refreshFirmwareParameters(); });
                _firmwareParameterNames.insert(name);
                added = true;
            }
        }
        if (added) {
            _refreshFirmwareParameters();
        }
    };

    (void) connect(manager, &ParameterManager::parametersReadyChanged, this, attachKnownParameters);
    (void) connect(manager, &ParameterManager::factAdded, this,
                   [attachKnownParameters](int, Fact *) { attachKnownParameters(); });
    attachKnownParameters();
}

void FlightTelemetryFactGroup::_refreshFirmwareParameters()
{
    if (!_parameterManager) {
        return;
    }
    QVariantMap values;
    for (const QString &name : std::as_const(_firmwareParameterNames)) {
        if (!_parameterManager->parameterExists(ParameterManager::defaultComponentId, name)) {
            continue;
        }
        Fact *fact = _parameterManager->getParameter(ParameterManager::defaultComponentId, name);
        if (!fact) {
            continue;
        }
        values.insert(name, fact->rawValue());
    }
    if (values == _firmwareParameters) {
        return;
    }
    _firmwareParameters = values;
    emit firmwareParametersChanged();
}

void FlightTelemetryFactGroup::setFamilyStaleThresholdMs(int ms)
{
    const int clamped = qMax(0, ms);
    if (clamped == _familyStaleThresholdMs) {
        return;
    }
    _familyStaleThresholdMs = clamped;
    _updateStaleDeadline(true);
}

void FlightTelemetryFactGroup::_markFamilyReceived(const QString &family)
{
    _lastReceiveElapsedMs.insert(family, _receiveClock.elapsed());
    _updateStaleDeadline(true);
}

void FlightTelemetryFactGroup::_updateStaleDeadline(bool receiveStateChanged)
{
    // Use the same snapshot to decide what expired and when to wake next. A family crossing
    // its deadline while this function runs must still have a timer scheduled for it.
    QSet<QString> currentlyStale;
    qint64 nearestDelayMs = -1;
    const qint64 nowMs = _receiveClock.elapsed();
    for (auto it = _lastReceiveElapsedMs.cbegin(); it != _lastReceiveElapsedMs.cend(); ++it) {
        const qint64 ageMs = nowMs - it.value();
        if (ageMs > _familyStaleThresholdMs) {
            currentlyStale.insert(it.key());
            continue;
        }
        const qint64 remainingMs = _familyStaleThresholdMs - ageMs + 1;
        if (nearestDelayMs < 0 || remainingMs < nearestDelayMs) {
            nearestDelayMs = remainingMs;
        }
    }

    if (nearestDelayMs < 0) {
        _staleTimer.stop();
    } else {
        _staleTimer.start(static_cast<int>(qMin<qint64>(nearestDelayMs, std::numeric_limits<int>::max())));
    }
    if (receiveStateChanged || currentlyStale != _lastNotifiedStaleFamilies) {
        _lastNotifiedStaleFamilies = currentlyStale;
        emit familyReceiveAgeMsChanged();
    }
}
bool FlightTelemetryFactGroup::_acceptTelemetryEpoch(quint64 bootId)
{
    if (bootId == 0) {
        return false;
    }
    if (_activeBootId == 0) {
        _activeBootId = bootId;
        return true;
    }
    if (bootId == _activeBootId) {
        return true;
    }
    // Any accepted message family may be the first frame observed after a reboot.
    // _activateBoot rejects retired IDs and resets all family watermarks/caches.
    return _activateBoot(bootId);
}

bool FlightTelemetryFactGroup::_acceptTelemetryMessage(
    quint64 bootId, quint64 timeBootUs, quint64 &lastTimeBootUs)
{
    if (bootId == 0 || timeBootUs == 0 || !_acceptTelemetryEpoch(bootId)) {
        return false;
    }
    if (timeBootUs <= lastTimeBootUs) {
        return false;
    }
    lastTimeBootUs = timeBootUs;
    return true;
}

bool FlightTelemetryFactGroup::_acceptTelemetryMessage(
    quint64 bootId, quint64 timeBootUs, quint32 instanceId,
    QHash<quint32, quint64> &lastTimeByInstance)
{
    if (bootId == 0 || timeBootUs == 0 || !_acceptTelemetryEpoch(bootId)) {
        return false;
    }
    const quint64 lastTimeBootUs = lastTimeByInstance.value(instanceId, 0);
    if (timeBootUs <= lastTimeBootUs) {
        return false;
    }
    lastTimeByInstance.insert(instanceId, timeBootUs);
    return true;
}

bool FlightTelemetryFactGroup::_acceptTelemetryProfile(quint64 bootId, quint32 profileId) const
{
    if (bootId == 0 || profileId == 0) {
        return false;
    }
    if (_activeBootId != 0 && bootId != _activeBootId) {
        // A different boot is a candidate new epoch. Callers validate the profile first,
        // then _acceptTelemetryEpoch() activates the candidate; this check only rejects
        // recently retired boots so delayed packets cannot roll the cache back.
        return !_retiredBootIds.contains(bootId);
    }
    return _activeProfileId == 0 || profileId == _activeProfileId;
}

void FlightTelemetryFactGroup::_commitTelemetryProfile(quint32 profileId)
{
    if (_activeProfileId == 0) {
        _activeProfileId = profileId;
    }
}

bool FlightTelemetryFactGroup::_activateBoot(quint64 bootId)
{
    if (bootId == 0) {
        return false;
    }
    if (bootId == _activeBootId) {
        return true;
    }
    // boot_id is a random session identifier, not an ordered counter. Keep a
    // bounded retired set so delayed telemetry from an earlier boot cannot roll
    // any family cache back to a previous session.
    if (_retiredBootIds.contains(bootId)) {
        return false;
    }
    if (_activeBootId != 0) {
        _retiredBootIds.insert(_activeBootId);
        _retiredBootIdOrder.enqueue(_activeBootId);
        while (_retiredBootIdOrder.size() > _retiredBootIdCapacity) {
            _retiredBootIds.remove(_retiredBootIdOrder.dequeue());
        }
    }
    _activeBootId = bootId;
    _activeProfileId = 0;
    _resetMessageTimestamps();
    _resetTelemetryAvailability();
    return true;
}

void FlightTelemetryFactGroup::_resetMessageTimestamps()
{
    _lastOperationTimeBootUs = 0;
    _lastNavigationTimeBootUs = 0;
    _lastSensorTimeByInstance.clear();
    _lastSensorMetricsTimeBootUs = 0;
    _lastControlTimeBootUs = 0;
    _lastActuatorTimeBootUs = 0;
    _lastLinkTimeByInstance.clear();
    _lastStorageTimeBootUs = 0;
    _lastResourceTimeByTask.clear();
    _lastTimeStatusTimeBootUs = 0;
    _lastEventTimeBootUs = 0;
    _eventIdsAtLastTimestamp.clear();
    _eventIdsAtLastTimestampOrder.clear();
    _lastPrearmTimeBootUs = 0;
    _lastPrearmTimeByCheckId.clear();
    _lastRcInputTimeBootUs = 0;
    _lastBuildInfoTimeBootUs = 0;
    _lastBuildInfoDigestMask = 0;
    _hasBuildSnapshotMetadata = false;
    _buildSnapshotSourceCommit.clear();
    _eventSequenceValue = 0;
    _prearmCheckEpochValue = 0;
    _hasPrearmCheckEpoch = false;
}

void FlightTelemetryFactGroup::_resetTelemetryAvailability()
{
    _operationAvailable.setRawValue(false);
    _opBootIdHex.setRawValue(QString());
    _navigationAvailable.setRawValue(false);
    _sensorHealthAvailable.setRawValue(false);
    _sensorMetricsAvailable.setRawValue(false);
    _controlAvailable.setRawValue(false);
    _actuatorAvailable.setRawValue(false);
    _linkAvailable.setRawValue(false);
    _storageAvailable.setRawValue(false);
    _resourceAvailable.setRawValue(false);
    _timeAvailable.setRawValue(false);
    _eventAvailable.setRawValue(false);
    _lastReceiveElapsedMs.clear();
    _lastNotifiedStaleFamilies.clear();
    _staleTimer.stop();
    emit familyReceiveAgeMsChanged();
    if (!_recentEvents.isEmpty()) {
        _recentEvents.clear();
        emit recentEventsChanged();
    }
    _prearmAvailable.setRawValue(false);
    if (!_prearmChecksById.isEmpty()) {
        _prearmChecksById.clear();
        emit prearmChecksChanged();
    }
    _prearmCheckEpoch.setRawValue(0);
    if (!_sensorHealthByInstance.isEmpty()) {
        _sensorHealthByInstance.clear();
        emit sensorHealthStatusesChanged();
    }
    if (!_linkStatusesByInstance.isEmpty()) {
        _linkStatusesByInstance.clear();
        emit linkStatusesChanged();
    }
    if (!_resourceStatusesByTask.isEmpty()) {
        _resourceStatusesByTask.clear();
        emit resourceStatusesChanged();
    }
    _rcInputAvailable.setRawValue(false);
    _buildInfoAvailable.setRawValue(false);
    _firmwareSha256.setRawValue(QString());
    _coreParametersSha256.setRawValue(QString());
    _profileSha256.setRawValue(QString());
    _abiSha256.setRawValue(QString());
    _sourceCommit.setRawValue(QString());
    _sourceCommitValid.setRawValue(false);
    _eventSequence.setRawValue(0);
    _setTelemetryAvailable(false);
}

void FlightTelemetryFactGroup::handleMessage(Vehicle *vehicle, const mavlink_message_t &message)
{
    if (!vehicle || message.sysid != vehicle->id() || message.compid != vehicle->compId()) {
        return;
    }
    // The group is normally created with the Vehicle as parent; keep the firmware
    // parameter mirror attached for tests and late-created vehicles.
    _attachParameterManager(vehicle);

    switch (message.msgid) {
    case MAVLINK_MSG_ID_FCU_OPERATION_STATUS: {
        mavlink_fcu_operation_status_t value{};
        mavlink_msg_fcu_operation_status_decode(&message, &value);
        if (value.boot_id == 0 || value.time_boot_us == 0 || value.profile_id == 0 ||
            value.arm_state > 3 || value.flight_mode > 8 || value.authority > 3 ||
            value.failsafe_level > 3 || value.mission_state > 5) {
            return;
        }
        if (!_activateBoot(value.boot_id) ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, _lastOperationTimeBootUs)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("operation"));
        _opTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _opBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _opBootIdHex.setRawValue(QString::number(value.boot_id, 16).rightJustified(16, QLatin1Char('0')).toUpper());
        _opProfileId.setRawValue(value.profile_id);
        _authorityEpoch.setRawValue(value.authority_epoch);
        _directiveEpoch.setRawValue(value.directive_epoch);
        _permitEpoch.setRawValue(value.permit_epoch);
        _requestId.setRawValue(value.request_id);
        _requestSessionId.setRawValue(value.request_session_id);
        _operationReasonCode.setRawValue(value.reason_code);
        _requestSourceId.setRawValue(value.request_source_id);
        _armState.setRawValue(value.arm_state);
        _flightMode.setRawValue(value.flight_mode);
        _authority.setRawValue(value.authority);
        _failsafeLevel.setRawValue(value.failsafe_level);
        _missionState.setRawValue(value.mission_state);
        _operationAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_NAV_STATUS: {
        mavlink_fcu_nav_status_t value{};
        mavlink_msg_fcu_nav_status_decode(&message, &value);
        constexpr quint32 validNavigationCapabilityMask = 0xFFU; // bits 0..7
        if ((value.capability_mask & ~validNavigationCapabilityMask) != 0 ||
            !std::isfinite(value.position_std_m) || value.position_std_m < 0.0F ||
            !std::isfinite(value.velocity_std_mps) || value.velocity_std_mps < 0.0F ||
            !std::isfinite(value.heading_std_rad) || value.heading_std_rad < 0.0F ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, _lastNavigationTimeBootUs)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("navigation"));
        _navTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _navBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _navProfileId.setRawValue(value.profile_id);
        _navStateEpoch.setRawValue(value.state_epoch);
        _originId.setRawValue(value.origin_id);
        _navigationCapabilities.setRawValue(value.capability_mask);
        _positionStdM.setRawValue(value.position_std_m);
        _velocityStdMps.setRawValue(value.velocity_std_mps);
        _headingStdRad.setRawValue(value.heading_std_rad);
        _navigationAgeUs.setRawValue(value.age_us);
        _navigationReasonCode.setRawValue(value.reason_code);
        _navigationAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_SENSOR_HEALTH: {
        mavlink_fcu_sensor_health_t value{};
        mavlink_msg_fcu_sensor_health_decode(&message, &value);
        if (value.sensor_instance_id < 1 || value.sensor_instance_id > 4 ||
            value.health_state > 7 ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, value.sensor_instance_id,
                                     _lastSensorTimeByInstance)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("sensorHealth"));
        _sensorTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _sensorBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _sensorProfileId.setRawValue(value.profile_id);
        _sensorInstanceId.setRawValue(value.sensor_instance_id);
        _sensorPolicyEpoch.setRawValue(value.policy_epoch);
        _sensorReasonCode.setRawValue(value.reason_code);
        _sensorGapCount.setRawValue(value.gap_count);
        _sensorRejectCount.setRawValue(value.reject_count);
        _sensorHealthState.setRawValue(value.health_state);
        _sensorAction.setRawValue(value.action);

        QVariantMap sensorStatus;
        sensorStatus.insert(QStringLiteral("sensorInstanceId"), value.sensor_instance_id);
        sensorStatus.insert(QStringLiteral("policyEpoch"), value.policy_epoch);
        sensorStatus.insert(QStringLiteral("healthState"), value.health_state);
        sensorStatus.insert(QStringLiteral("action"), value.action);
        sensorStatus.insert(QStringLiteral("reasonCode"), value.reason_code);
        sensorStatus.insert(QStringLiteral("gapCount"), value.gap_count);
        sensorStatus.insert(QStringLiteral("rejectCount"), value.reject_count);
        sensorStatus.insert(QStringLiteral("timeBootUs"), QVariant::fromValue<qulonglong>(value.time_boot_us));
        sensorStatus.insert(QStringLiteral("receiveElapsedMs"), _receiveClock.elapsed());
        _sensorHealthByInstance.insert(value.sensor_instance_id, sensorStatus);
        emit sensorHealthStatusesChanged();

        _sensorHealthAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_SENSOR_METRICS: {
        mavlink_fcu_sensor_metrics_t value{};
        mavlink_msg_fcu_sensor_metrics_decode(&message, &value);
        constexpr quint32 validMetricBits = 0x3FU;
        constexpr quint8 validVisibilityBits = 0x0FU;
        const auto invalidMetric = [mask = value.validity_mask](unsigned bit, float metric, bool signedValue = false) {
            return (mask & (1U << bit)) != 0 && (!std::isfinite(metric) || (!signedValue && metric < 0.0F));
        };
        const bool gnssProvided = (value.validity_mask & (1U << 4)) != 0;
        if (value.time_boot_us == 0 || (value.validity_mask & ~validMetricBits) != 0 ||
            invalidMetric(0, value.gyro_bias_stability_dps) || invalidMetric(1, value.mag_interference_gauss) ||
            invalidMetric(2, value.baro_drift_m_per_min, true) || invalidMetric(3, value.vibration_rms_g) ||
            invalidMetric(5, value.imu_attitude_error_deg) ||
            (gnssProvided && ((value.gnss_visibility_mask & ~validVisibilityBits) != 0 || value.gps_sats > 64 ||
                              value.beidou_sats > 64 || value.galileo_sats > 64 || value.other_sats > 64)) ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, _lastSensorMetricsTimeBootUs)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _sensorMetricsValidityMask.setRawValue(value.validity_mask);
        _sensorImuAttitudeErrorDeg.setRawValue(value.imu_attitude_error_deg);
        _sensorGyroBiasStabilityDps.setRawValue(value.gyro_bias_stability_dps);
        _sensorMagInterferenceGauss.setRawValue(value.mag_interference_gauss);
        _sensorBaroDriftMPerMin.setRawValue(value.baro_drift_m_per_min);
        _sensorVibrationRmsG.setRawValue(value.vibration_rms_g);
        _gnssVisibilityMask.setRawValue(value.gnss_visibility_mask);
        _gnssGpsSats.setRawValue(value.gps_sats);
        _gnssBeidouSats.setRawValue(value.beidou_sats);
        _gnssGalileoSats.setRawValue(value.galileo_sats);
        _gnssOtherSats.setRawValue(value.other_sats);
        _markFamilyReceived(QStringLiteral("sensorMetrics"));
        _sensorMetricsAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_CONTROL_STATUS: {
        mavlink_fcu_control_status_t value{};
        mavlink_msg_fcu_control_status_decode(&message, &value);
        constexpr quint32 validDofMask = 0x0FU;
        if (value.solver_status > 8 ||
            (value.controllable_dof_mask & ~validDofMask) != 0 ||
            (value.degraded_dof_mask & ~validDofMask) != 0 ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, _lastControlTimeBootUs)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("control"));
        _controlTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _controlBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _controlProfileId.setRawValue(value.profile_id);
        _controlSequence.setRawValue(value.control_sequence);
        _controlReferenceId.setRawValue(value.reference_id);
        _controlReferenceEpoch.setRawValue(value.reference_epoch);
        _controllableDofMask.setRawValue(value.controllable_dof_mask);
        _degradedDofMask.setRawValue(value.degraded_dof_mask);
        _controlSolveTimeUs.setRawValue(value.solve_time_us);
        _controlReasonCode.setRawValue(value.reason_code);
        _solverStatus.setRawValue(value.solver_status);
        _controlAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        emit controlStatusUpdated();
        break;
    }
    case MAVLINK_MSG_ID_FCU_ACTUATOR_STATUS: {
        mavlink_fcu_actuator_status_t value{};
        mavlink_msg_fcu_actuator_status_decode(&message, &value);
        constexpr quint32 validActuatorMask = 0x0FU; // QUAD_X4 motor channels 0..3
        if ((value.available_mask & ~validActuatorMask) != 0 ||
            (value.saturated_mask & ~validActuatorMask) != 0 ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, _lastActuatorTimeBootUs)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("actuator"));
        _actuatorTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _actuatorBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _actuatorProfileId.setRawValue(value.profile_id);
        _actuatorControlSequence.setRawValue(value.control_sequence);
        _actuatorPermitEpoch.setRawValue(value.permit_epoch);
        _actuatorAvailableMask.setRawValue(value.available_mask);
        _actuatorSaturatedMask.setRawValue(value.saturated_mask);
        _actuatorReasonCode.setRawValue(value.reason_code);
        _actuatorOutputPolicyId.setRawValue(value.output_policy_id);
        _actuatorFeedbackCapability.setRawValue(value.feedback_capability);
        _actuatorAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_LINK_STATUS: {
        mavlink_fcu_link_status_t value{};
        mavlink_msg_fcu_link_status_decode(&message, &value);
        const bool linkQualityValid = (value.validity_mask & (1U << 9)) != 0;
        const bool packetLossValid = (value.validity_mask & (1U << 10)) != 0;
        constexpr quint32 validLinkMask = (1U << 8) | (1U << 9) | (1U << 10);
        if (value.link_kind < 1 || value.link_kind > 4 ||
            value.link_instance_id != value.link_kind || value.link_state > 5 ||
            (value.validity_mask & ~validLinkMask) != 0 ||
            (linkQualityValid && value.link_quality_permille > 1000) ||
            (packetLossValid && value.packet_loss_ppm > 1000000U) ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, value.link_instance_id,
                                     _lastLinkTimeByInstance)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("link"));
        _linkTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _linkBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _linkProfileId.setRawValue(value.profile_id);
        _linkInstanceId.setRawValue(value.link_instance_id);
        _linkValidityMask.setRawValue(value.validity_mask);
        _linkPacketLossPpm.setRawValue(value.packet_loss_ppm);
        _linkAgeUs.setRawValue(value.age_us);
        _linkReasonCode.setRawValue(value.reason_code);
        _linkKind.setRawValue(value.link_kind);
        _linkState.setRawValue(value.link_state);
        _linkRssiDbm.setRawValue(value.rssi_dbm);
        _linkQualityPermille.setRawValue(value.link_quality_permille);

        QVariantMap linkStatus;
        linkStatus.insert(QStringLiteral("linkInstanceId"), value.link_instance_id);
        linkStatus.insert(QStringLiteral("linkKind"), value.link_kind);
        linkStatus.insert(QStringLiteral("linkState"), value.link_state);
        linkStatus.insert(QStringLiteral("validityMask"), value.validity_mask);
        linkStatus.insert(QStringLiteral("packetLossPpm"), value.packet_loss_ppm);
        linkStatus.insert(QStringLiteral("ageUs"), value.age_us);
        linkStatus.insert(QStringLiteral("reasonCode"), value.reason_code);
        linkStatus.insert(QStringLiteral("rssiDbm"), value.rssi_dbm);
        linkStatus.insert(QStringLiteral("linkQualityPermille"), value.link_quality_permille);
        linkStatus.insert(QStringLiteral("timeBootUs"), QVariant::fromValue<qulonglong>(value.time_boot_us));
        linkStatus.insert(QStringLiteral("receiveElapsedMs"), _receiveClock.elapsed());
        _linkStatusesByInstance.insert(value.link_instance_id, linkStatus);
        emit linkStatusesChanged();

        _linkAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_STORAGE_STATUS: {
        mavlink_fcu_storage_status_t value{};
        mavlink_msg_fcu_storage_status_decode(&message, &value);
        constexpr quint32 validStorageMask = 0x07U;
        const bool sdStateValid = (value.validity_mask & (1U << 0)) != 0;
        const bool norStateValid = (value.validity_mask & (1U << 1)) != 0;
        if ((value.validity_mask & ~validStorageMask) != 0 ||
            (sdStateValid && value.sd_state > 3) || (norStateValid && value.nor_state > 3) ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, _lastStorageTimeBootUs)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("storage"));
        _storageTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _storageBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _storageProfileId.setRawValue(value.profile_id);
        _storageValidityMask.setRawValue(value.validity_mask);
        _storageSettingsGeneration.setRawValue(value.settings_generation);
        _storageCriticalEventDrops.setRawValue(value.critical_event_drops);
        _storageLogDrops.setRawValue(value.log_drops);
        _storageFreeKib.setRawValue(value.free_kib);
        _storageReasonCode.setRawValue(value.reason_code);
        _sdState.setRawValue(value.sd_state);
        _norState.setRawValue(value.nor_state);
        _storageAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_RESOURCE_STATUS: {
        mavlink_fcu_resource_status_t value{};
        mavlink_msg_fcu_resource_status_decode(&message, &value);
        constexpr quint32 validResourceMask = 0x0FU;
        const bool cpuLoadValid = (value.validity_mask & (1U << 2)) != 0;
        if ((value.validity_mask & ~validResourceMask) != 0 ||
            (cpuLoadValid && value.cpu_load_permille > 1000) ||
            (!_resourceStatusesByTask.contains(value.task_id) &&
             _resourceStatusesByTask.size() >= _resourceTaskCapacity) ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, value.task_id,
                                     _lastResourceTimeByTask)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("resource"));
        _resourceTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _resourceBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _resourceProfileId.setRawValue(value.profile_id);
        _resourceValidityMask.setRawValue(value.validity_mask);
        _resourceTaskId.setRawValue(value.task_id);
        _resourceWcetUs.setRawValue(value.wcet_us);
        _resourceStackFreeBytes.setRawValue(value.stack_free_bytes);
        _resourceDeadlineMissCount.setRawValue(value.deadline_miss_count);
        _resourceAxiFreeBytes.setRawValue(value.axi_free_bytes);
        _resourceCpuLoadPermille.setRawValue(value.cpu_load_permille);

        QVariantMap resourceStatus;
        resourceStatus.insert(QStringLiteral("taskId"), value.task_id);
        resourceStatus.insert(QStringLiteral("validityMask"), value.validity_mask);
        resourceStatus.insert(QStringLiteral("wcetUs"), value.wcet_us);
        resourceStatus.insert(QStringLiteral("stackFreeBytes"), value.stack_free_bytes);
        resourceStatus.insert(QStringLiteral("deadlineMissCount"), value.deadline_miss_count);
        resourceStatus.insert(QStringLiteral("axiFreeBytes"), value.axi_free_bytes);
        resourceStatus.insert(QStringLiteral("cpuLoadPermille"), value.cpu_load_permille);
        resourceStatus.insert(QStringLiteral("timeBootUs"), QVariant::fromValue<qulonglong>(value.time_boot_us));
        resourceStatus.insert(QStringLiteral("receiveElapsedMs"), _receiveClock.elapsed());
        _resourceStatusesByTask.insert(value.task_id, resourceStatus);
        emit resourceStatusesChanged();

        _resourceAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_TIME_STATUS: {
        mavlink_fcu_time_status_t value{};
        mavlink_msg_fcu_time_status_decode(&message, &value);
        if (value.utc_valid > 1 || value.time_quality > 5 || value.discipline_state > 5 ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, _lastTimeStatusTimeBootUs)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("time"));
        _timeStatusTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _timeStatusBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _timeStatusUnixTimeUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.unix_time_us)));
        _timeStatusProfileId.setRawValue(value.profile_id);
        _timeEpoch.setRawValue(value.time_epoch);
        _sourceMappingEpoch.setRawValue(value.source_mapping_epoch);
        _eventUncertaintyUs.setRawValue(value.event_uncertainty_us);
        _utcUncertaintyUs.setRawValue(value.utc_uncertainty_us);
        _timeQuality.setRawValue(value.time_quality);
        _timeDisciplineState.setRawValue(value.discipline_state);
        _utcValid.setRawValue(value.utc_valid == 1);
        _timeAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_EVENT: {
        mavlink_fcu_event_t value{};
        mavlink_msg_fcu_event_decode(&message, &value);
        if (value.boot_id == 0 || value.time_boot_us == 0 || value.severity > 3 ||
            value.reason_namespace > 3 ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id)) {
            return;
        }
        // Events may share one timestamp, so keep their nondecreasing timestamp rule while
        // still allowing an EVENT frame itself to establish a new boot epoch.
        if (!_acceptTelemetryEpoch(value.boot_id) || value.time_boot_us < _lastEventTimeBootUs) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        if (value.time_boot_us > _lastEventTimeBootUs) {
            _lastEventTimeBootUs = value.time_boot_us;
            _eventIdsAtLastTimestamp.clear();
            _eventIdsAtLastTimestampOrder.clear();
        }
        if (_eventIdsAtLastTimestamp.contains(value.event_id)) {
            return;
        }
        _eventIdsAtLastTimestamp.insert(value.event_id);
        _eventIdsAtLastTimestampOrder.enqueue(value.event_id);
        while (_eventIdsAtLastTimestampOrder.size() > _recentEventHistoryCapacity) {
            _eventIdsAtLastTimestamp.remove(_eventIdsAtLastTimestampOrder.dequeue());
        }
        _markFamilyReceived(QStringLiteral("event"));
        _eventTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _eventBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _eventProfileId.setRawValue(value.profile_id);
        _eventId.setRawValue(value.event_id);
        _eventReasonCode.setRawValue(value.reason_code);
        _eventAuthorityEpoch.setRawValue(value.authority_epoch);
        _eventDirectiveEpoch.setRawValue(value.directive_epoch);
        _eventPermitEpoch.setRawValue(value.permit_epoch);
        _eventSourceId.setRawValue(value.source_id);
        _eventReasonNamespace.setRawValue(value.reason_namespace);
        _eventSeverity.setRawValue(value.severity);
        ++_eventSequenceValue;
        if (_eventSequenceValue == 0) {
            ++_eventSequenceValue;
        }
        _eventSequence.setRawValue(_eventSequenceValue);

        QVariantMap eventRecord;
        eventRecord.insert(QStringLiteral("sequence"), _eventSequenceValue);
        eventRecord.insert(QStringLiteral("eventId"), value.event_id);
        eventRecord.insert(QStringLiteral("bootId"), QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        eventRecord.insert(QStringLiteral("profileId"), value.profile_id);
        eventRecord.insert(QStringLiteral("timeBootUs"), QVariant::fromValue<qulonglong>(value.time_boot_us));
        eventRecord.insert(QStringLiteral("sourceId"), value.source_id);
        eventRecord.insert(QStringLiteral("reasonNamespace"), value.reason_namespace);
        eventRecord.insert(QStringLiteral("reasonCode"), value.reason_code);
        eventRecord.insert(QStringLiteral("severity"), value.severity);
        eventRecord.insert(QStringLiteral("authorityEpoch"), value.authority_epoch);
        eventRecord.insert(QStringLiteral("directiveEpoch"), value.directive_epoch);
        eventRecord.insert(QStringLiteral("permitEpoch"), value.permit_epoch);
        _recentEvents.prepend(eventRecord);
        while (_recentEvents.size() > _recentEventHistoryCapacity) {
            _recentEvents.removeLast();
        }
        emit recentEventsChanged();

        _eventAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_PREARM_STATUS: {
        mavlink_fcu_prearm_status_t value{};
        mavlink_msg_fcu_prearm_status_decode(&message, &value);
        if (value.check_epoch == 0 || value.check_id > 14 || value.check_state > 3 ||
            value.reason_namespace > 3 || value.recovery_condition > 4 ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id)) {
            return;
        }

        bool newCheckEpoch = !_hasPrearmCheckEpoch;
        if (_hasPrearmCheckEpoch && value.check_epoch != _prearmCheckEpochValue) {
            const quint32 epochDelta = value.check_epoch - _prearmCheckEpochValue;
            // Use wrap-safe serial-number ordering; the half-range value is ambiguous.
            if (epochDelta == 0 || epochDelta >= 0x80000000U) {
                return;
            }
            newCheckEpoch = true;
        }

        // Different check IDs in one snapshot may share a timestamp, but
        // the family timestamp itself must never move backwards.
        if (value.time_boot_us < _lastPrearmTimeBootUs) {
            return;
        }
        QHash<quint32, quint64> prearmTimeByCheckId =
            newCheckEpoch ? QHash<quint32, quint64>{} : _lastPrearmTimeByCheckId;
        if (!_acceptTelemetryMessage(value.boot_id, value.time_boot_us, value.check_id,
                                     prearmTimeByCheckId)) {
            return;
        }

        if (newCheckEpoch) {
            _prearmChecksById.clear();
            _prearmCheckEpochValue = value.check_epoch;
            _hasPrearmCheckEpoch = true;
        }
        _lastPrearmTimeBootUs = value.time_boot_us;
        _lastPrearmTimeByCheckId.swap(prearmTimeByCheckId);
        _commitTelemetryProfile(value.profile_id);

        _markFamilyReceived(QStringLiteral("prearm"));
        _prearmTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _prearmBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _prearmEvidenceTimeUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.evidence_time_us)));
        _prearmProfileId.setRawValue(value.profile_id);
        _prearmCheckEpoch.setRawValue(value.check_epoch);
        _prearmModeMask.setRawValue(value.mode_mask);
        _prearmReasonCode.setRawValue(value.reason_code);
        _prearmCheckId.setRawValue(value.check_id);
        _prearmReasonNamespace.setRawValue(value.reason_namespace);
        _prearmRecoveryCondition.setRawValue(value.recovery_condition);
        _prearmCheckState.setRawValue(value.check_state);

        QVariantMap check;
        check.insert(QStringLiteral("checkId"), value.check_id);
        check.insert(QStringLiteral("checkState"), value.check_state);
        check.insert(QStringLiteral("reasonNamespace"), value.reason_namespace);
        check.insert(QStringLiteral("reasonCode"), value.reason_code);
        check.insert(QStringLiteral("recoveryCondition"), value.recovery_condition);
        check.insert(QStringLiteral("modeMask"), value.mode_mask);
        check.insert(QStringLiteral("checkEpoch"), value.check_epoch);
        check.insert(QStringLiteral("evidenceTimeUs"), QVariant::fromValue<qulonglong>(value.evidence_time_us));
        check.insert(QStringLiteral("timeBootUs"), QVariant::fromValue<qulonglong>(value.time_boot_us));
        check.insert(QStringLiteral("receiveElapsedMs"), _receiveClock.elapsed());
        _prearmChecksById.insert(value.check_id, check);
        emit prearmChecksChanged();

        _prearmAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_RC_INPUT_STATUS: {
        mavlink_fcu_rc_input_status_t value{};
        mavlink_msg_fcu_rc_input_status_decode(&message, &value);
        const auto validAxisValue = [](bool valid, float axis, float minimum, float maximum) {
            return !valid || (std::isfinite(axis) && axis >= minimum && axis <= maximum);
        };
        if (value.valid_axes_mask > 0x0F || value.receiver_failsafe > 1 || value.link_state > 5 ||
            !validAxisValue((value.valid_axes_mask & (1U << 0)) != 0, value.roll_norm, -1.0F, 1.0F) ||
            !validAxisValue((value.valid_axes_mask & (1U << 1)) != 0, value.pitch_norm, -1.0F, 1.0F) ||
            !validAxisValue((value.valid_axes_mask & (1U << 2)) != 0, value.yaw_norm, -1.0F, 1.0F) ||
            !validAxisValue((value.valid_axes_mask & (1U << 3)) != 0, value.throttle_norm, 0.0F, 1.0F) ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id) ||
            !_acceptTelemetryMessage(value.boot_id, value.time_boot_us, _lastRcInputTimeBootUs)) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        _markFamilyReceived(QStringLiteral("rcInput"));
        _rcTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _rcBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _rcProfileId.setRawValue(value.profile_id);
        _rcValidAxesMask.setRawValue(value.valid_axes_mask);
        _rcRollNorm.setRawValue(value.roll_norm);
        _rcPitchNorm.setRawValue(value.pitch_norm);
        _rcYawNorm.setRawValue(value.yaw_norm);
        _rcThrottleNorm.setRawValue(value.throttle_norm);
        _rcAgeUs.setRawValue(value.age_us);
        _rcReceiverFailsafe.setRawValue(value.receiver_failsafe == 1);
        _rcLinkState.setRawValue(value.link_state);
        _rcInputAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    case MAVLINK_MSG_ID_FCU_BUILD_INFO: {
        mavlink_fcu_build_info_t value{};
        mavlink_msg_fcu_build_info_decode(&message, &value);
        if (value.boot_id == 0 || value.time_boot_us == 0 || value.digest_kind > 3 ||
            value.source_commit_valid > 1 ||
            !_acceptTelemetryProfile(value.boot_id, value.profile_id)) {
            return;
        }
        if (value.source_commit_valid == 0) {
            for (const uint8_t byte : value.source_commit) {
                if (byte != 0) {
                    return;
                }
            }
        }
        // BUILD_INFO can be the first valid family received after reboot. Validate the full
        // payload before activating its epoch or comparing its timestamp with the prior boot.
        if (!_acceptTelemetryEpoch(value.boot_id) || value.time_boot_us < _lastBuildInfoTimeBootUs) {
            return;
        }
        _commitTelemetryProfile(value.profile_id);
        const QByteArray sourceCommitBytes(
            reinterpret_cast<const char *>(value.source_commit),
            static_cast<qsizetype>(sizeof(value.source_commit)));
        if (value.time_boot_us > _lastBuildInfoTimeBootUs) {
            _lastBuildInfoTimeBootUs = value.time_boot_us;
            _lastBuildInfoDigestMask = 0;
            _hasBuildSnapshotMetadata = true;
            _buildSnapshotProfileId = value.profile_id;
            _buildSnapshotProductRevision = value.product_revision;
            _buildSnapshotPortRevision = value.port_revision;
            _buildSnapshotSchemaMajor = value.schema_major;
            _buildSnapshotSchemaMinor = value.schema_minor;
            _buildSnapshotSourceCommitValid = value.source_commit_valid;
            _buildSnapshotSourceCommit = sourceCommitBytes;
            // A new build-info snapshot must never be mixed with hashes from
            // the previous snapshot if one or more digest chunks are delayed.
            _firmwareSha256.setRawValue(QString());
            _coreParametersSha256.setRawValue(QString());
            _profileSha256.setRawValue(QString());
            _abiSha256.setRawValue(QString());
            _sourceCommit.setRawValue(QString());
            _sourceCommitValid.setRawValue(false);
        } else if (!_hasBuildSnapshotMetadata ||
                   value.profile_id != _buildSnapshotProfileId ||
                   value.product_revision != _buildSnapshotProductRevision ||
                   value.port_revision != _buildSnapshotPortRevision ||
                   value.schema_major != _buildSnapshotSchemaMajor ||
                   value.schema_minor != _buildSnapshotSchemaMinor ||
                   value.source_commit_valid != _buildSnapshotSourceCommitValid ||
                   sourceCommitBytes != _buildSnapshotSourceCommit) {
            // Chunks with one publication timestamp must describe one build
            // snapshot. Reject mixed metadata instead of displaying a hybrid.
            return;
        }
        const quint8 digestBit = static_cast<quint8>(1U << value.digest_kind);
        if ((_lastBuildInfoDigestMask & digestBit) != 0) {
            return;
        }
        _lastBuildInfoDigestMask |= digestBit;
        _markFamilyReceived(QStringLiteral("buildInfo"));
        _buildTimeBootUs.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.time_boot_us)));
        _buildBootId.setRawValue(QVariant::fromValue<qulonglong>(static_cast<qulonglong>(value.boot_id)));
        _buildProfileId.setRawValue(value.profile_id);
        _buildProductRevision.setRawValue(value.product_revision);
        _buildPortRevision.setRawValue(value.port_revision);
        _buildSchemaMajor.setRawValue(value.schema_major);
        _buildSchemaMinor.setRawValue(value.schema_minor);
        _buildDigestKind.setRawValue(value.digest_kind);

        const QByteArray digest(reinterpret_cast<const char *>(value.sha256),
                                static_cast<qsizetype>(sizeof(value.sha256)));
        const QString digestHex = QString::fromLatin1(digest.toHex());
        switch (value.digest_kind) {
        case 0: _firmwareSha256.setRawValue(digestHex); break;
        case 1: _coreParametersSha256.setRawValue(digestHex); break;
        case 2: _profileSha256.setRawValue(digestHex); break;
        case 3: _abiSha256.setRawValue(digestHex); break;
        default: return;
        }

        _sourceCommitValid.setRawValue(value.source_commit_valid == 1);
        if (value.source_commit_valid == 1) {
            _sourceCommit.setRawValue(QString::fromLatin1(sourceCommitBytes.toHex()));
        } else {
            _sourceCommit.setRawValue(QString());
        }
        _buildInfoAvailable.setRawValue(true);
        _setTelemetryAvailable(true);
        break;
    }
    default:
        break;
    }
}
