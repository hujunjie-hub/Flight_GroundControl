#pragma once

#include "FactGroup.h"

class VehicleTemperatureFactGroup : public FactGroup
{
    Q_OBJECT
    Q_PROPERTY(Fact *temperature1 READ temperature1 CONSTANT)
    Q_PROPERTY(Fact *temperature2 READ temperature2 CONSTANT)
    Q_PROPERTY(Fact *temperature3 READ temperature3 CONSTANT)
    Q_PROPERTY(Fact *pressure1 READ pressure1 CONSTANT)
    Q_PROPERTY(Fact *pressure2 READ pressure2 CONSTANT)
    Q_PROPERTY(Fact *pressure3 READ pressure3 CONSTANT)

public:
    explicit VehicleTemperatureFactGroup(QObject *parent = nullptr);

    Fact *temperature1() { return &_temperature1Fact; }
    Fact *temperature2() { return &_temperature2Fact; }
    Fact *temperature3() { return &_temperature3Fact; }
    Fact *pressure1() { return &_pressure1Fact; }
    Fact *pressure2() { return &_pressure2Fact; }
    Fact *pressure3() { return &_pressure3Fact; }

    // Overrides from FactGroup
    void handleMessage(Vehicle *vehicle, const mavlink_message_t &message) final;

private:
    void _handleScaledPressure(const mavlink_message_t &message);
    void _handleScaledPressure2(const mavlink_message_t &message);
    void _handleScaledPressure3(const mavlink_message_t &message);
    void _handleHighLatency(const mavlink_message_t &message);
    void _handleHighLatency2(const mavlink_message_t &message);

    Fact _temperature1Fact = Fact(0, QStringLiteral("temperature1"), FactMetaData::valueTypeDouble);
    Fact _temperature2Fact = Fact(0, QStringLiteral("temperature2"), FactMetaData::valueTypeDouble);
    Fact _temperature3Fact = Fact(0, QStringLiteral("temperature3"), FactMetaData::valueTypeDouble);
    Fact _pressure1Fact = Fact(0, QStringLiteral("pressure1"), FactMetaData::valueTypeDouble);
    Fact _pressure2Fact = Fact(0, QStringLiteral("pressure2"), FactMetaData::valueTypeDouble);
    Fact _pressure3Fact = Fact(0, QStringLiteral("pressure3"), FactMetaData::valueTypeDouble);
};
