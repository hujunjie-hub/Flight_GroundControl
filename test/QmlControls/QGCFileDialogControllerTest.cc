#include "QGCFileDialogControllerTest.h"

#include <QtCore/QDir>
#include <QtCore/QFile>
#include <QtCore/QRegularExpression>
#include <QtCore/QTemporaryDir>

#include "QGCFileDialogController.h"

UT_REGISTER_TEST(QGCFileDialogControllerTest, TestLabel::Unit)

void QGCFileDialogControllerTest::_readWriteTextFile()
{
    QTemporaryDir tempDir;
    QVERIFY(tempDir.isValid());
    const QString filename = tempDir.filePath(QStringLiteral("modes.json"));
    const QString text = QStringLiteral("{\n  \"modeChannel\": 5,\n  \"modes\": [2, 2, 3, 3, 4, 4]\n}\n");

    QVERIFY(QGCFileDialogController::writeTextFile(filename, text));
    QCOMPARE(QGCFileDialogController::readTextFile(filename), text);
}

void QGCFileDialogControllerTest::_writeCreatesParentFolder()
{
    QTemporaryDir tempDir;
    QVERIFY(tempDir.isValid());
    const QString filename = tempDir.filePath(QStringLiteral("nested/scheme/modes.json"));

    QVERIFY(QGCFileDialogController::writeTextFile(filename, QStringLiteral("{}")));
    QVERIFY(QFile::exists(filename));
}

void QGCFileDialogControllerTest::_readMissingFileReturnsEmpty()
{
    QTemporaryDir tempDir;
    QVERIFY(tempDir.isValid());
    expectLogMessage("QMLControls.QGCFileDialogController", QtWarningMsg,
                     QRegularExpression(QStringLiteral("readTextFile failed")));
    QCOMPARE(QGCFileDialogController::readTextFile(tempDir.filePath(QStringLiteral("missing.json"))), QString());
    verifyExpectedLogMessage();
}
