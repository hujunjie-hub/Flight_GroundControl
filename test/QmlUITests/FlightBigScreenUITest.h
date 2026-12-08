#pragma once

#include "VehicleConfigUITestBase.h"

/// Integration coverage for the Flight big-screen console.
///
/// Verifies that a Flight vehicle's Configure view is replaced by
/// `FlightBigScreen.qml`, that the 1672x941 design canvas and the five module
/// navigation entries exist, and that every one of the eleven pages loads with
/// its documented objectName. This replaces the retired per-page tests that
/// targeted the removed `FlightTelemetry.qml` / `FlightRadio.qml` /
/// `FlightSensors.qml` / `FlightStorage.qml` / `FlightGimbal.qml` pages.
class FlightBigScreenUITest : public VehicleConfigUITestBase
{
    Q_OBJECT

private slots:
    void _testConsoleShellAndAllPages();
    void _testBrandReturnsToOverview();
    void _testModesPageConfigurationStaging();

private:
    /// Filters the metadata-fetch warning emitted by the generic MockLink setup.
    void _ignoreKnownMockLinkWarnings();
};
