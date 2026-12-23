#pragma once
#include <QObject>
#include <QVariantList>

// Keep custom URLs out of the preferences and logs. The live profile's lock
// covers this sidecar too. Captures have no access to either file.
class Stations final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList entries READ entries NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
  public:
    static constexpr int maxFileBytes = 512 * 1024;
    static constexpr int maxCustomStations = 64;
    explicit Stations(const QString &directory, QObject *parent = nullptr);
    static bool validEntry(const QVariantMap &item);
    static bool validFile(const QByteArray &bytes);
    QVariantList entries() const { return catalog; }
    QString error() const { return problem; }
    Q_INVOKABLE QString store(const QString &id, QString name, QString city, QString url,
                              QString country = {}, QString website = {});
    Q_INVOKABLE bool remove(const QString &id);
    Q_INVOKABLE QString url(const QString &id) const;
  signals:
    void changed();
    void errorChanged();
  private:
    bool fail(const QString &reason);
    bool write(const QVariantList &next);
    QString path, problem;
    QByteArray savedBytes;
    QVariantList catalog, custom;
    bool writable = false;
};
