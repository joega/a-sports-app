#include "backend.h"
#include "profile.h"
#include "stations.h"
#include "HttpTransport.h"
#include <QPainter>
#include <QPainterPath>
#include <QQuickImageProvider>
#include <QSvgRenderer>
#include <cmath>
#include <numbers>

namespace {
QHash<QString, QImage> frosted;

class Badges : public QQuickImageProvider {
  public:
    Badges() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override {
        const auto path = QStringLiteral(":/assets/teams/") + id;
        QImage logo(400, 400, QImage::Format_ARGB32_Premultiplied);
        logo.fill(Qt::transparent);
        QPainter p(&logo);
        p.setRenderHint(QPainter::Antialiasing);
        p.setRenderHint(QPainter::SmoothPixmapTransform);
        if (id == "bos" || id == "nyy") {
            QSvgRenderer svg(path + ".svg");
            const auto box = svg.defaultSize().scaled(370, 370, Qt::KeepAspectRatio);
            svg.render(
                &p, QRect((400 - box.width()) / 2, (400 - box.height()) / 2, box.width(), box.height()));
        } else {
            p.drawImage(QRect(0, 0, 400, 400), QImage(path + ".png"));
        }
        p.end();
        // Add a fine light keyline to the dark marks so they work on all scenes.
        if (id == "nyy" || id == "tor" || id == "bos" || id == "bru") {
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
    const auto blur = frosted.value(scene);
    if (!blur.isNull()) {
        p->save();
        p->setClipPath(shape);
        p->drawImage(box, blur, QTransform::fromScale(blur.width(), blur.height()).mapRect(region));
        p->restore();
    }
    p->fillPath(shape, tint);
    p->setPen(QPen(QColor(255, 255, 255, 102), 1.5));
    p->drawPath(shape);
}

void loadPrototype(QQmlApplicationEngine &engine, QString view, QVariantMap properties) {
    registerScoreTransport();
    qmlRegisterType<Frost>("Sports", 1, 0, "Frost");
    engine.addImageProvider("badges", new Badges);
    for (const QString &name : {QString("fenway"), QString("boston"), QString("arena")}) {
        QImage photo(":/assets/scenes/" + name + ".png");
        // Downsample once. Smooth upsampling softens the scene behind each card.
        frosted[name] = photo.scaled(76, 61, Qt::IgnoreAspectRatio, Qt::SmoothTransformation)
                            .scaled(380, 305, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    }
    if (properties.value("liveMode").toBool()) {
        auto *profile = properties.value("profile").value<Profile *>();
        auto *stations = new Stations(profile ? profile->directory() : QString(), &engine);
        properties.insert("stationStore", QVariant::fromValue(stations));
    }
    properties.insert("initialView", view);
    engine.setInitialProperties(properties);
    engine.load(QUrl("qrc:/ui/Main.qml"));
}
