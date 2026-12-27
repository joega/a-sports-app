#include "QuickItems.h"
#include "backend.h"
#include <QDir>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QtTest>

class DemoWindowTests : public QObject {
    Q_OBJECT
    QQmlApplicationEngine engine;
    QQuickWindow *window = nullptr;
    QStringList warnings;
    QObject *session = nullptr;
    QObject *player = nullptr;

    QQuickItem *find(const QString &name) { return QuickItems::visible(window->contentItem(), name); }

    QRectF bounds(const QString &name) {
        auto *item = find(name);
        return item ? item->mapRectToScene(item->boundingRect()) : QRectF();
    }

    void checkStack(const QStringList &names) {
        QRectF previous;
        const QRectF viewport(QPointF(), window->size());
        for (const auto &name : names) {
            const auto box = bounds(name);
            QVERIFY2(box.isValid() && viewport.contains(box), qPrintable(name));
            if (previous.isValid()) {
                QVERIFY2(qAbs(box.left() - previous.left()) < 1, qPrintable(name));
                QVERIFY2(qAbs(box.right() - previous.right()) < 1, qPrintable(name));
                QVERIFY2(box.top() - previous.bottom() >= 10, qPrintable(name));
            }
            previous = box;
        }
    }

    void click(const QString &name) {
        QuickItems::clickCenter(window, name);
    }
    QVariant state(const char *property) const { return window->property(property); }
  private slots:
    void initTestCase() {
        QQuickStyle::setStyle("Basic");
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "following");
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
    void stationPreviews() {
        const QDir originals(":/assets/stations");
        const auto names = originals.entryList({"*.webp"}, QDir::Files);
        QVERIFY(!names.isEmpty());
        for (const auto &name : names) {
            const QImage master(originals.filePath(name));
            QVERIFY2(!master.isNull(), qPrintable(name));
            const QImage preview(":/previews/" + QFileInfo(name).completeBaseName() + ".png");
            const auto expected = master.width() > 256 ? master.scaledToWidth(256, Qt::SmoothTransformation) : master;
            const auto format = QImage::Format_ARGB32_Premultiplied;
            QCOMPARE(preview.convertToFormat(format), expected.convertToFormat(format));
        }
    }
    void overlappingSceneSamples() {
        ScenePhotos photos;
        auto expected = [](const QImage &photo) {
            return photo.scaled(76, 61, Qt::IgnoreAspectRatio, Qt::SmoothTransformation)
                .scaled(380, 305, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        };
        const auto dusk = expected(photos.requestImage("boston/soft-dusk", nullptr, {}));
        const auto mono = expected(photos.requestImage("boston/monochrome", nullptr, {}));
        // The second result can be ready before the first is taken.
        const auto active = photos.sample("boston/monochrome");
        QCOMPARE(active, mono);
        QCOMPARE(photos.sample("boston/soft-dusk"), dusk);
        QVERIFY(photos.sample("missing").isNull());
        for (const auto &city : {"london", "chicago", "dallas", "atlanta", "seattle", "manhattan", "denver"}) {
            const auto key = QString::fromLatin1(city) + "/soft-dusk";
            const auto next = expected(photos.requestImage(key, nullptr, {}));
            QCOMPARE(photos.sample(key), next);
        }
        // Dusk was touched more recently than monochrome. Evicting the
        // oldest key must leave the image held by a visible layer intact.
        QVERIFY(photos.sample("boston/monochrome").isNull());
        QCOMPARE(photos.sample("boston/soft-dusk"), dusk);
        QCOMPARE(active, mono);
    }
    void treatmentColors() {
        ScenePhotos photos;
        const QColor sunset(230, 120, 60, 128);
        QCOMPARE(photos.treatedColor(sunset, "original"), sunset);
        QCOMPARE(photos.treatedColor(sunset, "soft-dusk"), QColor(133, 102, 89, 128));
        const auto mono = photos.requestImage("boston/monochrome", nullptr, {});
        QVERIFY(mono.width() > 1);
        QVERIFY(mono.allGray());
        QVERIFY(photos.sample("boston/monochrome").allGray());
        const auto original = photos.requestImage("boston/original", nullptr, {});
        QVERIFY(!original.allGray());
        // Check the optimized full image against the single-color path
        // used for the gradient, including the last pixel on each axis.
        for (const auto &entry : photos.treatments()) {
            const auto id = entry.toMap()["id"].toString();
            const auto treated = photos.requestImage("boston/" + id, nullptr, {});
            QCOMPARE(treated.size(), original.size());
            for (int y : {0, original.height() / 2, original.height() - 1}) {
                for (int x : {0, original.width() / 2, original.width() - 1})
                    QCOMPARE(treated.pixel(x, y), photos.treatedColor(original.pixelColor(x, y), id).rgba());
            }
        }
        QVERIFY(!photos.sample("boston/original").allGray());
        QVERIFY(photos.sample("boston/monochrome").allGray());
        QCOMPARE(photos.requestImage("boston/unknown", nullptr, {}).size(), QSize(1, 1));
    }
    void sceneTransitions() {
        // Exercise the real failure path without changing the shipped assets.
        class MissingPhotos : public ScenePhotos {
          public:
            QImage requestImage(const QString &id, QSize *size, const QSize &requested) override {
                const bool missing = id.startsWith("yankee/") || id.startsWith("manhattan/");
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
        QCOMPARE(photos->sample("baseball/soft-dusk").size(), QSize(380, 305));
        deck->setProperty("requested", "manhattan");
        QCOMPARE(displayed(), "neutral");
        deck->setProperty("cityFallback", "football");
        QCOMPARE(displayed(), "football");
        deck->setProperty("treatment", "monochrome");
        QCOMPARE(displayed(), "football");
        QVERIFY(photos->sample("football/monochrome").allGray());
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
    void backgroundPicker() {
        click("tab3");
        auto *deck = find("sceneBackdrop");
        QVERIFY(deck);
        const auto current = [&] {
            return deck->property("current").value<QObject *>()->property("resource").toString();
        };
        // Software rendering can queue several full-size background decodes.
        // Bound the asynchronous work separately from the immediate UI checks.
        constexpr int decodeTimeoutMs = 15000;
        QTRY_COMPARE_WITH_TIMEOUT(current(), "boston/soft-dusk", decodeTimeoutMs);
        click("settings");
        click("backgroundSettings");
        QCOMPARE(state("overlay").toString(), "Background");
        QTest::keyClick(window, Qt::Key_Right);
        QCOMPARE(session->property("sceneTreatment").toString(), "original");
        QTRY_VERIFY(deck->property("blend").toDouble() > 0);
        click("treatment-dimmed");
        click("treatment-warm-sepia");
        click("treatment-blue-hour");
        click("treatment-monochrome");
        QTRY_COMPARE_WITH_TIMEOUT(current(), "boston/monochrome", decodeTimeoutMs);
        QCOMPARE(session->property("treatmentLabel").toString(), "Black & white");
        QTest::keyClick(window, Qt::Key_Left);
        QCOMPARE(session->property("sceneTreatment").toString(), "blue-hour");
        click("backToSettings");
        click("option1");
        click("backgroundSettings");
        click("treatment-soft-dusk");
        QTRY_COMPARE_WITH_TIMEOUT(current(), "boston/soft-dusk", decodeTimeoutMs);
        QCOMPARE(deck->property("blend").toDouble(), 0.);
        click("closeBackground");
        QCOMPARE(state("overlay").toString(), "");
        click("settings");
        click("option1");
        QTest::keyClick(window, Qt::Key_Escape);
        click("tab0");
    }
    void repeatedSportsTabs() {
        click("tab0");
        QPointer<QQuickItem> hero = find("heroScore");
        QVERIFY(hero);
        click("tab1");
        QPointer<QQuickItem> scores = find("browsePanel");
        QVERIFY(scores);
        for (int i = 0; i < 3; ++i) {
            click("tab0");
            QVERIFY(hero && hero == find("heroScore"));
            QVERIFY(scores && !scores->isVisible() && !scores->isEnabled());
            click("tab1");
            QVERIFY(scores && scores == find("browsePanel"));
            QVERIFY(hero && !hero->isVisible() && !hero->isEnabled());
        }
        click("tab3");
        QTRY_VERIFY(!hero && !scores);
        click("tab0");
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
    void keyboardPlayerResize_data() {
        QTest::addColumn<QSize>("compactSize");
        QTest::newRow("short") << QSize(480, 320);
        QTest::newRow("tall") << QSize(480, 480);
    }
    void keyboardPlayerResize() {
        QFETCH(QSize, compactSize);
        const auto original = state("smallSize");
        window->setProperty("smallSize", compactSize);
        click("tab3");
        const auto full = window->size();
        const auto volume = session->property("volume");
        const auto playing = session->property("playing");
        QPointer<QQuickItem> play = find("play");
        QPointer<QQuickItem> mute = find("mute");
        QPointer<QQuickItem> slider = find("volume");
        QVERIFY(play && mute && slider);
        QPointer<QQuickItem> navigation = find("tab3");
        QVERIFY(navigation);
        auto *loader = find("pageLoader");
        QVERIFY(loader);
        for (const auto &name : {"play", "rewind", "waveform", "mute", "volume"}) {
            auto *control = find(name);
            QVERIFY2(control && control->isEnabled(), name);
            control->forceActiveFocus(Qt::TabFocusReason);
            for (bool small : {true, false}) {
                // The controls persist, but the outgoing page must still unload.
                QPointer<QObject> outgoing = loader->property("item").value<QObject *>();
                QVERIFY(outgoing);
                QTest::keyClick(window, Qt::Key_E, Qt::ControlModifier);
                QTRY_COMPARE(state("compact").toBool(), small);
                QTRY_VERIFY2(find(name) && find(name)->hasActiveFocus(), name);
                QCOMPARE(window->size(), small ? compactSize : full);
                auto *surface = find(small ? "compactPlayer" : "radioPlayer");
                QVERIFY(surface);
                QTRY_VERIFY(!outgoing);
                QVERIFY(play);
                QCOMPARE(find("play"), play.data());
                QVERIFY(mute && slider);
                QCOMPARE(find("mute"), mute.data());
                QCOMPARE(find("volume"), slider.data());
                QVERIFY(navigation);
                QCOMPARE(navigation->isVisible(), !small);
                QCOMPARE(navigation->isEnabled(), !small);
                QVERIFY(find("waveform"));
                // Controls for other playback modes should not be built and hidden.
                if (small) {
                    QVERIFY(!surface->findChild<QQuickItem *>("compactSpeed"));
                    QVERIFY(!surface->findChild<QQuickItem *>("compactClip"));
                } else {
                    QVERIFY(!surface->findChild<QQuickItem *>("dockArtwork"));
                    QVERIFY(!surface->findChild<QQuickItem *>("playerBookmark"));
                }
                QCOMPARE(session->property("volume"), volume);
                QCOMPARE(session->property("playing"), playing);
            }
        }
        click("compactButton");
        slider->forceActiveFocus(Qt::TabFocusReason);
        QTest::keyClick(window, Qt::Key_Left);
        QCOMPARE(session->property("volume").toDouble(), volume.toDouble() - 0.05);
        QTest::keyClick(window, Qt::Key_PageDown);
        QCOMPARE(session->property("volume").toDouble(), volume.toDouble() - 0.15);
        QTest::keyClick(window, Qt::Key_Right);
        QTest::keyClick(window, Qt::Key_PageUp);
        QCOMPARE(session->property("volume").toDouble(), volume.toDouble());
        const auto center = slider->mapToScene(slider->boundingRect().center()).toPoint();
        // The demo is entirely in memory. Check limits and keep normal
        // pointer adjustment available beside the secondary button.
        QTest::keyClick(window, Qt::Key_End);
        QCOMPARE(session->property("volume").toDouble(), 1.);
        QTest::keyClick(window, Qt::Key_Home);
        QCOMPARE(session->property("volume").toDouble(), 0.);
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, center);
        QVERIFY(qAbs(session->property("volume").toDouble() - 0.5) < 0.01);
        QVERIFY(QMetaObject::invokeMethod(session, "setVolume", Q_ARG(QVariant, volume)));
        QTest::mouseClick(window, Qt::RightButton, Qt::NoModifier, center);
        QCOMPARE(session->property("volume").toDouble(), 0.);
        QTest::mouseClick(window, Qt::RightButton, Qt::NoModifier, center);
        QCOMPARE(session->property("volume").toDouble(), volume.toDouble());
        click("mute");
        QCOMPARE(session->property("volume").toDouble(), 0.);
        QVERIFY(find("compactVolume"));
        QCOMPARE(find("compactVolume")->property("text").toString(), "Muted");
        click("restore");
        QVERIFY(slider);
        QCOMPARE(slider->property("value").toDouble(), 0.);
        click("mute");
        QCOMPARE(session->property("volume"), volume);
        window->setProperty("smallSize", original);
        click("tab0");
    }
    void radioAndCompact() {
        const auto fullSize = window->size();
        click("tab3");
        QCOMPARE(state("scene").toString(), QString("boston"));
        click("station-wbz-fm");
        QCOMPARE(session->property("stationId").toString(), QString("wbz-fm"));
        click("rewind");
        QCOMPARE(session->property("delay").toInt(), 30);
        click("play");
        QVERIFY(!session->property("playing").toBool());
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        QVERIFY(state("compact").toBool());
        QVERIFY(!find("compactMatchup"));
        QVERIFY(bounds("compactStations").bottom() < bounds("compactPlayer").top());
        QVERIFY(session->property("delay").toInt() >= 30);
        QCOMPARE(session->property("stationId").toString(), QString("wbz-fm"));
        click("liveButton");
        QCOMPARE(session->property("delay").toInt(), 0);
        QVERIFY(session->property("playing").toBool());
        click("restore");
        QTRY_COMPARE(window->size(), fullSize);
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
    void playbackCues() {
        const auto label = [&](const QString &name) {
            auto *target = find(name);
            return target ? target->property("text").toString() : QString();
        };
        const auto fullSize = window->size();
        click("tab3");
        click("liveButton");
        QCOMPARE(label("liveButton"), "●  LIVE");
        click("rewind");
        QVERIFY(label("playbackStatus").contains("0:30 behind live"));
        QCOMPARE(label("liveButton"), "Go live");
        QVERIFY(bounds("playbackStatus").bottom() < bounds("waveform").top());
        QVERIFY(bounds("waveform").bottom() < bounds("play").top());
        click("play");
        QVERIFY(label("playbackStatus").startsWith("Paused"));
        QVERIFY(find("play"));
        QCOMPARE(find("play")->property("hint").toString(), "Resume");
        click("tab0");
        QVERIFY(label("playerContext").startsWith("Paused"));
        QCOMPARE(label("liveButton"), "Go live");
        QVERIFY(label("dockDelay").startsWith("−0:3"));
        QVERIFY(bounds("dockDelay").bottom() < bounds("liveButton").top());
        const auto normalWave = bounds("waveform");
        const auto normalPx = find("liveButton")->property("px");
        // A wider fallback font can push both labels past the minimum dock width.
        QVERIFY(find("liveButton")->setProperty("px", 22));
        QVERIFY(!find("liveButton")->property("truncated").toBool());
        const auto pausedWave = bounds("waveform");
        click("play");
        QVERIFY(label("playerContext").startsWith("Delayed"));
        QCOMPARE(bounds("waveform"), pausedWave);
        click("liveButton");
        QVERIFY(!find("dockDelay"));
        QCOMPARE(label("liveButton"), "●  LIVE");
        QCOMPARE(bounds("waveform"), pausedWave);
        QVERIFY(!find("liveButton")->property("truncated").toBool());
        QVERIFY(find("liveButton")->setProperty("px", normalPx));
        QCOMPARE(bounds("waveform"), normalWave);
        click("rewind");
        click("play");
        click("compactButton");
        for (const auto size : {QSize(360, 240), QSize(480, 480)}) {
            window->resize(size);
            QTRY_COMPARE(window->size(), size);
            QTRY_VERIFY(bounds("compactPlayer").bottom() <= size.height()
                        && bounds("compactPlayer").bottom() > size.height() - 20);
            QVERIFY(QQuickTest::qWaitForPolish(window));
            QVERIFY(label("liveButton").contains("Paused"));
            QVERIFY(bounds("waveform").right() < bounds("liveButton").left());
            QVERIFY(bounds("waveform").bottom() < bounds("play").top());
        }
        click("play");
        QVERIFY(!label("liveButton").contains("Paused"));
        QVERIFY(label("liveButton").contains("Go live"));
        click("liveButton");
        QCOMPARE(label("liveButton"), "●  LIVE");
        click("restore");
        QTRY_COMPARE(window->size(), fullSize);
    }
    void sizesAndTabs() {
        for (auto size : {QSize(760, 560), QSize(1400, 1120), QSize(1280, 720), QSize(800, 960)}) {
            window->resize(size);
            QRectF dock;
            for (int i = 0; i < 5; i++) {
                click(QString("tab%1").arg(i));
                QCOMPARE(state("page").toInt(), i);
                QVERIFY(find("play"));
                // Software grabs are physical pixels even when the returned
                // QImage carries a device pixel ratio of 1.
                QCOMPARE(window->size(), size);
                QCOMPARE(window->grabWindow().size(), size * window->devicePixelRatio());
                if (i == 3) {
                    checkStack({"radioPlayer", "radioDirectory"});
                    QVERIFY(!find("playerStrip"));
                    continue;
                }
                if (!i) {
                    QVERIFY(!find("favoriteStations"));
                    checkStack({"followingScores", "playerStrip"});
                    QVERIFY(bounds("matchupActions").bottom() < bounds("followingScores").top());
                    dock = bounds("playerStrip");
                } else {
                    checkStack({"browsePanel", "playerStrip"});
                    QCOMPARE(bounds("playerStrip"), dock);
                }
                QVERIFY(!find("dockTitle")->property("text").toString().isEmpty());
                QVERIFY(bounds("playerStrip").contains(bounds("dockArtwork")));
                QVERIFY(bounds("dockArtwork").right() < bounds("dockTitle").left());
                QVERIFY(bounds("playerContext").right() < bounds("rewind").left());
                QVERIFY(bounds("forward").right() < bounds("waveform").left());
                QVERIFY(bounds("waveform").right() < bounds("liveButton").left());
                QVERIFY(bounds("liveButton").right() < bounds("mute").left());
            }
        }
    }
    void compactLaunchDefersNavigation() {
        QQmlApplicationEngine local;
        connect(&local, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(local, "compact");
        auto *mini = qobject_cast<QQuickWindow *>(local.rootObjects().value(0));
        QVERIFY(mini);
        QVERIFY(QTest::qWaitForWindowExposed(mini));
        auto *header = mini->findChild<QObject *>("desktopHeader");
        QVERIFY(header);
        QVERIFY(!header->property("item").value<QObject *>());
        QuickItems::clickCenter(mini, "restore");
        QTRY_VERIFY(QuickItems::visible(mini->contentItem(), "tab0"));
        QVERIFY(header->property("item").value<QObject *>());
        mini->close();
    }
};

QTEST_MAIN(DemoWindowTests)
#include "ui.moc"
