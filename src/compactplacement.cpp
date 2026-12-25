#include "compactplacement.h"

#include <QCoreApplication>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>

namespace {
// Address only this process's main window. A score window or another app
// can hold focus at any point during mapping or a tray activation.
QJsonObject mainClient(const QByteArray &data) {
    const auto clients = QJsonDocument::fromJson(data).array();
    static const QRegularExpression address("^0x[0-9a-fA-F]{1,16}\\z");
    QJsonObject match;
    for (const auto &value : clients) {
        const auto client = value.toObject();
        if (client["pid"].toInteger() != QCoreApplication::applicationPid()
            || !client["mapped"].toBool() || client["class"].toString() != "a-sports-app"
            || client["title"].toString() != QGuiApplication::applicationDisplayName())
            continue;
        if (!match.isEmpty() || !address.match(client["address"].toString()).hasMatch()
            || !client["floating"].isBool())
            return {};
        match = client;
    }
    return match;
}
} // namespace

CompactPlacement *CompactPlacement::create(QObject *parent) {
    if (qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")
        || !(QGuiApplication::platformName().startsWith("wayland") || QGuiApplication::platformName() == "xcb"))
        return nullptr;
    const auto program = QStandardPaths::findExecutable("hyprctl");
    return program.isEmpty() ? nullptr : new CompactPlacement(program, parent);
}

CompactPlacement::CompactPlacement(const QString &program, QObject *parent) : QObject(parent) {
    process.setProgram(program);
    retry.setSingleShot(true);
    timeout.setSingleShot(true);
    connect(&retry, &QTimer::timeout, this, &CompactPlacement::inspect);
    connect(&timeout, &QTimer::timeout, &process, &QProcess::kill);
    connect(&process, &QProcess::finished, this, &CompactPlacement::finished);
}

CompactPlacement::~CompactPlacement() {
    process.disconnect(this);
    if (process.state() != QProcess::NotRunning) {
        process.kill();
        process.waitForFinished(250);
    }
}

void CompactPlacement::place(bool small, QSize size) {
    retry.stop();
    compact = small;
    requested = size;
    confirmedFloat = false;
    positioning = true;
    attempts = 0;
    inspect();
}

void CompactPlacement::resized() {
    // A manual re-tile must not replace the last floating preference.
    if (compact && !positioning) {
        // Closing or restoring immediately after a re-tile must not commit
        // its geometry using the previous floating confirmation.
        confirmedFloat = false;
        retry.start(150);
    }
}

void CompactPlacement::inspect() {
    if (process.state() != QProcess::NotRunning) {
        // A slow query can outlast the resize debounce. Keep the newer
        // request pending so its predecessor cannot confirm stale bounds.
        if (compact && !positioning)
            retry.start(60);
        return;
    }
    if (!compact && !positioning)
        return;
    dispatching = false;
    timeout.start(1000);
    process.setArguments({"-j", "clients"});
    process.start();
}

void CompactPlacement::finished(int code) {
    timeout.stop();
    const auto data = process.readAllStandardOutput();
    if (dispatching) {
        // Re-read the actual state even on a partial failure or rapid toggle.
        inspect();
        return;
    }
    const auto client = code == 0 ? mainClient(data) : QJsonObject();
    if (client.isEmpty()) {
        // The first configure can arrive before the window is mapped.
        if (positioning && ++attempts < 12)
            retry.start(60);
        return;
    }
    const bool floating = client["floating"].toBool();
    if (!positioning) {
        // A newer resize can land while this query is in flight.
        confirmedFloat = !retry.isActive() && compact && floating && client["fullscreen"].toInt() == 0;
        return;
    }

    const auto target = QStringLiteral("window=\"address:%1\"").arg(client["address"].toString());
    QStringList commands;
    // Mapping again after a tray restore can create a fresh tile. Preserve
    // the full window's original layout across the entire compact session.
    if (compact && fullLayout == FullLayout::Unknown)
        fullLayout = floating ? FullLayout::Floating : FullLayout::Tiled;
    if (compact || fullLayout == FullLayout::Floating) {
        if (!floating)
            commands << "dispatch hl.dsp.window.float({" + target + ",action=\"on\"})";
        commands << QStringLiteral("dispatch hl.dsp.window.resize({%1,x=%2,y=%3,relative=false})")
                        .arg(target).arg(requested.width()).arg(requested.height());
        if (!floating)
            commands << "dispatch hl.dsp.window.center({" + target + "})";
    } else if (fullLayout == FullLayout::Tiled && floating) {
        commands << "dispatch hl.dsp.window.float({" + target + ",action=\"off\"})";
    }
    if (!compact)
        fullLayout = FullLayout::Unknown;
    positioning = false;
    if (commands.isEmpty())
        return;
    dispatching = true;
    timeout.start(1000);
    process.setArguments({"--batch", commands.join(" ; ")});
    process.start();
}
