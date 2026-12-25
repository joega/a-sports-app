// Both providers publish UTC with seconds and an optional fractional part.
// Round-trip to reject impossible calendar dates even on lenient JS engines.
function utc(value) {
  if (typeof value !== "string" || value.length > 24) return undefined;
  var match = /^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(?:\.(\d{1,3}))?Z$/.exec(value);
  if (!match) return undefined;
  var iso = match[1] + "." + ((match[2] || "") + "000").slice(0, 3) + "Z";
  var ms = Date.parse(iso);
  return ms > 0 && isFinite(ms) && new Date(ms).toISOString() === iso ? ms : undefined;
}

// Collect before limiting visible rows so the start of a game stays available.
function include(starts, chapter, ms) {
  if (chapter && ms && (!starts[chapter] || ms < starts[chapter])) starts[chapter] = ms;
}

function chapters(starts) {
  return Object.keys(starts).map(chapter => ({chapter, atMs: starts[chapter]}))
    .sort((a, b) => a.atMs - b.atMs).slice(0, 64);
}
