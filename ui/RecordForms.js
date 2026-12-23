.pragma library

// Schedule and duration rules adapted from Yakker’s desktop capture and schedule forms.

const MiB = 1024 * 1024
const days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

function whole(text, min, max) {
    return /^\d+$/.test(text) && Number(text) >= min && Number(text) <= max
}

function validDate(text) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(text))
        return false
    const date = new Date(text + "T00:00:00Z")
    return !isNaN(date.getTime()) && date.toISOString().slice(0, 10) === text
}

function clock(text) {
    return /^([01]\d|2[0-3]):[0-5]\d$/.test(text)
        ? Number(text.slice(0, 2)) * 60 + Number(text.slice(3)) : -1
}

function validate(row, minutes) {
    if (!row.stationId)
        return "Choose a station."
    if (row.kind === "now")
        return whole(minutes, 1, 720) ? "" : "Enter 1–720 whole minutes."
    if (row.kind === "once" && !validDate(row.date))
        return "Enter a valid date in YYYY-MM-DD format."
    if (row.kind === "weekly" && !row.weekdays.length)
        return "Choose at least one weekday."
    const start = clock(row.startTime), end = clock(row.endTime)
    if (start < 0 || end < 0)
        return "Use 24-hour times in HH:mm format."
    const duration = (end - start + 1440) % 1440
    if (!duration || duration > 720)
        return "Set an end time 1 minute to 12 hours after the start."
    if (!row.timezone || row.timezone === "Local")
        return "Enter a time zone such as America/New_York or UTC."
    if (!whole(row.preRollSeconds, 0, 7200) || !whole(row.postRollSeconds, 0, 7200))
        return "Padding must be 0–7,200 whole seconds on each side."
    return ""
}

function limits(folder, cap, reserve, slots) {
    if (!folder.trim())
        return "Enter an absolute recording folder path."
    const max = Math.floor(Number.MAX_SAFE_INTEGER / MiB)
    if (!whole(cap, 1, max) || !whole(reserve, 0, max))
        return "Use whole MiB. Set a positive cap and a reserve of zero or more."
    return whole(slots, 1, 3) ? "" : "Choose 1, 2 or 3 recording slots."
}

function warning(check) {
    const warnings = []
    if (check.conflict) {
        const time = Qt.formatDateTime(new Date(check.conflict.at), "MMM d, HH:mm t")
        // Show titles can include spoilers. The conflict time and limit are safe to display.
        warnings.push("Overlap on " + time + ". " + (check.concurrency === 1 ? "The only recording slot is"
            : "All " + check.concurrency + " recording slots are") + " in use. Move this recording or shorten its window.")
    }
    if (check.libraryBytes < check.estimatedBytes)
        warnings.push("Library cap short by " + Math.ceil((check.estimatedBytes - check.libraryBytes) / MiB)
            + " MiB. Shorten the recording or raise the cap in Storage.")
    if (check.diskChecked && check.diskBytes < check.estimatedBytes)
        warnings.push("Free another " + Math.ceil((check.estimatedBytes - check.diskBytes) / MiB)
            + " MiB to keep the disk reserve, or choose another folder in Storage.")
    if (check.estimatedBytes && !check.diskChecked)
        warnings.push("Free space unknown. Check the recording drive and folder in Storage.")
    return warnings.join(" ")
}

// Only suggest a shorter wall-clock window. The helper checks the actual
// capture again, including timezone transitions and both padding fields.
function shorterWindow(row, check) {
    if (!check?.diskChecked || !check.estimatedBytes)
        return null
    const available = Math.min(check.libraryBytes, check.diskBytes)
    if (available >= check.estimatedBytes)
        return null
    const minutes = Math.floor((available / 3000 - Number(row.preRollSeconds) - Number(row.postRollSeconds)) / 60)
    const start = clock(row.startTime)
    if (minutes < 1 || minutes >= (clock(row.endTime) - start + 1440) % 1440)
        return null
    const end = (start + minutes) % 1440
    return {minutes, end: String(Math.floor(end / 60)).padStart(2, "0") + ":" + String(end % 60).padStart(2, "0")}
}

function ruleText(row) {
    const date = row.kind === "once" ? row.date : row.weekdays.map(day => days[day]).join(", ")
    return date + "   ·   " + row.startTime + "–" + row.endTime + (row.endTime < row.startTime ? " next day" : "")
        + "   ·   " + row.timezone
}

// Like Yakker's occurrenceText, keep the recorder's wall clock at both ends.
// The RFC 3339 offsets can change overnight, independently of the desktop.
function occurrenceText(start, end) {
    const day = value => Qt.locale("en_US").monthName(Number(value.slice(5, 7)) - 1).slice(0, 3)
        + " " + Number(value.slice(8, 10))
    const time = value => value.slice(11, value.slice(17, 19) === "00" ? 16 : 19)
    const overnight = start.slice(0, 10) !== end.slice(0, 10)
    return day(start) + " " + time(start) + "–" + (overnight ? day(end) + " " : "") + time(end)
}

function programText(row) {
    if (row.enabled && row.nextStart && row.nextEnd)
        return occurrenceText(row.nextStart, row.nextEnd)
    const daysText = row.kind === "once" ? row.date : row.weekdays.map(day => days[day]).join(", ")
    return daysText + "  " + row.startTime + "–" + row.endTime + (row.endTime < row.startTime ? " +1d" : "")
}

function captureText(row) {
    if (!row.enabled || !row.nextCaptureStart || !row.nextCaptureEnd
            || (row.nextStart === row.nextCaptureStart && row.nextEnd === row.nextCaptureEnd))
        return ""
    return occurrenceText(row.nextCaptureStart, row.nextCaptureEnd)
}
