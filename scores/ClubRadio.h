#pragma once

#include <QString>

// Club pages are HTML, never navigable input. Share the closed list of origins
// with the request gate and authorize only the exact reviewed team pages.
namespace ClubRadio {
struct Route {
    const char *team;
    const char *host;
    const char *path = "/schedule/";
};
inline constexpr Route routes[] = {
    {"nhl:29", "www.nhl.com", "/bluejackets/multimedia/broadcast-schedule"},
    {"nhl:3", "www.nhl.com", "/rangers/team/broadcast"},
    {"nfl:3", "www.chicagobears.com"},
    {"nfl:5", "www.clevelandbrowns.com"},
    {"nfl:6", "www.dallascowboys.com"},
    {"nfl:14", "www.therams.com"},
    {"nfl:16", "www.vikings.com"},
    {"nfl:17", "www.patriots.com"},
    {"nfl:19", "www.giants.com"},
    {"nfl:20", "www.newyorkjets.com"},
    {"nfl:21", "www.philadelphiaeagles.com"},
    {"nfl:23", "www.steelers.com"},
    {"nfl:25", "www.49ers.com"},
    {"nfl:26", "www.seahawks.com"},
    {"nfl:27", "www.buccaneers.com"},
    {"nfl:33", "www.baltimoreravens.com"}
};

inline bool hasHost(const QString &host)
{
    for (const auto &route : routes)
        if (host == route.host)
            return true;
    return false;
}

inline bool allowed(const QString &league, const QString &team, const QString &host, const QString &url)
{
    for (const auto &route : routes)
        if (team == route.team && league == team.section(':', 0, 0) && host == route.host)
            return url == "https://" + host + route.path;
    return false;
}
}
