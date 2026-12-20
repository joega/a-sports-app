#include "audio.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QtTest>
#include <iostream>

// Launch this test executable as a child to exercise actual pipe boundaries
// and failures without depending on a shell, interpreter or audio drivers.
static int fakeHelper(QString mode) {
    std::string input;
    while (std::getline(std::cin, input)) {
        const auto request = QJsonDocument::fromJson(QByteArray::fromStdString(input)).object();
        const int id = request["id"].toInt();
        const auto op = request["op"].toString();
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
        if (mode == "peaks")
            reply["peaks"] = QJsonArray{1.1};
        const auto bytes = QJsonDocument(reply).toJson(QJsonDocument::Compact).toStdString();
        std::cout << bytes.substr(0, 10) << std::flush;
        QThread::msleep(5);
        std::cout << bytes.substr(10) << '\n' << std::flush;
    }
    return 0;
}

class AudioTests : public QObject {
    Q_OBJECT
  private slots:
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
        for (const char *name : {"id", "version", "peaks", "oversize", "silent"})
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
        audio.play();
        QTRY_VERIFY(!audio.error().isEmpty());
        QVERIFY(!audio.playing());
        QVERIFY(audio.peaks().isEmpty());
        audio.retry();
        QTRY_VERIFY(audio.ready());
        QVERIFY(audio.error().isEmpty());
        QVERIFY(!audio.playing());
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
    if (app.arguments().value(1) == "--fake")
        return fakeHelper(app.arguments().value(2));
    AudioTests tests;
    return QTest::qExec(&tests, argc, argv);
}
#include "audio.moc"
