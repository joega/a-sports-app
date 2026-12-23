#include "radioimport.h"
#include "stations.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>

namespace {
constexpr int preferencesLimit = 4 * 1024 * 1024;

// Yakker Desktop can contain IDs from an earlier widget import. Keep both
// copies under the same ID even when only one source still has the stream.
QString mappedId(const QString &id) {
    static const QRegularExpression legacy(R"(\Auser-[0-9a-f]{32}\z)");
    static const QRegularExpression safe(R"(\A[A-Za-z0-9][A-Za-z0-9_-]{0,127}\z)");
    if (legacy.match(id).hasMatch())
        return "custom-" + id;
    return safe.match(id).hasMatch() ? id : QString();
}

void collectWidgets(const QJsonValue &value, QJsonArray &widgets) {
    if (value.isArray()) {
        for (const auto &item : value.toArray())
            collectWidgets(item, widgets);
    } else if (value.isObject()) {
        const auto row = value.toObject();
        if (row["id"] == "io.github.joega.yakker") {
            QJsonObject entry;
            for (const auto key : {"id", "stationId", "favorites", "volume", "muted", "bufferMinutes",
                                   "recordingNotifications", "recordingStartNotifications",
                                   "recordingSleepProtection", "mprisPlugin"}) {
                const auto field = row[key];
                if (key == QStringLiteral("favorites") && field.isArray()) {
                    QJsonArray favorites;
                    for (const auto &id : field.toArray())
                        if (id.isString())
                            favorites.append(id);
                    entry.insert(key, favorites);
                } else if (field.isBool() || field.isDouble() || field.isString())
                    entry.insert(key, field);
            }
            widgets.append(entry);
            return;
        }
        for (auto it = row.begin(); it != row.end(); ++it)
            collectWidgets(it.value(), widgets);
    }
}

QVariantList stations(const QJsonArray &rows, const QJsonObject &details, bool widget,
                      QStringList &warnings) {
    QVariantList result;
    for (const auto &value : rows) {
        const auto row = value.toObject();
        const auto id = row[widget ? "id" : "ID"].toString();
        const auto info = widget ? row : details[id].toObject();
        QVariantMap entry{{"id", mappedId(id)}, {"city", QString()},
                          {"name", row[widget ? "name" : "Name"].toString()},
                          {"url", row[widget ? "streamUrl" : "StreamURL"].toString()}};
        if (!Stations::validEntry(entry))
            continue;
        for (const auto &field : {QStringLiteral("City"), QStringLiteral("Country"), QStringLiteral("Website")}) {
            const auto key = field.toLower();
            const auto detail = info[widget ? key : field].toString().trimmed();
            if (detail.isEmpty())
                continue;
            // A city is optional in Yakker but our directory expects the key even when empty.
            auto candidate = entry;
            candidate.insert(key, detail);
            if (Stations::validEntry(candidate))
                entry = candidate;
            else
                warnings << QString("Ignored an invalid custom station %1.").arg(key);
        }
        result.append(entry);
    }
    if (rows.size() != result.size())
        warnings << QString("Skipped %1 invalid or unsupported custom station(s).").arg(rows.size() - result.size());
    return result;
}

void listening(const QJsonObject &row, bool widget, QVariantMap &settings, QStringList &warnings) {
    const auto station = row[widget ? "stationId" : "Station"];
    const auto volume = row[widget ? "volume" : "Volume"];
    const bool muted = row[widget ? "muted" : "Muted"].toBool();
    const auto buffer = row[widget ? "bufferMinutes" : "Buffer"];
    const int minutes = buffer.toInt(-2);
    QVariantMap next;
    if (const auto id = mappedId(station.toString()); !id.isEmpty())
        next["stationId"] = id;
    else if (!station.isUndefined() && station != "")
        warnings << "Ignored an invalid radio station ID.";
    if (muted) {
        next["volume"] = 0.0;
        if (!settings.contains("volume") && volume.toDouble() > 0 && volume.toDouble() <= 100)
            next["unmuteVolume"] = volume.toDouble() / 100;
    } else if (volume.toDouble(-1) >= 0 && volume.toDouble() <= 100)
        next["volume"] = volume.toDouble() / 100;
    else if (!volume.isUndefined())
        warnings << "Ignored an invalid radio volume.";
    if (minutes == 5 || minutes == 15 || minutes == 30 || minutes == (widget ? 0 : -1))
        next["rewindMinutes"] = qMax(minutes, 0);
    else if (!buffer.isUndefined())
        warnings << "Ignored an invalid radio rewind length.";
    for (auto it = next.cbegin(); it != next.cend(); ++it) {
        if (!settings.contains(it.key()))
            settings.insert(it.key(), it.value());
        else if (settings.value(it.key()) != it.value())
            warnings << "Multiple Yakker widgets disagree. Kept the first listening preference.";
    }
}
} // namespace

QByteArray RadioImport::widgetBackup(const QByteArray &shell) {
    if (shell.size() > preferencesLimit)
        return {};
    QJsonArray widgets;
    collectWidgets(QJsonDocument::fromJson(shell).object(), widgets);
    if (widgets.isEmpty())
        return {};
    return QJsonDocument(QJsonObject{{"widgets", widgets}}).toJson(QJsonDocument::Compact);
}

QVariantMap RadioImport::convert(const QByteArray &data, bool widget, QStringList &warnings, QString &error) {
    error.clear();
    const auto doc = data.size() <= preferencesLimit ? QJsonDocument::fromJson(data) : QJsonDocument();
    const auto root = doc.object();
    QVariantMap settings;
    QVariantList custom, favorites;
    QSet<QString> seen;
    bool hasFavorites = false;
    int skipped = 0;
    auto favorite = [&](const QString &original) {
        const auto id = mappedId(original);
        if (id.isEmpty())
            ++skipped;
        else if (!seen.contains(id)) {
            favorites.append(id);
            seen.insert(id);
        }
    };
    if (widget && doc.isArray() && data.size() <= 256 * 1024 && doc.array().size() <= 100) {
        custom = stations(doc.array(), {}, true, warnings);
    } else if (widget && doc.isObject()) {
        QJsonArray widgets;
        collectWidgets(root, widgets);
        for (const auto &value : widgets) {
            const auto row = value.toObject();
            listening(row, true, settings, warnings);
            hasFavorites |= row["favorites"].isArray();
            for (const auto &id : row["favorites"].toArray())
                favorite(id.toString());
        }
    } else if (!widget && doc.isObject() && (root.contains("Listening") || root.contains("Buffer") ||
               root.contains("Favorites") || root.contains("Custom"))) {
        for (const auto key : {"Listening", "Favorites", "Details", "Custom"}) {
            const auto field = root[key];
            if (!field.isUndefined() && !field.isNull() &&
                !(key == QStringLiteral("Custom") ? field.isArray() : field.isObject())) {
                error = "Invalid Yakker desktop preferences.";
                return {};
            }
        }
        auto row = root["Listening"].toObject();
        row.insert("Buffer", root["Buffer"]);
        listening(row, false, settings, warnings);
        if (root.contains("Minutes")) {
            const int minutes = root["Minutes"].toInt();
            if (minutes >= 1 && minutes <= 720)
                settings["recordMinutes"] = minutes;
            else
                warnings << "Ignored an invalid default recording duration.";
        }
        if (root["CloseToTray"].isBool())
            settings["background"] = root["CloseToTray"].toBool();
        if (root["Background"] == "always" || root["Background"] == "")
            settings["background"] = root["Background"] == "always";
        if (root["Background"] == "busy")
            settings["background"] = "busy";
        custom = stations(root["Custom"].toArray(), root["Details"].toObject(), false, warnings);
        // Desktop stores a boolean map and displays favorites in catalog
        // order followed by custom stations in their original array order.
        hasFavorites = root["Favorites"].isObject();
        auto flags = root["Favorites"].toObject();
        for (const auto &entry : Stations(QString()).entries()) {
            const auto id = entry.toMap().value("id").toString();
            if (flags.take(id).toBool())
                favorite(id);
        }
        for (const auto &entry : root["Custom"].toArray()) {
            const auto id = entry.toObject().value("ID").toString();
            if (flags.take(id).toBool())
                favorite(id);
        }
        // Profile accepts unavailable IDs so future catalog additions work.
        for (auto it = flags.begin(); it != flags.end(); ++it)
            if (it.value().toBool())
                favorite(it.key());
    } else {
        error = "Invalid or unsupported Yakker data.";
        return {};
    }
    if (hasFavorites)
        settings["favoriteStations"] = favorites;
    if (skipped)
        warnings << QString("Ignored %1 invalid favorite station ID(s).").arg(skipped);
    return {{"settings", settings}, {"stations", custom}};
}
