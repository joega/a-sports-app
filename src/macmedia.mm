// Adapted from Yakker tools/desktop/media_darwin.go (see audio/licenses/yakker.txt).
#import <MediaPlayer/MediaPlayer.h>
#import <dispatch/dispatch.h>
#include "desktop.h"
#include "nowplaying.h"
#include <QGuiApplication>
#include <atomic>
#include <memory>

namespace {
class MacMedia final : public QObject {
  public:
    explicit MacMedia(Desktop *owner) : QObject(owner), desktop(owner) {
        clock.start();
        connect(owner, &Desktop::nativePlaybackChanged, this,
                [this](const QString &name, bool saved, double speed, bool changed) {
            state.playback(name, saved, speed, changed, clock.elapsed());
            if (name.isEmpty()) {
                clear();
                return;
            }
            if (changed || !session) {
                detach();
                attach();
            }
            publish();
        });
        connect(owner, &Desktop::timelineChanged, this, [this](int pos, int length) {
            if (state.timeline(pos, length, clock.elapsed()))
                publish();
        });
    }

    ~MacMedia() override { clear(); }

  private:
    void attach() {
        MPRemoteCommandCenter *center = MPRemoteCommandCenter.sharedCommandCenter;
        commands = @[center.togglePlayPauseCommand, center.playCommand, center.pauseCommand,
                     center.stopCommand, center.previousTrackCommand, center.nextTrackCommand];
        static constexpr const char *actions[] = {"toggle", "play", "pause", "stop", "previous", "next"};
        session = std::make_shared<std::atomic_bool>(true);
        const auto active = session;
        Desktop *target = desktop;
        for (NSUInteger i = 0; i < commands.count; ++i) {
            MPRemoteCommand *command = commands[i];
            const char *action = actions[i];
            enabled[i] = command.enabled;
            tokens[i] = [command addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *) {
                // A background callback may already be queued at teardown or retune.
                if (!active->load())
                    return MPRemoteCommandHandlerStatusCommandFailed;
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (active->load())
                        target->mediaCommand(QString::fromLatin1(action), true);
                });
                return MPRemoteCommandHandlerStatusSuccess;
            }];
            if (tokens[i])
                command.enabled = YES;
        }
    }

    void detach() {
        if (!session)
            return;
        session->store(false);
        session.reset();
        for (NSUInteger i = 0; i < commands.count; ++i) {
            if (tokens[i]) {
                [commands[i] removeTarget:tokens[i]];
                commands[i].enabled = enabled[i];
                tokens[i] = nil;
            }
        }
        commands = nil;
    }

    void clear() {
        if (!session)
            return;
        detach();
        MPNowPlayingInfoCenter *info = MPNowPlayingInfoCenter.defaultCenter;
        info.playbackState = MPNowPlayingPlaybackStateStopped;
        info.nowPlayingInfo = nil;
    }

    void publish() {
        NSMutableDictionary *data = [@{
            MPMediaItemPropertyTitle: state.title.toNSString(),
            MPMediaItemPropertyArtist: @"A Sports App",
            MPNowPlayingInfoPropertyPlaybackRate: @(state.rate),
            MPNowPlayingInfoPropertyIsLiveStream: @(!state.saved)
        } mutableCopy];
        if (state.duration > 0) {
            data[MPMediaItemPropertyPlaybackDuration] = @(state.duration / 1000.);
            data[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(state.position / 1000.);
        }
        MPNowPlayingInfoCenter *info = MPNowPlayingInfoCenter.defaultCenter;
        info.nowPlayingInfo = data;
        info.playbackState = state.rate > 0 ? MPNowPlayingPlaybackStatePlaying
                                           : MPNowPlayingPlaybackStatePaused;
    }

    Desktop *desktop;
    QElapsedTimer clock;
    NowPlaying state;
    std::shared_ptr<std::atomic_bool> session;
    NSArray<MPRemoteCommand *> *commands = nil;
    id tokens[6] = {};
    BOOL enabled[6] = {};
};
}

void attachNativeMedia(Desktop *desktop) {
    if (QGuiApplication::platformName() == "cocoa")
        new MacMedia(desktop);
}
