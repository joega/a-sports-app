#pragma once

#include <QString>
#ifndef Q_OS_LINUX
#include <QLockFile>
#include <memory>
#endif

// One reservation spans one HTTP transfer. The caller schedules retries
// asynchronously when the host is busy or a completion gap is still active.
class ProviderGate
{
public:
    enum class Result { Ready, Wait, Paused, Error };

    explicit ProviderGate(QString host);
    ~ProviderGate();
    Q_DISABLE_COPY_MOVE(ProviderGate)

    Result tryAcquire();
    int retryMs() const { return delay; }
    int status() const { return responseStatus; }
    void finish(int httpStatus, int pauseMs);

private:
    Result lock();
    void release();
    bool readRecord(quint64 &deadline, int &status);
    bool writeRecord(int gapMs, int status);

    const QString host;
    bool reserved = false;
    int delay = 0;
    int responseStatus = 0;
#ifdef Q_OS_LINUX
    int fd = -1;
#else
    QString path;
    std::unique_ptr<QLockFile> fileLock;
#endif
};
