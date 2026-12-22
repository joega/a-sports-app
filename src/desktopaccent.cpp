#include "desktopaccent.h"
#include "profile.h"
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <cmath>

namespace {
// Leave bright accents intact. Mix darker colors toward white until they
// contrast with both dark text on buttons and the selected-row background.
QColor readable(const QColor &color) {
    const auto linear = [](double c) {
        return c <= .04045 ? c / 12.92 : std::pow((c + .055) / 1.055, 2.4);
    };
    for (int step = 0; step <= 100; ++step) {
        const auto mix = [step](int c) { return c + (255 - c) * step / 100; };
        const QColor adjusted(mix(color.red()), mix(color.green()), mix(color.blue()));
        if (.2126 * linear(adjusted.redF()) + .7152 * linear(adjusted.greenF()) +
                .0722 * linear(adjusted.blueF()) >= .54)
            return adjusted;
    }
    return Qt::white;
}

QColor readAccent(const QString &path) {
    constexpr int limit = 64 * 1024;
    QFile file(path);
    if (!QFileInfo(path).isFile() || !file.open(QIODevice::ReadOnly))
        return {};
    const auto bytes = file.read(limit + 1);
    if (bytes.size() > limit || file.error() != QFile::NoError)
        return {};
    static const QRegularExpression entry(
        R"re(^\s*accent\s*=\s*(["']?)(#[0-9a-fA-F]{6})\1\s*(#.*)?$)re");
    for (const auto &line : bytes.split('\n')) {
        const auto match = entry.match(QString::fromUtf8(line));
        if (match.hasMatch())
            return readable(QColor(match.captured(2)));
    }
    return {};
}
} // namespace

DesktopAccent::DesktopAccent(Profile &profile, QString current, QObject *parent)
    : QObject(parent), directory(std::move(current)) {
    debounce.setSingleShot(true);
    debounce.setInterval(80);
    connect(&debounce, &QTimer::timeout, this, &DesktopAccent::reload);
    const auto schedule = [this] { debounce.start(); };
    connect(&watcher, &QFileSystemWatcher::fileChanged, this, schedule);
    connect(&watcher, &QFileSystemWatcher::directoryChanged, this, schedule);
    const auto sync = [this, &profile] {
        const bool follow = profile.settings().value("omarchyAccent").toBool();
        if (enabled == follow)
            return;
        enabled = follow;
        debounce.stop();
        reload();
    };
    connect(&profile, &Profile::settingsChanged, this, sync);
    sync();
}

void DesktopAccent::reload() {
    const auto old = watcher.files() + watcher.directories();
    if (!old.isEmpty())
        watcher.removePaths(old);
    QColor next;
    if (enabled) {
        // Omarchy replaces symlinks as well as files. Re-arm the parents
        // and the nearest existing ancestor even before the first theme.
        const auto theme = directory + "/theme";
        const auto path = theme + "/colors.toml";
        auto ancestor = directory;
        while (!QFileInfo(ancestor).isDir()) {
            const auto parent = QFileInfo(ancestor).absolutePath();
            if (parent == ancestor)
                break;
            ancestor = parent;
        }
        QStringList paths{ancestor, directory, theme, path};
        if (ancestor == directory)
            paths << QFileInfo(directory).absolutePath();
        paths.removeDuplicates();
        for (const auto &candidate : paths) {
            const QFileInfo info(candidate);
            if (info.isDir() || info.isFile())
                watcher.addPath(candidate);
        }
        next = readAccent(path);
    }
    if (accent != next) {
        accent = next;
        emit changed();
    }
}
