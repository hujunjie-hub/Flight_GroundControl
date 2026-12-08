#include "FlightFirmwareInstaller.h"

#include <QtCore/QDateTime>
#include <QtCore/QFile>
#include <QtCore/QFileInfo>
#include <QtCore/QRegularExpression>
#include <QtCore/QStandardPaths>
#include <QtCore/QtEndian>

namespace {

constexpr int kMaxStatusTextLength = 240;

/// True when the line is only the textual progress bar STM32CubeProgrammer renders while
/// downloading, for example "[=================]  42%". Such lines make a poor status text.
bool isProgressDecoration(const QString &line)
{
    static const QRegularExpression decoration(QStringLiteral(R"(^[\s\[\]=<>#*.\-0-9%]*$)"));
    return decoration.match(line).hasMatch();
}

}  // namespace

FlightFirmwareInstaller::FlightFirmwareInstaller(QObject *parent)
    : QObject(parent)
{
    _stage = QStringLiteral("idle");
    _process.setProcessChannelMode(QProcess::MergedChannels);
    connect(&_process, &QProcess::stateChanged, this, &FlightFirmwareInstaller::stateChanged);
    connect(&_process, &QProcess::readyRead, this, &FlightFirmwareInstaller::_readOutput);
    connect(&_process, &QProcess::finished, this, &FlightFirmwareInstaller::_finish);
    connect(&_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            _output = tr("Unable to start STM32CubeProgrammer. %1").arg(_process.errorString());
            _stage = QStringLiteral("error");
            emit stateChanged();
        }
    });
}

QUrl FlightFirmwareInstaller::defaultProgrammer() const
{
    QString program = QStandardPaths::findExecutable(QStringLiteral("STM32_Programmer_CLI"));
#ifdef Q_OS_WIN
    if (program.isEmpty()) {
        const QString cubeClt = QStringLiteral("D:/STM32CubeCLT/STM32CubeProgrammer/bin/STM32_Programmer_CLI.exe");
        if (QFileInfo::exists(cubeClt)) {
            program = cubeClt;
        }
    }
#endif
    return program.isEmpty() ? QUrl() : QUrl::fromLocalFile(program);
}

void FlightFirmwareInstaller::invalidateTarget()
{
    _acceptProbe = false;
    _target.clear();
    if (!busy()) {
        // No programmer process is running: the page is back to an idle snapshot instead of
        // showing the progress/stage of the previous run.
        _progress = 0;
        _stage = QStringLiteral("idle");
    }
    emit stateChanged();
}

void FlightFirmwareInstaller::selectImage(const QUrl &image)
{
    if (busy()) {
        return;
    }

    const bool resetRunState = (_progress != 0) || (_stage != QStringLiteral("idle"));
    _progress = 0;
    _stage = QStringLiteral("idle");

    QString name;
    QString version;
    QString date;
    qint64 size = 0;
    if (image.isLocalFile()) {
        const QFileInfo info(image.toLocalFile());
        if (info.exists() && info.isFile()) {
            name = info.fileName();
            size = info.size();
            date = info.lastModified().toString(Qt::ISODate);

            // The release binary is named like "Flight-v1.8.0-stm32h743.bin"; prefer an
            // explicitly "v"-prefixed semantic version, otherwise accept a bare x.y[.z] token.
            static const QRegularExpression prefixedVersion(
                QStringLiteral(R"((?:^|[^0-9A-Za-z])v(\d+\.\d+(?:\.\d+)?)(?=$|[^0-9]))"),
                QRegularExpression::CaseInsensitiveOption);
            static const QRegularExpression bareVersion(QStringLiteral(R"((?<![0-9.])(\d+\.\d+(?:\.\d+)?)(?![0-9.]))"));
            const QString baseName = info.completeBaseName();
            const QRegularExpressionMatch prefixedMatch = prefixedVersion.match(baseName);
            if (prefixedMatch.hasMatch()) {
                version = QStringLiteral("v%1").arg(prefixedMatch.captured(1));
            } else {
                const QRegularExpressionMatch bareMatch = bareVersion.match(baseName);
                if (bareMatch.hasMatch()) {
                    version = bareMatch.captured(1);
                }
            }
        }
    }

    const bool imageChangedNow = (_imageName != name) || (_imageSizeBytes != size) ||
                                 (_imageVersion != version) || (_imageDate != date);
    if (!imageChangedNow && !resetRunState) {
        return;
    }
    _imageName = name;
    _imageSizeBytes = size;
    _imageVersion = version;
    _imageDate = date;
    if (imageChangedNow) {
        emit imageChanged();
    }
    emit stateChanged();
}

void FlightFirmwareInstaller::probe(const QUrl &programmer, const QString &serial)
{
    if (busy()) {
        return;
    }
    _target.clear();
    const QFileInfo cli(programmer.toLocalFile());
    static const QRegularExpression serialPattern(QStringLiteral("^[A-Fa-f0-9]{24}$"));
    if (!programmer.isLocalFile() || !cli.isFile() ||
        cli.completeBaseName() != QStringLiteral("STM32_Programmer_CLI") ||
        !serialPattern.match(serial.trimmed()).hasMatch()) {
        _output = tr("Select STM32_Programmer_CLI and enter the 24-digit hexadecimal ST-LINK serial number.");
        _progress = 0;
        _stage = QStringLiteral("error");
        emit stateChanged();
        return;
    }
    _programmer = cli.absoluteFilePath();
    _serial = serial.trimmed();
    _acceptProbe = true;
    _start({}, true);
}

void FlightFirmwareInstaller::flash(const QUrl &image)
{
    if (busy() || !targetReady()) {
        return;
    }
    QFile file(image.toLocalFile());
    constexpr quint32 flashBase = 0x08000000u;
    constexpr qint64 flashSize = 1024 * 1024;
    if (!image.isLocalFile() || QFileInfo(file).suffix().compare(QStringLiteral("bin"), Qt::CaseInsensitive) ||
        !file.open(QIODevice::ReadOnly) || file.size() < 8 || file.size() > flashSize) {
        _output = tr("Select a valid Flight binary image of at most 1 MiB.");
        _progress = 0;
        _stage = QStringLiteral("error");
        emit stateChanged();
        return;
    }
    const QByteArray vector = file.read(8);
    if (vector.size() != 8) {
        _output = tr("Unable to read the firmware vector table.");
        _progress = 0;
        _stage = QStringLiteral("error");
        emit stateChanged();
        return;
    }
    const quint32 stack = qFromLittleEndian<quint32>(vector.constData());
    const quint32 reset = qFromLittleEndian<quint32>(vector.constData() + 4);
    const bool stackInRam = (stack > 0x20000000u && stack <= 0x20020000u) ||
                            (stack > 0x24000000u && stack <= 0x24050000u);
    if (!stackInRam || (stack & 7u) || !(reset & 1u) ||
        reset < flashBase || reset - flashBase >= static_cast<quint32>(file.size())) {
        _output = tr("The binary vector table does not match the Flight H723 flash layout.");
        _progress = 0;
        _stage = QStringLiteral("error");
        emit stateChanged();
        return;
    }
    _target.clear();
    _start({QStringLiteral("-d"), QFileInfo(file).absoluteFilePath(),
            QStringLiteral("0x08000000"), QStringLiteral("-v")}, false);
}

void FlightFirmwareInstaller::cancel()
{
    if (!busy()) {
        return;
    }
    _cancelled = true;
    _acceptProbe = false;
    _process.kill();
    _process.waitForFinished(2000);
    _progress = 0;
    _stage = QStringLiteral("idle");
    emit stateChanged();
}

void FlightFirmwareInstaller::_start(const QStringList &args, bool probe)
{
    _probing = probe;
    _cancelled = false;
    _output.clear();
    _progress = 0;
    _stage = probe ? QStringLiteral("probing") : QStringLiteral("preparing");
    QStringList command = {QStringLiteral("-c"), QStringLiteral("port=SWD"),
                           QStringLiteral("sn=%1").arg(_serial)};
    command.append(args);
    _process.start(_programmer, command);
    emit stateChanged();
}

void FlightFirmwareInstaller::_readOutput()
{
    _output.append(QString::fromLocal8Bit(_process.readAll()));
    _updateParsedState();
    emit stateChanged();
}

/// Derives the read-only progress/stage snapshot from the accumulated real CLI output.
/// Percentages only exist once STM32CubeProgrammer starts the download phase; before that
/// progress stays at 0 instead of being estimated.
void FlightFirmwareInstaller::_updateParsedState()
{
    const qsizetype verifyIndex = _output.indexOf(QStringLiteral("Verifying"), 0, Qt::CaseInsensitive);
    const QString progressText = verifyIndex >= 0 ? _output.left(verifyIndex) : _output;

    static const QRegularExpression percentPattern(QStringLiteral(R"((?<![\d.])(\d{1,3})\s*%)"));
    int progress = _progress;
    auto matches = percentPattern.globalMatch(progressText);
    while (matches.hasNext()) {
        const QRegularExpressionMatch match = matches.next();
        bool ok = false;
        const int percent = match.captured(1).toInt(&ok);
        if (ok) {
            progress = qBound(0, percent, 100);
        }
    }
    _progress = progress;

    if (_process.state() == QProcess::NotRunning) {
        // The terminal stage ("done"/"error") is set by _finish() from the real exit status.
        return;
    }
    if (_probing) {
        _stage = QStringLiteral("probing");
    } else if (verifyIndex >= 0) {
        _stage = QStringLiteral("verify");
    } else if (_output.contains(QStringLiteral("Download in Progress"), Qt::CaseInsensitive)) {
        _stage = QStringLiteral("write");
    } else if (_output.contains(QStringLiteral("Erasing"), Qt::CaseInsensitive)) {
        _stage = QStringLiteral("erase");
    } else {
        _stage = QStringLiteral("preparing");
    }
}

QString FlightFirmwareInstaller::statusText() const
{
    static const QRegularExpression lineBreak(QStringLiteral(R"([\r\n]+)"));
    const QStringList lines = _output.split(lineBreak, Qt::SkipEmptyParts);
    for (auto line = lines.crbegin(); line != lines.crend(); ++line) {
        const QString trimmed = line->trimmed();
        if (trimmed.isEmpty() || isProgressDecoration(trimmed)) {
            continue;
        }
        return trimmed.left(kMaxStatusTextLength);
    }
    return {};
}

void FlightFirmwareInstaller::_finish(int exitCode, QProcess::ExitStatus exitStatus)
{
    _readOutput();
    if (_cancelled) {
        _cancelled = false;
        _output.append(tr("\nProbe/flash cancelled by operator. The target may be partially written; "
                          "re-probe it before flashing again."));
        _progress = 0;
        _stage = QStringLiteral("idle");
        emit stateChanged();
        return;
    }
    const bool ok = exitStatus == QProcess::NormalExit && exitCode == 0;
    if (_probing) {
        static const QRegularExpression deviceId(QStringLiteral(R"(Device\s+ID\s*:\s*0x483\b)"),
                                                  QRegularExpression::CaseInsensitiveOption);
        if (_acceptProbe && ok && deviceId.match(_output).hasMatch()) {
            _target = tr("STM32H723 family (0x483), ST-LINK %1").arg(_serial);
            _stage = QStringLiteral("idle");
        } else {
            _output.append(tr("\nFlight target probe failed. Expected STM32 device ID 0x483."));
            _stage = QStringLiteral("error");
        }
    } else if (ok && _output.contains(QStringLiteral("Download verified successfully"), Qt::CaseInsensitive)) {
        _output.append(tr("\nFirmware written and verified."));
        _progress = 100;
        _stage = QStringLiteral("done");
    } else {
        _output.append(tr("\nFirmware verification did not succeed. Check the programmer output."));
        _stage = QStringLiteral("error");
    }
    emit stateChanged();
}
