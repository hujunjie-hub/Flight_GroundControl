#pragma once

#include "FactGroup.h"

/// RT-Thread / FCU memory telemetry reported through MAVLink MEMINFO.
///
/// Only values the FCU actually publishes are exposed: MEMINFO carries the free
/// heap size (and, in MAVLink 2, the 32-bit free heap size). The FCU protocol does
/// not publish a total heap size, so no usage percentage is synthesised here.
class VehicleMemoryFactGroup : public FactGroup
{
    Q_OBJECT
    Q_PROPERTY(Fact *memFreeBytes READ memFreeBytes CONSTANT)

public:
    explicit VehicleMemoryFactGroup(QObject *parent = nullptr);

    Fact *memFreeBytes() { return &_memFreeBytesFact; }

    // Overrides from FactGroup
    void handleMessage(Vehicle *vehicle, const mavlink_message_t &message) final;

private:
    void _handleMemInfo(const mavlink_message_t &message);

    Fact _memFreeBytesFact = Fact(0, QStringLiteral("memFreeBytes"), FactMetaData::valueTypeUint32);
};
