#include "desktop.h"
#include "sports_build.h"
#include <QDir>
#include <QFile>
#include <QHash>
#include <QVariantMap>

QString Desktop::previewDiagnostics(bool ready, const QString &playback, bool saved,
                                    const QVariantMap &library) {
    // Only render fixed phrases. The live snapshot can contain custom URLs,
    // recording titles, credentials, private paths and arbitrary error text.
    static const QHash<QString, QString> states{
        {"idle", "Stopped"}, {"playing", "Playing"}, {"paused", "Paused"},
        {"connecting", "Connecting"}, {"buffering", "Buffering"},
        {"interrupted", "Reconnecting. Check the network if this continues."},
        {"recovering", "Reopening audio. Check the selected output."},
        {"error", "Failed. Check the network or try another station."}
    };
    static const QHash<QString, QString> readiness{
        {"idle", "No upcoming schedules"}, {"ready", "Ready"},
        {"index", "Index unavailable. Review metadata backups."},
        {"history", "History full. Review old entries."},
        {"attention", "Review the issue in Library."},
        {"cap", "Storage cap reached. Review Storage limits."},
        {"space", "Free up disk space or review the reserve."},
        {"folder", "Choose a writable recording folder."},
        {"busy", "All recording slots in use."},
        {"unavailable", "Unavailable. Retry in Recorder."}
    };
    static const QHash<QString, QString> protection{
        {"active", "Active"}, {"off", "Off"}, {"standby", "Standby"},
        {"starting", "Starting"}, {"unavailable", "Unavailable. Keep the computer awake."}
    };
    const bool connected = ready && library.value("revision").toLongLong() > 0;
    const auto metadata = library.value("metadata").toMap();
    const auto cap = library.value("settings").toMap().value("storageCapBytes").toLongLong();
    QStringList lines{"A Sports App " SPORTS_BUILD_ID "   /   Qt " QT_VERSION_STR,
                      ready ? "Audio helper: Connected" : "Audio helper: Disconnected. Retry playback."};
    lines << "Playback: " + (!ready ? QString("Unavailable")
        : saved && playback == "error" ? QString("Failed. Check the saved file in Library.")
        : states.value(playback, "Unknown"));
    lines << (!connected ? "Recorder: Unreachable. Check Recorder in Library."
        : !library.value("available").toBool() ? "Recorder: Unavailable. Review metadata backups."
        : library.value("loginEnabled").toBool() ? "Recorder: Login service" : "Recorder: In app");
    if (connected) {
        lines << "Scheduler: " + readiness.value(library.value("schedulerReadiness").toString(), "Unknown");
        lines << "Sleep protection: " + protection.value(library.value("sleepProtection").toString(), "Unknown");
        lines << (!metadata.contains("writable") ? "Metadata: Unknown"
            : !metadata.value("writable").toBool() ? "Metadata: Read only. Review backups."
            : !metadata.value("error").toString().isEmpty() ? "Metadata: Check backup access and free space."
            : "Metadata: Writable");
        lines << (cap <= 0 || !library.contains("usedBytes") ? "Library storage: Unknown"
            : library.value("usedBytes").toLongLong() >= cap ? "Library storage: Cap reached. Review Storage limits."
            : "Library storage: Below cap");
    }
    diagnosticPreview = lines.join('\n') + '\n';
    return diagnosticPreview;
}

bool Desktop::saveDiagnostics(const QString &path, const QString &preview) const {
    const auto local = QDir::fromNativeSeparators(path);
    if (diagnosticPreview.isEmpty() || diagnosticPreview != preview || !local.endsWith(".txt", Qt::CaseInsensitive)
        || !QDir::isAbsolutePath(local) || local.startsWith("//") || local.startsWith(':') || local.contains(QChar::Null))
        return false;
#ifdef Q_OS_WIN
    if (local.mid(2).contains(':'))
        return false; // No alternate data streams.
#endif
    QFile file(local);
    if (!file.open(QIODevice::WriteOnly | QIODevice::NewOnly, QFile::ReadOwner | QFile::WriteOwner))
        return false;
    const auto data = diagnosticPreview.toUtf8();
    if (file.write(data) != data.size() || !file.flush()) {
        file.remove();
        return false;
    }
    return true;
}
