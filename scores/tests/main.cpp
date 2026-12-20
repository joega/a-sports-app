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
        engine->rootContext()->setContextProperty("localServer", server);
        engine->rootContext()->setContextProperty("localHttp", http);
    }
};

QUICK_TEST_MAIN_WITH_SETUP(scores, Setup)
#include "main.moc"
