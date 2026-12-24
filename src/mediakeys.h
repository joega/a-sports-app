#pragma once

#include <QString>
#include <array>

// Yakker tools/desktop/keys_windows.go (d1449db, audio/licenses/yakker.txt).
// Pair a system notification and the focused key for the same press. Two
// rapid presses from just one source must still advance two stations.
class MediaKeyPair {
  public:
    bool accept(const QString &action, bool system, qint64 now) {
        if (!action.isEmpty() && action == last && system != fromSystem && now - when < 100 && now >= when) {
            last.clear();
            return false;
        }
        last = action;
        fromSystem = system;
        when = now;
        return true;
    }

  private:
    QString last;
    bool fromSystem = false;
    qint64 when = 0;
};

// A thread hot key is owned only if its individual registration succeeded.
// Keep OS calls at the edge so tests never steal a real listener's keys.
class WindowsMediaKeys {
  public:
    static constexpr int firstKey = 0xb0; // VK_MEDIA_NEXT_TRACK
    static constexpr int firstId = 0x53b0;
    static constexpr std::array<const char *, 4> actions{"next", "previous", "stop", "toggle"};

    template<class Register, class Release>
    void update(bool active, Register acquire, Release release) {
        if (active == listening)
            return;
        listening = active;
        for (int i = 0; i < int(actions.size()); ++i) {
            if (active) {
                registered[i] = acquire(firstId + i, firstKey + i);
            } else if (registered[i]) {
                registered[i] = false;
                release(firstId + i);
            }
        }
    }

    const char *hotkey(quintptr id, unsigned key) const {
        if (!listening || id < firstId || id >= firstId + actions.size())
            return nullptr;
        const auto i = id - firstId;
        return registered[i] && key == firstKey + i ? actions[i] : nullptr;
    }

    static const char *appCommand(unsigned code) {
        // Exclude device flags and leave system volume and mute to Windows.
        code &= 0xfff;
        if (code >= 11 && code <= 14)
            return actions[code - 11];
        return code == 46 ? "play" : code == 47 ? "pause" : nullptr;
    }

  private:
    bool listening = false;
    std::array<bool, actions.size()> registered{};
};
