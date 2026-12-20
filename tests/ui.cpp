#include "backend.h"
#include <QGuiApplication>
int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    QQmlApplicationEngine engine;
    loadPrototype(engine, "following");
    return engine.rootObjects().isEmpty();
}
