#include "backend.h"
#include <QQuickStyle>
#include <QQuickWindow>
#include <QtTest>

class PrototypeTests : public QObject {
    Q_OBJECT
    QQmlApplicationEngine engine;
    QQuickWindow *window = nullptr;
    QStringList warnings;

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
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
    }
    void cleanup() { QVERIFY2(warnings.empty(), qPrintable(warnings.join('\n'))); }
    void scenesAndSpoilers() {
        click("hideScore");
        QVERIFY(state("hiddenScore").toBool());
        QCOMPARE(find("heroScore")->property("text").toString(), QString("• – •"));
        click("tab1");
        click("game5");
        QCOMPARE(state("overlay").toString(), QString("Upcoming"));
        QTest::keyClick(window, Qt::Key_Escape);
        click("game3");
        QCOMPARE(state("scene").toString(), QString("arena"));
        QVERIFY(!state("hiddenScore").toBool());
        click("scenes");
        QCOMPARE(state("overlay").toString(), QString("Scenes"));
        QTest::keyClick(window, Qt::Key_Escape);
        QCOMPARE(state("overlay").toString(), QString(""));
        QTest::keyClick(window, Qt::Key_1, Qt::ControlModifier);
        QCOMPARE(state("scene").toString(), QString("fenway"));
        QVERIFY(state("hiddenScore").toBool());
        click("hideScore");
    }
    void radioAndCompact() {
        click("tab3");
        QCOMPARE(state("scene").toString(), QString("boston"));
        click("station1");
        QCOMPARE(state("stationId").toInt(), 1);
        click("rewind");
        QCOMPARE(state("delay").toInt(), 30);
        click("play");
        QVERIFY(!state("playing").toBool());
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 320));
        QVERIFY(state("compact").toBool());
        QVERIFY(state("delay").toInt() >= 30);
        QCOMPARE(state("stationId").toInt(), 1);
        click("liveButton");
        QCOMPARE(state("delay").toInt(), 0);
        QVERIFY(state("playing").toBool());
        click("restore");
        QTRY_COMPARE(window->size(), QSize(1120, 896));
        QCOMPARE(state("page").toInt(), 3);
        click("searchStations");
        QTest::keyClick(window, Qt::Key_W);
        QTest::keyClick(window, Qt::Key_E);
        QVERIFY(find("station0"));
        QVERIFY(!find("station1"));
        click("station0");
        QCOMPARE(state("stationId").toInt(), 0);
    }
    void recordingAndLibrary() {
        click("tab3");
        click("record");
        QVERIFY(state("recordStart").toInt() >= 0);
        click("record");
        QCOMPARE(state("recordStart").toInt(), -1);
        QCOMPARE(state("library").value<QJSValue>().property("length").toInt(), 1);
        click("tab4");
        QCOMPARE(state("page").toInt(), 4);
    }
    void favoritesAndDisplay() {
        click("tab3");
        click("heart2");
        QVERIFY(!find("station2"));
        click("filter");
        QVERIFY(find("station2"));
        click("heart2");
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
