#pragma once
#include <QQmlApplicationEngine>
#include <QQuickPaintedItem>

// A frosted pane samples its own portion of the photographic backdrop.
// No screen capture or dependency on a particular scene graph renderer.
class Frost : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QString scene MEMBER scene NOTIFY appearanceChanged)
    Q_PROPERTY(QRectF region MEMBER region NOTIFY appearanceChanged)
    Q_PROPERTY(QColor tint MEMBER tint NOTIFY appearanceChanged)
    Q_PROPERTY(qreal radius MEMBER radius NOTIFY appearanceChanged)
  public:
    Frost();
    void paint(QPainter *painter) override;
  signals:
    void appearanceChanged();

  private:
    QString scene;
    QRectF region;
    QColor tint;
    qreal radius = 20;
};

void loadPrototype(QQmlApplicationEngine &engine, QString view, QVariantMap properties = {});
