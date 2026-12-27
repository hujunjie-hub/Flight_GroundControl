# Flight FCU Telemetry Facts

## Source and scope

The wire contract is copied from `Flight/spec/contracts/FCU.xml` into
`src/MAVLink/flight.xml`. The QGC MAVLink `all` dialect is extended at CPM
configure time by `mavlink-flight-dialect.patch`; the patch adds both the
`flight.xml` include and the XML file itself to the pinned upstream MAVLink
source tree. Message IDs, field order, payload lengths and CRC_EXTRA remain
owned by the Flight repository.

All values are informational telemetry. They do not grant control authority,
approve arming, clear a failsafe, or authorize actuator output. FMS remains the
only authority for operational decisions.

## Ground station page

The Flight Configure sidebar includes **飞控诊断** (`FlightTelemetry.qml`). It is a read-only
operations dashboard with a header, four family-gated summary tiles, and a responsive
12/6/1-column diagnostic-card grid. Visual hierarchy and state semantics are specified in
[`spec/Flight-Diagnostics-大屏设计规范.md`](../../spec/Flight-Diagnostics-大屏设计规范.md).
The page retains operation, navigation, sensor health, control, actuator, link, storage,
resource, time, event, pre-arm, RC input and build information, with a bounded recent-event history.
The Phase 2 dashboard adds a flight-state hero, numeric navigation-accuracy metrics, RC input bars gated by `rcValidAxesMask`, a 13-family freshness matrix, and bounded 1 Hz GCS-side trend samples for position/velocity/heading standard deviation and control solve time. Trend samples are observations of current Facts, not FCU-native history; stale/invalid samples create gaps, and buffers are reset when the active Vehicle or operation boot ID changes. The current 13 FCU message families do not publish aircraft roll/pitch/yaw attitude angles, so no artificial-horizon instrument is shown.
Sensor health is shown per sensor instance, communication state per RC/GCS/Companion
link instance, and resource records are keyed by task ID. The current Flight publisher
leaves `task_id` at zero and fills the deadline-miss count from the global
`RuntimeStats` snapshot; the page labels that record as a system aggregate rather than
a per-task measurement. Per-task resource reporting requires corresponding firmware
publisher support. Each telemetry card shows its own message availability and local
ground-station receive age. The page honors the link/storage/resource validity masks
and the RC valid-axis mask; it does not send commands or grant control authority.

The Configure sidebar also provides a dedicated **存储卡** page (`FlightStorage.qml`). It reads the same `FCU_STORAGE_STATUS` Facts, gates SD/NOR/free-space independently with validity bits 0/1/2, immediately hides cached values on `VehicleLinkManager.communicationLost`, continues hiding the previous sample after link recovery until a new `storageTimeBootUs` frame arrives, and treats storage data older than 5500 ms as stale. It does not infer total capacity or usage percentage. MAVLink Onboard Log list/read/erase operations are not implemented by the current Flight firmware, so the page deliberately does not load the generic log downloader or send those requests.

The **云台** page (`FlightGimbal.qml`) reuses `Vehicle.gimbalController` and the MAVLink Gimbal Manager protocol; it is not part of FCU telemetry. It displays discovered devices and live attitude, requires explicit local primary-control ownership before enabling commands, and disables takeover when another controller owns the device. Communication loss clears cached ownership and invalidates both manager-status and attitude-status receive timestamps in GimbalController; a fresh manager-status message is required after recovery to confirm ownership, and a fresh attitude-status message is required before attitude commands can be enabled again. GIMBAL_MANAGER_STATUS uses a 6500 ms monotonic receive-age limit (including the 5 s low-rate fallback plus margin), while GIMBAL_DEVICE_ATTITUDE_STATUS uses 3500 ms. Either stale stream blocks attitude commands; stale attitude values are hidden even if vehicle heartbeats continue. MockLink implements Configure parameter values 0/−1/−2/−3 and rejects non-owner attitude commands.

## Flight-map heading and magnetic compass

The map's vehicle marker uses the `heading` Fact from the flight controller's
MAVLink attitude stream. The right-hand telemetry compass uses the separate
`magneticHeading` Fact. Flight sends calibrated body-frame magnetic measurements
in the three magnetic fields of MAVLink `HIGHRES_IMU` (gauss). QGroundControl
uses recent roll and pitch to compensate for tilt and displays the angle
relative to magnetic north. Its arrow and degree label use the same value.
The arrow is hidden and the label shows a dash when the link is lost or a
valid magnetic heading is unavailable. The magnetic reading expires after
1.5 seconds without an update.

## QML access

The per-vehicle FactGroup is exposed as:

```qml
vehicle.flightTelemetry
```

The 64-bit `opBootId` is also exposed as `opBootIdHex` (16-digit,
zero-padded hexadecimal) for display. QML/JavaScript numbers cannot exactly
represent every 64-bit integer, so do not format boot IDs through numeric
conversion.

Read a value using:

```qml
vehicle.flightTelemetry.getFact("solverStatus").rawValue
vehicle.flightTelemetry.sensorHealthStatuses
vehicle.flightTelemetry.linkStatuses
vehicle.flightTelemetry.resourceStatuses
vehicle.flightTelemetry.prearmChecks
vehicle.flightTelemetry.recentEvents
```

The list properties return the latest accepted record for each instance/check,
ordered by their numeric key. Sensor, link and resource list entries also expose
`receiveAgeMs`, a per-instance monotonic ground-station receipt age; this avoids
one active sensor/link/task masking another instance that has stopped updating.
Facts are intentionally flat within this group. Each message family has an
`<family>Available` boolean and its own `<family>TimeBootUs`,
`<family>BootId`, and `<family>ProfileId` facts where present. Consumers
must check the availability flag before displaying a value. Availability means
that at least one valid message in that family has been received during the
current boot; it is not a freshness watchdog. A zero value is not a substitute
for checking validity. For periodic data, compare each family timestamp with
the latest `opTimeBootUs` (same boot); apply a UI-side age threshold only after
the corresponding publisher frequency has been defined and measured. For link
and navigation measurements, also honor their transmitted `linkAgeUs` and
`navigationAgeUs` fields. The `familyReceiveAgeMs` property separately reports
monotonic ground-station receive age for all 13 message families (`-1` means no
valid message received in the current boot). The QML page refreshes this display
twice per second. This is host-side packet receipt age, not FCU sample age.
The current publisher schedule supports a 1.0 s family freshness limit for
the 10 Hz operation/navigation/actuator/pre-arm/time families and a 5.5 s
family/per-instance limit for the 11-slot rotating diagnostic families. Sensor,
link and resource lists use per-instance ages for their timeout indication;
the family age only says that at least one instance was received recently.
These are display freshness limits, not flight-safety decisions; a delayed or
dropped frame is shown as telemetry timeout, never as an unhealthy sensor or
failed flight prerequisite. Events are asynchronous and are not subject to a
stale threshold.

The group accepts only messages from the connected vehicle's system and
autopilot component IDs. The GCS dialect currently targets FCU schema 6.0 and
QUAD_X4 profile 0x00010001. The diagnostics page labels exact 6.0 as compatible,
a different major version as incompatible, and a different minor version as
unverified; Profile is cross-checked between operation status and build info.
These labels are informational UI diagnostics only and do not authorize,
inhibit, or alter flight operations. Until build info arrives, compatibility is
unknown.

A bounded set of recently retired boot IDs is retained for the lifetime of the
Vehicle object. This prevents a delayed OPERATION_STATUS packet from a prior
boot from rolling the telemetry cache back to an old session. No ordering is
assumed for the random 64-bit boot ID.

All 13 telemetry families must carry a nonzero `profile_id`. The first
accepted message in a boot session establishes the active profile; subsequent
messages with a different profile are rejected before their timestamps or
cached values are updated. A newly accepted boot session clears that profile
baseline and establishes a new one. This prevents navigation, control, actuator
and diagnostic snapshots from different product profiles being mixed in one
Vehicle view.

For single-instance periodic families it rejects duplicate or older
`time_boot_us` samples. Sensor-health, link-status and resource-status use
independent timestamp watermarks keyed by `sensor_instance_id`,
`link_instance_id` and `task_id`; different instances may legitimately publish
at the same timestamp. Sensor IDs in the Flight ICD are 1 IMU, 2 GNSS, 3 barometer and 4 magnetometer.
Link IDs are 1 RC, 2 GCS, 3 Companion and 4 other (the first-version contract
requires `link_instance_id == link_kind`).

**Known cross-repository mismatch:** the current Flight `task_sensor.c` health
publisher enumerates its source array as IMU, MAG, BARO, GNSS and publishes
`sensor_instance_id = index + 1`. GroundControl therefore displays the raw
sensor instance ID instead of inferring a sensor name. The firmware publisher
must be aligned with the ICD before named sensor labels are restored. Resource records are bounded to 64
task IDs. It tracks one active `boot_id`; any accepted nonzero boot ID that differs
from the active, non-retired ID establishes a new epoch, regardless of which
telemetry family arrives first. This includes EVENT and BUILD_INFO frames, not
only OPERATION_STATUS. A new epoch resets family availability, per-instance
records, digest values and timestamp watermarks. The QML page gates every
displayed fact on its family availability flag, so values left in the cache from
the previous boot appear as 未上报 until a new family sample arrives.
Event messages reject older publication timestamps and exact duplicate
`(event_id, time_boot_us)` pairs while the event ID remains in the bounded
64-ID deduplication window for the current timestamp. Repeated updates to the
same event ID with a newer timestamp remain valid, and distinct event IDs may
share one publication timestamp. The separate per-boot recent-event history
also retains at most 64 accepted records. Build-info digest chunks are keyed by `digest_kind`; duplicate chunks
at the same publication timestamp are rejected independently, so all four
hashes can be retained even when they share one snapshot timestamp. All chunks
in a snapshot must agree on profile, product/port revision, schema and source
commit. Mixed metadata is rejected. A newer snapshot timestamp clears every
old digest and source-commit value before accepting the new snapshot, preventing
hashes from different builds being mixed. Reserved enum values, navigation
capability bits outside 0..7, actuator channel mask bits outside 0..3 and
invalid boolean/validity-mask ranges are rejected rather than interpreted as healthy.

## Automated verification

`FlightTelemetryDispatchTest` is an Integration/Vehicle test fixture. It uses
`MockLink::respondWithMavlinkMessage()` to serialize FCU frames onto the mock
link, then relies on the normal `bytesReceived` → MAVLink parser →
`MAVLinkProtocol::messageReceived` → `Vehicle::_mavlinkMessageReceived` →
per-vehicle FactGroup path. These tests do not call
`FlightTelemetryFactGroup::handleMessage()` directly.

The fixture verifies:

- All 13 FCU message families reach the per-Vehicle FactGroup through the
  serialized MAVLink wire parser.
- A corrupted MAVLink checksum is rejected before Vehicle dispatch.
- Wrong system/component IDs, reserved enum values and out-of-order samples do
  not overwrite the last accepted telemetry.
- Two simultaneously connected generic FCUs retain independent telemetry caches.
- Disconnect/reconnect creates a fresh Vehicle telemetry state before new
  samples are accepted.
- Seeded MockLink fault schedules cover drop, delay, reorder, duplicate,
  disconnect-buffer-drop and reconnect/new-epoch delivery.
- FCU_EVENT regressions verify duplicate suppression, the bounded 64-ID
  current-timestamp deduplication window, the 64-record per-boot history and
  EVENT-first boot-epoch activation with delayed retired-boot rejection.
- FCU_BUILD_INFO regressions verify shuffled chunks, duplicate rejection,
  missing digest chunks, same-timestamp mixed-metadata rejection and
  BUILD_INFO-first boot-epoch activation when a new boot reuses a timestamp.

The unit fixture also pins the generated dialect's message IDs, payload
lengths and CRC_EXTRA values with compile-time assertions.

Run the focused tests from a configured Debug build with:

```sh
ctest --test-dir build -R 'Flight(FirmwarePlugin|TelemetryDispatch)Test' --output-on-failure
```

These are host-side protocol/dispatch tests. They do not replace UDP SIL
interoperability, packet-loss testing against a running Flight firmware build,
or H723 hardware validation. A passing host test must never be presented as
evidence that real-flight safety prerequisites have been met.

## Message coverage

| ID | Message | Availability fact | Main fields |
|---:|---|---|---|
| 43000 | `FCU_OPERATION_STATUS` | `operationAvailable` | arm/mode/authority/failsafe/mission; authority/directive/permit epochs |
| 43001 | `FCU_NAV_STATUS` | `navigationAvailable` | state/origin, capabilities, position/velocity/heading accuracy, age |
| 43002 | `FCU_SENSOR_HEALTH` | `sensorHealthAvailable` | sensor/policy IDs, health/action, reason, gap/reject counts |
| 43003 | `FCU_CONTROL_STATUS` | `controlAvailable` | control/reference IDs, DOF masks, solve time/status, reason |
| 43004 | `FCU_ACTUATOR_STATUS` | `actuatorAvailable` | control/permit epochs, availability/saturation masks, policy, feedback |
| 43005 | `FCU_LINK_STATUS` | `linkAvailable` | link kind/state, validity, loss, RSSI/LQ, age, reason |
| 43006 | `FCU_STORAGE_STATUS` | `storageAvailable` | validity, settings generation, event/log drops, free space, SD/NOR |
| 43007 | `FCU_RESOURCE_STATUS` | `resourceAvailable` | validity, task, WCET, stack, deadline misses, AXI, CPU |
| 43008 | `FCU_TIME_STATUS` | `timeAvailable` | time/source epochs, UTC, uncertainty, quality, discipline, validity |
| 43009 | `FCU_EVENT` | `eventAvailable` | event/source IDs, severity, reason, authority/directive/permit epochs |
| 43010 | `FCU_PREARM_STATUS` | `prearmAvailable` | check ID/state, mode mask, evidence time, reason, recovery |
| 43011 | `FCU_RC_INPUT_STATUS` | `rcInputAvailable` | axis mask/values, sample age, receiver failsafe, link state |
| 43012 | `FCU_BUILD_INFO` | `buildInfoAvailable` | product/port/schema revisions, digest type/hash, source commit |

## Fixed enum meanings

The values below follow the Flight ICD and safety contract. Unknown/reserved
values should be displayed as unknown, not silently mapped to healthy.

- Arm state: 0 DISARMED, 1 ARMING, 2 ARMED, 3 DISARMING.
- Flight mode: 0 NONE, 1 MANUAL_RATE, 2 MANUAL_ATTITUDE, 3 ALT_HOLD,
  4 POS_HOLD, 5 AUTO_MISSION, 6 AUTO_RETURN, 7 AUTO_LAND, 8 EMERGENCY_LAND.
- Authority: 0 NONE, 1 PILOT, 2 MISSION, 3 GCS_SUPERVISED.
- Failsafe level: 0 NORMAL, 1 DEGRADED, 2 ACTION_REQUIRED, 3 TERMINAL.
- Mission state: 0 IDLE, 1 LOADED, 2 RUNNING, 3 PAUSED, 4 ABORTED, 5 COMPLETED.

- Sensor health state: 0 UNKNOWN, 1 INITIALIZING, 2 HEALTHY, 3 SUSPECT,
  4 DEGRADED, 5 QUARANTINED, 6 FAILED, 7 RECOVERY_PROBATION.
- Solver status: 0 NOT_RUN, 1 SOLVED, 2 SOLVED_INACCURATE, 3 MAX_ITER,
  4 PRIMAL_INFEASIBLE, 5 DUAL_INFEASIBLE, 6 NUMERICAL_FAILURE,
  7 DEADLINE_EXCEEDED, 8 INVALID_INPUT.
- Link state: 0 UNKNOWN, 1 INITIALIZING, 2 HEALTHY, 3 DEGRADED, 4 LOST,
  5 RECOVERING. Link kind: 1 RC, 2 GCS, 3 COMPANION, 4 OTHER.
- Storage state: 0 UNKNOWN, 1 READY, 2 DEGRADED, 3 UNAVAILABLE.
- Time quality: 0 LOCAL_ONLY, 1 ACQUIRING, 2 LOCKED, 3 HOLDOVER,
  4 DEGRADED, 5 INVALID. Local timebase discipline uses the same 0..5
  ordering: NOMINAL, ACQUIRING, LOCKED, HOLDOVER, DEGRADED, INVALID.
- Event severity: 0 INFO, 1 WARNING, 2 ERROR, 3 CRITICAL. Reason namespace:
  0 common, 1 Guidance, 2 Control, 3 SensorConsistency. Reason-code labels follow
  the Flight ICD: common codes 0–25, Guidance 0x0601–0x060F, Control
  0x0701–0x0705, and SensorConsistency 0–8. The UI displays unknown numeric
  codes as unknown rather than guessing their meaning.
- Pre-arm check state: 0 UNKNOWN, 1 PASS, 2 FAIL, 3 WARNING. Check IDs are
  fixed 0..14; bit positions in masks equal the check ID. Check epochs start at
  1; epoch 0 is reserved and rejected.
- Build digest kind: 0 FIRMWARE, 1 CORE_PARAMETERS, 2 PROFILE, 3 ABI.
  Each digest is a complete 32-byte SHA-256 represented as 64 lowercase hex
  characters. Source commit is 20 bytes represented as 40 hex characters
  only when `sourceCommitValid` is true.

## Validity masks

The raw mask is always exposed; consumers must gate individual measurements
with the corresponding bit rather than interpreting a zero as a valid value.

- Link validity: bit 8 RSSI valid, bit 9 link-quality valid, bit 10 packet-loss
  valid (same definitions as `ContractHeader.validity_flags`).
- Storage validity: bit 0 SD, bit 1 NOR, bit 2 free-space value.
- Resource validity: bit 0 WCET, bit 1 stack, bit 2 CPU, bit 3 AXI.
- RC valid axes: bit 0 roll, bit 1 pitch, bit 2 yaw, bit 3 throttle. Valid
  roll/pitch/yaw values must be finite and in [-1, 1]; throttle must be finite
  and in [0, 1].
- Control DOF masks: bit 0 total thrust, bit 1 roll torque, bit 2 pitch torque,
  bit 3 yaw torque.
- Navigation capability bits mirror Flight `NavigationCapability.capability_mask`: bit 2 HEADING, bit 3 HORIZONTAL_POSITION, bit 5 HORIZONTAL_VELOCITY, bit 6 VERTICAL_VELOCITY. Do not infer position/velocity capability from numeric accuracy fields alone.
- `FCU_NAV_STATUS.position_std_m` is the horizontal-position standard deviation and requires bit 3; `velocity_std_mps` is displayed only when both bits 5 and 6 are set; `heading_std_rad` requires bit 2. A fresh navigation message with a missing capability bit is still a fresh family message, but the affected metric is unavailable and its GCS trend sample must be a gap.

## Deliberate limitations

- The Flight runtime publisher is implemented in
  `applications/tasks/communication/task_gcs.c`. `publish_flight_status()`
  runs every 100 ms and publishes operation, navigation, actuator and pre-arm
  status at 10 Hz; time status is also 10 Hz when both time services are
  available. One rotating diagnostic is added per status cycle. With the
  release ABI lock enabled, its 11 slots cover four sensor instances, control,
  RC input, two link instances, resource, storage and build info; each slot is
  therefore nominally published every 1.1 s. `FCU_EVENT` is event-driven.
  The transmit queue can drop frames under load, so the GCS uses freshness
  margins rather than assuming every scheduled frame arrives. Do not interpret
  silence or default zero values as healthy measurements.
- Current publisher coverage is intentionally conservative: pre-arm reports
  actuator readiness (check ID 5); build info reports the ABI digest (kind 3)
  when the release ABI lock is enabled; link state/age and storage/resource
  measurements without source evidence leave their validity bits clear. The
  GCS preserves these states and must show unavailable/unknown rather than
  interpreting zero as a healthy measurement.
- `FCU_EVENT` exposes the latest event plus a per-boot, bounded history of the
  most recent 64 accepted records. The UI displays the latest eight. Exact
  duplicate event IDs at the same publication timestamp are suppressed;
  repeated updates with a newer timestamp remain visible. Acknowledgement and
  persistent cross-session history require a separate protocol/storage design.
- `FCU_PREARM_STATUS` carries one check per message. The ground station
  aggregates the latest result for each check ID within `check_epoch`, permits
  distinct check IDs to share one publication timestamp, and rejects duplicate
  or older samples per check ID. It clears the set on a newer epoch or FCU reboot
  and rejects delayed older epochs. The current firmware publisher reports only
  the actuator-readiness check (ID 5); the UI is ready to display additional
  checks when the publisher emits them.
- Sensor/link/resource records are retained per instance. Resource records
  have a fixed 64-ID cache limit; additional unseen task IDs are ignored until
  the next FCU boot rather than allowing unbounded ground-station memory growth.
  In the current Flight publisher, resource ID 0 represents the global runtime
  statistics snapshot (only deadline misses are populated); nonzero per-task
  records are not yet published.
- `FCU_BUILD_INFO` exposes each digest chunk separately. A release-verification
  workflow must compare these values with a trusted build manifest; a telemetry
  hash alone is not a signature or proof of provenance.
- The group exposes numeric enum values and raw masks. Human-readable labels
  and dashboard severity styling belong in the QML presentation layer.
- The group does not issue commands or modify any Flight state.

## Big-screen console data mapping (2026-12-10)

The current dashboard is `src/FlightBigScreen/` (five pages across two modules, 1672 x 941
design canvas). Older pages `FlightTelemetry.qml`, `FlightSensors.qml`,
`FlightRadio.qml`, `FlightStorage.qml`, `FlightGimbal.qml` and the old diagnostics
specification are retired; they are kept in Git history only.

Every dynamic value on the console is bound to one of these sources:

| Console area | Source |
| --- | --- |
| Flight mode and battery percentage in the header | Standard MAVLink via Vehicle and battery Facts |
| GPS fix/satellites/HDOP | `GPS_RAW_INT` / `GPS_STATUS` via Vehicle GPS Facts |
| Receiver link | Fresh RC entries in `FCU_LINK_STATUS.linkStatuses`. Bits 8/9/10 gate RSSI, link quality and loss |
| Calibration cards | `FlightSensorsComponent` session state, downloaded `CAL_*` Facts and fresh `FCU_SENSOR_METRICS`. Each derived reading requires its validity bit |
| Sensor sampling diagnostics | Fresh `FCU_SENSOR_HEALTH`: instance 1 for IMU (gyro and accelerometer), 2 for magnetometer and 3 for barometer. Counters represent isolation events and rejected samples since boot |
| RC monitor / channel binding | `RC_CHANNELS` via `FlightRadioComponent.rcMonitor`; binding/reverse/mode channel from `firmwareParameters` (`RC_MODE_CH`, `RC_AUX_6..16`, `RC_REV_1..4`) |
| Mode mapping | `firmwareParameters.RC_MODE_1..6` with firmware PWM thresholds and the fresh FCU operation mode code |
| Safety and pre-arm | `SAF_*` Facts, recently reported `prearmChecks`, and separately freshness-gated control and actuator status |
| Parameter center | `ParameterEditorController` over the firmware parameter protocol (49 exposed tuning entries) |

`FlightTelemetryFactGroup.firmwareParameters` is a read-only `QVariantMap` mirror of the
firmware parameter Facts registered for the active vehicle (prefixes `RC_`, `CAL_`,
`VEH_` and `SAF_`). It is populated from `ParameterManager` and emits
`firmwareParametersChanged` on every mirrored Fact change. The console never writes
through this channel; configuration writes remain the Parameter Center workflow.

The console omits controls and indicators with no data source or implemented
action, such as storage usage, radio response curves and safety presets. Optional
hardware readings and supported measurements are shown when fresh and valid. The
current firmware publishes pre-arm blockers and transitions to unknown. A missing
check stays unknown.

The Host SIL at `D:\STM32Project\Flight\work\ground-sil-20261205` relays only the real
firmware `FCU_*` frames; its standard MAVLink traffic is synthesized from the same
firmware runtime snapshots by `ground_station.c` (including a latched SIL launch
home), so a screenshot of the live console demonstrates firmware-driven values for
the FCU families and simulated standard telemetry, not H723 hardware evidence.

## Flight actions and plan synchronization

The Flight plugin enables remote arm/disarm and guided actions for an identified
Host SIL or a native Flight link with confirmed MAVLink signing and mission
capabilities. Native Flight publishes the FMS landed state via `EXTENDED_SYS_STATE`
and the committed mission progress via `MISSION_CURRENT` and `MISSION_ITEM_REACHED`.
The Fly view uses the reported loaded, running and paused states to select mission
actions. The Host SIL takeoff phase is displayed as `Takeoff`.

In Fly View, map following is enabled by default. Dragging or zooming suspends
automatic centering for 10 seconds after the gesture. Mission downloads leave
the viewport in place while the map follows the active vehicle or it is flying.
Flight uses fused global position while fresh and falls back to a valid 3D GNSS
fix after a two-second interruption. The map holds its last center if neither
position stream stays current.

On a disarmed vehicle, the explicit clear action removes the onboard plan. Native
signed Flight exposes the mission, fence and rally-point types independently, and
uploading a plan with an empty layer leaves that layer on the vehicle. An uploaded
fence adds limits to the board configuration. Rally points are available for plan
transfer, while automatic return continues to use the vehicle's Home.
