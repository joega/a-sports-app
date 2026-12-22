#include "LocalServer.h"
#include <QFont>
#include <QGuiApplication>
#include <QQmlContext>
#include <QQmlEngine>
#include <QtQuickTest>

class Setup : public QObject
{
    Q_OBJECT
public slots:
    void applicationAvailable()
    {
        registerScoreTransport();
#if defined(Q_OS_MACOS) || defined(Q_OS_WIN)
        // The offscreen theme supplies "Sans Serif" even for native controls
        // that inherit the application font before QML applies its own family.
        if (QGuiApplication::platformName() == "offscreen") {
            QFont font = QGuiApplication::font();
#ifdef Q_OS_MACOS
            font.setFamily("Helvetica Neue");
#else
            font.setFamily("Segoe UI");
#endif
            QGuiApplication::setFont(font);
        }
#endif
    }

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
