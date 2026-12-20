// A session bus name can be claimed by any local process. Keep the shared
// tooltip to one bounded line of station text with no markup or bidi overrides.
function label(value) {
  return String(value || "").slice(0, 64)
    .replace(/[<>\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/g, " ")
    .replace(/\s+/g, " ").trim()
}
