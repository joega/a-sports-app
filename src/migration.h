#pragma once
#include <QStringList>
#include <QVariantMap>

namespace Migration {
struct Paths {
    QString config, data, sportsDesktop, sportsWidget, radioDesktop, radioWidget, shell, stations;
    QString imports() const { return data + "/imports"; }
    QString snapshot(const QString &id) const { return imports() + "/" + id; }
    QString profile(const QString &id) const {
        return id.isEmpty() ? config + "/live" : snapshot(id) + "/profile";
    }
    QString dvr(const QString &id) const { return (id.isEmpty() ? data : snapshot(id)) + "/dvr"; }
    static Paths discover(const QString &workspace = {});
};
QString active(const Paths &paths, QString &error);
QVariantMap reviewSports(const Paths &paths);
QVariantMap run(const Paths &paths, const QString &action, const QString &sports, const QString &radio,
                const QString &token);
int command(const QStringList &arguments);
} // namespace Migration
