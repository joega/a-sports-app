.pragma library

// Adapted from Sportray 546a494 model/SpoilerPresentation.js (Sportray-LICENSE.txt).
var MAX_REVEALED_GAMES = 32;

function isHidden(spoilerMode, revealedKeys, key) {
  return spoilerMode === true && (!key || revealedKeys.indexOf(key) === -1);
}

function toggleReveal(revealedKeys, key) {
  if (!key) return revealedKeys;
  if (revealedKeys.indexOf(key) !== -1) {
    return revealedKeys.filter(function(value) { return value !== key; });
  }
  return revealedKeys.slice(1 - MAX_REVEALED_GAMES).concat(key);
}

// Allow only matchup fields. Never project provider status, score, clocks,
// period, liveDetail, completion flags or live indicators into a protected view.
function matchup(game) {
    return {
        id: game.id, a: game.a, b: game.b, league: game.league,
        venue: game.venue, tv: game.tv, masked: true,
        venueCity: game.venueCity, venueState: game.venueState, venueCountry: game.venueCountry,
        venueProvider: game.venueProvider, venueId: game.venueId, neutralSite: game.neutralSite,
        score: "• – •", state: "Protected", detail: "Score protected"
    };
}
