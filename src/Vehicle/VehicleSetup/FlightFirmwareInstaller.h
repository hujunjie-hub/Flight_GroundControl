#pragma once

#include <QtCore/QProcess>
#include <QtCore/QUrl>
#include <QtQmlIntegration/QtQmlIntegration>

/// Runs the STM32CubeProgrammer CLI to probe the ST-LINK target and to write/verify the
/// Flight binary over SWD. The class only reports state parsed from the real CLI output;
/// it never synthesises progress or flashing activity.
///
/// `stage` is parsed from that output and is one of: "idle", "probing", "preparing",
/// "erase", "write", "verify", "done" or "error". `progress` is the last percentage the
/// CLI printed during the download phase (0 when the CLI printed none).
class FlightFirmwareInstaller : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool busy READ busy NOTIFY stateChanged)
    Q_PROPERTY(bool targetReady READ targetReady NOTIFY stateChanged)
    Q_PROPERTY(QString output READ output NOTIFY stateChanged)
    Q_PROPERTY(QString target READ target NOTIFY stateChanged)
    Q_PROPERTY(QUrl defaultProgrammer READ defaultProgrammer CONSTANT)
    Q_PROPERTY(int progress READ progress NOTIFY stateChanged)
    Q_PROPERTY(QString stage READ stage NOTIFY stateChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY stateChanged)
    Q_PROPERTY(QString imageName READ imageName NOTIFY imageChanged)
    Q_PROPERTY(qint64 imageSizeBytes READ imageSizeBytes NOTIFY imageChanged)
    Q_PROPERTY(QString imageVersion READ imageVersion NOTIFY imageChanged)
    Q_PROPERTY(QString imageDate READ imageDate NOTIFY imageChanged)

public:
    explicit FlightFirmwareInstaller(QObject *parent = nullptr);

    bool busy() const { return _process.state() != QProcess::NotRunning; }
    bool targetReady() const { return !_target.isEmpty(); }
    QString output() const { return _output; }
    QString target() const { return _target; }
    QUrl defaultProgrammer() const;
    int progress() const { return _progress; }
    QString stage() const { return _stage; }
    QString statusText() const;
    QString imageName() const { return _imageName; }
    qint64 imageSizeBytes() const { return _imageSizeBytes; }
    QString imageVersion() const { return _imageVersion; }
    QString imageDate() const { return _imageDate; }

    /// Records the firmware image chosen in the file dialog and refreshes its read-only
    /// metadata (name, size, version parsed from the file name, last-modified ISO date).
    Q_INVOKABLE void selectImage(const QUrl &image);
    Q_INVOKABLE void probe(const QUrl &programmer, const QString &serial);
    Q_INVOKABLE void flash(const QUrl &image);
    /// Aborts a running probe/flash by terminating the STM32CubeProgrammer process. The
    /// target may be left partially written; callers must re-probe before flashing again.
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void invalidateTarget();

signals:
    void stateChanged();
    void imageChanged();

private:
    void _start(const QStringList &args, bool probe);
    void _readOutput();
    void _finish(int exitCode, QProcess::ExitStatus exitStatus);
    void _updateParsedState();

    QProcess _process;
    QString _programmer;
    QString _serial;
    QString _target;
    QString _output;
    QString _imageName;
    QString _imageVersion;
    QString _imageDate;
    qint64 _imageSizeBytes = 0;
    int _progress = 0;
    QString _stage;
    bool _probing = false;
    bool _acceptProbe = false;
    bool _cancelled = false;
};
