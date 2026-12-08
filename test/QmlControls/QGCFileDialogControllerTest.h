#pragma once

#include <QtCore/QObject>

#include "UnitTest.h"

class QGCFileDialogControllerTest : public UnitTest
{
    Q_OBJECT

private slots:
    void _readWriteTextFile();
    void _writeCreatesParentFolder();
    void _readMissingFileReturnsEmpty();
};
