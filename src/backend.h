#pragma once
#include <QCache>
#include <QImage>
#include <QMutex>
#include <QQmlApplicationEngine>
#include <QQuickImageProvider>
#include <QQuickPaintedItem>

// Active layers hold implicitly shared glass samples even after eviction.
class ScenePhotos : public QQuickImageProvider {
    Q_OBJECT
    Q_PROPERTY(QVariantList treatments READ treatments CONSTANT)
  public:
    ScenePhotos();
    QVariantList treatments() const;
    Q_INVOKABLE QColor treatedColor(const QColor &color, const QString &treatment) const;
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;
    Q_INVOKABLE QImage sample(const QString &id);

  private:
    QMutex mutex;
    // Keep only the latest decode at display size. Older keys need just
    // the small intermediate image for a delayed handoff to another layer.
    QCache<QString, QImage> samples{8};
    QString preparedId;
    QImage prepared;
};

// A frosted pane samples its own portion of the photographic backdrop.
// No screen capture or dependency on a particular scene graph renderer.
class Frost : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QImage frostSample MEMBER sample NOTIFY appearanceChanged)
    Q_PROPERTY(QImage incoming MEMBER incoming NOTIFY appearanceChanged)
    Q_PROPERTY(QRectF incomingRegion MEMBER incomingRegion NOTIFY appearanceChanged)
    Q_PROPERTY(qreal blend MEMBER blend NOTIFY appearanceChanged)
    Q_PROPERTY(QRectF region MEMBER region NOTIFY appearanceChanged)
    Q_PROPERTY(QColor fillTint MEMBER tint NOTIFY appearanceChanged)
    Q_PROPERTY(qreal radius MEMBER radius NOTIFY appearanceChanged)
  public:
    Frost();
    void paint(QPainter *painter) override;
  signals:
    void appearanceChanged();

  private:
    QImage sample, incoming;
    QRectF incomingRegion;
    qreal blend = 0;
    QRectF region;
    QColor tint;
    qreal radius = 20;
};

void loadSportsWindow(QQmlApplicationEngine &engine, QString view, QVariantMap properties = {});
