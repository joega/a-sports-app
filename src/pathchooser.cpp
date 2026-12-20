#include "desktop.h"
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QUrl>
#ifdef SPORTS_FILE_PORTAL
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QTimer>
#include <QUuid>
#elif defined(Q_OS_WIN) || defined(Q_OS_MACOS)
#include <QFileDialog>
#endif

namespace {
QString unavailable() {
    return Desktop::tr("The file picker is unavailable. Enter a local path manually.");
}

bool metadataPath(const QString &purpose) {
    return purpose == "metadataExport" || purpose == "metadataOpen";
}

bool savePath(const QString &purpose) {
    return purpose == "export" || purpose == "metadataExport" || purpose == "diagnostics";
}

QString exportName(const QString &purpose, QString name) {
    if (purpose == "diagnostics") {
        if (name.isEmpty())
            return "Sports diagnostics.txt";
        return name.endsWith(".txt", Qt::CaseInsensitive) ? name : name + ".txt";
    }
    if (metadataPath(purpose)) {
        if (name.isEmpty())
            return "Recording metadata.json";
        return name.endsWith(".json", Qt::CaseInsensitive) ? name : name + ".json";
    }
    if (name.isEmpty())
        return "Clip.opus";
    if (!name.endsWith(".opus", Qt::CaseInsensitive))
        name += ".opus";
    return name;
}

void selected(Desktop *owner, const QString &purpose, QString path) {
    const QFileInfo file(path);
    if (!file.isAbsolute() || path.contains(QChar::Null) ||
        (purpose == "folder" && !file.isDir()) ||
        (purpose == "metadataOpen" && (!file.isFile() || file.isSymLink())) ||
        (purpose == "locate" && (!file.isFile() || file.isSymLink() ||
          !(path.endsWith(".opus", Qt::CaseInsensitive) || path.endsWith(".partial"))))) {
        emit owner->pathError(Desktop::tr("Choose a regular local file or folder."));
        return;
    }
    if (savePath(purpose))
        path = exportName(purpose, path);
    emit owner->pathChosen(purpose, QDir::toNativeSeparators(path));
}

#ifdef SPORTS_FILE_PORTAL
constexpr auto portal = "org.freedesktop.portal.Desktop";
constexpr auto requestInterface = "org.freedesktop.portal.Request";

// The portal's filters option has D-Bus signature a(sa(us)).
QVariant fileFilters(const QString &purpose, bool save) {
    using Pattern = std::pair<uint, QString>;
    using Filter = std::pair<QString, QList<Pattern>>;
    qDBusRegisterMetaType<Pattern>();
    qDBusRegisterMetaType<Filter>();
    qDBusRegisterMetaType<QList<Filter>>();
    if (purpose == "diagnostics")
        return QVariant::fromValue(QList<Filter>{{Desktop::tr("Text reports"), {{0, "*.[tT][xX][tT]"}}}});
    if (metadataPath(purpose))
        return QVariant::fromValue(QList<Filter>{{Desktop::tr("Recording metadata"), {{0, "*.[jJ][sS][oO][nN]"}}}});
    QList<Pattern> patterns{{0, "*.[oO][pP][uU][sS]"}};
    if (!save)
        patterns.append({0, "*.partial"});
    return QVariant::fromValue(QList<Filter>{{Desktop::tr("Opus audio"), patterns}});
}

class PortalChooser final : public QObject {
    Q_OBJECT
  public:
    PortalChooser(Desktop *owner, const QString &purpose)
        : QObject(owner), owner(owner), purpose(purpose) {}

    void open(const QString &title, const QString &folder, const QString &name) {
        const bool save = savePath(purpose);
        const QString token = "sports_" + QUuid::createUuid().toString(QUuid::Id128);
        QVariantMap options{{"handle_token", token}};
        if (!folder.isEmpty())
            options["current_folder"] = QFile::encodeName(folder) + '\0';
        if (save)
            options["current_name"] = name;
        else
            options["directory"] = purpose == "folder";
        if (purpose != "folder")
            options["filters"] = fileFilters(purpose, save);

        // Subscribe before the call. A fast portal can send Response before
        // the method reply. Each request has a separate, unpredictable path.
        const auto sender = bus.baseService().mid(1).replace('.', '_');
        if (!bus.isConnected() || !subscribe("/org/freedesktop/portal/desktop/request/" + sender + "/" + token)) {
            fail();
            return;
        }
        auto call = QDBusMessage::createMethodCall(portal, "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.FileChooser", save ? "SaveFile" : "OpenFile");
        call << QString() << title << options;
        auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(call, 10000), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
            const QDBusPendingReply<QDBusObjectPath> reply = *watcher;
            if (!finished && (reply.isError() ||
                (reply.value().path() != handle && !subscribe(reply.value().path()))))
                fail();
        });
        // Do not leave a dead portal blocking the next request indefinitely.
        QTimer::singleShot(300000, this, [this] {
            bus.send(QDBusMessage::createMethodCall(portal, handle, requestInterface, "Close"));
            fail();
        });
    }

  private slots:
    void response(uint code, const QVariantMap &results) {
        if (finished)
            return;
        finished = true;
        deleteLater();
        if (code == 1)
            return; // Cancelled.
        const auto uris = results.value("uris").toStringList();
        const QUrl uri(uris.value(0), QUrl::StrictMode);
        if (code != 0 || uris.size() != 1 || !uri.isValid() || !uri.isLocalFile() ||
            (!uri.authority().isEmpty() && uri.authority() != "localhost") ||
            uri.hasQuery() || uri.hasFragment()) {
            emit owner->pathError(Desktop::tr("Choose a local file or folder."));
            return;
        }
        selected(owner, purpose, uri.path(QUrl::FullyDecoded));
    }

  private:
    bool subscribe(const QString &path) {
        if (!handle.isEmpty())
            bus.disconnect(portal, handle, requestInterface, "Response", this, SLOT(response(uint,QVariantMap)));
        handle = path;
        return bus.connect(portal, handle, requestInterface, "Response", this, SLOT(response(uint,QVariantMap)));
    }
    void fail() {
        finished = true;
        deleteLater();
        emit owner->pathError(unavailable());
    }
    Desktop *owner;
    QString purpose, handle;
    QDBusConnection bus = QDBusConnection::sessionBus();
    bool finished = false;
};
#endif
} // namespace

void Desktop::choosePath(const QString &purpose, const QString &initialPath) {
    if (!savePath(purpose) && purpose != "metadataOpen" && purpose != "locate" && purpose != "folder") {
        emit pathError(tr("Unknown file picker action."));
        return;
    }
    if (chooser) {
        emit pathError(tr("Finish the open file picker first."));
        return;
    }
    const bool save = savePath(purpose);
    const bool directory = purpose == "folder";
    const QString title = purpose == "diagnostics" ? tr("Save diagnostics report")
        : metadataPath(purpose) ? (save ? tr("Export recording metadata") : tr("Preview recording metadata"))
        : directory ? tr("Choose recording folder")
        : save ? tr("Export Opus clip") : tr("Locate saved audio");
    const QFileInfo initial(initialPath);
    const QString folder = !initial.isAbsolute() ? QString()
        : directory || initial.isDir() ? initial.filePath() : initial.absolutePath();
    const QString name = exportName(purpose, initial.isDir() ? QString() : initial.fileName());
#ifdef SPORTS_FILE_PORTAL
    auto *dialog = new PortalChooser(this, purpose);
    chooser = dialog;
    dialog->open(title, folder, name);
#elif defined(Q_OS_WIN) || defined(Q_OS_MACOS)
    auto *dialog = new QFileDialog(nullptr, title, folder);
    chooser = dialog;
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->setWindowModality(Qt::ApplicationModal);
    dialog->setFileMode(directory ? QFileDialog::Directory : save ? QFileDialog::AnyFile : QFileDialog::ExistingFile);
    if (directory) {
        dialog->setOption(QFileDialog::ShowDirsOnly);
    } else if (save) {
        dialog->setAcceptMode(QFileDialog::AcceptSave);
        dialog->setNameFilter(purpose == "diagnostics" ? tr("Text reports (*.txt)")
            : metadataPath(purpose) ? tr("Recording metadata (*.json)") : tr("Opus audio (*.opus)"));
        dialog->setDefaultSuffix(purpose == "diagnostics" ? "txt" : metadataPath(purpose) ? "json" : "opus");
        dialog->selectFile(name);
    } else {
        dialog->setNameFilter(metadataPath(purpose) ? tr("Recording metadata (*.json)") : tr("Saved audio (*.opus *.partial)"));
    }
    connect(this, &QObject::destroyed, dialog, &QObject::deleteLater);
    connect(dialog, &QFileDialog::fileSelected, this, [this, purpose](const QString &path) {
        selected(this, purpose, path);
    });
    dialog->show();
#else
    emit pathError(unavailable());
#endif
}

bool Desktop::reveal(const QString &absoluteFilePath) {
    const QFileInfo file(absoluteFilePath);
    return file.isAbsolute() && file.isFile() && !file.isSymLink() &&
           QDesktopServices::openUrl(QUrl::fromLocalFile(file.absolutePath()));
}

#ifdef SPORTS_FILE_PORTAL
#include "pathchooser.moc"
#endif
