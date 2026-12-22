#include "ProviderGate.h"
#include "ClubRadio.h"

#include <QtEndian>
#include <QList>
#include <QScopeGuard>
#include <algorithm>
#include <utility>

#ifdef Q_OS_LINUX
#include <cerrno>
#include <ctime>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>
#else
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QSaveFile>
#include <QStandardPaths>
#endif

namespace {
constexpr int gapMs = 3000;
constexpr int maxPauseMs = 86400000;
constexpr quint64 nsPerMs = 1000000;
constexpr int recordSize = 10;

#ifdef Q_OS_LINUX
// Share Sportray's private runtime directory, flock and
// network-order !QH record. The clock must match Python's time.monotonic_ns().
quint64 nowNs()
{
    timespec time{};
    if (clock_gettime(CLOCK_MONOTONIC, &time) != 0)
        return 0;
    return quint64(time.tv_sec) * 1000000000 + time.tv_nsec;
}

int openGate(const QByteArray &name)
{
    const auto runtime = qgetenv("XDG_RUNTIME_DIR");
    if (!runtime.startsWith('/'))
        return -1;
    constexpr int flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC;
    int dir = open("/", flags);
    if (dir < 0)
        return -1;
    const auto cleanup = qScopeGuard([&dir] { close(dir); });
    struct stat info{};
    if (fstat(dir, &info) != 0)
        return -1;
    const auto system = info.st_uid;
    const auto user = getuid();
    for (const auto &part : runtime.split('/')) {
        if (part.isEmpty())
            continue;
        if (part == "." || part == "..")
            return -1;
        const int child = openat(dir, part.constData(), flags);
        if (child < 0)
            return -1;
        close(std::exchange(dir, child));
        if (fstat(dir, &info) != 0 || (info.st_uid != user && info.st_uid != system))
            return -1;
        if ((info.st_mode & 0022) && !(info.st_uid == system && (info.st_mode & S_ISVTX)))
            return -1;
    }
    if (info.st_uid != user || (info.st_mode & 07777) != 0700)
        return -1;
    if (mkdirat(dir, "sportray-https", 0700) != 0 && errno != EEXIST)
        return -1;
    const int child = openat(dir, "sportray-https", flags);
    if (child < 0)
        return -1;
    close(std::exchange(dir, child));
    if (fstat(dir, &info) != 0 || info.st_uid != user || (info.st_mode & 07777) != 0700)
        return -1;
    const int file = openat(dir, name.constData(), O_RDWR | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0600);
    if (file < 0)
        return -1;
    if (fstat(file, &info) != 0 || !S_ISREG(info.st_mode) || info.st_uid != user
        || info.st_nlink != 1 || (info.st_mode & 07777) != 0600) {
        close(file);
        return -1;
    }
    return file;
}
#else
// Other desktops persist deadlines across reboots, so use UTC there.
quint64 nowNs()
{
    return quint64(QDateTime::currentMSecsSinceEpoch()) * nsPerMs;
}
#endif
}

ProviderGate::ProviderGate(QString host) : host(std::move(host)) {}

ProviderGate::~ProviderGate()
{
    finish(0, 0);
}

ProviderGate::Result ProviderGate::lock()
{
#ifdef Q_OS_LINUX
    fd = openGate(host.toLatin1() + ".gate");
    if (fd < 0)
        return Result::Error;
    if (flock(fd, LOCK_EX | LOCK_NB) == 0)
        return Result::Ready;
    const bool busy = errno == EWOULDBLOCK;
    release();
    return busy ? Result::Wait : Result::Error;
#else
    const auto base = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
    if (base.isEmpty() || !QDir(base).mkpath("sportray-https"))
        return Result::Error;
    path = QDir(base).filePath("sportray-https/" + host + ".gate");
    fileLock = std::make_unique<QLockFile>(path + ".lock");
    fileLock->setStaleLockTime(0);
    if (fileLock->tryLock(0))
        return Result::Ready;
    return fileLock->error() == QLockFile::LockFailedError ? Result::Wait : Result::Error;
#endif
}

void ProviderGate::release()
{
#ifdef Q_OS_LINUX
    close(std::exchange(fd, -1));
#else
    fileLock.reset();
#endif
}

bool ProviderGate::readRecord(quint64 &deadline, int &status)
{
    char bytes[recordSize + 1];
#ifdef Q_OS_LINUX
    const auto length = pread(fd, bytes, sizeof bytes, 0);
#else
    QFile file(path);
    if (!file.exists())
        return true;
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const auto length = file.read(bytes, sizeof bytes);
#endif
    if (length == 0)
        return true;
    if (length != recordSize)
        return false;
    deadline = qFromBigEndian<quint64>(bytes);
    status = qFromBigEndian<quint16>(bytes + 8);
    return status == 0 || status == 429 || status == 503;
}

bool ProviderGate::writeRecord(int duration, int status)
{
    const auto now = nowNs();
    if (!now)
        return false;
    char bytes[recordSize];
    qToBigEndian<quint64>(now + duration * nsPerMs, bytes);
    qToBigEndian<quint16>(status, bytes + 8);
#ifdef Q_OS_LINUX
    return pwrite(fd, bytes, sizeof bytes, 0) == recordSize;
#else
    QSaveFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(bytes, sizeof bytes) == recordSize && file.commit();
#endif
}

ProviderGate::Result ProviderGate::tryAcquire()
{
    if (reserved || (host != "api-web.nhle.com" && host != "site.api.espn.com" && host != "statsapi.mlb.com"
                     && !ClubRadio::hasHost(host)))
        return Result::Error;
    responseStatus = 0;
    delay = 0;
    const auto result = lock();
    if (result != Result::Ready) {
        if (result == Result::Wait)
            delay = 250;
        return result;
    }
    const auto cleanup = qScopeGuard([this] {
        if (!reserved)
            release();
    });
    quint64 deadline = 0;
    if (!readRecord(deadline, responseStatus))
        return Result::Error;
    const auto now = nowNs();
    if (!now || deadline > now + maxPauseMs * nsPerMs)
        return Result::Error;
    if (deadline > now) {
        delay = int((deadline - now + nsPerMs - 1) / nsPerMs);
        return responseStatus ? Result::Paused : Result::Wait;
    }
    // Reserve a minimum gap even if this process dies during the transfer.
    responseStatus = 0;
    reserved = writeRecord(gapMs, 0);
    return reserved ? Result::Ready : Result::Error;
}

void ProviderGate::finish(int httpStatus, int pauseMs)
{
    if (!reserved)
        return;
    const bool paused = (httpStatus == 429 || httpStatus == 503) && pauseMs > 0;
    if (!writeRecord(paused ? std::clamp(pauseMs, gapMs, maxPauseMs) : gapMs, paused ? httpStatus : 0))
        qWarning("Could not persist provider pacing deadline");
    reserved = false;
    release();
}
