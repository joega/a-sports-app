#include "backend.h"
#include "desktopaccent.h"
#include <QDir>
#include "scenetreatment.h"
#ifdef SPORTS_LAYER_SHELL
#include "tickerplacement.h"
#endif
#include <QQmlContext>
#include "profile.h"
#include "stations.h"
#include "HttpTransport.h"
#include <QPainter>
#include <QPainterPath>
#include <QQuickImageProvider>
#include <QRegularExpression>
#include <QSvgRenderer>
#include <cmath>
#include <numbers>
#if defined(Q_OS_LINUX) && defined(__GLIBC__)
#include <QGuiApplication>
#include <QTimer>
#include <malloc.h>
#endif

ScenePhotos::ScenePhotos() : QQuickImageProvider(QQuickImageProvider::Image) {}

static QImage glassSample(const QImage &small) {
    return small.scaled(380, 305, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
}

QVariantList ScenePhotos::treatments() const {
    QVariantList result;
    for (const auto &look : sceneTreatments)
        result.append(QVariantMap{{"id", look.id}, {"label", look.label}});
    return result;
}

QColor ScenePhotos::treatedColor(const QColor &color, const QString &treatment) const {
    const auto *look = sceneTreatment(treatment);
    return look ? QColor::fromRgba(look->apply(color.rgba())) : color;
}

QImage ScenePhotos::requestImage(const QString &id, QSize *size, const QSize &) {
    // Use the full request as the sample key. Different windows and both
    // sides of a transition can show the same city with different colors.
    static const QRegularExpression valid(QStringLiteral("^([a-z0-9-]+)/([a-z-]+)$"));
    const auto match = valid.match(id);
    const auto *look = match.hasMatch() ? sceneTreatment(match.captured(2)) : nullptr;
    QImage photo;
    if (look)
        photo.load(":/assets/scenes/" + match.captured(1));
    if (photo.isNull()) {
        // A one-pixel result lets QML try a fallback without an Image warning.
        photo = QImage(1, 1, QImage::Format_ARGB32_Premultiplied);
        photo.fill(Qt::transparent);
    } else {
        // Run once during decode, before sampling the glass. No per-frame
        // work or shader dependency, including on Qt Quick's software backend.
        if (look->opacity != 100 || look->saturation != 100) {
            photo.convertTo(QImage::Format_RGB32);
            // Keep Qt accessors out of the inner loop. With a fixed row
            // length and a local treatment the compiler can process pixels
            // in batches, preserving the same integer rounding on every CPU.
            const auto treatment = *look;
            const int width = photo.width(), height = photo.height();
            for (int y = 0; y < height; ++y) {
                auto *line = reinterpret_cast<QRgb *>(photo.scanLine(y));
                for (int x = 0; x < width; ++x)
                    line[x] = treatment.apply(line[x]);
            }
        }
        auto small = photo.scaled(76, 61, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        auto blur = glassSample(small);
        QMutexLocker lock(&mutex);
        samples.insert(id, new QImage(std::move(small)));
        preparedId = id;
        prepared = std::move(blur);
    }
    if (size)
        *size = photo.size();
    return photo;
}

QImage ScenePhotos::sample(const QString &id) {
    QImage small;
    {
        QMutexLocker lock(&mutex);
        const auto *cached = samples.object(id);
        if (!cached)
            return {};
        if (id == preparedId)
            return prepared;
        small = *cached;
    }
    // Overlapping decodes can finish before the GUI takes the earlier
    // result. Repeat only the final scaling step, outside the cache lock.
    return glassSample(small);
}

namespace {
// The preview uses short names. Live IDs are league-qualified, including
// opponents which appear only in schedules and never enter the team picker.
QString markName(const QString &key) {
    static const QHash<QString, QString> originals{
        {"nhl-6", "bru"}, {"nhl-10", "tor"}, {"mlb-2", "bos"}, {"mlb-10", "nyy"},
        {"mlb-16", "chc"}, {"mlb-24", "stl"}, {"mlb-25", "sd"}, {"mlb-19", "lad"},
        {"nba-2", "cel"}, {"nba-8", "det"}, {"nfl-17", "ne"}, {"nfl-2", "buf"}};
    static const QRegularExpression team(
        R"(^(nhl|mlb|nfl|nba|eng\.1|usa\.1|college-football|mens-college-basketball)-([0-9]{1,8})$)");
    const auto match = team.match(key);
    if (!match.hasMatch())
        return originals.values().contains(key) ? key : QString();
    const auto league = match.captured(1);
    if (league == "college-football" || league == "mens-college-basketball")
        return "ncaa-" + match.captured(2);
    if (league == "eng.1" || league == "usa.1")
        return "soccer-" + match.captured(2);
    return originals.value(key, key);
}

// Sample the rendered mark once on image load. Sparse wordmarks like Washington's
// need a light edge on dark glass even though most of the image is transparent.
bool needsLightEdge(const QImage &mark) {
    int solid = 0;
    int dark = 0;
    for (int y = 4; y < mark.height(); y += 8) {
        const auto *line = reinterpret_cast<const QRgb *>(mark.constScanLine(y));
        for (int x = 4; x < mark.width(); x += 8) {
            if (qAlpha(line[x]) < 192)
                continue;
            ++solid;
            if (qGray(qUnpremultiply(line[x])) < 130)
                ++dark;
        }
    }
    return solid && dark * 100 >= solid * 85;
}

class Badges : public QQuickImageProvider {
    // Qt may evict unused textures during a long compact visit. Keep only
    // small, finished team marks. Charge at least 1 KiB per entry so even
    // tiny requests are bounded. Never hold the lock while painting.
    QMutex mutex;
    QCache<QPair<QString, int>, QImage> marks{128 * 1024};

  public:
    Badges() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &key, QSize *size, const QSize &requested) override {
        const auto id = markName(key);
        const int edge = std::min(requested.width(), requested.height());
        const bool small = edge > 1 && edge <= 128 && !id.isEmpty();
        if (small) {
            QMutexLocker lock(&mutex);
            if (const auto *hit = marks.object({id, edge})) {
                if (size)
                    *size = hit->size();
                return *hit;
            }
        }
        const auto path = QStringLiteral(":/assets/teams/") + id;
        const bool vector = id == "bos" || id == "nyy";
        const auto raster = vector || id.isEmpty() ? QImage() : QImage(path);
        if (!vector && raster.isNull()) {
            // Sportray uses a transparent pixel for expected cache misses.
            // Preserve its native size so QML can show the abbreviation.
            QImage empty(1, 1, QImage::Format_ARGB32_Premultiplied);
            empty.fill(Qt::transparent);
            if (size)
                *size = empty.size();
            return empty;
        }
        QImage logo(400, 400, QImage::Format_ARGB32_Premultiplied);
        logo.fill(Qt::transparent);
        QPainter p(&logo);
        p.setRenderHint(QPainter::Antialiasing);
        p.setRenderHint(QPainter::SmoothPixmapTransform);
        if (vector) {
            QSvgRenderer svg(path + ".svg");
            const auto box = svg.defaultSize().scaled(370, 370, Qt::KeepAspectRatio);
            svg.render(
                &p, QRect((400 - box.width()) / 2, (400 - box.height()) / 2, box.width(), box.height()));
        } else {
            const auto box = raster.size().scaled(400, 400, Qt::KeepAspectRatio);
            p.drawImage(QRect((400 - box.width()) / 2, (400 - box.height()) / 2,
                              box.width(), box.height()), raster);
        }
        p.end();
        // Add a fine light keyline to the dark marks so they work on all scenes.
        if (vector || id == "tor" || id == "bru" || needsLightEdge(logo)) {
            QImage ink = logo;
            QPainter mask(&ink);
            mask.setCompositionMode(QPainter::CompositionMode_SourceIn);
            mask.fillRect(ink.rect(), Qt::white);
            mask.end();
            QPainter outline(&logo);
            outline.setCompositionMode(QPainter::CompositionMode_DestinationOver);
            for (int a = 0; a < 24; ++a)
                outline.drawImage(QPointF(8 * std::cos(a * std::numbers::pi / 12),
                                          8 * std::sin(a * std::numbers::pi / 12)),
                                  ink);
        }
        if (requested.isValid())
            logo = logo.scaled(requested, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        if (small) {
            QMutexLocker lock(&mutex);
            marks.insert({id, edge}, new QImage(logo), std::max<qsizetype>(1024, logo.sizeInBytes()));
        }
        if (size)
            *size = logo.size();
        return logo;
    }
};
} // namespace

Frost::Frost() {
    connect(this, &Frost::appearanceChanged, this, [this] { update(); });
}

void Frost::paint(QPainter *p) {
    const QRectF box = boundingRect().adjusted(1, 1, -1, -1);
    if (box.isEmpty())
        return;
    p->setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
    QPainterPath shape;
    shape.addRoundedRect(box, radius, radius);
    p->save();
    p->setClipPath(shape);
    const auto draw = [&](const QImage &image, const QRectF &crop, qreal opacity) {
        if (!image.isNull() && opacity > 0) {
            p->setOpacity(opacity);
            p->drawImage(box, image, QTransform::fromScale(image.width(), image.height()).mapRect(crop));
        }
    };
    draw(sample, region, incoming.isNull() ? 1 - blend : 1);
    draw(incoming, incomingRegion, blend);
    p->restore();
    p->fillPath(shape, tint);
    p->setPen(QPen(QColor(255, 255, 255, 102), 1.5));
    p->drawPath(shape);
}

void loadSportsWindow(QQmlApplicationEngine &engine, QString view, QVariantMap properties) {
    registerScoreTransport();
    static const int frostType = qmlRegisterType<Frost>("Sports", 1, 0, "Frost");
    Q_UNUSED(frostType)
    engine.addImageProvider("badges", new Badges);
    auto *photos = new ScenePhotos;
    engine.addImageProvider("scenes", photos);
    engine.rootContext()->setContextProperty("scenePhotos", photos);
#ifdef SPORTS_LAYER_SHELL
    engine.rootContext()->setContextProperty("tickerPlacement", new TickerPlacement(&engine));
#endif
    if (properties.value("liveMode").toBool()) {
        auto *profile = properties.value("profile").value<Profile *>();
#if defined(Q_OS_LINUX) && !defined(Q_OS_ANDROID)
        if (profile) {
            auto state = qEnvironmentVariable("XDG_STATE_HOME");
            if (!QDir::isAbsolutePath(state))
                state = QDir::homePath() + "/.local/state";
            auto *accent = new DesktopAccent(*profile, state + "/omarchy/current", &engine);
            properties.insert("desktopAccent", QVariant::fromValue(accent));
        }
#endif
        auto *stations = new Stations(profile ? profile->directory() : QString(), &engine);
        if (profile)
            profile->enableBackups(stations);
        properties.insert("stationStore", QVariant::fromValue(stations));
    }
    properties.insert("initialView", view);
    engine.setInitialProperties(properties);
    engine.load(QUrl("qrc:/ui/Main.qml"));
#if defined(Q_OS_LINUX) && defined(__GLIBC__)
    // glibc can keep released surfaces and playback buffers resident in
    // its arenas. Debounce the two transitions separately so restoring the
    // full window never schedules a trim just because playback is idle.
    if (auto *window = engine.rootObjects().value(0)) {
        auto reclaimAfter = [window](const char *signal, const char *condition, int delay,
                                     QQmlEngine *pageEngine = nullptr) {
            auto *timer = new QTimer(window);
            timer->setSingleShot(true);
            timer->setInterval(delay);
            QObject::connect(window, signal, timer, SLOT(start()));
            QObject::connect(timer, &QTimer::timeout, window, [window, condition, pageEngine] {
                if (!window->property(condition).toBool())
                    return;
                // Collect the retired pages' script objects before trimming
                // their arenas, off the switch path. Skip during a drag or
                // while the user is working in an overlay.
                if (pageEngine) {
                    if (QGuiApplication::mouseButtons() || !window->property("overlay").toString().isEmpty())
                        return;
                    pageEngine->collectGarbage();
                }
                malloc_trim(pageEngine ? 0 : 512 * 1024);
            });
        };
        reclaimAfter(SIGNAL(compactChanged()), "compact", 2000, &engine);
        // Do not reclaim between quick retunes or while recording.
        if (window->property("liveMode").toBool())
            reclaimAfter(SIGNAL(playbackIdleChanged()), "playbackIdle", 5000);
    }
#endif
}
