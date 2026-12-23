#include "alertdelivery.h"
#include <QDateTime>
#include <QSystemTrayIcon>
#include <algorithm>
#include <utility>

#ifdef SPORTS_NOTIFICATIONS
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QUuid>
#endif

namespace {
constexpr int maxPending = 16;
constexpr int maxAge = 120000;
constexpr int maxTargets = 64;
constexpr int clickLifetime = 24 * 60 * 60 * 1000;
#ifdef SPORTS_NOTIFICATIONS
const QString service = QStringLiteral("org.freedesktop.Notifications");
const QString path = QStringLiteral("/org/freedesktop/Notifications");
#endif
}

// Match Sportray's delivery policy. Wall time includes suspend, unlike a timer.
void AlertQueue::prune(qint64 now) {
    pending.removeIf([now](const GameAlert &item) {
        return now < item.queuedAt || now - item.queuedAt >= maxAge;
    });
}

void AlertQueue::enqueue(GameAlert alert, qint64 now) {
    prune(now);
    const auto sameGame = [&](const GameAlert &item) {
        return !alert.gameId.isEmpty() && item.gameId == alert.gameId && item.day == alert.day;
    };
    const bool final = alert.type == "game-final";
    if (!final && std::any_of(pending.cbegin(), pending.cend(), [&](const GameAlert &item) {
            return sameGame(item) && item.type == "game-final";
        }))
        return;
    pending.removeIf([&](const GameAlert &item) {
        return (alert.type == "preview" && item.type == "preview")
            || (sameGame(item) && (final || (alert.type == "score-change" && item.type == alert.type)
                || (alert.type == "game-start" && item.type == "pregame-reminder")));
    });
    const auto ordinary = [](const GameAlert &item) { return item.type != "game-final"; };
    if (pending.size() >= maxPending) {
        auto victim = std::find_if(pending.begin(), pending.end(), ordinary);
        if (victim == pending.end() && !final)
            return;
        pending.erase(victim == pending.end() ? pending.begin() : victim);
    }
    alert.queuedAt = now;
    if (final)
        pending.insert(std::find_if(pending.begin(), pending.end(), ordinary), alert);
    else
        pending.append(alert);
}

AlertDelivery::AlertDelivery(QSystemTrayIcon *icon, QObject *parent) : QObject(parent), tray(icon) {
    timer.setSingleShot(true);
    connect(&timer, &QTimer::timeout, this, &AlertDelivery::drain);
    connect(tray, &QSystemTrayIcon::messageClicked, this, [this] { invoked(1, "tray"); });
#ifdef SPORTS_NOTIFICATIONS
    auto bus = QDBusConnection::sessionBus();
    auto *watcher = new QDBusServiceWatcher(service, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this,
            [this](const QString &, const QString &, const QString &newOwner) {
        owner = newOwner;
        targets.clear();
    });
    native = bus.connect(service, path, service, "ActionInvoked", this, SLOT(invoked(uint,QString)))
        && bus.connect(service, path, service, "NotificationClosed", this, SLOT(closed(uint,uint)));
#endif
}

void AlertDelivery::send(const GameAlert &alert) {
    queue.enqueue(alert, QDateTime::currentMSecsSinceEpoch());
    // Coalesce the entire snapshot before starting a delivery.
    if (sending.isEmpty() && !timer.isActive())
        timer.start(0);
}

void AlertDelivery::clear() {
    ++generation;
    queue.pending.clear();
    timer.stop();
    targets.clear();
}

void AlertDelivery::showTrayMessage(const GameAlert &alert) {
    if (!tray->isVisible() || !QSystemTrayIcon::supportsMessages()) {
        emit fallback(alert.gameId, alert.day, alert.body, alert.type);
        return;
    }
    // Qt only reports messageClicked(), with no platform receipt.
    targets = {{1, {{"tray", "open"}}, alert.gameId, alert.day, alert.isReminder(), QDeadlineTimer(clickLifetime)}};
    tray->showMessage(alert.title, alert.body, QSystemTrayIcon::Information, 5000);
}

void AlertDelivery::drain() {
    queue.prune(QDateTime::currentMSecsSinceEpoch());
    if (queue.pending.isEmpty() || !sending.isEmpty())
        return;
    const auto alert = queue.pending.takeFirst();
    if (alert.banner) {
        timer.start(6500);
        emit fallback(alert.gameId, alert.day, alert.body, alert.type);
        return;
    }
    if (!native) {
        timer.start(5000);
        showTrayMessage(alert);
        return;
    }
#ifdef SPORTS_NOTIFICATIONS
    sending.insert("default", "open");
    earlyClicks.clear();
    closedEarly.clear();
    QStringList actions{"default", tr("Open")};
    const auto addAction = [&](const QString &action, const QString &label) {
        const auto key = QUuid::createUuid().toString(QUuid::Id128);
        sending.insert(key, action);
        actions << key << label;
    };
    if (alert.isReminder()) {
        if (alert.listen)
            addAction("listen", tr("Listen"));
        if (alert.record)
            addAction("record", tr("Record"));
        addAction("details", tr("Game details"));
        addAction("gameDay", tr("Game Day"));
    } else if (!alert.gameId.isEmpty()) {
        addAction("open", tr("Open game"));
    }
    auto message = QDBusMessage::createMethodCall(service, path, service, "Notify");
    message << QStringLiteral("A Sports App") << uint(0) << QStringLiteral("a-sports-app")
            << alert.title.left(160).toHtmlEscaped() << alert.body.left(320).toHtmlEscaped()
            << actions
            << QVariantMap{{"urgency", QVariant::fromValue(uchar(1))}} << -1;
    const auto epoch = generation;
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 5000), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, alert, epoch](auto *done) {
        const QDBusPendingReply<uint> reply = *done;
        done->deleteLater();
        const uint id = reply.isError() ? 0 : reply.value();
        const auto sender = reply.reply().service();
        const auto sent = std::exchange(sending, {});
        // A preference change can retire a notification while Notify is in flight.
        // Never replay it as a banner or attach a click to a new daemon's ID.
        if (epoch == generation) {
            if (!id || (!sender.isEmpty() && !owner.isNull() && sender != owner)) {
                timer.start(6500);
                emit fallback(alert.gameId, alert.day, alert.body, alert.type);
            } else {
                targets.removeIf([id](const Target &t) { return t.id == id || t.expires.hasExpired(); });
                const Target target{id, sent, alert.gameId, alert.day, alert.isReminder(), QDeadlineTimer(clickLifetime)};
                if (earlyClicks.contains(id)) {
                    activate(target, earlyClicks.value(id));
                } else if (!closedEarly.contains(id)) {
                    if (targets.size() >= maxTargets)
                        targets.removeFirst();
                    targets.append(target);
                }
            }
        }
        if (!timer.isActive())
            drain();
    });
#endif
}

void AlertDelivery::activate(const Target &target, const QString &action) {
    if (target.expires.hasExpired())
        return;
    if (target.reminder)
        emit reminderAction(target.gameId, target.day, action);
    else
        emit openGame(target.gameId, target.day);
}

void AlertDelivery::invoked(uint id, const QString &key) {
    if (!id || key.isEmpty())
        return;
    for (qsizetype i = 0; i < targets.size(); ++i) {
        const auto &target = targets.at(i);
        if (target.id != id || !target.actions.contains(key))
            continue;
        const auto match = targets.takeAt(i);
        activate(match, match.actions.value(key));
        return;
    }
    // ActionInvoked can precede Notify's reply.
    if (sending.contains(key) && !closedEarly.contains(id) && !earlyClicks.contains(id)
        && earlyClicks.size() < maxTargets)
        earlyClicks.insert(id, sending.value(key));
}

void AlertDelivery::closed(uint id, uint) {
    targets.removeIf([id](const Target &target) { return target.id == id; });
    if (!sending.isEmpty() && closedEarly.size() < maxTargets)
        closedEarly.insert(id);
}
