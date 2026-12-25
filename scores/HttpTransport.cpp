#include "HttpTransport.h"
#include "ProviderGate.h"
#include "ClubRadio.h"
#include <memory>

#include <QDateTime>
#include <QElapsedTimer>
#include <QJSEngine>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QTimer>
#include <QRegularExpression>
#include <QQmlEngine>
#include <algorithm>

namespace {
constexpr int maxBytes = 2 * 1024 * 1024;
constexpr int defaultPause = 60000;
constexpr int maxPause = 86400000;

int retryDelay(const QByteArray &header)
{
    const auto value = header.trimmed();
    if (value.isEmpty() || value.size() > 128)
        return defaultPause;
    if (std::all_of(value.begin(), value.end(), [](char c) { return c >= '0' && c <= '9'; })) {
        int seconds = 0;
        for (char digit : value)
            seconds = qMin(maxPause / 1000, seconds * 10 + digit - '0');
        return seconds * 1000;
    }
    // Qt's RFC 2822 parser expects a numeric offset for an HTTP GMT date.
    const auto normalized = value.endsWith(" GMT") ? value.chopped(3) + "+0000" : value;
    const auto date = QDateTime::fromString(QString::fromLatin1(normalized), Qt::RFC2822Date);
    if (!date.isValid())
        return defaultPause;
    return std::clamp<qint64>(QDateTime::currentDateTimeUtc().msecsTo(date), 0, maxPause);
}

void deliver(QJSEngine *engine, QJSValue callback, const QByteArray &bytes, qint64 completedAt,
             const QString &failure, int status, int pause)
{
    auto response = engine->newObject();
    response.setProperty("exitCode", failure.isEmpty() ? 0 : 4);
    const QJsonObject error{{"sportrayTransport", 1}, {"code", failure},
                            {"status", status}, {"retryAfterMs", pause}};
    response.setProperty("body", QString::fromUtf8(failure.isEmpty()
        ? bytes : QJsonDocument(error).toJson(QJsonDocument::Compact)));
    response.setProperty("completedAt", double(completedAt));
    callback.call({response});
}

class Transfer : public QObject
{
public:
    Transfer(QJSEngine *engine, QNetworkReply *reply, QJSValue callback, qint64 startedAt, int deadlineMs,
             std::shared_ptr<ProviderGate> reservation)
        : QObject(reply), engine(engine), reply(reply), callback(callback), startedAt(startedAt), gate(std::move(reservation))
    {
        elapsed.start();
        reply->setReadBufferSize(64 * 1024);
        connect(reply, &QNetworkReply::metaDataChanged, this, &Transfer::checkHeaders);
        connect(reply, &QIODevice::readyRead, this, &Transfer::readChunk);
        connect(reply, &QNetworkReply::finished, this, &Transfer::finish);
        // Activity must not extend the absolute deadline.
        QTimer::singleShot(deadlineMs, Qt::PreciseTimer, this, [this] { stop("timeout"); });
    }

private:
    void stop(const QString &code)
    {
        if (!reply->isRunning() || !failure.isEmpty())
            return;
        failure = code;
        reply->abort();
    }

    void checkHeaders()
    {
        status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status == 429 || status == 503) {
            pause = retryDelay(reply->rawHeader("Retry-After"));
            if (status == 429)
                pause = qMax(defaultPause, pause);
        }
        if (status < 200 || status >= 300) {
            stop(status == 429 ? "rate-limited" : status >= 500 ? "server" : "unavailable");
            return;
        }
        if (reply->hasRawHeader("Content-Length")) {
            bool valid = false;
            const auto length = reply->rawHeader("Content-Length").toLongLong(&valid);
            if (!valid || length < 0 || length > maxBytes)
                stop("invalid-data");
        }
    }

    void readChunk()
    {
        if (!failure.isEmpty())
            return;
        while (reply->bytesAvailable() > 0) {
            const auto chunk = reply->read(maxBytes + 1 - bytes.size());
            if (chunk.isEmpty())
                break;
            bytes.append(chunk);
            if (bytes.size() > maxBytes) {
                stop("invalid-data");
                return;
            }
        }
    }

    void finish()
    {
        reply->deleteLater();
        if (failure.isEmpty() && reply->error() != QNetworkReply::NoError)
            failure = reply->error() == QNetworkReply::TimeoutError ? "timeout" : "offline";
        if (failure.isEmpty()) {
            readChunk();
            if (bytes.size() > maxBytes || !bytes.isValidUtf8())
                failure = "invalid-data";
        }
        if (gate)
            gate->finish(status, pause);
        deliver(engine, callback, bytes, gate ? QDateTime::currentMSecsSinceEpoch() : startedAt + elapsed.elapsed(),
                failure, status, pause);
    }

    QJSEngine *engine;
    QNetworkReply *reply;
    QJSValue callback;
    qint64 startedAt;
    std::shared_ptr<ProviderGate> gate;
    QElapsedTimer elapsed;
    QByteArray bytes;
    QString failure;
    int status = 0;
    int pause = 0;
};
}

HttpTransport::HttpTransport(quint16 port, QJSEngine *parent, int deadlineMs)
    : QObject(parent), engine(parent), port(port), deadlineMs(deadlineMs)
{
    network.setProxy(QNetworkProxy::NoProxy);
    network.setRedirectPolicy(QNetworkRequest::ManualRedirectPolicy);
}

HttpTransport::HttpTransport(QJSEngine *parent) : HttpTransport(0, parent)
{
    production = true;
}

bool HttpTransport::allowedScoreboard(const QVariantMap &route)
{
    const auto key = route.value("dateKey").toString();
    const auto date = QDate::fromString(key, Qt::ISODate);
    if (!date.isValid() || date.toString(Qt::ISODate) != key)
        return false;
    const auto league = route.value("league").toString();
    const auto host = route.value("host").toString();
    const auto url = route.value("url").toString();
    const auto kind = route.value("kind").toString();
    const auto team = route.value("teamId").toString();
    const auto id = team.section(':', 1, 1);
    const bool schedule = !team.isEmpty();
    if (kind == "club-radio")
        return ClubRadio::allowed(league, team, host, url);
    if (kind == "standings") {
        if (schedule)
            return false;
        if (league == "nhl")
            return host == "api-web.nhle.com" && url == "https://api-web.nhle.com/v1/standings/" + key;
        // ESPN tables share the scoreboard origin and its provider gate, but
        // use a different API path. Neither college league has a table.
        static const QHash<QString, QString> tables{
            {"nfl", "football/nfl"}, {"nba", "basketball/nba"}, {"mlb", "baseball/mlb"},
            {"eng.1", "soccer/eng.1"}, {"usa.1", "soccer/usa.1"}
        };
        return host == "site.api.espn.com" && tables.contains(league)
            && url == "https://site.api.espn.com/apis/v2/sports/" + tables.value(league) + "/standings";
    }
    if (!schedule && kind == "mlb-radio")
        return league == "mlb" && host == "statsapi.mlb.com"
            && url == "https://statsapi.mlb.com/api/v1/schedule?sportId=1&date=" + key
                + "&hydrate=team,linescore,broadcasts";
    static const QHash<QString, QString> sports{
        {"nfl", "football"}, {"college-football", "football"},
        {"nba", "basketball"}, {"mens-college-basketball", "basketball"},
        {"mlb", "baseball"}, {"eng.1", "soccer"}, {"usa.1", "soccer"}
    };
    const auto sport = sports.value(league);
    if (!schedule && (kind == "game-box" || kind == "game-plays")) {
        const auto game = route.value("providerGameId").toString();
        static const QRegularExpression eventId(R"(\A[1-9][0-9]{0,14}\z)");
        if (!eventId.match(game).hasMatch())
            return false;
        if (league == "nhl")
            return host == "api-web.nhle.com" && url == "https://api-web.nhle.com/v1/gamecenter/" + game
                + (kind == "game-box" ? "/boxscore" : "/play-by-play");
        if (league == "mlb" && host == "statsapi.mlb.com")
            return url == "https://statsapi.mlb.com/api/v1.1/game/" + game
                + "/feed/live?fields=gamePk,liveData,boxscore,teams,team,id,teamStats,players,person,fullName,stats,"
                  "batting,pitching,fielding,batters,pitchers,runs,hits,errors,atBats,homeRuns,rbi,baseOnBalls,"
                  "strikeOuts,inningsPitched,earnedRuns,numberOfPitches,plays,allPlays,result,description,"
                  "awayScore,homeScore,about,isScoringPlay,inning,halfInning,atBatIndex,startTime,endTime,away,home";
        return host == "site.api.espn.com" && !sport.isEmpty()
            && url == "https://site.api.espn.com/apis/site/v2/sports/" + sport + "/" + league
                + "/summary?event=" + game;
    }
    if (!schedule && !kind.isEmpty())
        return false;
    if (schedule) {
        static const QRegularExpression digits(R"(\A[0-9]{1,32}\z)");
        const auto start = QDate::fromString(route.value("startDate").toString(), Qt::ISODate);
        const auto end = QDate::fromString(route.value("endDate").toString(), Qt::ISODate);
        if (team != league + ":" + id || !digits.match(id).hasMatch() || start != date
            || !end.isValid() || start.daysTo(end) < 0 || start.daysTo(end) >= 35)
            return false;
        if (host == "api-web.nhle.com") {
            static const QRegularExpression club(R"(\Ahttps://api-web\.nhle\.com/v1/club-schedule/[A-Z]{3}/month/([0-9]{4}-[0-9]{2})\z)");
            const auto month = club.match(url).captured(1);
            return league == "nhl" && kind == "nhl-month"
                && QDate::fromString(month + "-01", Qt::ISODate).isValid()
                && month >= start.addDays(-1).toString("yyyy-MM") && month <= end.addDays(1).toString("yyyy-MM");
        }
        if (host == "statsapi.mlb.com") {
            static const QRegularExpression range(R"(\Ahttps://statsapi\.mlb\.com/api/v1/schedule\?sportId=1&teamId=[0-9]+&startDate=)");
            const auto match = range.match(url);
            return league == "mlb" && kind == "mlb-range" && match.hasMatch()
                && url.mid(match.capturedEnd()) == start.addDays(-1).toString(Qt::ISODate)
                    + "&endDate=" + end.addDays(1).toString(Qt::ISODate) + "&hydrate=team,linescore";
        }
    }
    if (host == "api-web.nhle.com")
        return league == "nhl" && url == "https://api-web.nhle.com/v1/score/" + key;
    if (host == "statsapi.mlb.com")
        return league == "mlb" && url == "https://statsapi.mlb.com/api/v1/schedule?sportId=1&date="
            + key + "&hydrate=team,linescore";

    if (schedule) {
        if (host != "site.api.espn.com" || sport.isEmpty() || league == "mlb")
            return false;
        const auto base = "https://site.api.espn.com/apis/site/v2/sports/" + sport + "/" + league + "/teams/" + id;
        if (kind == "espn-hint")
            return sport == "soccer" && url == base;
        const auto prefix = base + "/schedule?season=";
        if (!url.startsWith(prefix))
            return false;
        const auto year = url.mid(prefix.size(), 4).toInt();
        if (year < 2000 || year > 2100)
            return false;
        const auto season = prefix + QString::number(year);
        if (sport == "soccer")
            return (kind == "espn-fixture" && url == season + "&fixture=true")
                || (kind == "espn-results" && url == season);
        return kind == "espn-season" && (url == season + "&seasontype=1"
            || url == season + "&seasontype=2" || url == season + "&seasontype=3");
    }
    return host == "site.api.espn.com" && !sport.isEmpty()
        && url == "https://site.api.espn.com/apis/site/v2/sports/" + sport + "/" + league
            + "/scoreboard?dates=" + date.toString("yyyyMMdd");
}

void registerScoreTransport()
{
    static const int type = qmlRegisterSingletonType<HttpTransport>(
        "Sports.Scores", 1, 0, "ScoreTransport",
        [](QQmlEngine *, QJSEngine *engine) -> QObject * { return new HttpTransport(engine); });
    Q_UNUSED(type)
}

bool HttpTransport::cancelPending(int id)
{
    auto *timer = pending.take(id);
    if (!timer)
        return false;
    timer->stop();
    timer->deleteLater();
    return true;
}

void HttpTransport::request(const QVariantMap &route, QJSValue complete)
{
    QUrl url(route.value("url").toString());
    if (!production) {
        QUrl local;
        local.setScheme("http");
        local.setHost("127.0.0.1");
        local.setPort(port);
        local.setPath(url.path(QUrl::FullyEncoded), QUrl::StrictMode);
        local.setQuery(url.query(QUrl::FullyEncoded), QUrl::StrictMode);
        url = local;
    } else if (!allowedScoreboard(route)) {
        deliver(engine, complete, {}, QDateTime::currentMSecsSinceEpoch(), "rejected", 0, 0);
        return;
    }

    const auto startedAt = route.value("startedAt").toLongLong();
    const bool html = route.value("kind").toString() == "club-radio";
    auto send = [this, url, complete, startedAt, html](std::shared_ptr<ProviderGate> gate) {
        QNetworkRequest request(url);
        request.setRawHeader("Accept", html ? "text/html" : "application/json");
        request.setRawHeader("Accept-Encoding", "identity");
        request.setRawHeader("Connection", "close");
        request.setRawHeader("User-Agent", "A-Sports-App/0.1 (desktop)");
        request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
        request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
        new Transfer(engine, network.get(request), complete, startedAt, deadlineMs, std::move(gate));
    };
    if (!production) {
        send(nullptr);
        return;
    }

    // One asynchronous reservation per host. A busy widget never blocks the UI.
    auto gate = std::make_shared<ProviderGate>(url.host());
    auto *wait = new QTimer(this);
    wait->setSingleShot(true);
    const int id = route.value("id").toInt();
    pending.insert(id, wait);
    QElapsedTimer elapsed;
    elapsed.start();
    connect(wait, &QTimer::timeout, this, [this, wait, gate, send, elapsed, complete, id] {
        const auto remaining = 30000 - elapsed.elapsed();
        const auto result = remaining > 0 ? gate->tryAcquire() : ProviderGate::Result::Error;
        if (result == ProviderGate::Result::Wait && gate->retryMs() < remaining) {
            wait->start(qMax(1, gate->retryMs()));
            return;
        }
        pending.remove(id);
        wait->deleteLater();
        if (result == ProviderGate::Result::Ready) {
            send(gate);
            return;
        }
        const int status = result == ProviderGate::Result::Paused ? gate->status() : 0;
        deliver(engine, complete, {}, QDateTime::currentMSecsSinceEpoch(),
                status == 429 ? "rate-limited" : status == 503 ? "server" : "unavailable",
                status, status ? gate->retryMs() : 0);
    });
    wait->start(0);
}
