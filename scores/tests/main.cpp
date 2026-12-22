#include "LocalServer.h"
#include <QQmlContext>
#include <QQmlEngine>
#include <QtQuickTest>

class Setup : public QObject
{
    Q_OBJECT
public slots:
    void applicationAvailable() { registerScoreTransport(); }

    void qmlEngineAvailable(QQmlEngine *engine)
    {
        auto *server = new LocalServer(engine);
        auto *http = new HttpTransport(server->serverPort(), engine, 600);
        auto *bulkHttp = new HttpTransport(server->serverPort(), engine);
        engine->rootContext()->setContextProperty("localServer", server);
        engine->rootContext()->setContextProperty("localHttp", http);
        engine->rootContext()->setContextProperty("bulkHttp", bulkHttp);
    }
};

QUICK_TEST_MAIN_WITH_SETUP(scores, Setup)
#include "main.moc"
