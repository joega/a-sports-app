.pragma library

// Only format structured fields from this score snapshot. A missing situation
// isn't evidence of empty bases, a possession change or even strength.
function baseball(outs, occupied) {
    const parts = [];
    if (Number.isInteger(outs) && outs >= 0 && outs <= 3)
        parts.push(outs === 1 ? "1 out" : outs + " outs");
    if (outs !== 3) {
        const bases = ["1st", "2nd", "3rd"].filter((_, i) => occupied[i] === true);
        if (bases.length)
            parts.push(bases.length === 3 ? "Bases loaded" : "On " + bases.join(" & "));
        else if (occupied.every(value => value === false))
            parts.push("Bases empty");
    }
    return parts.join(" · ");
}

function teamLabel(team, side) {
    return /^[A-Za-z0-9]{1,6}$/.test(team.abbreviation || "") ? team.abbreviation : side;
}

function football(raw, away, home) {
    const parts = [];
    const id = String(raw?.possession ?? "");
    if (id && away.providerTeamId !== home.providerTeamId) {
        if (id === away.providerTeamId) parts.push(teamLabel(away, "Away") + " ball");
        if (id === home.providerTeamId) parts.push(teamLabel(home, "Home") + " ball");
    }
    if (Number.isInteger(raw?.down) && raw.down >= 1 && raw.down <= 4) {
        const down = ["1st", "2nd", "3rd", "4th"][raw.down - 1];
        const distance = raw.isGoalToGo === true ? "Goal"
            : Number.isInteger(raw.distance) && raw.distance > 0 && raw.distance < 100 ? raw.distance : "";
        parts.push(distance ? down + " & " + distance : down + " down");
    }
    return parts.join(" · ");
}

function hockey(raw, away, home) {
    function powerPlay(side) {
        const labels = side?.situationDescriptions;
        return Array.isArray(labels) && labels.includes("PP");
    }
    const a = powerPlay(raw?.awayTeam);
    const b = powerPlay(raw?.homeTeam);
    if (a === b) return "";
    return (a ? teamLabel(away, "Away") : teamLabel(home, "Home")) + " power play";
}

function basketball(league, period, clock) {
    const regulation = league === "nba" ? 4 : 2;
    if (!Number.isInteger(period) || period < 1 || period > 20) return "";
    const label = period > regulation ? (period === regulation + 1 ? "OT" : (period - regulation) + "OT")
        : regulation === 4 ? "Q" + period : period + "H";
    return /^([0-9]{1,2}:[0-5][0-9](\.[0-9])?|[0-5]?[0-9]\.[0-9])$/.test(clock)
        ? label + " · " + clock : label;
}
