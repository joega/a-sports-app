.pragma library
.import "BroadcastStations.js" as Radio
.import "GameIdentity.js" as Identity

// No scores, results, stream URLs or raw provider strings enter the recorder.
function project(slates, ids) {
    const games = [], radio = [], demand = [];
    if (!ids.length)
        return {games, radio, demand};
    for (const dates of Object.values(slates)) {
        for (const date of dates) {
            if (!date.fresh)
                continue;
            for (const row of date.games) {
                const a = row.awayTeam.id, b = row.homeTeam.id;
                const start = row.timeKnown === false ? 0 : Date.parse(row.startTime) || 0;
                // A provider's last slate can include starts on the next local day.
                if (row.status === "scheduled" && start >= date.until)
                    continue;
                const game = {id:row.id, league:row.league.toUpperCase(), a, b, start, gameDay:date.day,
                    providerId:row.league + ":" + row.providerGameId, status:row.status, radio:row.radio,
                    live:["live", "intermission"].includes(row.status), finished:row.status === "final",
                    away:row.awayTeam.name || row.awayTeam.abbreviation,
                    home:row.homeTeam.name || row.homeTeam.abbreviation};
                // Keep the MLB gamePk stable even if the scoreboard switches providers.
                if (row.league === "mlb") {
                    const exact = date.radio.filter(r => r.a === a && r.b === b && r.start === start
                        && r.timeKnown !== false);
                    if (exact.length === 1 && date.games.filter(g => g.awayTeam.id === a
                            && g.homeTeam.id === b && Date.parse(g.startTime) === start).length === 1) {
                        game.key = exact[0].id;
                        radio.push(exact[0]);
                    } else if (date.provider === "mlb-stats") {
                        game.key = game.providerId;
                    }
                } else {
                    game.key = row.id;
                }
                games.push(game);
                if ((ids.includes(a) || ids.includes(b)) && game.status === "scheduled" && start
                        && ["NHL","NFL"].includes(game.league))
                    demand.push(game);
            }
        }
    }
    return {games, radio, demand};
}

function captureTime(row) {
    const start = Date.parse(row.date + "T" + row.startTime + ":00Z");
    let end = Date.parse(row.date + "T" + row.endTime + ":00Z");
    if (end < start)
        end += 86400000;
    return {start, from:start - (row.preRollSeconds || 0) * 1000, until:end + (row.postRollSeconds || 0) * 1000};
}

function draft(game, teamIds, rules, stationId, label, now) {
    const max = key => Math.max(...teamIds.map(team => rules[team][key]));
    const start = new Date(game.start).toISOString();
    const end = new Date(game.start + max("durationMinutes") * 60000).toISOString();
    return {
        id:"team-" + game.key.replace(":", "-").replace(".", "_"),
        teamGame:game.key, teamIds, label, stationId, kind:"once", enabled:true, timezone:"UTC",
        date:start.slice(0,10), startTime:start.slice(11,16), endTime:end.slice(11,16),
        // If a rule was added close to kickoff, preserve as much lead time as possible.
        preRollSeconds:Math.min(max("preRollSeconds"), Math.max(0, Math.floor((game.start - now - 10000) / 60000) * 60)),
        postRollSeconds:max("postRollSeconds"),
        autoExtend:teamIds.some(team => rules[team].autoExtend === true)
    };
}

function same(a, b) {
    return a && Object.keys(b).every(key => key === "teamIds"
        ? Array.from(a.teamIds).join() === b.teamIds.join() : key === "autoExtend" ? !!a[key] === b[key] : (a[key] ?? 0) === b[key]);
}

function choose(game, owners, state, gamesById) {
    const prefs = {};
    for (const id of owners)
        prefs[id] = state.teamStations[id];
    const override = Identity.matchingKeys(game.id, gamesById, Object.keys(state.overrides))[0];
    const saved = state.overrides[override] || state.overrides[game.key];
    const flags = Identity.broadcastFlags(game, gamesById, state.flags, state.now);
    const report = Radio.resolve(game, state.slate || state.data.games, state.listings, state.stations, owners, prefs,
        saved, state.currentClubs, station => !!flags[station]);
    const feed = report.feeds.find(row => {
        if (flags[row.station] || report.shared.includes(row.station) || row.reason === "UK radio slot")
            return false;
        if (row.reason !== "Team radio")
            return true;
        const team = row.side === "home" ? game.b : game.a;
        return !!state.rules[team]?.allowUsual;
    });
    if (!feed && report.feeds.some(row => flags[row.station]))
        return {review:true, status:"Flagged broadcast · review station"};
    if (!feed)
        return {unconfirmed:!report.shared.length && !report.missing.length, status:report.shared.length ? "Conflicting broadcasts" : report.missing.length
            ? "Listed station unavailable" : "Waiting for a listed station"};
    return {stationId:feed.station, status:feed.reason === "Team radio" ? "Usual station · unconfirmed"
        : report.conflicts.includes(feed.station) ? "Saved station differs from listing" : feed.reason};
}

// Compute changes from the latest authoritative snapshots. Never infer a
// cancellation from an empty, partial, stale or temporarily unavailable day.
function reconcile(state) {
    const {data, rules, schedules, now, skips} = state;
    const plans = [], actions = [], existing = {}, seen = new Set(), gamesById = {};
    for (const row of schedules) {
        if (row.teamGame)
            existing[row.teamGame] = row;
    }
    for (const game of data.games)
        gamesById[game.id] = game;
    function cancel(row, plan) {
        actions.push({action:"teamCancel", key:row.teamGame, fields:{id:row.id}, plan});
    }
    for (const game of data.games) {
        const owners = [game.b, game.a].filter(id => rules[id]);
        if (!owners.length)
            continue;
        if (owners.length === 2 && state.favorites.find(id => owners.includes(id)) === game.a)
            owners.reverse();
        const key = game.key || game.id;
        const row = game.key && existing[key];
        if (seen.has(key) || (row && captureTime(row).from <= now))
            continue;
        if (row && !row.enabled)
            continue;
        if (game.finished || game.live) {
            // An early kickoff can move an event ahead of a future reservation.
            if (row) {
                seen.add(key);
                cancel(row, null);
            }
            continue;
        }
        if (!["scheduled", "postponed", "canceled"].includes(game.status))
            continue;
        if (game.status !== "scheduled" && !row)
            continue;
        if (!row && game.status === "scheduled" && game.start && game.start <= now)
            continue;
        if (game.key)
            seen.add(key);
        const name = (id, fallback) => state.names[id]?.name || fallback || id;
        const label = [name(game.a, game.away), name(game.b, game.home)].map(
            s => s.replace(/[\u0000-\u001f\u007f]/g," ").trim().slice(0,38)).join(" at ");
        const plan = {key, label, teamId:owners[0], start:game.start, stationId:row?.stationId || "",
            scheduled:!!row, skipped:skips[key] > now, canSkip:!!game.key};
        plans.push(plan);
        if (!game.key) {
            plan.status = "Checking MLB game and station";
            continue;
        }
        if (game.start && game.start <= now && game.status === "scheduled") {
            plan.status = "Start time has passed";
            if (row)
                cancel(row, plan);
            continue;
        }
        if (plan.skipped || game.status !== "scheduled" || !game.start) {
            plan.status = plan.skipped ? "Skipped" : game.status === "postponed" ? "Postponed"
                : game.status === "canceled" ? "Canceled" : "Waiting for game time";
            if (row)
                cancel(row, plan);
            continue;
        }
        // A fresh club lookup may override the bundled assignment. Wait
        // for the first result before booking a fallback or switching feeds.
        if (state.checking?.has(key)) {
            plan.status = row ? "Scheduled · checking station" : "Checking station";
            continue;
        }
        // Feedback must not silently retune or remove a booking already
        // approved by the listener. Surface it for review instead.
        if (row && Identity.broadcastFlags(game, gamesById, state.flags, now)[row.stationId]) {
            plan.status = "Scheduled · flagged broadcast, review station";
            continue;
        }
        const choice = choose(game, owners, state, gamesById);
        plan.status = choice.status;
        if (choice.review)
            continue;
        if (!choice.stationId) {
            // A failed club lookup is inconclusive. Keep an unchanged booking
            // unless the club explicitly replaces it or the start moves.
            if (row) {
                if (captureTime(row).start === game.start && choice.unconfirmed && state.unavailable.has(key))
                    plan.status = "Scheduled · awaiting station update";
                else
                    cancel(row, plan);
            }
            continue;
        }
        if (row && state.unavailable.has(key) && captureTime(row).start === game.start
                && row.stationId !== choice.stationId && !choice.status.startsWith("Saved")) {
            plan.status = "Scheduled · awaiting station update";
            continue;
        }
        plan.stationId = choice.stationId;
        const schedule = draft(game, owners, rules, choice.stationId, label, now);
        // Never move a previously booked pre-roll forward as its start approaches.
        if (row && captureTime(row).start === game.start)
            schedule.preRollSeconds = Math.max(schedule.preRollSeconds, Math.min(row.preRollSeconds || 0,
                Math.max(...owners.map(id => rules[id].preRollSeconds))));
        if (same(row, schedule)) {
            plan.status = "Scheduled · " + choice.status;
        } else if (captureTime(schedule).from <= now + 3000) {
            plan.status = "Too close to start";
        } else {
            actions.push({key, action:"teamSchedule", fields:{schedule}, plan});
        }
    }
    for (const [key, row] of Object.entries(existing)) {
        if (seen.has(key))
            continue;
        const time = captureTime(row);
        const future = time.from > now;
        const teamId = row.teamIds.find(id => rules[id]);
        const skipped = skips[key] > now;
        if (time.until <= now) {
            cancel(row, null);
            continue;
        }
        const plan = {key, label:row.label, start:time.start, stationId:row.stationId, teamId:teamId || row.teamIds[0],
            scheduled:row.enabled, skipped, canSkip:future, status:!row.enabled ? "Paused after restore"
                : !future ? "Recording window started" : "Scheduled · awaiting update"};
        plans.push(plan);
        if (future && (skipped || (row.enabled && (!teamId || !state.leagues.includes(teamId.split(":")[0])))))
            cancel(row, plan);
    }
    // Clear obsolete future reservations before competing for slots.
    actions.sort((a,b) => (a.action === "teamSchedule") - (b.action === "teamSchedule")
        || (a.plan?.start || 0) - (b.plan?.start || 0));
    plans.sort((a,b) => (a.start || Infinity) - (b.start || Infinity));
    return {plans, actions};
}
