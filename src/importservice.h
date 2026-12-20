#pragma once
#include <QProcess>
#include <QVariantMap>

// Keep potentially long disk and decoder work outside the Qt render loop.
class ImportService final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(QString sports READ sports NOTIFY changed)
    Q_PROPERTY(QString radio READ radio NOTIFY changed)
    Q_PROPERTY(QVariantMap report READ report NOTIFY changed)
  public:
    explicit ImportService(QString workspace = {}, QString program = {});
    ~ImportService() override;
    bool busy() const { return running; }
    QString error() const { return problem; }
    QString sports() const { return sportsChoice; }
    QString radio() const { return radioChoice; }
    QVariantMap report() const { return latest; }
    Q_INVOKABLE QVariantMap reviewSports() const;
    Q_INVOKABLE void run(const QString &action, const QString &sports, const QString &radio,
                         const QString &token);
    Q_INVOKABLE bool requestSwitch(const QString &action, const QString &token);
    QString pendingAction() const { return actionOnExit; }
    QString pendingToken() const { return tokenOnExit; }

  signals:
    void changed();

  private:
    void finish(bool success);
    QProcess worker;
    const QString root, executable;
    bool running = false, initial = true;
    QString problem, sportsChoice = "desktop", radioChoice = "desktop", actionOnExit, tokenOnExit;
    QVariantMap latest;
};
