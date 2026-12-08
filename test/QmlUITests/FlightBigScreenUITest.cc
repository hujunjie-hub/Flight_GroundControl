#include "FlightBigScreenUITest.h"

#include <QtCore/QFile>
#include <QtCore/QList>
#include <QtCore/QMetaObject>
#include <QtCore/QPair>
#include <QtCore/QPointer>
#include <QtCore/QRectF>
#include <QtCore/QRegularExpression>
#include <QtCore/QTemporaryDir>
#include <QtCore/QVariantList>
#include <QtGui/QTransform>
#include <QtQuick/QQuickItem>
#include <QtQuick/QQuickWindow>
#include <QtTest/QTest>

#include "MockLink.h"
#include "Vehicle.h"

UT_REGISTER_TEST(FlightBigScreenUITest, TestLabel::Integration)

namespace {

constexpr const char* kBigScreenRoot = "flightBigScreen_root";
constexpr const char* kBigScreenCanvas = "flightBigScreen_canvas";

/// Drive the shell page index directly. The reference design hides the module tab
/// row on the sensor-calibration page (it shows the page-title row instead), so an
/// operator reaches the other preparation pages through the page switcher popup;
/// driving the property keeps this smoke test free of pixel-dependent clicks.
bool selectPage(QQuickItem* shell, int index)
{
    if (!shell) {
        return false;
    }
    shell->setProperty("pageIndex", index);
    // Wait on the condition itself, never on a fixed delay.
    return QTest::qWaitFor([shell, index] { return shell->property("pageIndex").toInt() == index; },
                           TestTimeout::shortMs());
}

/// All console pages share one fixed grid: a 1440 px wide page area to the right of the
/// persistent side navigation. Every visible direct child of a page (its cards and bars)
/// must stay inside the page, so a card that overflows the page area and gets clipped
/// is caught as a layout defect instead of shipping unnoticed. Returns an empty string
/// when the page is on the grid, otherwise a description of the first violation.
QString gridViolation(QQuickItem* page)
{
    if (!page) {
        return QStringLiteral("page item is missing");
    }
    if (!qFuzzyCompare(page->width(), 1440.0)) {
        return QStringLiteral("page width is %1 px, expected 1440 px").arg(page->width());
    }
    const QRectF pageRect(0.0, 0.0, page->width(), page->height());
    const QList<QQuickItem*> children = page->childItems();
    for (QQuickItem* const child : children) {
        if (!child->isVisible() || (child->width() <= 0.0 && child->height() <= 0.0)) {
            continue;
        }
        const QRectF childRect(child->position(), child->size());
        if (!pageRect.contains(childRect)) {
            return QStringLiteral("%1 '%2' at (%3, %4) %5 x %6 lies outside the %7 x %8 page")
                .arg(QString::fromLatin1(child->metaObject()->className()), child->objectName())
                .arg(childRect.x())
                .arg(childRect.y())
                .arg(childRect.width())
                .arg(childRect.height())
                .arg(page->width())
                .arg(page->height());
        }
    }
    return QString();
}

}  // namespace

void FlightBigScreenUITest::_ignoreKnownMockLinkWarnings()
{
    ignoreLogMessage("ComponentInformation.RequestMetaDataTypeStateMachine", QtWarningMsg,
                     QRegularExpression(QStringLiteral(
                         "COMP_METADATA_TYPE_GENERAL : failed to load metadata \\(primary and fallback\\)")));
}

void FlightBigScreenUITest::_testConsoleShellAndAllPages()
{
    _ignoreKnownMockLinkWarnings();

    runWithMockLink(
        []() { return MockLink::startGenericMockLink(); },
        [this](QPointer<MockLink> mockLink, Vehicle* vehicle) {
            QVERIFY(mockLink);
            QVERIFY(vehicle);

            QVERIFY2(clickToolSelectDropdownButton(QStringLiteral("toolbar_viewConfigure")),
                     "Failed to open the Configure view for the Flight vehicle");
            QTest::qWait(_viewDelay);

            QQuickItem* const root = findVisibleItem(_rootItem, QString::fromLatin1(kBigScreenRoot), 5000);
            QVERIFY2(root, "Flight big-screen console did not load for a Flight vehicle");

            // The legacy QGC configure view must not be instantiated for Flight vehicles.
            QVERIFY2(!findItem(_rootItem, QStringLiteral("vehicleConfig_root")),
                     "Legacy VehicleConfigView was loaded for a Flight vehicle");

            QQuickItem* const canvas = findVisibleItem(_rootItem, QString::fromLatin1(kBigScreenCanvas), 3000);
            QVERIFY2(canvas, "Big-screen design canvas missing");

            // The design canvas is fixed at 1672 x 941; the window aspect is absorbed by
            // the bounded fill scale below, not by re-flowing every page.
            QCOMPARE(canvas->width(), 1672.0);
            QCOMPARE(canvas->height(), 941.0);

            // Like the Fly-view map, the console uses the whole window: a 16:10 viewport
            // is absorbed by extra page height (uniform scale), taller aspects allow a
            // bounded stretch, and only extreme aspects fall back to letterboxing.
            const QTransform sceneTransform = canvas->itemTransform(nullptr, nullptr);
            const qreal scaleX = sceneTransform.m11();
            const qreal scaleY = sceneTransform.m22();
            QVERIFY2(scaleX > 0.0 && scaleY > 0.0, "Canvas has a non-positive scale");
            const qreal stretch = qMax(scaleX / scaleY, scaleY / scaleX);
            QVERIFY2(stretch <= 1.25 + 0.001,
                     qPrintable(QStringLiteral("Canvas stretch %1 exceeds the 25%% limit (x %2, y %3)")
                                    .arg(stretch)
                                    .arg(scaleX)
                                    .arg(scaleY)));

            const QRectF canvasSceneRect = canvas->mapRectToScene(QRectF(0.0, 0.0, canvas->width(), canvas->height()));
            const QRectF windowRect(0.0, 0.0, _window->width(), _window->height());
            const bool fillsWindow = canvasSceneRect.width() >= windowRect.width() - 2.0 &&
                                     canvasSceneRect.height() >= windowRect.height() - 2.0;
            QVERIFY2(fillsWindow || qFuzzyCompare(scaleX, scaleY),
                     qPrintable(QStringLiteral("Canvas %1 x %2 does not fill the %3 x %4 window and is not uniform")
                                    .arg(canvasSceneRect.width())
                                    .arg(canvasSceneRect.height())
                                    .arg(windowRect.width())
                                    .arg(windowRect.height())));

            // The scaled canvas stays inside the window: no row of cards is cut off.
            QVERIFY2(windowRect.contains(canvasSceneRect.adjusted(1.0, 1.0, -1.0, -1.0)),
                     qPrintable(QStringLiteral("Canvas rect %1 x %2 at (%3, %4) leaves the %5 x %6 window")
                                    .arg(canvasSceneRect.width())
                                    .arg(canvasSceneRect.height())
                                    .arg(canvasSceneRect.x())
                                    .arg(canvasSceneRect.y())
                                    .arg(windowRect.width())
                                    .arg(windowRect.height())));

            // A page is healthy when it loaded, is 1440 px wide and keeps every direct
            // child (cards, bars) inside the page area. A freshly loaded page needs a
            // moment for its bindings to settle, so the grid is polled for a short while;
            // `issue` carries the last violation so a failure names the offending item.
            QString issue;
            const auto pageOnGrid = [this, &issue](const QString& objectName) -> bool {
                QQuickItem* const page = findVisibleItem(_rootItem, objectName, 5000);
                if (!page) {
                    issue = QStringLiteral("%1 did not load").arg(objectName);
                    return false;
                }
                return QTest::qWaitFor([&issue, page] { return (issue = gridViolation(page)).isEmpty(); },
                                       TestTimeout::shortMs());
            };

            // Overview module is the landing page and shows the side navigation.
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_overviewPage")), qPrintable(issue));
            for (const char* navKey : {"overview", "prepare", "device", "parameters"}) {
                const QString navName = QStringLiteral("flightBigScreen_nav_%1").arg(QString::fromLatin1(navKey));
                QVERIFY2(findVisibleItem(_rootItem, navName, 3000),
                         qPrintable(QStringLiteral("Side navigation entry missing: %1").arg(navName)));
            }

            // 飞行准备: sensor calibration is the landing page; the remaining three
            // preparation pages load from the module page index.
            QVERIFY(clickButton(QStringLiteral("flightBigScreen_nav_prepare")));
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_sensorsPage")), qPrintable(issue));

            // Every sensor variant keeps its illustration contained inside the
            // centre column: the hero image is centred in the stage with a margin
            // on every side, so the vehicle is shown whole instead of being
            // clipped by the panel edges.
            QQuickItem* const sensorsPage = findVisibleItem(_rootItem, QStringLiteral("bigScreen_sensorsPage"), 3000);
            QVERIFY(sensorsPage);
            const QList<QPair<const char*, int>> heroVariants = {{"gyro", 0}, {"accel", 1}, {"mag", 2}, {"baro", 3}};
            for (const QPair<const char*, int>& hero : heroVariants) {
                const QString heroTag = QString::fromLatin1(hero.first);
                sensorsPage->setProperty("sensorIndex", hero.second);
                const QString stageName = QStringLiteral("bigScreen_sensorHeroStage_%1").arg(heroTag);
                QQuickItem* const stage = findVisibleItem(_rootItem, stageName, 3000);
                QVERIFY2(stage, qPrintable(QStringLiteral("%1 is missing").arg(stageName)));
                const QRectF stageRect =
                    stage->mapRectToItem(sensorsPage, QRectF(0.0, 0.0, stage->width(), stage->height()));
                QVERIFY2(stageRect.width() >= 520.0,
                         qPrintable(QStringLiteral("%1 is only %2 px wide, the hero does not fill the column")
                                        .arg(stageName)
                                        .arg(stageRect.width())));

                const QString imageName = stageName + QStringLiteral("_image");
                QQuickItem* const image = findVisibleItem(_rootItem, imageName, 3000);
                QVERIFY2(image, qPrintable(QStringLiteral("%1 is missing").arg(imageName)));
                const QRectF imageRect =
                    image->mapRectToItem(sensorsPage, QRectF(0.0, 0.0, image->width(), image->height()));
                QVERIFY2(stageRect.contains(imageRect),
                         qPrintable(QStringLiteral("%1 at (%2, %3) %4 x %5 leaves the %6 x %7 stage")
                                        .arg(imageName)
                                        .arg(imageRect.x())
                                        .arg(imageRect.y())
                                        .arg(imageRect.width())
                                        .arg(imageRect.height())
                                        .arg(stageRect.width())
                                        .arg(stageRect.height())));
                QVERIFY2(imageRect.width() <= stageRect.width() - 40.0,
                         qPrintable(QStringLiteral("%1 is %2 px wide, wider than the padded %3 px stage")
                                        .arg(imageName)
                                        .arg(imageRect.width())
                                        .arg(stageRect.width())));
                QVERIFY2(qAbs(imageRect.center().x() - stageRect.center().x()) <= 1.0,
                         qPrintable(QStringLiteral("%1 is not horizontally centred in %2")
                                        .arg(imageName)
                                        .arg(stageName)));
            }
            sensorsPage->setProperty("sensorIndex", 0);

            QVERIFY(selectPage(root, 1));
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_radioPage")), qPrintable(issue));
            QVERIFY(selectPage(root, 2));
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_modesPage")), qPrintable(issue));
            QVERIFY(selectPage(root, 3));
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_safetyPage")), qPrintable(issue));

            // The brand lockup always returns to the overview.
            QVERIFY(clickButton(QStringLiteral("flightBigScreen_brand")));
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_overviewPage")), qPrintable(issue));

            QVERIFY(clickButton(QStringLiteral("flightBigScreen_nav_device")));
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_devicePage")), qPrintable(issue));

            QVERIFY(clickButton(QStringLiteral("flightBigScreen_nav_overview")));
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_overviewPage")), qPrintable(issue));

            // The maintenance section was reduced to the parameter center page only.
            QVERIFY(clickButton(QStringLiteral("flightBigScreen_nav_parameters")));
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_parametersPage")), qPrintable(issue));

            // The side navigation is persistent: it stays available on every module, so the
            // operator moves on directly instead of going back through the brand lockup.
            QVERIFY2(findVisibleItem(_rootItem, QStringLiteral("flightBigScreen_nav_overview"), 3000),
                     "Side navigation is not available on the parameter center page");
            QVERIFY(clickButton(QStringLiteral("flightBigScreen_nav_overview")));
            QVERIFY2(pageOnGrid(QStringLiteral("bigScreen_overviewPage")), qPrintable(issue));

            // Escape returns to the Fly view through FlightConsoleBridge (the reference
            // artwork has no exit button).
            QTest::keyClick(static_cast<QWindow*>(_window), Qt::Key_Escape);
            QTRY_VERIFY_WITH_TIMEOUT(!findVisibleItem(_rootItem, QString::fromLatin1(kBigScreenRoot), 500), 3000);
            QVERIFY(findVisibleItem(_rootItem, QStringLiteral("mainView_fly"), 3000));
        });
}

void FlightBigScreenUITest::_testBrandReturnsToOverview()
{
    _ignoreKnownMockLinkWarnings();

    runWithMockLink([]() { return MockLink::startGenericMockLink(); },
                    [this](QPointer<MockLink> mockLink, Vehicle* vehicle) {
                        QVERIFY(mockLink);
                        QVERIFY(vehicle);

                        QVERIFY(clickToolSelectDropdownButton(QStringLiteral("toolbar_viewConfigure")));
                        QTest::qWait(_viewDelay);
                        QVERIFY(findVisibleItem(_rootItem, QString::fromLatin1(kBigScreenRoot), 5000));
                        QVERIFY(findVisibleItem(_rootItem, QStringLiteral("bigScreen_overviewPage"), 5000));

                        // The side navigation is persistent and stays visible on every module; the
                        // brand lockup remains a second, always-available way back to the overview.
                        QVERIFY(clickButton(QStringLiteral("flightBigScreen_nav_parameters")));
                        QVERIFY(findVisibleItem(_rootItem, QStringLiteral("bigScreen_parametersPage"), 5000));
                        QVERIFY(findVisibleItem(_rootItem, QStringLiteral("flightBigScreen_nav_prepare"), 3000));
                        QVERIFY(clickButton(QStringLiteral("flightBigScreen_brand")));
                        QVERIFY(findVisibleItem(_rootItem, QStringLiteral("bigScreen_overviewPage"), 5000));
                    });
}

void FlightBigScreenUITest::_testModesPageConfigurationStaging()
{
    _ignoreKnownMockLinkWarnings();

    runWithMockLink([]() { return MockLink::startGenericMockLink(); },
                    [this](QPointer<MockLink> mockLink, Vehicle* vehicle) {
                        QVERIFY(mockLink);
                        QVERIFY(vehicle);

                        QVERIFY(clickToolSelectDropdownButton(QStringLiteral("toolbar_viewConfigure")));
                        QQuickItem* const root =
                            findVisibleItem(_rootItem, QStringLiteral("flightBigScreen_root"), 5000);
                        QVERIFY(root);
                        QVERIFY(clickButton(QStringLiteral("flightBigScreen_nav_prepare")));
                        QVERIFY(selectPage(root, 2));
                        QQuickItem* const page =
                            findVisibleItem(_rootItem, QStringLiteral("bigScreen_modesPage"), 5000);
                        QVERIFY(page);

                        const auto modesEqual = [](const QVariant& value, const QVariantList& expected) {
                            const QVariantList actual = value.toList();
                            if (actual.size() != expected.size()) {
                                return false;
                            }
                            for (int index = 0; index < actual.size(); ++index) {
                                if (actual[index].toInt() != expected[index].toInt()) {
                                    return false;
                                }
                            }
                            return true;
                        };

                        // Presets only stage values; nothing is written to the vehicle.
                        QVERIFY(clickButton(QStringLiteral("bigScreen_modesSchemeThree")));
                        QCOMPARE(page->property("_activeScheme").toString(), QStringLiteral("three"));
                        QVERIFY(modesEqual(page->property("_stagedModes"), {2, 2, 3, 3, 4, 4}));

                        // Swapping slots returns the page to the custom scheme.
                        QVERIFY(QMetaObject::invokeMethod(page, "_swapStagedModes",
                                                          Q_ARG(QVariant, 0), Q_ARG(QVariant, 5)));
                        QCOMPARE(page->property("_activeScheme").toString(), QStringLiteral("custom"));
                        QVERIFY(modesEqual(page->property("_stagedModes"), {4, 2, 3, 3, 4, 2}));

                        // Channel selection drives the enable switch state.
                        QVERIFY(QMetaObject::invokeMethod(page, "_setStagedChannel", Q_ARG(QVariant, 7)));
                        QCOMPARE(page->property("_stagedChannel").toInt(), 7);
                        QQuickItem* const enableSwitch =
                            findVisibleItem(_rootItem, QStringLiteral("bigScreen_modesEnableSwitch"), 3000);
                        QVERIFY(enableSwitch);
                        QTRY_COMPARE(enableSwitch->property("checked").toBool(), true);

                        // Export the staged scheme, reset, then import it back.
                        QTemporaryDir tempDir;
                        QVERIFY(tempDir.isValid());
                        const QString schemeFile = tempDir.filePath(QStringLiteral("modes-scheme.json"));
                        QVERIFY(QMetaObject::invokeMethod(page, "_exportScheme", Q_ARG(QVariant, schemeFile)));
                        QVERIFY(QFile::exists(schemeFile));

                        QVERIFY(clickButton(QStringLiteral("bigScreen_modesResetDefaults")));
                        QCOMPARE(page->property("_stagedChannel").toInt(), 0);
                        QVERIFY(modesEqual(page->property("_stagedModes"), {0, 0, 0, 0, 0, 0}));

                        // Interval rows can be added and deleted while the six-slot
                        // firmware mapping stays well-formed.
                        QCOMPARE(page->property("_planRowCount").toInt(), 6);
                        QVERIFY(QMetaObject::invokeMethod(page, "_addIntervalRow"));
                        QCOMPARE(page->property("_planRowCount").toInt(), 7);
                        QCOMPARE(page->property("_stagedModes").toList().size(), 6);
                        QVERIFY(QMetaObject::invokeMethod(page, "_removeIntervalRow", Q_ARG(QVariant, 0)));
                        QCOMPARE(page->property("_planRowCount").toInt(), 6);
                        QCOMPARE(page->property("_stagedModes").toList().size(), 6);

                        QVERIFY(QMetaObject::invokeMethod(page, "_importScheme", Q_ARG(QVariant, schemeFile)));
                        QCOMPARE(page->property("_stagedChannel").toInt(), 7);
                        QVERIFY(modesEqual(page->property("_stagedModes"), {4, 2, 3, 3, 4, 2}));

                        // The generic MockLink exposes no RC_MODE_* parameters, so the guarded
                        // apply path stays locked instead of pretending to write.
                        QCOMPARE(page->property("_canWrite").toBool(), false);
                    });
}
