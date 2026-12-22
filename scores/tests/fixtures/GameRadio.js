// Synthetic NFL club card. The embedded event has a UTC date without a zone.
function card(labels = "WFAN") {
    const data = {
        "@type":"SportsEvent", sport:"Football", eventStatus:"https://schema.org/EventScheduled",
        url:"https://www.giants.com/schedule/#example", startDate:"2027-01-04T01:20:00",
        awayTeam:{name:"New York Giants"}, homeTeam:{name:"Dallas Cowboys"}
    };
    return '<div class="nfl-o-matchup-cards nfl-o-matchup-cards--pre-game" data-gametime="01/03/2027 20:20:00 -05:00">'
            + '<span class="nfl-o-matchup-cards__media-tv--networks">WBZ-FM</span>'
            + '<span class="nfl-o-matchup-cards__media-radio--networks"> ' + labels + ' </span></div>'
            + '<script type="application/ld+json">' + JSON.stringify(data) + '</script>';
}
