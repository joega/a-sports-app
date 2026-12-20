#include "stations.h"
#include <algorithm>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QUrl>
#include <QUuid>

namespace {
constexpr int maximum = 64;
bool valid(const QVariantMap &item) {
    static const QRegularExpression id("^custom-[a-z0-9-]{1,64}$");
    static const QRegularExpression unsafe("[\\x00-\\x1f\\x7f]");
    const auto name = item.value("name").toString();
    const auto city = item.value("city").toString();
    const auto address = item.value("url").toString();
    const QUrl url(address, QUrl::StrictMode);
    return item.size() == 4 && id.match(item.value("id").toString()).hasMatch()
        && !name.trimmed().isEmpty() && name.size() <= 70 && city.size() <= 60
        && !unsafe.match(name + city + address).hasMatch() && address.toUtf8().size() <= 2048
        && url.isValid() && (url.scheme() == "https" || url.scheme() == "http")
        && !url.host().isEmpty() && !url.authority().contains('@') && !url.hasFragment() && url.port(1) > 0;
}
QVariantList visibleEntries(const QVariantList &items) {
    QVariantList result;
    for (const auto &entry : items) {
        auto station = entry.toMap();
        station.remove("url");
        result.append(station);
    }
    return result;
}
} // namespace

Stations::Stations(const QString &directory, QObject *parent) : QObject(parent) {
    QFile bundled(":/audio/stations.json");
    if (bundled.open(QIODevice::ReadOnly)) {
        for (auto item : QJsonDocument::fromJson(bundled.readAll()).array().toVariantList()) {
            auto station = item.toMap();
            station.remove("streamUrl");
            station.remove("websiteUrl");
            catalog.append(station);
        }
    }
    if (directory.isEmpty())
        return;
    path = QDir(directory).filePath("stations.json");
    QFile file(path);
    if (file.exists()) {
        const auto data = file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.read(256 * 1024)) : QJsonDocument();
        const auto entries = data.array().toVariantList();
        QSet<QString> ids;
        for (const auto &entry : entries) {
            if (valid(entry.toMap()))
                ids.insert(entry.toMap().value("id").toString());
        }
        if (!data.isArray() || !file.atEnd() || entries.size() > maximum || ids.size() != entries.size()) {
            fail(tr("Custom station file is unreadable or invalid. It was left untouched."));
            return;
        }
        custom = entries;
        catalog += visibleEntries(custom);
    }
    writable = true;
}

bool Stations::fail(const QString &reason) {
    problem = reason;
    emit errorChanged();
    return false;
}

bool Stations::write(const QVariantList &next) {
    if (!writable)
        return fail(problem.isEmpty() ? tr("A live profile is required.") : problem);
    if (next.size() > maximum)
        return fail(tr("Remove a custom station before adding another."));
    QSaveFile file(path);
    const auto bytes = QJsonDocument(QJsonArray::fromVariantList(next)).toJson();
    if (!file.open(QIODevice::WriteOnly)
#ifndef Q_OS_WIN
        || !file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner)
#endif
        || file.write(bytes) != bytes.size() || !file.commit())
        return fail(tr("Could not save custom stations."));
    catalog.resize(catalog.size() - custom.size());
    custom = next;
    catalog += visibleEntries(custom);
    problem.clear();
    emit errorChanged();
    emit changed();
    return true;
}

QString Stations::store(const QString &id, QString name, QString city, QString address) {
    const auto key = id.isEmpty() ? "custom-" + QUuid::createUuid().toString(QUuid::WithoutBraces) : id;
    const QVariantMap station{{"id", key}, {"name", name.trimmed()}, {"city", city.trimmed()},
                              {"url", address.trimmed()}};
    if (!valid(station)) {
        fail(tr("Enter a name and a direct HTTP or HTTPS stream without credentials or fragments."));
        return {};
    }
    auto next = custom;
    if (id.isEmpty())
        next.append(station);
    else {
        const auto found = std::find_if(next.begin(), next.end(),
            [&](const QVariant &entry) { return entry.toMap().value("id") == id; });
        if (found == next.end())
            return {};
        *found = station;
    }
    return write(next) ? key : QString();
}

bool Stations::remove(const QString &id) {
    auto next = custom;
    return next.removeIf([&](const QVariant &entry) { return entry.toMap().value("id") == id; }) && write(next);
}

QString Stations::url(const QString &id) const {
    for (const auto &entry : custom)
        if (entry.toMap().value("id") == id)
            return entry.toMap().value("url").toString();
    return {};
}
