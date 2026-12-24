// Age runs from the later of capture and the most recent finished listen.
// Unknown dates, missing show identity and incomplete playback fail closed.
function preview(rows, clips, savedId, settings, now) {
    if (![7, 30, 90].includes(settings.days))
        return [];
    const cutoff = now - settings.days * 86400000;
    const blocked = new Set(settings.keep);
    const shows = new Map();
    blocked.add(savedId);
    for (const clip of clips)
        blocked.add(clip.sourceRecordingId);
    for (const r of rows) {
        blocked.add(r.parentId);
        shows.set(r.showId, (shows.get(r.showId) || 0) + 1);
    }
    return rows.filter(r => r.id && !blocked.has(r.id) && r.showId && shows.get(r.showId) === 1
        && !r.parentId && !r.showPart && r.status === "complete" && r.playable === true
        && r.playbackCompleted === true && !r.resumePosition && !r.bookmarks?.length
        && r.bytes > 0 && Date.parse(r.endedAt) <= cutoff && Date.parse(r.lastPlayedAt) <= cutoff)
        .sort((a, b) => Date.parse(a.lastPlayedAt) - Date.parse(b.lastPlayedAt));
}

function fingerprint(row, revision, days) {
    return JSON.stringify([revision, days, row.id, row.showId, row.label, row.stationName,
        row.folder, row.filename, row.bytes, row.endedAt, row.lastPlayedAt]);
}
