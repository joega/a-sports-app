#pragma once
#include <QByteArray>
#include <QLockFile>
#include <QFileInfo>
#include <QObject>
#include <QSize>
#include <QVariantMap>

class Stations;

// Owned for the lifetime of one non-demo session. The lock covers the audio
// owner as well as the profile, including the interval between atomic writes.
class Profile final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap settings READ settings NOTIFY settingsChanged)
    Q_PROPERTY(QVariantMap retention READ retention NOTIFY retentionChanged)
    Q_PROPERTY(QString launchMode READ launchMode NOTIFY windowPreferencesChanged)
    Q_PROPERTY(bool compactOnTop READ compactOnTop NOTIFY windowPreferencesChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
  public:
    static constexpr int maxFileBytes = 64 * 1024;
    explicit Profile(const QString &directory);
    static bool validSettings(const QVariantMap &settings);
    QString directory() const { return opened ? QFileInfo(path).absolutePath() : QString(); }
    bool isOpen() const { return opened; }
    bool alreadyRunning() const { return !opened && lock.error() == QLockFile::LockFailedError; }
    void enableBackups(Stations *stations);
    Q_INVOKABLE QVariantList backups() const;
    Q_INVOKABLE bool backupNow();
    Q_INVOKABLE bool previewBackup(const QString &id);
    Q_INVOKABLE bool restoreBackup(const QString &id);
    Q_INVOKABLE QString backupError() const { return backupProblem; }
    bool restored() const { return restart; }
    QString error() const { return errorText; }
    QVariantMap settings() const { return preferences; }
    QVariantMap retention() const { return retentionSettings; }
    Q_INVOKABLE bool retentionCurrent() const;
    Q_INVOKABLE bool saveRetention(int days, const QStringList &keep);
    QString launchMode() const { return mode; }
    bool compactOnTop() const { return onTop; }
    bool startsCompact() const { return mode == "compact" || (mode == "last" && lastCompact); }
    Q_INVOKABLE bool saveWindowPreferences(const QString &launch, bool top, bool compact);
    Q_INVOKABLE QSize compactSize() const;
    Q_INVOKABLE bool saveCompactSize(QSize size);
    Q_INVOKABLE QStringList recentStations() const;
    Q_INVOKABLE bool saveRecentStations(const QStringList &ids) const;
    Q_INVOKABLE QVariantList broadcastFlags() const;
    Q_INVOKABLE bool saveBroadcastFlags(const QVariantList &flags) const;
    Q_INVOKABLE QVariantMap noticeHistory() const;
    Q_INVOKABLE bool saveNoticeHistory(const QVariantMap &history) const;
    Q_INVOKABLE QString readScheduleCache() const;
    Q_INVOKABLE bool writeScheduleCache(const QString &json) const;
    Q_INVOKABLE QVariantMap scoreboardSettings() const;
    Q_INVOKABLE bool saveScoreboardSettings(const QVariantMap &settings) const;
    Q_INVOKABLE QVariantMap catchUpSettings() const;
    Q_INVOKABLE bool saveCatchUpSettings(const QVariantMap &settings) const;
    bool needsWelcome() const;
    Q_INVOKABLE bool finishWelcome();
    Q_INVOKABLE bool save(const QVariantMap &changes);

  signals:
    void settingsChanged();
    void retentionChanged();
    void windowPreferencesChanged();
    void errorChanged();

  private:
    bool saveSettings(const QVariantMap &changes, bool initialize);
    bool setError(const QString &message);
    const QString path;
    QLockFile lock;
    bool opened = false;
    void loadRetention();
    QByteArray retentionBytes;
    QVariantMap retentionSettings;
    QByteArray savedBytes;
    QVariantMap preferences;
    QString mode = "full";
    bool onTop = false;
    bool lastCompact = false;
    QString errorText;
    bool backupFailed(const QString &message);
    QVariantList verifiedBackups(bool &overflow, bool includePreview) const;
    bool backingUp = false;
    bool restart = false;
    QString backupProblem, previewId;
    QByteArray stationBytes, previewProfile, previewStations;
};
