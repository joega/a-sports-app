#include "backend.h"
#include <QCommandLineParser>
#include <QGuiApplication>
#include <QIcon>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName("a-sports-app");
    app.setApplicationDisplayName("A Sports App");
    app.setDesktopFileName("a-sports-app");
    app.setWindowIcon(QIcon(":/share/a-sports-app.svg"));
    QQuickStyle::setStyle("Basic");
    QCommandLineParser options;
    options.addHelpOption();
    options.addOption({"view", "following, hockey, radio, compact, scores, standings or library", "name",
                       "following"});
    options.addOption({"capture", "Save an image of the rendered window and exit", "file"});
    options.addOption({"size", "Initial size, e.g. 1120x896", "WxH"});
    options.process(app);
    QQmlApplicationEngine engine;
    loadPrototype(engine, options.value("view"));
    if (engine.rootObjects().isEmpty())
        return 1;
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    const auto dimensions = options.value("size").split('x');
    if (dimensions.size() == 2)
        window->resize(dimensions[0].toInt(), dimensions[1].toInt());
    if (options.isSet("capture")) {
        QTimer::singleShot(
            650, &app, [&] { app.exit(window->grabWindow().save(options.value("capture")) ? 0 : 2); });
    }
    return app.exec();
}
