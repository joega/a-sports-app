.import QtQml 2.15 as Qml

// Adapted from Sportray model/GameTime.js. Use the session's short clock,
// including its hour cycle, punctuation and localized day period.
function format(value, locale) {
    if (!value)
        return ""
    const date = new Date(value)
    if (!Number.isFinite(date.getTime()))
        return ""
    return date.toLocaleTimeString(locale || Qt.locale(), Qml.Locale.ShortFormat)
}
