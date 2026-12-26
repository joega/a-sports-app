#include "audio.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QtTest>
#include <iostream>

static const QString airplayId = "airplay-0123456789abcdef0123456789abcdef";

static int fakeCheck() {
    std::string input;
    if (!std::getline(std::cin, input) || std::cin.peek() != EOF)
        return 1;
    const auto request = QJsonDocument::fromJson(QByteArray::fromStdString(input)).object();
    const auto id = request["stationId"].toString();
    if (id == "weei-fm") {
        if (request.size() != 1)
            return 2;
    } else if (!id.startsWith("custom-") || request.size() != 2 ||
               request["streamUrl"] != "https://example.org/music?token=private") {
        return 3;
    }
    auto status = id == "weei-fm" ? QString("ok") : id.mid(7);
    if (status == "slow")
        QThread::msleep(5000);
    if (status == "large")
        std::cout << std::string(2048, ' ');
    if (status == "bad-json")
        std::cout << "junk";
    if (status == "unknown")
        status = request["streamUrl"].toString();
    QJsonObject reply{{"stationId", status == "wrong" ? QString("other") : id},
                      {"status", QStringList{"wrong", "large", "bad-json", "exit"}.contains(status) ? QString("ok") : status}};
    std::cout << QJsonDocument(reply).toJson(QJsonDocument::Compact).toStdString() << std::endl;
    return status == "exit" ? 4 : 0;
}

// Launch this test executable as a child to exercise actual pipe boundaries
// and failures without depending on a shell, interpreter or audio drivers.
static int fakeHelper(QString mode) {
    int generation = 0;
    QString station;
    QString selected;
    int minutes = 30;
    bool foundAirplay = false;
    bool stored = false;
    int airplayScans = 0;
    bool recorderCurrent = false;
    bool denied = false, restoredDefault = false;
    std::string input;
    while (std::getline(std::cin, input)) {
        const auto request = QJsonDocument::fromJson(QByteArray::fromStdString(input)).object();
        const int id = request["id"].toInt();
        const auto op = request["op"].toString();
        if (mode == "live-restart") {
            if (op == "syncDelay" && request["outputId"] == "" && request["delayMs"] == 1700)
                restoredDefault = true;
            if ((op == "outputs" && !restoredDefault) || op == "output" || op == "castOutputs" ||
                op == "airplayOutputs" || op == "sonosOutputs" || op == "rememberAirplay" || op == "tune")
                return 10;
        }
        if (mode == "exit" && op == "play")
            return 4;
        if (mode == "silent") {
            QThread::msleep(3000);
            return 0;
        }
        if (mode == "oversize") {
            std::cout << std::string(65536, 'x') << std::flush;
            continue;
        }
        QJsonObject reply{{"v", mode == "version" ? 2 : 1},
                          {"ok", true},
                          {"id", mode == "id" ? id + 1 : id},
                          {"positionMs", 0},
                          {"durationMs", 65000},
                          {"playing", op == "play"},
                          {"peaks", QJsonArray{0.1, 0.5, 0.7}},
                          {"volume", 0.68}};
        if (mode.startsWith("live")) {
            if (op == "tune") {
                station = request["stationId"].toString();
                generation = request["generation"].toInt();
            }
            if (op == "stop")
                station.clear();
            if (op == "rewind")
                minutes = request["rewindMinutes"].toInt();
            reply["rewindMinutes"] = minutes;
            reply["metadata"] = station.isEmpty() ? "" : "Live program";
            if (station.startsWith("custom-") && op == "tune" && request["streamUrl"] != "https://example.org/music")
                return 3;
            reply["generation"] = generation;
            reply["stationId"] = station;
            reply["state"] = station.isEmpty() ? "idle" : "playing";
            reply["playing"] = !station.isEmpty();
            reply["positionMs"] = op == "seek" ? request["positionMs"].toInt() : 65000;
            if (station.isEmpty()) {
                reply["positionMs"] = reply["durationMs"] = 0;
                reply["peaks"] = QJsonArray{};
            } else if (mode == "live-wrong") {
                reply["stationId"] = "other";
            } else if ((mode == "live-failure" || mode == "live-local-error") && generation == 1) {
                reply["state"] = "error";
                reply["error"] = "Stream unavailable";
                if (mode == "live-failure")
                    reply["stationUnavailable"] = true;
                reply["playing"] = false;
            } else if (mode == "live-retry") {
                if (op == "retryStream" && (request["generation"].toInt() != generation ||
                        request.contains("streamUrl") || request.contains("stationId")))
                    return 11;
                if (op == "tune" || op == "pause") {
                    reply["state"] = op == "pause" ? "paused" : "interrupted";
                    reply["playing"] = false;
                    reply["retryLimit"] = 8;
                    reply["retryAttempt"] = op == "pause" ? 0 : 3;
                    reply["stationUnavailable"] = op == "pause";
                }
            } else if (mode == "live-stall") {
                reply["state"] = "interrupted";
                reply["playing"] = false;
            } else if (op == "pause") {
                reply["state"] = "paused";
                reply["playing"] = false;
            }
        }
        if (mode == "peaks")
            reply["peaks"] = QJsonArray{1.1};
        if (mode == "deferred") {
            reply["peaks"] = QJsonValue::Null;
            reply["peaksDeferred"] = true;
        }
        if (op == "output" || op == "outputs" || op == "castOutputs" || op == "sonosOutputs" ||
            op == "airplayOutputs" || op == "pairAirplay" || op == "rememberAirplay" || op == "forgetAirplay") {
            if (op == "airplayOutputs") {
                ++airplayScans;
                foundAirplay = true;
            }
            const bool restored = op == "output" && request["outputId"] == airplayId && request["stored"].toBool();
            if (restored && (!stored || request["delayMs"].toInt() != 1100 || airplayScans < 2))
                return 8;
            if (op == "pairAirplay") {
                if (request["outputId"] != airplayId || !request["pin"].isString())
                    return 6;
                if (request["pin"] == "0123")
                    selected = airplayId;
                else if (!request["pin"].toString().isEmpty())
                    return 7;
            }
            if (op == "output") {
                if (!request["outputId"].isString())
                    return 5;
                if (request["outputId"] != airplayId || restored)
                    selected = request["outputId"].toString();
            }
            const QJsonObject device{{"id", "usb-1"}, {"name", "USB speakers"}};
            QJsonArray devices{device};
            if (op == "castOutputs" || selected == "cast-test")
                devices.append(QJsonObject{{"id", "cast-test"}, {"name", "Study TV"}});
            if (op == "sonosOutputs" || selected == "sonos-abcdef0123456789")
                devices.append(QJsonObject{{"id", "sonos-abcdef0123456789"}, {"name", "Study + Kitchen"}});
            QJsonObject output{{"selected", selected}, {"busy", op == "output"},
                               {"error", ""}};
            if (foundAirplay)
                devices.append(QJsonObject{{"id", airplayId}, {"name", "Bedroom"}});
            if (op == "output" && request["outputId"] == airplayId && !restored)
                output["pairing"] = airplayId;
            else if (mode.startsWith("live"))
                output["busy"] = false;
            if (selected == airplayId)
                output["paired"] = true;
            if (op == "rememberAirplay" || op == "forgetAirplay") {
                const bool forget = op == "forgetAirplay";
                if (request["outputId"] != airplayId || (forget && !request["stored"].toBool()))
                    return 9;
                stored = !forget;
                const bool ok = mode != "live-restart" || denied;
                denied = !ok;
                output["storage"] = QJsonObject{{"id", airplayId}, {"forget", forget}, {"ok", ok}};
                output["paired"] = stored;
            }
            if (mode == "live-stale" && op == "airplayOutputs" && airplayScans > 1)
                output["error"] = "AirPlay discovery unavailable.";
            if (selected == "bad-airplay") {
                devices.append(QJsonObject{{"id", "airplay-invalid"}, {"name", "Bedroom"}});
            } else if (selected == "bad-pairing") {
                output["pairing"] = "usb-1";
            } else if (selected == "missing-airplay") {
                output["pairing"] = airplayId;
            } else if (selected == "offline") {
                output["busy"] = false;
                output["error"] = "Output disconnected.";
                reply["ok"] = false;
            } else if (selected == "duplicate") {
                devices.append(device);
            } else if (selected == "oversized") {
                devices.append(QJsonObject{{"id", "usb-2"}, {"name", QString(65, QChar(0xe9))}});
            } else if (selected == "whitespace") {
                devices.append(QJsonObject{{"id", "usb-2"}, {"name", " Headphones"}});
            } else if (selected == "count") {
                for (int i = 0; i < 32; ++i)
                    devices.append(QJsonObject{{"id", QString::number(i)}, {"name", "Speakers"}});
            } else if (selected == "invalid") {
                output["selected"] = "bad id";
            } else if (selected == "partial") {
                output.remove("busy");
            } else if (selected == "long-error") {
                output["error"] = QString(257, 'x');
            }
            output["devices"] = devices;
            reply["output"] = output;
        }
        if (mode == "live-recorder") {
            if (op == "dvr") {
                const auto action = request["dvr"].toObject()["action"].toString();
                if (action == "updateLogin")
                    recorderCurrent = true;
                else if (action != "refresh")
                    return 12;
                reply["result"] = QJsonObject{{"action", action}};
            }
            reply["library"] = QJsonObject{{"revision", 1}, {"available", true}, {"loginEnabled", true},
                                           {"loginSupported", true}, {"loginUpdateAvailable", !recorderCurrent},
                                           {"schedulerReadiness", "idle"}, {"activeCount", 0}};
        }
        const auto bytes = QJsonDocument(reply).toJson(QJsonDocument::Compact).toStdString();
        std::cout << bytes.substr(0, 10) << std::flush;
        QThread::msleep(5);
        std::cout << bytes.substr(10) << '\n' << std::flush;
        if (op == "output" && mode == "event") {
            auto output = reply["output"].toObject();
            output["busy"] = false;
            reply["output"] = output;
            reply["id"] = 0;
            std::cout << QJsonDocument(reply).toJson(QJsonDocument::Compact).toStdString()
                      << '\n' << std::flush;
        }
        if (mode == "live" && generation == 2 && op == "tune") {
            reply["id"] = 0;
            reply["generation"] = 1;
            reply["stationId"] = "weei-fm";
            reply["state"] = "interrupted";
            reply["playing"] = false;
            std::cout << QJsonDocument(reply).toJson(QJsonDocument::Compact).toStdString()
                      << '\n' << std::flush;
        }
    }
    return 0;
}

class AudioTests : public QObject {
    Q_OBJECT
  private slots:
    void gameWindow() {
        const auto instant = [](const QString &iso) { return QDateTime::fromString(iso, Qt::ISODate).toMSecsSinceEpoch(); };
        const auto start = instant("2028-07-01T03:30:00Z");
        const auto window = Audio::gameWindow(start, 165, "America/New_York");
        QCOMPARE(window.value("date").toString(), "2028-06-30");
        QCOMPARE(window.value("startTime").toString(), "23:30");
        QCOMPARE(window.value("endTime").toString(), "02:15");
        QVERIFY(Audio::gameWindow(start, 165, "Not/AZone").isEmpty());
        QVERIFY(Audio::gameWindow(start, 0, "UTC").isEmpty());
        QVERIFY(Audio::gameWindow(instant("2028-03-12T06:30:00Z"), 120, "America/New_York").isEmpty());
        QVERIFY(Audio::gameWindow(instant("2028-11-05T06:30:00Z"), 120, "America/New_York").isEmpty());
    }
    void unavailable() {
        QTemporaryDir dir;
        Audio audio(dir.filePath("absent"));
        audio.retry();
        QTRY_VERIFY(!audio.error().isEmpty());
        QVERIFY(!audio.ready());
        QVERIFY(!audio.playing());
    }
    void badReplies_data() {
        QTest::addColumn<QString>("mode");
        for (const char *name : {"id", "version", "peaks", "deferred", "oversize", "silent"})
            QTest::newRow(name) << QString::fromLatin1(name);
    }
    void badReplies() {
        QFETCH(QString, mode);
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", mode}, 900);
        audio.retry();
        QTRY_VERIFY(!audio.error().isEmpty());
        QVERIFY(!audio.ready());
        QVERIFY(audio.peaks().isEmpty());
    }
    void interrupted() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "exit"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        QCOMPARE(audio.peaks().size(), 3);
        audio.selectOutput("usb-1");
        QTRY_COMPARE(audio.outputId(), "usb-1");
        QVERIFY(audio.outputBusy());
        audio.play();
        QTRY_VERIFY(!audio.error().isEmpty());
        QVERIFY(audio.outputId().isEmpty());
        QVERIFY(audio.outputDevices().isEmpty());
        QVERIFY(!audio.outputBusy());
        QVERIFY(audio.outputError().isEmpty());
        QVERIFY(!audio.playing());
        QVERIFY(audio.peaks().isEmpty());
        audio.retry();
        QTRY_VERIFY(audio.ready());
        QVERIFY(audio.error().isEmpty());
        QVERIFY(!audio.playing());
    }
    void sampleOutputs() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "event"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        QSignalSpy updates(&audio, &Audio::outputChanged);
        QSignalSpy replies(&audio, &Audio::timelineChanged);
        for (int i = 0; i < 100; ++i) {
            audio.refreshOutputs();
            QVERIFY(audio.outputBusy());
            audio.selectOutput("bad id");
            audio.selectOutput(QString(65, 'a'));
            audio.selectOutput(i == 99 ? "usb-1" : "other");
        }
        QTRY_COMPARE(updates.count(), 4); // scan start, list, opening, then unsolicited completion
        QCOMPARE(replies.count(), 2);
        QCOMPARE(audio.outputId(), "usb-1");
        QVERIFY(!audio.outputBusy());
        QCOMPARE(audio.outputDevices().size(), 1);
        const auto device = audio.outputDevices().first().toMap();
        QCOMPARE(device["id"].toString(), "usb-1");
        QCOMPARE(device["name"].toString(), "USB speakers");
        audio.play();
        QTRY_VERIFY(audio.playing());
        QCOMPARE(updates.count(), 4);
        QCOMPARE(audio.outputId(), "usb-1");
        audio.selectOutput("");
        QTRY_VERIFY(audio.outputId().isEmpty());
        QVERIFY(audio.ready());
    }
    void castOutputs() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.tune("wbz-fm");
        QTRY_VERIFY(audio.playing());
        audio.discoverCast();
        QVERIFY(audio.outputBusy());
        QTRY_COMPARE(audio.outputDevices().size(), 2);
        QCOMPARE(audio.outputDevices().last().toMap()["name"].toString(), "Study TV");
        audio.selectOutput("cast-test");
        QTRY_COMPARE(audio.outputId(), "cast-test");
        QVERIFY(audio.playing());
        audio.selectOutput("");
        QTRY_VERIFY(audio.outputId().isEmpty());
        QCOMPARE(audio.stationId(), "wbz-fm");
    }
    void sonosOutputs() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.refreshOutputs();
        QTRY_COMPARE(audio.outputDevices().size(), 1);
        audio.discoverSonos();
        QVERIFY(audio.outputBusy());
        QTRY_COMPARE(audio.outputDevices().size(), 2);
        const auto group = audio.outputDevices().last().toMap();
        QCOMPARE(group["name"].toString(), "Study + Kitchen");
        QVERIFY(audio.outputId().isEmpty());
        audio.selectOutput(group["id"].toString());
        QTRY_COMPARE(audio.outputId(), "sonos-abcdef0123456789");
        audio.selectOutput("");
        QTRY_VERIFY(audio.outputId().isEmpty());
        QCOMPARE(audio.state(), "idle");
    }
    void airplayPairing() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        QSignalSpy replies(&audio, &Audio::timelineChanged);
        audio.selectOutput("airplay-short");
        audio.selectOutput(airplayId + "0");
        audio.selectOutput("airplay-" + QString(32, 'g'));
        audio.discoverAirplay();
        QTRY_COMPARE(audio.outputDevices().size(), 2);
        QCOMPARE(replies.count(), 1);
        audio.selectOutput(airplayId);
        QTRY_COMPARE(audio.pairingId(), airplayId);
        QVERIFY(audio.outputBusy());
        QVERIFY(audio.outputId().isEmpty());
        audio.pairAirplay("usb-1", "0123");
        for (const char *bad : {"123", "12345", "12a4", "1234\n", "１２３４"})
            audio.pairAirplay(airplayId, QString::fromUtf8(bad));
        audio.pairAirplay(airplayId, "");
        QTRY_VERIFY(audio.pairingId().isEmpty());
        QCOMPARE(replies.count(), 3);
        QVERIFY(audio.ready() && audio.outputId().isEmpty() && !audio.outputBusy());
        audio.selectOutput(airplayId);
        QTRY_COMPARE(audio.pairingId(), airplayId);
        audio.pairAirplay(airplayId, "0123");
        QTRY_COMPARE(audio.outputId(), airplayId);
        QVERIFY(audio.pairingId().isEmpty());
        QCOMPARE(audio.state(), "idle");
        audio.selectOutput("");
        QTRY_VERIFY(audio.outputId().isEmpty());
    }
    void reconnectOutput() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live-stale", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.discoverAirplay();
        QTRY_COMPARE(audio.outputDevices().size(), 2);
        audio.reconnectOutput(airplayId, 0, false);
        QVERIFY(audio.outputBusy());
        QTRY_VERIFY(!audio.outputBusy());
        QVERIFY(!audio.outputError().isEmpty() && audio.outputId().isEmpty() && audio.pairingId().isEmpty());
        // A successful scan that finds a different receiver must never select it.
        audio.reconnectOutput("cast-1123456789abcdef0123456789abcdef", 0, false);
        QTRY_VERIFY(!audio.outputBusy());
        QVERIFY(audio.outputError().contains("Saved output unavailable") && audio.outputId().isEmpty());
        QCOMPARE(audio.state(), "idle");
    }

    void noNetworkDiscovery() {
        for (const auto &args : {QStringList{"--fake", "sample"},
                                 QStringList{"--fake", "live", "--live", "--null-output"}}) {
            Audio audio(QCoreApplication::applicationFilePath(), args);
            audio.retry();
            QTRY_VERIFY(audio.ready());
            audio.discoverSonos();
            audio.discoverCast();
            audio.discoverAirplay();
            QVERIFY(!audio.outputBusy());
            QVERIFY(audio.outputDevices().isEmpty());
        }
    }
    void outputDuringTune() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.selectOutput("usb-1");
        audio.tune("wbz-fm");
        QTRY_VERIFY(audio.playing());
        QCOMPARE(audio.outputId(), "usb-1");
        audio.selectOutput("offline");
        QTRY_COMPARE(audio.outputError(), "Output disconnected.");
        QCOMPARE(audio.outputId(), "offline");
        QVERIFY(audio.error().isEmpty());
        QVERIFY(audio.playing());
        audio.selectOutput("");
        QTRY_VERIFY(audio.outputError().isEmpty());
        QVERIFY(audio.playing());
    }
    void malformedOutputs() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "sample"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        for (const char *bad : {"duplicate", "oversized", "whitespace", "count", "invalid",
                                "partial", "long-error", "bad-airplay", "bad-pairing", "missing-airplay"}) {
            audio.selectOutput("usb-1");
            QTRY_VERIFY(audio.outputBusy());
            QVERIFY(audio.outputError().isEmpty());
            audio.selectOutput(bad);
            QTRY_VERIFY(!audio.outputError().isEmpty());
            QVERIFY(!audio.outputBusy());
            QCOMPARE(audio.outputId(), "usb-1");
            QCOMPARE(audio.outputDevices().size(), 1);
            QVERIFY(audio.ready());
        }
    }
    void customRadio() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        for (const auto *bad : {"file:///etc/hosts", "https://user:secret@test.com",
                                "https://host:0", "https://host/path#fragment", "http://"})
            QVERIFY(!audio.validStreamUrl(bad));
        audio.setRewindMinutes(5);
        QTRY_COMPARE(audio.rewindMinutes(), 5);
        audio.tuneCustom("wbz-fm", "https://example.org/music");
        audio.tuneCustom("custom-one", "ftp://example.org/music");
        QCOMPARE(audio.state(), "idle");
        audio.tuneCustom("custom-one", "https://example.org/music");
        QTRY_COMPARE(audio.stationId(), "custom-one");
        QCOMPARE(audio.metadata(), "Live program");
        audio.setRewindMinutes(0);
        QTRY_COMPARE(audio.rewindMinutes(), 0);
        audio.stop();
        QTRY_VERIFY(audio.metadata().isEmpty());
    }
    void retryInterruptedStream() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live-retry", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.tune("weei-fm");
        QTRY_COMPARE(audio.retryAttempt(), 3);
        QCOMPARE(audio.retryLimit(), 8);
        QVERIFY(!audio.stationUnavailable());
        audio.pause();
        QTRY_VERIFY(audio.stationUnavailable());
        QCOMPARE(audio.state(), "paused");
        QCOMPARE(audio.retryAttempt(), 0);
        QVERIFY(audio.error().isEmpty());
        audio.retryStream();
        QTRY_VERIFY(audio.playing());
        QCOMPARE(audio.stationId(), "weei-fm");
        QCOMPARE(audio.retryLimit(), 0);
        QVERIFY(!audio.stationUnavailable());
    }
    void consecutiveSkips() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.tune("weei-fm");
        QTRY_COMPARE(audio.positionMs(), 65000);
        // No event processing between presses. Exercise both in-flight
        // and coalesced seeks, including reversals at the buffer boundary.
        audio.skip(-30000);
        audio.skip(-30000);
        QTRY_COMPARE(audio.positionMs(), 5000);
        audio.seek(41000);
        audio.skip(-30000);
        audio.skip(-30000);
        audio.skip(30000);
        QTRY_COMPARE(audio.positionMs(), 30000);
        audio.skip(30000);
        audio.skip(30000);
        QTRY_COMPARE(audio.positionMs(), 65000);
        audio.skip(-30000);
        audio.seek(12000);
        QTRY_COMPARE(audio.positionMs(), 12000);
    }
    void retune() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        QCOMPARE(audio.state(), "idle");
        QVERIFY(!audio.playing());
        QCOMPARE(audio.durationMs(), 0);
        audio.tune("weei-fm");
        audio.tune("wbz-fm");
        QVERIFY(!audio.playing());
        QVERIFY(audio.peaks().isEmpty());
        QTRY_COMPARE(audio.stationId(), "wbz-fm");
        QCOMPARE(audio.state(), "playing");
        QCOMPARE(audio.positionMs(), 65000);
        // The fake also emits an obsolete interruption after acknowledging WBZ.
        QSignalSpy state(&audio, &Audio::stateChanged);
        QSignalSpy timeline(&audio, &Audio::timelineChanged);
        audio.seek(35000);
        QTRY_COMPARE(audio.positionMs(), 35000);
        QCOMPARE(timeline.count(), 1);
        audio.seek(35000);
        QTRY_COMPARE(timeline.count(), 2);
        QCOMPARE(state.count(), 0);
        QCOMPARE(audio.stationId(), "wbz-fm");
        audio.pause();
        QTRY_COMPARE(audio.state(), "paused");
        QCOMPARE(state.count(), 1);
        QVERIFY(!audio.playing());
        audio.goLive();
        QTRY_VERIFY(audio.playing());
        QCOMPARE(audio.positionMs(), audio.durationMs());
        audio.stop();
        QTRY_COMPARE(audio.state(), "idle");
        QVERIFY(audio.peaks().isEmpty());
    }
    void stationCheck() {
        const QString url = "https://example.org/music?token=private";
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live", "--live"});
        QVERIFY(!audio.checkStation("weei-fm"));
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.tune("wbz-fm");
        QTRY_VERIFY(audio.playing());
        audio.seek(12345);
        QTRY_COMPARE(audio.positionMs(), 12345);
        QSignalSpy state(&audio, &Audio::stateChanged);
        QSignalSpy checked(&audio, &Audio::stationChecked);
        QVERIFY(!audio.checkStation("unknown"));
        QVERIFY(!audio.checkStation("weei-fm", url));
        QVERIFY(!audio.checkStation("custom-"));
        QVERIFY(!audio.checkStation("custom-ok"));
        QVERIFY(!audio.checkStation("custom-ok", "file:///music"));
        const auto longest = url.leftJustified(4096, 'x');
        QVERIFY(Audio::validStreamUrl(longest));
        QVERIFY(!audio.checkStation("custom-ok", longest + 'x'));
        QVERIFY(!Audio::validStreamUrl(longest.left(4095) + QString::fromUtf8("é")));
        QVERIFY(!audio.checkStation("custom-a b", url));
        QVERIFY(audio.checkStation("weei-fm"));
        QVERIFY(!audio.checkStation("custom-ok", url));
        QTRY_COMPARE(checked.count(), 1);
        QCOMPARE(checked.takeFirst(), QVariantList({"weei-fm", "ok"}));
        for (const QString status : {"ok", "timeout", "unsupported", "unavailable", "restricted", "invalid"}) {
            const auto id = "custom-" + status;
            QVERIFY(audio.checkStation(id, url));
            QTRY_COMPARE(checked.count(), 1);
            QCOMPARE(checked.takeFirst(), QVariantList({id, status}));
        }
        for (const QString bad : {"wrong", "bad-json", "unknown", "large", "exit"}) {
            const auto id = "custom-" + bad;
            QVERIFY(audio.checkStation(id, url));
            QTRY_COMPARE(checked.count(), 1);
            QCOMPARE(checked.takeFirst(), QVariantList({id, "error"}));
        }
        QCOMPARE(state.count(), 0);
        QCOMPARE(audio.stationId(), "wbz-fm");
        QCOMPARE(audio.positionMs(), 12345);
        QVERIFY(audio.playing());
        QVERIFY(audio.error().isEmpty());
        QVERIFY(!audio.stationUnavailable());
    }
    void cancelStationCheck() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "live", "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        QSignalSpy checked(&audio, &Audio::stationChecked);
        QVERIFY(audio.checkStation("weei-fm"));
        audio.cancelStationCheck();
        QVERIFY(audio.checkStation("custom-slow", "https://example.org/music?token=private"));
        audio.tune("wbz-fm");
        QTRY_VERIFY(audio.playing());
        QVERIFY(!audio.checkStation("weei-fm"));
        audio.cancelStationCheck();
        QVERIFY(audio.checkStation("weei-fm"));
        QTRY_COMPARE(checked.count(), 1);
        QCOMPARE(checked.first(), QVariantList({"weei-fm", "ok"}));
        QVERIFY(audio.playing());
    }
    void noStationCheckInDemo() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "demo"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        QVERIFY(!audio.checkStation("weei-fm"));
    }
    void recoverStation_data() {
        QTest::addColumn<QString>("mode");
        QTest::newRow("stream") << QString("live-failure");
        QTest::newRow("local") << QString("live-local-error");
    }
    void recoverStation() {
        QFETCH(QString, mode);
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", mode, "--live"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.tune("weei-fm");
        QTRY_COMPARE(audio.error(), "Stream unavailable");
        QCOMPARE(audio.stationUnavailable(), mode == "live-failure");
        QVERIFY(audio.ready());
        QVERIFY(!audio.playing());
        audio.tune("weei-fm");
        QVERIFY(!audio.stationUnavailable());
        QTRY_VERIFY(audio.playing());
        QVERIFY(audio.error().isEmpty());
    }
    void badLiveState_data() {
        QTest::addColumn<QString>("mode");
        QTest::newRow("wrong station") << QString("live-wrong");
        QTest::newRow("stalled reconnect") << QString("live-stall");
    }
    void badLiveState() {
        QFETCH(QString, mode);
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", mode, "--live"}, 900);
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.tune("weei-fm");
        if (mode == "live-stall")
            QTRY_COMPARE(audio.state(), "interrupted");
        QTRY_VERIFY(!audio.ready());
        QVERIFY(!audio.error().isEmpty());
    }
    void stalledPlayback() {
        Audio audio(QCoreApplication::applicationFilePath(), {"--fake", "stall"}, 1000);
        audio.retry();
        QTRY_VERIFY(audio.ready());
        audio.play();
        QTRY_VERIFY(audio.playing());
        QTRY_VERIFY(!audio.error().isEmpty());
        QVERIFY(!audio.ready());
    }
};
int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    if (app.arguments().value(1) == "--check-station")
        return argc == 2 ? fakeCheck() : 5;
    if (app.arguments().value(1) == "--fake")
        return fakeHelper(app.arguments().value(2));
    AudioTests tests;
    return QTest::qExec(&tests, argc, argv);
}
#include "audio.moc"
