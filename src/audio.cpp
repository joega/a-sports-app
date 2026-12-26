#include "audio.h"
#include "stations.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSet>
#include <QTimeZone>
#include <QUrl>
#include <QWindow>
#include <algorithm>
#include <cmath>
#include <tuple>
#include <utility>

namespace {
constexpr int maxFrame = 64 * 1024;
constexpr int maxCommands = 32;
constexpr int maxCheckRequest = 8192;
constexpr int maxCheckReply = 1024;

bool customStationId(const QString &id) {
    static const QRegularExpression pattern(R"(^custom-[a-z0-9-]{1,64}\z)");
    return pattern.match(id).hasMatch();
}

bool bundledStationId(const QString &id) {
    static const auto catalog = Stations(QString()).entries();
    return std::any_of(catalog.cbegin(), catalog.cend(), [&](const QVariant &item) {
        return item.toMap().value("id").toString() == id;
    });
}

bool normalized(QJsonValue n) { return n.isDouble() && n.toDouble() >= 0 && n.toDouble() <= 1; }
bool validOutputId(const QString &id) {
    static const QRegularExpression airplay(R"(^airplay-[0-9a-f]{32}\z)");
    if (id.startsWith("airplay-"))
        return airplay.match(id).hasMatch();
    static const QRegularExpression pattern(R"(^[a-z0-9-]{1,64}\z)");
    return id.size() <= 64 && pattern.match(id).hasMatch();
}

bool validOutputText(const QString &text, int limit) {
    return text.size() <= limit && text.isValidUtf16() && text.toUtf8().size() <= limit &&
           text == text.trimmed() &&
           std::all_of(text.cbegin(), text.cend(), [](QChar c) {
               return c.category() != QChar::Other_Control && c.category() != QChar::Other_Format &&
                      c != QChar::LineSeparator && c != QChar::ParagraphSeparator;
           });
}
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
    normalTimeout = timeoutMs;
    recorder = live && arguments.contains("--library");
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

    probe.setProgram(program);
    probe.setArguments({"--check-station"});
    probe.setStandardErrorFile(QProcess::nullDevice());
    probeWatchdog.setSingleShot(true);
    connect(&probeWatchdog, &QTimer::timeout, this, [this] { finishCheck("error"); });
    connect(&probe, &QProcess::readyReadStandardOutput, this, [this] {
        if (probe.bytesAvailable() > maxCheckReply && checkRequest.isEmpty())
            finishCheck("error");
    });
    connect(&probe, &QProcess::errorOccurred, this, [this](QProcess::ProcessError code) {
        if (code == QProcess::FailedToStart || code == QProcess::ReadError || code == QProcess::WriteError) {
            if (checkRequest.isEmpty())
                finishCheck("error");
            else if (code == QProcess::FailedToStart)
                launchCheck();
        }
    });
    connect(&probe, &QProcess::finished, this, [this](int code, QProcess::ExitStatus exit) {
        const auto bytes = probe.readAllStandardOutput();
        // A canceled process can still deliver output. Reap it before starting its replacement.
        if (!checkRequest.isEmpty()) {
            launchCheck();
            return;
        }
        if (checkId.isEmpty())
            return;
        if (exit != QProcess::NormalExit || code != 0 || bytes.size() > maxCheckReply) {
            finishCheck("error");
            return;
        }
        static const QSet<QString> allowed{"ok", "timeout", "unavailable", "unsupported", "restricted", "invalid"};
        const auto result = QJsonDocument::fromJson(bytes).object();
        const auto status = result["status"].toString();
        finishCheck(result.size() == 2 && result["stationId"] == checkId && allowed.contains(status)
                        ? status : "error");
    });
}

Audio::~Audio() {
    probe.disconnect(this);
    cancelStationCheck();
    if (probe.state() != QProcess::NotRunning)
        probe.waitForFinished(1000);
    child.disconnect(this);
    shutdown();
}

void Audio::shutdown() {
    watchdog.stop();
    if (child.state() != QProcess::NotRunning) {
        // EOF also closes the Go audio device when Qt exits mid-command.
        child.closeWriteChannel();
        if (!child.waitForFinished(recorder ? 15000 : 450)) {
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
    devices.clear();
    selectedOutput.clear();
    reconnectId.clear();
    reconnectScan.clear();
    paired = waitingForDelay = false;
    pairingOutput.clear();
    answeringPairing = false;
    queue.clear();
    deviceError.clear();
    switching = false;
    emit outputChanged();
    station.clear();
    title.clear();
    saved.clear();
    kind.clear();
    auditionMs = 0;
    audition = false;
    catalog.clear();
    emit libraryChanged();
    streamError.clear();
    streamAttempt = streamLimit = 0;
    unavailable = false;
    transport = "idle";
    position = duration = 0;
    peakSamples = {};
    waveform.clear();
    emit readyChanged();
    emit errorChanged();
    emit stateChanged();
    emit timelineChanged();
    emit peaksChanged();
}

bool Audio::validStreamUrl(const QString &url) {
    if (url.size() > maxStreamBytes || !url.isValidUtf16() || url.toUtf8().size() > maxStreamBytes)
        return false;
    const QUrl parsed(url, QUrl::StrictMode);
    return parsed.isValid() &&
           (parsed.scheme() == "http" || parsed.scheme() == "https") &&
           !parsed.host().isEmpty() && !parsed.authority().contains('@') &&
           !parsed.hasFragment() && parsed.port(1) > 0;
}

// The recorder stores a civil date and two wall clocks. Refuse a move
// that would lose the requested instant or duration in a clock transition.
QVariantMap Audio::gameWindow(qint64 startMs, int minutes, const QString &timezone) {
    const QTimeZone zone(timezone.toUtf8());
    if (!zone.isValid() || startMs <= 0 || minutes < 1 || minutes > 720)
        return {};
    const auto start = QDateTime::fromMSecsSinceEpoch(startMs, zone);
    const auto end = start.addSecs(minutes * 60);
    if (!start.isValid() || !end.isValid() || start.offsetFromUtc() != end.offsetFromUtc())
        return {};
    // A repeated wall time can resolve to a different instant on the recorder.
    for (const auto &time : {start, end}) {
        const auto transition = zone.previousTransition(time.addSecs(1));
        if (transition.atUtc.isValid()) {
            const int fold = zone.offsetFromUtc(transition.atUtc.addSecs(-1)) - transition.offsetFromUtc;
            if (time < transition.atUtc.addSecs(fold))
                return {};
        }
    }
    return {{"date", start.date().toString(Qt::ISODate)}, {"startTime", start.time().toString("HH:mm")},
            {"endTime", end.time().toString("HH:mm")}};
}

bool Audio::libraryCommand(const QString &action, const QVariantMap &fields) {
    if (!connected || !recorder || action.isEmpty() || queue.size() >= maxCommands)
        return false;
    auto body = QJsonObject::fromVariantMap(fields);
    body.insert("action", action);
    if (QJsonDocument(body).toJson(QJsonDocument::Compact).size() > maxFrame - 256)
        return false;
    enqueue({{"op", "dvr"}, {"dvr", body}});
    return connected;
}

void Audio::setRewindMinutes(int value) {
    if (live && (value == 0 || value == 5 || value == 15 || value == 30))
        enqueue({{"op", "rewind"}, {"rewindMinutes", value}});
}

void Audio::tune(const QString &id) { startTune(id, {}); }

void Audio::tuneCustom(const QString &id, const QString &url) {
    if (customStationId(id) && validStreamUrl(url))
        startTune(id, url);
}

bool Audio::checkStation(const QString &id, const QString &url) {
    if (!live || !connected || !checkId.isEmpty())
        return false;
    QJsonObject request{{"stationId", id}};
    if (customStationId(id)) {
        if (!validStreamUrl(url))
            return false;
        request.insert("streamUrl", url);
    } else if (!url.isEmpty() || !bundledStationId(id)) {
        return false;
    }
    const auto bytes = QJsonDocument(request).toJson(QJsonDocument::Compact) + '\n';
    if (bytes.size() > maxCheckRequest)
        return false;
    checkId = id;
    checkRequest = bytes;
    probeWatchdog.start(11000);
    // Even a synchronous startup failure must reach the caller after checkStation returns.
    QTimer::singleShot(0, this, &Audio::launchCheck);
    return true;
}

void Audio::launchCheck() {
    if (checkRequest.isEmpty() || probe.state() != QProcess::NotRunning)
        return;
    const auto request = std::exchange(checkRequest, {});
    probe.start();
    if (checkId.isEmpty() || !checkRequest.isEmpty())
        return;
    if (probe.write(request) != request.size()) {
        finishCheck("error");
        return;
    }
    probe.closeWriteChannel();
}

void Audio::cancelStationCheck() {
    probeWatchdog.stop();
    checkId.clear();
    checkRequest.clear();
    if (probe.state() != QProcess::NotRunning)
        probe.kill();
}

void Audio::finishCheck(const QString &status) {
    if (checkId.isEmpty())
        return;
    const auto id = checkId;
    cancelStationCheck();
    emit stationChecked(id, status);
}

void Audio::retryStream() {
    if (live && connected && streamLimit && !station.isEmpty() && saved.isEmpty())
        enqueue({{"op", "retryStream"}, {"generation", generation}});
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
    peakSamples = {};
    waveform.clear();
    streamError.clear();
    streamAttempt = streamLimit = 0;
    unavailable = false;
    QJsonObject command{{"op", "tune"}, {"stationId", id}, {"generation", generation}};
    if (!url.isEmpty())
        command.insert("streamUrl", url);
    enqueue(command);
    emit stateChanged();
    emit timelineChanged();
    emit peaksChanged();
    emit errorChanged();
}

void Audio::seek(int absoluteMs) {
    enqueue({{"op", "seek"}, {"positionMs", qBound(0, absoluteMs, duration)}});
}

void Audio::skip(int deltaMs) {
    if (!connected || duration <= 0)
        return;
    // A second key press can arrive before the first seek is acknowledged.
    // Extend the most recent target, leaving the reported clock authoritative.
    int base = position;
    if (!queue.isEmpty() && queue.last()["op"] == "seek")
        base = queue.last()["positionMs"].toInt();
    else if (queue.isEmpty() && pending && pendingOp == "seek")
        base = pendingSeekMs;
    const auto end = live ? duration : duration - 1;
    seek(int(qBound(qint64(0), qint64(base) + deltaMs, qint64(end))));
}

void Audio::setVolume(double value) {
    if (std::isfinite(value))
        enqueue({{"op", "volume"}, {"volume", qBound(0.0, value, 1.0)}});
}

void Audio::refreshOutputs() { requestOutputs("outputs"); }

void Audio::discoverCast() {
    if (live && !nullOutput())
        requestOutputs("castOutputs");
}

void Audio::discoverSonos() {
    if (live && !nullOutput())
        requestOutputs("sonosOutputs");
}

void Audio::discoverAirplay() {
    if (live && !nullOutput())
        requestOutputs("airplayOutputs");
}

void Audio::pairAirplay(const QString &id, const QString &pin) {
    static const QRegularExpression digits(R"(^[0-9]{4}\z)");
    if (!connected || id.isEmpty() || id != pairingOutput || answeringPairing ||
        (!pin.isEmpty() && !digits.match(pin).hasMatch()))
        return;
    answeringPairing = true;
    enqueue({{"op", "pairAirplay"}, {"outputId", id}, {"pin", pin}});
}

void Audio::requestOutputs(const QString &operation) {
    if (!connected || switching || !pairingOutput.isEmpty() || queue.size() >= maxCommands)
        return;
    // A previous list can already be visible when the picker reopens.
    // Mark it busy before the helper's first asynchronous acknowledgement.
    switching = true;
    emit outputChanged();
    enqueue({{"op", operation}});
}

void Audio::setSyncDelay(const QString &id, int ms) {
    if (live && connected && id == selectedOutput && ms >= 0 && ms <= 30000 && ms % 100 == 0)
        enqueue({{"op", "syncDelay"}, {"outputId", id}, {"delayMs", ms}});
}

bool Audio::manageAirplay(const QString &id, bool forget, bool stored) {
    if (!live || !connected || nullOutput() || outputBusy() || !pairingOutput.isEmpty() ||
        !id.startsWith("airplay-") || !validOutputId(id) || queue.size() >= maxCommands ||
        (!forget && (id != selectedOutput || !paired)))
        return false;
    switching = true;
    emit outputChanged();
    enqueue({{"op", forget ? "forgetAirplay" : "rememberAirplay"}, {"outputId", id}, {"stored", stored}});
    return true;
}

void Audio::reconnectOutput(const QString &id, int ms, bool stored) {
    if (!live || !connected || outputBusy() || !pairingOutput.isEmpty() || !validOutputId(id) ||
        ms < 0 || ms > 30000 || ms % 100 || queue.size() >= maxCommands)
        return;
    const QString op = id.startsWith("cast-") ? "castOutputs" : id.startsWith("sonos-") ? "sonosOutputs"
        : id.startsWith("airplay-") ? "airplayOutputs" : "outputs";
    if (nullOutput() && op != "outputs")
        return;
    reconnectId = id;
    reconnectDelay = ms;
    reconnectStored = stored;
    // A cached row (including a stale address) is never sufficient. Wait
    // for this search's acknowledgement and its terminal snapshot.
    reconnectScan = op;
    requestOutputs(op);
}

void Audio::selectOutput(const QString &id) { chooseOutput(id, 0, false); }

void Audio::chooseOutput(const QString &id, int ms, bool stored) {
    if (ms < 0 || ms > 30000 || ms % 100 || !reconnectId.isEmpty())
        return;
    if (!connected || !pairingOutput.isEmpty() || (!id.isEmpty() && !validOutputId(id)))
        return;
    const QJsonObject choice{{"op", "output"}, {"outputId", id}, {"delayMs", ms}, {"stored", stored}};
    // Only the newest choice matters, even if transport requests intervene.
    for (auto &command : queue) {
        if (command["op"] == "output") {
            command = choice;
            return;
        }
    }
    if (queue.size() < maxCommands) {
        if (live && !switching) {
            switching = true;
            emit outputChanged();
        }
        enqueue(choice);
    }
}

void Audio::enqueue(QJsonObject command) {
    if (!connected)
        return;
    // A drag can generate hundreds of changes while a device is opening.
    // Keep only the latest adjacent seek or volume request, preserving order.
    const auto op = command["op"].toString();
    if (!queue.isEmpty() && (op == "volume" || op == "seek" || op == "syncDelay") && queue.last()["op"] == op)
        queue.last() = command;
    else if (queue.size() < maxCommands)
        queue.enqueue(command);
    else
        return fail(tr("Too many pending audio commands."));
    dispatch();
}

void Audio::watchWindow(QWindow *window) {
    if (!live)
        return;
    window->installEventFilter(this);
    connect(window, &QWindow::visibilityChanged, this, [this, window] { updateExposure(window); });
    updateExposure(window);
}

bool Audio::eventFilter(QObject *target, QEvent *event) {
    // A Wayland workspace switch can suspend a still-visible window.
    // Losing keyboard focus alone leaves a tiled or compact player visible.
    if (event->type() == QEvent::Expose)
        updateExposure(static_cast<QWindow *>(target));
    return false;
}

void Audio::updateExposure(QWindow *window) {
    const bool hidden = !window->isVisible() || !window->isExposed() || window->visibility() == QWindow::Minimized;
    if (background == hidden)
        return;
    background = hidden;
    emit presentingChanged();
    dispatch();
}

void Audio::dispatch() {
    if (pending || !failure.isEmpty())
        return;
    // Let transport commands go first. Rapid hide/show cycles need at most
    // one fresh snapshot once the outstanding command has been acknowledged.
    if (queue.isEmpty() && connected && background != sentBackground)
        queue.enqueue({{"op", "hello"}});
    if (queue.isEmpty())
        return;
    auto request = queue.dequeue();
    if (request["op"] == "tune")
        issuedGeneration = request["generation"].toInt();
    pending = ++nextId;
    pendingOp = request["op"].toString();
    if (pendingOp == "seek")
        pendingSeekMs = request["positionMs"].toInt();
    if (live && pendingOp == "hello") {
        sentBackground = background;
        request.insert("background", background);
        if (background)
            request.insert("deferPeaks", true);
    }
    request.insert("v", 1);
    request.insert("id", pending);
    const auto bytes = QJsonDocument(request).toJson(QJsonDocument::Compact) + '\n';
    if (child.write(bytes) != bytes.size())
        return fail(tr("Cannot send an audio command."));
    // Opening a large index or checking a relocated recording can take
    // longer than a transport acknowledgement, especially on slow storage.
    watchdog.start(recorder && (request["op"] == "dvr" || request["op"] == "hello")
                       ? 60000 : normalTimeout);
}

void Audio::readFrames() {
    // Recorder indexes are independently bounded on disk. Only an opted-in
    // library process may send a full snapshot instead of a small audio frame.
    const int limit = recorder ? 32 * 1024 * 1024 : maxFrame;
    while (failure.isEmpty() && child.bytesAvailable() > 0) {
        const auto piece = child.readLine(limit + 1 - buffer.size());
        if (piece.isEmpty())
            return;
        buffer.append(piece);
        if (buffer.endsWith('\n')) {
            const auto message = QJsonDocument::fromJson(buffer).object();
            buffer.clear();
            accept(message);
        } else if (buffer.size() >= limit) {
            fail(tr("Oversized audio message."));
        }
    }
}

void Audio::acceptLibrary(const QJsonObject &frame) {
    if (!recorder)
        return;
    if (frame["library"].isObject()) {
        catalog = frame["library"].toObject().toVariantMap();
        emit libraryChanged();
    }
    if (frame["result"].isObject())
        emit libraryResult(frame["result"].toObject().toVariantMap());
}

void Audio::acceptOutput(const QJsonValue &value) {
    if (value.isUndefined())
        return;
    const auto invalid = [this] {
        const auto message = tr("Invalid audio output information.");
        if (deviceError != message || outputBusy() || !pairingOutput.isEmpty()) {
            pairingOutput.clear();
            reconnectId.clear();
            reconnectScan.clear();
            paired = false;
            deviceError = message;
            switching = false;
            emit outputChanged();
        }
    };
    const auto data = value.toObject();
    const auto list = data["devices"].toArray();
    const auto selected = data["selected"].toString();
    const auto message = data["error"].toString();
    const auto pairing = data["pairing"].toString();
    const bool hasKey = data["paired"].toBool();
    const auto result = data["storage"].toObject();
    const auto keyId = result["id"].toString();
    if ((data.contains("paired") && !data["paired"].isBool()) ||
        (hasKey && !selected.startsWith("airplay-")) ||
        (data.contains("storage") && (!keyId.startsWith("airplay-") || !validOutputId(keyId)
            || !result["ok"].isBool() || !result["forget"].isBool())))
        return invalid();
    if ((!data["pairing"].isUndefined() && !data["pairing"].isString()) ||
        (!pairing.isEmpty() && (!live || nullOutput() || !pairing.startsWith("airplay-") ||
                               !validOutputId(pairing))))
        return invalid();
    if (!data["devices"].isArray() || list.size() > 32 || !data["busy"].isBool() ||
        !data["selected"].isString() || (!selected.isEmpty() && !validOutputId(selected)) ||
        !data["error"].isString() || !validOutputText(message, 256))
        return invalid();

    QVariantList next;
    QSet<QString> seen;
    for (const auto &item : list) {
        const auto device = item.toObject();
        const auto id = device["id"].toString();
        const auto name = device["name"].toString();
        if (!validOutputId(id) || seen.contains(id) || name.isEmpty() || !validOutputText(name, 128))
            return invalid();
        seen.insert(id);
        next.append(QVariantMap{{"id", id}, {"name", name}});
    }
    if (!pairing.isEmpty() && !seen.contains(pairing))
        return invalid();
    // A disconnected device can still be the selected output.
    const bool busy = data["busy"].toBool();
    if (!reconnectId.isEmpty() && reconnectScan.isEmpty() && !busy) {
        const QString target = std::exchange(reconnectId, {});
        if (message.isEmpty() && seen.contains(target)) {
            // Keep the picker busy across the handoff to the actual open.
            devices = next;
            switching = true;
            chooseOutput(target, reconnectDelay, reconnectStored);
            emit outputChanged();
            return;
        }
        devices = next;
        switching = false;
        deviceError = message.isEmpty() ? tr("Saved output unavailable. Check the device and try again.") : message;
        emit outputChanged();
        return;
    }
    if (devices == next && paired == hasKey && result.isEmpty() && selectedOutput == selected && pairingOutput == pairing &&
        switching == busy && deviceError == message)
        return;
    paired = hasKey;
    devices = next;
    selectedOutput = selected;
    pairingOutput = pairing;
    switching = busy;
    deviceError = message;
    emit outputChanged();
    if (!result.isEmpty())
        emit airplayStorageFinished(keyId, result["forget"].toBool(), result["ok"].toBool());
}

void Audio::accept(const QJsonObject &frame) {
    const int id = frame["id"].toInt(-1);
    if (frame["v"].toInt() != 1 || !frame["ok"].isBool() || id < 0 ||
        (id == 0 ? !connected : id != pending))
        return fail(tr("Invalid or incompatible audio reply."));
    if (id && pendingOp == reconnectScan)
        reconnectScan.clear();
    const bool outputReply = id && (pendingOp == "outputs" || pendingOp == "castOutputs" ||
                                    pendingOp == "sonosOutputs" || pendingOp == "airplayOutputs" ||
                                    pendingOp == "pairAirplay" || pendingOp == "output" ||
                                    pendingOp == "rememberAirplay" || pendingOp == "forgetAirplay");
    if (id && pendingOp == "pairAirplay")
        answeringPairing = false;
    const auto output = outputReply && !frame.contains("output") ? QJsonValue(QJsonValue::Null) : frame["output"];
    if (live) {
        const int received = frame["generation"].toInt(-1);
        if (received < 0 || received > issuedGeneration || (id && received != issuedGeneration))
            return fail(tr("Invalid audio generation."));
        if (received < generation) {
            // Tuning supersedes audio progress, never device or recording changes.
            acceptOutput(output);
            acceptLibrary(frame);
            // A superseded command still owns its reply slot. Progress events
            // can never release that slot or refresh its deadline.
            if (id) {
                pending = 0;
                dispatch();
            }
            return;
        }
    }
    if (!frame["ok"].toBool() && !outputReply)
        return fail(tr("Audio unavailable. Check your output device."));
    const auto samples = frame["peaks"].toArray();
    // An in-flight hidden update can precede the foreground hello reply.
    // Every command reply, especially that first visible snapshot, must
    // still supply a waveform. Older helpers always send complete frames.
    const bool deferred = frame["peaksDeferred"].toBool();
    if (deferred && (!live || id || !frame["peaks"].isNull() ||
                     (!sentBackground && !(pending && pendingOp == "hello"))))
        return fail(tr("Invalid audio state."));
    const int end = frame["durationMs"].toInt(-1);
    const int cursor = frame["positionMs"].toInt(-1);
    if (!frame["playing"].isBool() || !normalized(frame["volume"]) || end < (live ? 0 : 1) || cursor < 0 ||
        cursor > end || (!deferred && samples.isEmpty() && (!live || end > 0)) || samples.size() > 256 ||
        !std::all_of(samples.constBegin(), samples.constEnd(), normalized))
        return fail(tr("Invalid audio state."));

    // Progress can arrive ten times a second. Keep it independent of the station,
    // transport and library bindings that only change on actual transitions.
    const auto state = [this] {
        return std::tuple{transport, station, title, minutes, saved, kind, playbackRate,
                          auditionMs, audition, active, waitingForDelay, unavailable, streamAttempt, streamLimit};
    };
    const auto previous = state();
    const bool moved = cursor != position || end != duration;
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
        saved = frame["savedId"].toString();
        waitingForDelay = saved.isEmpty() && frame["syncing"].toBool();
        kind = frame["savedType"].toString();
        playbackRate = frame["speed"].toDouble(1);
        auditionMs = frame["previewMs"].toInt();
        audition = frame["previewing"].toBool();
        if (!saved.isEmpty() && (!recorder || !station.isEmpty() ||
            (kind != "recording" && kind != "clip") || playbackRate < 0.75 || playbackRate > 2))
            return fail(tr("Invalid library playback state."));
        if (!states.contains(transport) ||
            (saved.isEmpty() && transport != "idle" && (station.isEmpty() || station != requestedStation)) ||
            (transport == "playing" && !sound) ||
            (sound && (transport == "paused" || transport == "idle" || transport == "error")))
            return fail(tr("Invalid radio state."));
        streamError = transport == "error"
            ? frame["error"].toString(tr("Station unavailable.")) : QString();
        streamAttempt = frame["retryAttempt"].toInt();
        streamLimit = frame["retryLimit"].toInt();
        if (streamLimit < 0 || streamLimit > 32 || streamAttempt < 0 || streamAttempt > streamLimit ||
            (streamLimit && (station.isEmpty() || !saved.isEmpty())))
            return fail(tr("Invalid station retry state."));
        unavailable = saved.isEmpty() && frame["stationUnavailable"].toBool() &&
                      (transport == "error" || (streamLimit && !streamAttempt));
    }
    if (id > 0)
        pending = 0;
    active = frame["playing"].toBool();
    position = cursor;
    duration = end;
    const auto newVolume = frame["volume"].toDouble();
    const bool first = !connected;
    connected = true;
    if (level != newVolume) {
        level = newVolume;
        emit volumeChanged();
    }
    if ((!deferred || !end) && peakSamples != samples) {
        peakSamples = samples;
        waveform.clear();
        emit peaksChanged();
    }
    if (oldError != streamError)
        emit errorChanged();
    acceptOutput(output);
    acceptLibrary(frame);
    if (first)
        emit readyChanged();
    if (previous != state())
        emit stateChanged();
    // A command can acknowledge a seek clamped to the current position.
    // The desktop still needs that acknowledgement to finish the seek.
    if (moved || id > 0)
        emit timelineChanged();
    // Unsolicited progress must never extend a pending command deadline.
    if (!pending) {
        if (active || (live && transport != "idle" && transport != "error"))
            watchdog.start(normalTimeout);
        else
            watchdog.stop();
    }
    dispatch();
}
