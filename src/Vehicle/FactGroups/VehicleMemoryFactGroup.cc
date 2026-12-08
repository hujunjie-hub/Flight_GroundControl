#include "VehicleMemoryFactGroup.h"
#include "Vehicle.h"

VehicleMemoryFactGroup::VehicleMemoryFactGroup(QObject *parent)
    : FactGroup(1000, QStringLiteral(":/json/Vehicle/MemoryFact.json"), parent)
{
    _addFact(&_memFreeBytesFact);
    _memFreeBytesFact.setRawValue(QVariant());
}

void VehicleMemoryFactGroup::handleMessage(Vehicle *vehicle, const mavlink_message_t &message)
{
    Q_UNUSED(vehicle);

    if (message.msgid == MAVLINK_MSG_ID_MEMINFO) {
        _handleMemInfo(message);
    }
}

void VehicleMemoryFactGroup::_handleMemInfo(const mavlink_message_t &message)
{
    mavlink_meminfo_t memInfo{};
    mavlink_msg_meminfo_decode(&message, &memInfo);

    // MAVLink 2 carries a 32-bit free-memory extension; fall back to the 16-bit
    // value (KiB) that legacy senders populate.
    const uint32_t freeBytes = (memInfo.freemem32 != 0)
            ? memInfo.freemem32
            : static_cast<uint32_t>(memInfo.freemem) * 1024u;
    memFreeBytes()->setRawValue(freeBytes);
    _setTelemetryAvailable(true);
}
