# A Sports App release notes

## 0.2.0 — in development

- Library shows recorder status, the next scheduled capture, recent results and storage use. Open a result to inspect the recording.
- Settings → Profile backups keeps up to eight local copies and lets you preview changes before restoring. Recordings and recording rules stay in place.
- Run silent station checks for favorites or retry stations with issues. Custom streams stay private.
- Paused playback refreshes the waveform once a second to reduce CPU usage.
- Settings → App updates shows the installed version and source revision. Include both when reporting a problem. The same information appears in diagnostics and the output of `a-sports-app --version`.
- Development builds carry a `-dev` suffix. A source archive without revision information shows `unknown`.
- Update checks require a trusted channel. The default build ships without a trusted update key. Keep using your existing installation method.

## 0.1.0 — private builds

The original development line combined live scores, team radio, recording schedules and desktop playback controls. These builds shared one version number across multiple revisions.
