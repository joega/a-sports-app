#pragma once
#include <QCoreApplication>
#include <QProcess>
#include <QSettings>
#include <QTimer>

// The only worker is a separate invocation of the bundled helper. No
// network or package verification takes place on the UI thread.
class AppUpdater final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString revision READ revision CONSTANT)
    Q_PROPERTY(QString availableVersion READ availableVersion NOTIFY changed)
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString message READ message NOTIFY changed)
    Q_PROPERTY(QString installKind READ installKind NOTIFY changed)
    Q_PROPERTY(bool automatic READ automatic NOTIFY changed)
    Q_PROPERTY(bool configured READ configured NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
  public:
    AppUpdater(const QString &helper, const QString &settingsFile, bool configured);
    ~AppUpdater() override;
    QString version() const { return QCoreApplication::applicationVersion(); }
    QString revision() const;
    QString availableVersion() const { return offered; }
    QString state() const { return phase; }
    QString message() const { return description; }
    QString installKind() const { return kind; }
    bool automatic() const { return autoCheck; }
    bool configured() const { return trusted; }
    bool busy() const { return !operation.isEmpty() || phase == "restarting"; }
    Q_INVOKABLE void check();
    Q_INVOKABLE void download();
    Q_INVOKABLE void setAutomatic(bool enabled);
    Q_INVOKABLE void restart();
    Q_INVOKABLE void openRelease();
    void defer(const QString &reason);
  signals:
    void changed();
    void restartRequested();
  private:
    void schedule();
    void run(const QString &action, const QString &next, const QString &info);
    void finish(bool ok);
    void show(const QString &next, const QString &info);
    QString executable, phase, description, offered, operation, kind = "portable";
    bool trusted, autoCheck = false;
    QSettings prefs;
    QTimer deadline, daily;
    QProcess worker;
};
