#include "audio.h"
#include <QCoreApplication>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QUrl>
#include <algorithm>
#include <cmath>

namespace {
constexpr int maxFrame = 64 * 1024;
constexpr int maxCommands = 32;
bool normalized(QJsonValue n) { return n.isDouble() && n.toDouble() >= 0 && n.toDouble() <= 1; }
} // namespace

QString Audio::bundledPath() {
    QString name = "a-sports-audio";
#ifdef Q_OS_WIN
    name += ".exe";
#endif
    return QDir(QCoreApplication::applicationDirPath()).absoluteFilePath(name);
}

Audio::Audio(QString program, QStringList arguments, int timeoutMs) {
    live = arguments.contains("--live");
    child.setProgram(program);
    child.setArguments(arguments);
    child.setStandardErrorFile(QProcess::nullDevice());
    watchdog.setInterval(timeoutMs);
    watchdog.setSingleShot(true);
    connect(&watchdog, &QTimer::timeout, this, [this] { fail(tr("Audio helper timed out.")); });
    connect(&child, &QProcess::started, this, [this] {
        queue.enqueue({{"op", "hello"}});
        dispatch();
    });
    connect(&child, &QProcess::readyReadStandardOutput, this, &Audio::readFrames);
    connect(&child, &QProcess::errorOccurred, this, [this](QProcess::ProcessError code) {
        fail(code == QProcess::FailedToStart ? tr("Cannot start the bundled audio helper.")
                                             : tr("Audio helper interrupted."));
    });
    connect(&child, &QProcess::finished, this, [this] { fail(tr("Audio helper exited.")); });
}

Audio::~Audio() {
    child.disconnect(this);
    shutdown();
}

void Audio::shutdown() {
    watchdog.stop();
    if (child.state() != QProcess::NotRunning) {
        // EOF also closes the Go audio device when Qt exits mid-command.
        child.closeWriteChannel();
        if (!child.waitForFinished(450)) {
            child.kill();
            child.waitForFinished(1000);
        }
    }
}

void Audio::retry() {
    if (connected || (failure.isEmpty() && child.state() != QProcess::NotRunning))
        return;
    shutdown();
    if (child.state() != QProcess::NotRunning)
        return;
    buffer.clear();
    queue.clear();
    pending = 0;
    generation = issuedGeneration = 0;
    failure.clear();
    emit errorChanged();
    watchdog.start();
    child.start();
}

void Audio::fail(const QString &message) {
    if (!failure.isEmpty())
        return;
    failure = message;
    watchdog.stop();
    if (child.state() != QProcess::NotRunning)
        child.kill();
    connected = active = false;
    station.clear();
    title.clear();
    streamError.clear();
    transport = "idle";
    position = duration = 0;
    waveform.clear();
    emit readyChanged();
    emit errorChanged();
    emit stateChanged();
    emit peaksChanged();
}

bool Audio::validStreamUrl(const QString &url) {
    const QUrl parsed(url, QUrl::StrictMode);
    return url.toUtf8().size() <= 2048 && parsed.isValid() &&
           (parsed.scheme() == "http" || parsed.scheme() == "https") &&
           !parsed.host().isEmpty() && !parsed.authority().contains('@') &&
           !parsed.hasFragment() && parsed.port(1) > 0;
}

void Audio::setRewindMinutes(int value) {
    if (live && (value == 0 || value == 5 || value == 15 || value == 30))
        enqueue({{"op", "rewind"}, {"rewindMinutes", value}});
}

void Audio::tune(const QString &id) { startTune(id, {}); }

void Audio::tuneCustom(const QString &id, const QString &url) {
    static const QRegularExpression customId(R"(^custom-[a-z0-9-]{1,64}\z)");
    if (customId.match(id).hasMatch() && validStreamUrl(url))
        startTune(id, url);
}

void Audio::startTune(const QString &id, const QString &url) {
    if (!live || !connected)
        return;
    // A selection invalidates the old history immediately. Only the helper
    // may report which station is playing, even when reselecting the same ID.
    requestedStation = id;
    ++generation;
    transport = "connecting";
    active = false;
    station.clear();
    title.clear();
    position = duration = 0;
    waveform.clear();
    streamError.clear();
    QJsonObject command{{"op", "tune"}, {"stationId", id}, {"generation", generation}};
    if (!url.isEmpty())
        command.insert("streamUrl", url);
    enqueue(command);
    emit stateChanged();
    emit peaksChanged();
    emit errorChanged();
}

void Audio::seek(int absoluteMs) {
    enqueue({{"op", "seek"}, {"positionMs", qBound(0, absoluteMs, duration)}});
}

void Audio::setVolume(double value) {
    if (std::isfinite(value))
        enqueue({{"op", "volume"}, {"volume", qBound(0.0, value, 1.0)}});
}

void Audio::enqueue(QJsonObject command) {
    if (!connected)
        return;
    // A drag can generate hundreds of changes while a device is opening.
    // Keep only the latest adjacent seek or volume request, preserving order.
    const auto op = command["op"].toString();
    if (!queue.isEmpty() && (op == "volume" || op == "seek") && queue.last()["op"] == op)
        queue.last() = command;
    else if (queue.size() < maxCommands)
        queue.enqueue(command);
    else
        return fail(tr("Too many pending audio commands."));
    dispatch();
}

void Audio::dispatch() {
    if (pending || queue.isEmpty() || !failure.isEmpty())
        return;
    auto request = queue.dequeue();
    if (request["op"] == "tune")
        issuedGeneration = request["generation"].toInt();
    pending = ++nextId;
    request.insert("v", 1);
    request.insert("id", pending);
    const auto bytes = QJsonDocument(request).toJson(QJsonDocument::Compact) + '\n';
    if (child.write(bytes) != bytes.size())
        return fail(tr("Cannot send an audio command."));
    watchdog.start();
}

void Audio::readFrames() {
    while (failure.isEmpty() && child.bytesAvailable() > 0) {
        const auto piece = child.readLine(maxFrame + 1 - buffer.size());
        if (piece.isEmpty())
            return;
        buffer.append(piece);
        if (buffer.endsWith('\n')) {
            const auto message = QJsonDocument::fromJson(buffer).object();
            buffer.clear();
            accept(message);
        } else if (buffer.size() >= maxFrame) {
            fail(tr("Oversized audio message."));
        }
    }
}

void Audio::accept(const QJsonObject &frame) {
    const int id = frame["id"].toInt(-1);
    if (frame["v"].toInt() != 1 || !frame["ok"].isBool() || id < 0 ||
        (id == 0 ? !connected : id != pending))
        return fail(tr("Invalid or incompatible audio reply."));
    if (live) {
        const int received = frame["generation"].toInt(-1);
        if (received < 0 || received > issuedGeneration || (id && received != issuedGeneration))
            return fail(tr("Invalid audio generation."));
        if (received < generation) {
            // A superseded command still owns its reply slot. Progress events
            // can never release that slot or refresh its deadline.
            if (id) {
                pending = 0;
                dispatch();
            }
            return;
        }
    }
    if (!frame["ok"].toBool())
        return fail(tr("Audio unavailable. Check your output device."));
    const auto samples = frame["peaks"].toArray();
    const int end = frame["durationMs"].toInt(-1);
    const int cursor = frame["positionMs"].toInt(-1);
    if (!frame["playing"].isBool() || !normalized(frame["volume"]) || end < (live ? 0 : 1) || cursor < 0 ||
        cursor > end || (samples.isEmpty() && (!live || end > 0)) || samples.size() > 256 ||
        !std::all_of(samples.constBegin(), samples.constEnd(), normalized))
        return fail(tr("Invalid audio state."));

    const auto oldError = streamError;
    if (live) {
        static const QStringList states{"idle", "connecting", "buffering", "playing",
                                        "paused", "interrupted", "recovering", "error"};
        transport = frame["state"].toString();
        station = frame["stationId"].toString();
        title = frame["metadata"].toString();
        minutes = frame["rewindMinutes"].toInt(30);
        if (title.size() > 512 || (minutes != 0 && minutes != 5 && minutes != 15 && minutes != 30))
            return fail(tr("Invalid radio settings."));
        const bool sound = frame["playing"].toBool();
        if (!states.contains(transport) ||
            (transport != "idle" && (station.isEmpty() || station != requestedStation)) ||
            (transport == "playing" && !sound) ||
            (sound && (transport == "paused" || transport == "idle" || transport == "error")))
            return fail(tr("Invalid radio state."));
        streamError = transport == "error"
            ? frame["error"].toString(tr("Station unavailable.")) : QString();
    }
    if (id > 0)
        pending = 0;
    active = frame["playing"].toBool();
    position = cursor;
    duration = end;
    const auto newVolume = frame["volume"].toDouble();
    const auto newPeaks = samples.toVariantList();
    const bool first = !connected;
    connected = true;
    if (level != newVolume) {
        level = newVolume;
        emit volumeChanged();
    }
    if (waveform != newPeaks) {
        waveform = newPeaks;
        emit peaksChanged();
    }
    if (oldError != streamError)
        emit errorChanged();
    if (first)
        emit readyChanged();
    emit stateChanged();
    // Unsolicited progress must never extend a pending command deadline.
    if (!pending) {
        if (active || (live && transport != "idle" && transport != "error"))
            watchdog.start();
        else
            watchdog.stop();
    }
    dispatch();
}
