#include "backend.h"
#include <QQmlComponent>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QtTest>

class PrototypeTests : public QObject {
    Q_OBJECT
    QQmlApplicationEngine engine;
    QQuickWindow *window = nullptr;
    QStringList warnings;
    QObject *session = nullptr;
    QObject *player = nullptr;

    static QQuickItem *lookup(QQuickItem *parent, const QString &name) {
        if (!parent->isVisible())
            return nullptr;
        if (parent->objectName() == name)
            return parent;
        for (auto *child : parent->childItems())
            if (auto *match = lookup(child, name))
                return match;
        return nullptr;
    }

    QQuickItem *find(const QString &name) { return lookup(window->contentItem(), name); }

    void click(const QString &name) {
        QCoreApplication::processEvents();
        auto *item = find(name);
        QVERIFY2(item, qPrintable(name));
        auto point = item->mapToScene(item->boundingRect().center()).toPoint();
        QVERIFY2(QRect(QPoint(), window->size()).contains(point), qPrintable(name));
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, point);
        QCoreApplication::processEvents();
    }
    QVariant state(const char *property) const { return window->property(property); }
  private slots:
    void initTestCase() {
        QQuickStyle::setStyle("Basic");
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadPrototype(engine, "following");
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().at(0));
        QVERIFY(window);
        session = window->findChild<QObject *>("session");
        QVERIFY(session);
        player = session->property("player").value<QObject *>();
        QVERIFY(player);
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
    }
    void cleanup() {
        QCOMPARE(player, session->property("player").value<QObject *>());
        QCOMPARE(session, window->findChild<QObject *>("session"));
        QVERIFY2(warnings.empty(), qPrintable(warnings.join('\n')));
    }
    void sceneTransitions() {
        // Exercise the real failure path without changing the shipped assets.
        class MissingPhotos : public ScenePhotos {
          public:
            QImage requestImage(const QString &id, QSize *size, const QSize &requested) override {
                const bool missing = id == "yankee" || id == "manhattan";
                return ScenePhotos::requestImage(missing ? "missing" : id, size, requested);
            }
        };
        QQmlEngine local;
        connect(&local, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        auto *photos = new MissingPhotos;
        local.addImageProvider("scenes", photos);
        local.rootContext()->setContextProperty("scenePhotos", photos);
        QQmlComponent component(&local, QUrl("qrc:/ui/SceneBackdrop.qml"));
        QScopedPointer<QObject> deck(component.createWithInitialProperties({
            {"width", 1400}, {"height", 1120}, {"requested", "yankee"},
            {"synchronous", true}, {"motion", true}}));
        QVERIFY2(deck, qPrintable(component.errorString()));
        const auto displayed = [&] { return deck->property("displayed").toString(); };
        const auto blend = [&] { return deck->property("blend").toDouble(); };
        QCOMPARE(displayed(), "baseball");
        QCOMPARE(photos->sample("baseball").size(), QSize(380, 305));
        deck->setProperty("requested", "manhattan");
        QCOMPARE(displayed(), "neutral");
        deck->setProperty("cityFallback", "football");
        QCOMPARE(displayed(), "football");
        deck->setProperty("cityFallback", "soccer");
        QCOMPARE(displayed(), "soccer");
        deck->setProperty("cityFallback", "neutral");
        QCOMPARE(displayed(), "neutral");
        deck->setProperty("requested", "arena");
        QCOMPARE(displayed(), "arena");
        deck->setProperty("synchronous", false);
        deck->setProperty("requested", "yankee");
        QCOMPARE(displayed(), "arena");
        QTRY_VERIFY(blend() > 0);
        QCOMPARE(displayed(), "baseball");
        deck->setProperty("motion", false);
        QCOMPARE(blend(), 0);
        QCOMPARE(displayed(), "baseball");
        for (const auto *key : {"arena", "soccer", "manhattan", "fenway", "football"})
            deck->setProperty("requested", key);
        QTRY_COMPARE(displayed(), "football");
        QCOMPARE(blend(), 0);
        auto *idle = deck->property("incoming").value<QObject *>();
        QVERIFY(idle);
        QCOMPARE(idle->property("key").toString(), "neutral");
        auto *image = idle->property("photo").value<QObject *>();
        QVERIFY(image && image->property("source").toUrl().isEmpty());
        deck->setProperty("requested", "../teams/bru");
        QCOMPARE(displayed(), "neutral");
    }
    void scenesAndSpoilers() {
        click("hideScore");
        QVERIFY(session->property("hiddenScore").toBool());
        QCOMPARE(find("heroScore")->property("text").toString(), QString("• – •"));
        const auto station = session->property("stationId");
        click("tab1");
        click("game-nfl-ne-buf");
        QCOMPARE(state("overlay").toString(), QString("Upcoming"));
        QTest::keyClick(window, Qt::Key_Escape);
        click("game-nhl-bru-tor");
        QCOMPARE(station, session->property("stationId"));
        QCOMPARE(session->property("gameId").toString(), QString("nhl-bru-tor"));
        QCOMPARE(state("scene").toString(), QString("arena"));
        QVERIFY(!session->property("hiddenScore").toBool());
        click("scenes");
        QCOMPARE(state("overlay").toString(), QString("Scenes"));
        QTest::keyClick(window, Qt::Key_Escape);
        QCOMPARE(state("overlay").toString(), QString(""));
        QTest::keyClick(window, Qt::Key_1, Qt::ControlModifier);
        QCOMPARE(state("scene").toString(), QString("fenway"));
        QVERIFY(session->property("hiddenScore").toBool());
        click("hideScore");
    }
    void radioAndCompact() {
        click("tab3");
        QCOMPARE(state("scene").toString(), QString("boston"));
        click("station-wbz-fm");
        QCOMPARE(session->property("stationId").toString(), QString("wbz-fm"));
        click("rewind");
        QCOMPARE(session->property("delay").toInt(), 30);
        click("play");
        QVERIFY(!session->property("playing").toBool());
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 320));
        QVERIFY(state("compact").toBool());
        QVERIFY(session->property("delay").toInt() >= 30);
        QCOMPARE(session->property("stationId").toString(), QString("wbz-fm"));
        click("liveButton");
        QCOMPARE(session->property("delay").toInt(), 0);
        QVERIFY(session->property("playing").toBool());
        click("restore");
        QTRY_COMPARE(window->size(), QSize(1120, 896));
        QCOMPARE(state("page").toInt(), 3);
        click("searchStations");
        QTest::keyClick(window, Qt::Key_W);
        QTest::keyClick(window, Qt::Key_E);
        QVERIFY(find("station-weei-fm"));
        QVERIFY(!find("station-wbz-fm"));
        click("station-weei-fm");
        QCOMPARE(session->property("stationId").toString(), QString("weei-fm"));
    }
    void recordingAndLibrary() {
        click("tab3");
        click("record");
        QVERIFY(player->property("recordStart").toInt() >= 0);
        click("record");
        QCOMPARE(player->property("recordStart").toInt(), -1);
        QCOMPARE(player->property("library").value<QJSValue>().property("length").toInt(), 1);
        click("tab4");
        QCOMPARE(state("page").toInt(), 4);
    }
    void favoritesAndDisplay() {
        click("tab3");
        click("heart-wscr");
        QVERIFY(!find("station-wscr"));
        click("filter");
        QVERIFY(find("station-wscr"));
        click("heart-wscr");
        click("settings");
        click("option0");
        QVERIFY(state("highContrast").toBool());
        click("option1");
        QVERIFY(!state("motion").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        click("scenes");
        click("option1");
        QCOMPARE(state("scene").toString(), QString("arena"));
        QCOMPARE(state("page").toInt(), 0);
    }
    void sizesAndTabs() {
        for (auto size : {QSize(760, 560), QSize(1400, 1120), QSize(1280, 720), QSize(800, 960)}) {
            window->resize(size);
            for (int i = 0; i < 5; i++) {
                click(QString("tab%1").arg(i));
                QCOMPARE(state("page").toInt(), i);
                QVERIFY(find("play"));
                QCOMPARE(window->grabWindow().deviceIndependentSize().toSize(), size);
            }
        }
    }
};

QTEST_MAIN(PrototypeTests)
#include "ui.moc"
