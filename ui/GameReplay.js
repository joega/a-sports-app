.pragma library
.import "RecordingTimeline.js" as Timeline

// Parts already belong to one chosen show. Never match a station or use a
// scheduled start. A manual bookmark is file-relative and needs no UTC mapping.
function target(parts, event, delay, hidden) {
    if (hidden || !event || !Array.isArray(parts)) return null
    if (event.markId) {
        const row = parts.find(p => p.id === event.partId && p.playable && p.status !== "recording")
        const mark = row?.bookmarks?.find(m => m.id === event.markId)
        if (!mark || !Number.isFinite(mark.position) || mark.position < 0 || !(mark.position < row.durationSeconds))
            return null
        const positionMs = Math.floor(mark.position * 1000)
        return {id:row.id, positionMs, eventMs:positionMs}
    }
    return Timeline.target(parts, event.atMs, 12000, delay * 1000)
}

function moments(parts, data, delay, hidden) {
    if (hidden || !parts?.length) return []
    const result = []
    function append(event, kind, title) {
        const point = target(parts, event, delay, false)
        if (!point) return
        const index = parts.findIndex(part => part.id === point.id)
        result.push({event, kind, title, index, point})
    }
    for (const chapter of data?.chapters || [])
        append(chapter, "chapter", chapter.chapter)
    for (const score of data?.scoring || [])
        append(score, "score", score.text)
    for (const part of parts)
        for (const mark of part.bookmarks || [])
            if (mark.id) append({markId:mark.id, partId:part.id}, "mark", mark.name)
    return result.sort((a, b) => a.index - b.index || a.point.eventMs - b.point.eventMs)
}
