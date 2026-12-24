#pragma once

#include <QString>
#include <cmath>

// Now Playing advances elapsed time by itself. Keep the latest sample for
// pause/speed changes, but publish ordinary playback ticks only on drift.
struct NowPlaying {
    QString title;
    bool saved = false;
    double rate = 0.;
    int position = 0, duration = 0;

    void playback(const QString &name, bool file, double speed, bool changed, qint64 now) {
        if (changed || name.isEmpty() || !file)
            position = duration = 0;
        title = name;
        saved = file && !name.isEmpty();
        rate = speed;
        anchor(now);
    }

    bool timeline(int pos, int length, qint64 now) {
        if (!saved)
            return false;
        duration = qMax(0, length);
        position = qBound(0, pos, duration);
        const double predicted = start + (now - time) * rate;
        if ((duration == 0) == (publishedLength == 0)
            && (duration == publishedLength || now - time < 5000)
            && std::abs(position - predicted) < (rate > 0 ? 750 : 1))
            return false;
        anchor(now);
        return true;
    }

  private:
    void anchor(qint64 now) {
        time = now;
        start = position;
        publishedLength = duration;
    }
    qint64 time = 0;
    int start = 0, publishedLength = 0;
};
