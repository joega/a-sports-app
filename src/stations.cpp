#include "stations.h"
#include "audio.h"
#include <algorithm>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QUrl>
#include <QUuid>

namespace {
// Match the recorder's UTF-8 station name budget. Keep city length in Qt
// units so previously valid multi-byte cities still load without data loss.
constexpr int maxNameBytes = 256;
constexpr int maxCityLength = 128;

QUrl endpoint(QUrl url) {
    if ((url.scheme() == "https" && url.port() == 443) || (url.scheme() == "http" && url.port() == 80))
        url.setPort(-1);
    if (url.path().isEmpty())
        url.setPath("/");
    return url.adjusted(QUrl::RemoveFragment | QUrl::NormalizePathSegments);
}

bool validWebsite(const QString &website, const QString &stream) {
    if (website.isEmpty())
        return true;
    const QUrl url(website, QUrl::StrictMode);
    return website.toUtf8().size() <= 4096 && url.isValid() && !url.host().isEmpty()
        && (url.scheme() == "http" || url.scheme() == "https") && url.port(1) > 0
        && !url.authority().contains('@') && endpoint(url) != endpoint(QUrl(stream));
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

bool readStations(const QString &path, QByteArray &bytes) {
    const QFileInfo info(path);
    if (info.isSymLink())
        return false;
    if (!info.exists()) {
        bytes.clear();
        return true;
    }
    QFile file(path);
    if (!info.isFile() || !file.open(QIODevice::ReadOnly))
        return false;
    bytes = file.read(Stations::maxFileBytes + 1);
    return !bytes.isEmpty() && bytes.size() <= Stations::maxFileBytes && file.error() == QFile::NoError;
}
} // namespace

bool Stations::validEntry(const QVariantMap &item) {
    static const QRegularExpression id(R"(\Acustom-[a-z0-9-]{1,64}\z)");
    static const QRegularExpression unsafe(R"([\x00-\x1f\x7f])");
    static const QSet<QString> fields{"id", "name", "city", "url", "country", "website"};
    for (auto it = item.cbegin(); it != item.cend(); ++it)
        if (!fields.contains(it.key()) || it.value().typeId() != QMetaType::QString
            || unsafe.match(it.value().toString()).hasMatch())
            return false;
    const auto name = item.value("name").toString();
    const auto address = item.value("url").toString();
    return id.match(item.value("id").toString()).hasMatch()
        && !name.trimmed().isEmpty() && name.toUtf8().size() <= maxNameBytes
        && item.contains("city") && item.value("city").toString().size() <= maxCityLength
        && item.value("country").toString().toUtf8().size() <= 128
        && Audio::validStreamUrl(address) && validWebsite(item.value("website").toString(), address);
}

bool Stations::validFile(const QByteArray &bytes) {
    if (bytes.size() > maxFileBytes)
        return false;
    const auto data = QJsonDocument::fromJson(bytes);
    if (!data.isArray() || data.array().size() > maxCustomStations)
        return false;
    QSet<QString> ids;
    for (const auto entry : data.array()) {
        const auto item = entry.toObject().toVariantMap();
        if (!validEntry(item))
            return false;
        ids.insert(item.value("id").toString());
    }
    return ids.size() == data.array().size();
}

Stations::Stations(const QString &directory, QObject *parent) : QObject(parent) {
    QFile bundled(":/audio/stations.json");
    if (bundled.open(QIODevice::ReadOnly)) {
        for (auto item : QJsonDocument::fromJson(bundled.readAll()).array().toVariantList()) {
            auto station = item.toMap();
            const auto stream = station.take("streamUrl").toString();
            const auto website = station.take("websiteUrl").toString();
            if (!website.isEmpty() && validWebsite(website, stream))
                station.insert("website", website);
            catalog.append(station);
        }
    }
    if (directory.isEmpty())
        return;
    path = QDir(directory).filePath("stations.json");
    if (!readStations(path, savedBytes) || (!savedBytes.isEmpty() && !validFile(savedBytes))) {
        fail(tr("Custom station file is unreadable or invalid. It was left untouched."));
        return;
    }
    if (!savedBytes.isEmpty()) {
        custom = QJsonDocument::fromJson(savedBytes).array().toVariantList();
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
    if (next.size() > maxCustomStations)
        return fail(tr("Remove a custom station before adding another."));
    QByteArray current;
    if (!readStations(path, current) || current != savedBytes)
        return fail(tr("Custom stations changed or became unreadable. Reopen before saving."));
    QSaveFile file(path);
    const auto bytes = QJsonDocument(QJsonArray::fromVariantList(next)).toJson();
    if (bytes.size() > maxFileBytes)
        return fail(tr("Custom station file is too large."));
    if (!file.open(QIODevice::WriteOnly)
#ifndef Q_OS_WIN
        || !file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner)
#endif
        || file.write(bytes) != bytes.size() || !file.commit())
        return fail(tr("Could not save custom stations."));
    savedBytes = bytes;
    catalog.resize(catalog.size() - custom.size());
    custom = next;
    catalog += visibleEntries(custom);
    problem.clear();
    emit errorChanged();
    emit changed();
    return true;
}

QString Stations::store(const QString &id, QString name, QString city, QString address,
                        QString country, QString website) {
    const auto key = id.isEmpty() ? "custom-" + QUuid::createUuid().toString(QUuid::WithoutBraces) : id;
    name = name.trimmed();
    city = city.trimmed();
    address = address.trimmed();
    if (name.toUtf8().size() > maxNameBytes) {
        fail(tr("Use up to 256 bytes for the station name."));
        return {};
    }
    if (city.size() > maxCityLength) {
        fail(tr("Use up to 128 characters for the city."));
        return {};
    }
    if (address.toUtf8().size() > Audio::maxStreamBytes) {
        fail(tr("Use up to 4,096 bytes for the stream address."));
        return {};
    }
    country = country.trimmed();
    website = website.trimmed();
    if (country.toUtf8().size() > 128) {
        fail(tr("Use up to 128 bytes for the country."));
        return {};
    }
    if (!validWebsite(website, address)) {
        fail(tr("Enter a separate HTTP or HTTPS website without credentials, up to 4,096 bytes."));
        return {};
    }
    QVariantMap station{{"id", key}, {"name", name}, {"city", city}, {"url", address}};
    if (!country.isEmpty())
        station.insert("country", country);
    if (!website.isEmpty())
        station.insert("website", website);
    if (!validEntry(station)) {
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
