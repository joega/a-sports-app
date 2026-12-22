#pragma once
#include <QByteArray>
#include <QLockFile>
#include <QFileInfo>
#include <QObject>
#include <QSize>
#include <QVariantMap>

// Owned for the lifetime of one non-demo session. The lock covers the audio
// owner as well as the profile, including the interval between atomic writes.
class Profile final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap settings READ settings NOTIFY settingsChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
  public:
    static constexpr int maxFileBytes = 64 * 1024;
    explicit Profile(const QString &directory);
    static bool validSettings(const QVariantMap &settings);
    QString directory() const { return opened ? QFileInfo(path).absolutePath() : QString(); }
    bool isOpen() const { return opened; }
    QString error() const { return errorText; }
    QVariantMap settings() const { return preferences; }
    Q_INVOKABLE QSize compactSize() const;
    Q_INVOKABLE bool saveCompactSize(QSize size);
    Q_INVOKABLE QString readScheduleCache() const;
    Q_INVOKABLE bool writeScheduleCache(const QString &json) const;
    Q_INVOKABLE bool save(const QVariantMap &changes);

  signals:
    void settingsChanged();
    void errorChanged();

  private:
    bool setError(const QString &message);
    const QString path;
    QLockFile lock;
    bool opened = false;
    QByteArray savedBytes;
    QVariantMap preferences;
    QString errorText;
};
