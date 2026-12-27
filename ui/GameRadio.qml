import QtQuick
import "RadioContext.js" as Context
import "BroadcastDiscovery.js" as Discovery
import "GameIdentity.js" as Identity
import "BroadcastStations.js" as Broadcasts
import "../scores/model/SpoilerPresentation.js" as Spoilers

// Listening, changing the featured game and revealing a result are independent.
// Only an explicit pairing links future transport actions to a game.
QtObject {
    id: radio
    required property var owner
    readonly property var catalog: owner.catalog
    readonly property var games: owner.liveMode ? catalog.games : ({})
    readonly property var liveGames: owner.liveMode ? catalog.liveGames : ({})
    readonly property var pairedGames: owner.liveMode && catalog.dateKey ? Object.assign({}, games, liveGames) : games
    property string pairingId: ""
    property string linkedKey: ""
    // Keep the matchup identity through playback errors without showing it as playing.
    readonly property string pairedId: linkedKey
        ? Object.keys(pairedGames).find(id => Identity.matchingKeys(id, pairedGames, [linkedKey]).length) || "" : ""
    readonly property string linkedId: pairedId && owner.player.ready && !["idle","error"].includes(owner.player.state)
        ? pairedId : ""
    property var teamStations: ({})
    property var overrides: ({})
    property var flags: []
    property var protectedGames: []
    property bool spoilerMode: false
    property var revealed: []
    property bool protectionUnsaved: false

    // A manual reveal never opts into alerts. Invalidate pending deliveries
    // even if protection was turned on and off in the same event loop turn.
    property int alertGeneration: 0
    onProtectedGamesChanged: ++alertGeneration
    onSpoilerModeChanged: ++alertGeneration
    function canAnnounce(id) {
        return !spoilerMode && !!liveRows[id] && !liveRows[id].masked;
    }

    function restore(prefs) {
        teamStations = prefs.teamStations ?? {};
        overrides = prefs.gameStations ?? {};
        const saved = Array.from(owner.profile.broadcastFlags());
        flags = saved.filter(row => row.expires > Date.now());
        if (flags.length !== saved.length)
            owner.profile.saveBroadcastFlags(flags);
        protectedGames = Array.from(prefs.protectedGames ?? []);
        spoilerMode = prefs.spoilerMode ?? false;
    }

    // These are the only game rows consumed by live score displays. A reveal
    // under global spoiler mode is private to this session, as in Sportray.
    readonly property var rows: project(games)
    readonly property var liveRows: owner.liveMode && catalog.dateKey ? project(liveGames) : rows
    // Only changes that can affect station assignment or eligibility should
    // rebuild the radio index. Keep provider IDs and exact starts for MLB
    // doubleheaders. The full, current game is still used when opening a game.
    function broadcastSnapshot(source) {
        const result = {};
        for (const game of Object.values(source)) {
            const {id, providerId, a, b, league, gameDay, start, status, live, finished, stale, radio} = game;
            result[id] = {id, providerId, a, b, league, gameDay, start, status, live, finished, stale, radio,
                state: game.state === "Partial" ? "Partial" : ""};
        }
        return JSON.stringify(result);
    }
    readonly property string broadcastKey: broadcastSnapshot(games)
    readonly property var broadcastGames: JSON.parse(broadcastKey)
    readonly property string todayKey: owner.liveMode && catalog.dateKey ? broadcastSnapshot(liveGames) : ""
    readonly property var todayGames: todayKey ? JSON.parse(todayKey) : broadcastGames
    readonly property var publicListings: project(todayGames)
    readonly property var linkedGame: liveRows[linkedId] ?? rows[linkedId]
    readonly property bool showContext: !owner.profile?.settings.hideGameContext
    readonly property var contextGame: {
        if (!owner.liveMode || !owner.player || !showContext || owner.player.service?.savedId || owner.player.service?.previewing)
            return null;
        if (linkedGame)
            return linkedGame;
        if (spoilerMode || protectedGames.length || !owner.player.playing || owner.player.delay > 1
                || !owner.player.stationId || owner.player.stationId !== owner.stationId)
            return null;
        return Context.listed(publicListings, owner.stationId, id => resolveToday(id));
    }
    readonly property string contextLabel: contextGame
        ? [contextGame.a, contextGame.b].map(id => catalog.teams[id]?.code || id).join(" vs ") : ""
    function openContext() {
        const game = contextGame;
        if (game)
            app.openLiveGame(game.id, game.gameDay, "gameDay");
    }
    readonly property string matchup: linkedGame
        ? [catalog.teams[linkedGame.a]?.code, catalog.teams[linkedGame.b]?.code].filter(Boolean).join(" vs ") : ""
    function project(slate) {
        if (!spoilerMode && !protectedGames.length)
            return slate;
        const result = {};
        for (const id of Object.keys(slate)) {
            const hidden = Spoilers.isHidden(spoilerMode, revealed, id + "@" + slate[id].gameDay)
                || Identity.matchingKeys(id, slate, protectedGames, true).length > 0;
            result[id] = hidden ? Spoilers.matchup(slate[id]) : slate[id];
        }
        return result;
    }
    // League records and rankings can reveal how a hidden game ended,
    // including a game outside the currently selected day.
    function standingsHidden(leagueId) {
        return spoilerMode || protectedGames.some(key => key.startsWith(leagueId.toLowerCase() + ":"));
    }
    function protectedGame(id) {
        return !!rows[id]?.masked;
    }
    function revealKey(id) {
        return id + "@" + games[id]?.gameDay;
    }
    function saveProtection() {
        // Hide immediately even when storage is unavailable. Session retries
        // the dirty fields on the next preference write and on close.
        protectionUnsaved = true;
        owner.save({});
    }
    function toggleSpoilerMode() {
        revealed = [];
        spoilerMode = !spoilerMode;
        saveProtection();
    }
    function protect(key) {
        if (!key || (protectedGames.includes(key) && !protectionUnsaved))
            return;
        // This can arrive while browsing a different day or during an outage.
        revealed = revealed.filter(entry => !Identity.matchingKeys(entry.split("@")[0], pairedGames, [key], true).length);
        if (!protectedGames.includes(key))
            protectedGames = protectedGames.concat(key);
        saveProtection();
    }
    function toggleScore(id) {
        if (!games[id])
            return;
        // A mask or reveal can change automatic ranking. Keep the action
        // on the exact game the user chose, even when another favorite plays.
        if (catalog.pinned !== id)
            catalog.feature(id);
        if (!protectedGame(id)) {
            protect(Identity.key(id, games));
            return;
        }
        const next = Identity.afterReveal(id, games, protectedGames);
        if (next.length !== protectedGames.length || next.some((key, i) => key !== protectedGames[i])) {
            if (!owner.save({protectedGames: next}))
                return;
            protectedGames = next;
        }
        if (spoilerMode && !revealed.includes(revealKey(id)))
            revealed = Spoilers.toggleReveal(revealed, revealKey(id));
    }
    readonly property var gameStations: {
        const result = {};
        const keys = Object.keys(overrides);
        if (!keys.length)
            return result;
        for (const id of Object.keys(broadcastGames)) {
            const key = Identity.matchingKeys(id, broadcastGames, keys)[0];
            if (key)
                result[id] = overrides[key];
        }
        return result;
    }
    // A hidden result keeps the same listing demand before and after the game.
    readonly property var listingGame: {
        if (!owner.liveMode || !app.visible)
            return null;
        const id = ["Details", "GameDay"].includes(app.overlay) ? app.previewId
                 : app.overlay === "AgendaDetails" && app.agendaDetail ? catalog.agendaGameId(app.agendaDetail)
                 : ["Broadcasts", "Pairing"].includes(app.overlay) ? pairingId
                 : !app.overlay && !app.compact && app.page === 0 ? owner.gameId : "";
        const game = id ? broadcastGames[id] : null;
        return game && (protectedGame(id) || game.live || game.status === "scheduled") ? game : null;
    }
    readonly property string listingDay: listingGame?.league === "MLB" ? listingGame.gameDay : ""
    readonly property var slate: Object.values(broadcastGames)
    readonly property var reminderGames: (app.gameAlerts?.upcomingIds ?? [])
        .map(id => liveGames[id]).filter(Boolean)
    readonly property string reminderDay: reminderGames.find(g => g.league === "MLB")?.gameDay ?? ""
    readonly property var clubDemand: {
        const demand = listingGame ? Broadcasts.relevantClubs(listingGame, slate) : [];
        if (reminderGames.length) {
            const today = Object.values(liveGames);
            for (const game of reminderGames)
                demand.push(...Broadcasts.relevantClubs(game, today));
        }
        return demand;
    }
    readonly property var clubListings: owner.liveMode ? catalog.source.clubs.matches(slate) : []
    function failed(station) {
        return !!app.stationHealth?.failed(station);
    }
    function flag(id, station, reason) {
        if (!games[id] || !["", "program", "region"].includes(reason)
                || !resolve(id).feeds.some(row => row.station === station))
            return;
        const now = Date.now();
        const keys = Identity.matchingKeys(id, games, [...new Set(flags.map(row => row.game))]);
        const next = flags.filter(row => row.expires > now && !(row.station === station && keys.includes(row.game)));
        if (reason)
            next.push({game: Identity.key(id, games), station, reason, expires: now + 7 * 86400000});
        const kept = next.slice(-64);
        if (owner.profile.saveBroadcastFlags(kept))
            flags = kept;
        else
            app.notify(qsTr("Could not save your broadcast note."));
    }
    // A new slate, station directory or set of published listings replaces
    // this lookup. Never share an index across different MLB schedule dates.
    function slateLookup(dayGames, listings) {
        const directory = catalog.stationIds;
        const clubs = Object.keys(catalog.source.clubs.pages);
        const cache = catalog.source.radioCache;
        const indexes = new Map();
        let byId;
        return (game, flagged) => {
            if (flagged && !byId) {
                byId = {};
                for (const row of dayGames)
                    byId[row.id] = row;
            }
            const baseball = cache[game?.gameDay]?.rows;
            const key = baseball ? game.gameDay : "";
            if (!indexes.has(key)) {
                const schedule = baseball ? listings.concat(baseball) : listings;
                indexes.set(key, {schedule, clubs,
                    competing: Broadcasts.competition(dayGames, schedule, directory, clubs)});
            }
            return {dayGames, byId, index: indexes.get(key)};
        };
    }
    readonly property var mainLookup: owner.liveMode ? slateLookup(slate, clubListings) : null
    readonly property var todaySlate: todayKey ? Object.values(todayGames) : []
    readonly property var todayLookup: todaySlate.length
        ? slateLookup(todaySlate, catalog.source.clubs.matches(todaySlate)) : null
    function resolveOn(game, lookup, override) {
        if (!game || !lookup)
            return {feeds: [], missing: [], conflicts: [], shared: []};
        const {dayGames, byId, index} = lookup(game, flags.length);
        const issues = Identity.broadcastFlags(game, byId || {}, flags, Date.now());
        const result = Broadcasts.resolve(game, dayGames, index.schedule,
            catalog.stationIds, catalog.favoriteTeams, teamStations, override, index.clubs,
            station => failed(station) || !!issues[station], index.competing);
        if (Object.keys(issues).length) {
            for (const row of result.feeds)
                row.issue = issues[row.station] || "";
            result.feeds = result.feeds.filter(row => !row.issue).concat(result.feeds.filter(row => row.issue));
        }
        return result;
    }
    function resolve(id) {
        return resolveOn(broadcastGames[id], mainLookup, gameStations[id]);
    }
    function resolveToday(id) {
        if (!catalog.dateKey)
            return resolve(id);
        const key = Identity.matchingKeys(id, todayGames, Object.keys(overrides))[0];
        return resolveOn(todayGames[id], todayLookup, overrides[key]);
    }
    function reminderFeeds(id) {
        if (liveGames[id]?.status !== "scheduled")
            return [];
        const result = resolveToday(id);
        return result.feeds.filter(row => !row.issue && !result.shared.includes(row.station) && !result.conflicts.includes(row.station))
            .map(row => Object.assign({}, row, {note: failed(row.station) || Broadcasts.restriction(liveGames[id], row.station)}));
    }
    function hasAlternative(result, station) {
        return result.feeds.some(row => row.station === station)
            && result.feeds.some(row => row.station !== station && !row.issue && !failed(row.station)
                && !result.conflicts.includes(row.station) && !result.shared.includes(row.station));
    }
    // A local report only applies to the exact pairing. It never marks the
    // station down for another game, or silently changes a working stream.
    readonly property string reportedAlternative: {
        if (!owner.liveMode || !flags.length || !linkedId || owner.stationId !== owner.player.stationId)
            return "";
        const today = !!liveGames[linkedId];
        const row = today ? liveRows[linkedId] : rows[linkedId];
        if (!row || !(row.masked || Discovery.live(row) || row.status === "scheduled"))
            return "";
        const result = today ? resolveToday(linkedId) : resolve(linkedId);
        return result.feeds.some(feed => feed.station === owner.stationId && feed.issue)
            && hasAlternative(result, owner.stationId) ? linkedId : "";
    }
    function alternativeGame(station) {
        if (reportedAlternative && station === owner.stationId)
            return reportedAlternative;
        if (!owner.liveMode || !station || !failed(station))
            return "";
        // Never redirect a failed pairing to another game on the same station.
        if (pairedId && owner.stationId === station) {
            const today = !!liveGames[pairedId];
            const row = today ? liveRows[pairedId] : rows[pairedId];
            return row && (row.masked || row.live || row.status === "scheduled")
                && hasAlternative(today ? resolveToday(pairedId) : resolve(pairedId), station) ? pairedId : "";
        }
        const viewed = owner.gameId;
        const row = rows[viewed];
        if (row && (row.masked || row.live || row.status === "scheduled") && hasAlternative(resolve(viewed), station))
            return viewed;
        // Only infer a game from an unambiguous, publicly live assignment.
        let match = "";
        for (const game of Object.values(liveRows)) {
            if (!Discovery.live(game))
                continue;
            const result = resolveToday(game.id);
            if (!result.feeds.some(feed => feed.station === station))
                continue;
            if (match || result.shared.includes(station) || result.conflicts.includes(station)
                    || !hasAlternative(result, station))
                return "";
            match = game.id;
        }
        return match;
    }
    function openAlternatives(station) {
        const id = alternativeGame(station);
        if (!id)
            return false;
        if (!games[id])
            catalog.dateKey = "";
        if (!games[id] || !hasAlternative(resolve(id), station))
            return false;
        pairingId = id;
        app.overlay = "Broadcasts";
        return true;
    }
    function recommendedStation(id) {
        if (id && id === linkedId && !resolve(id).feeds.some(row => row.station === owner.player.stationId && row.issue))
            return owner.player.stationId;
        const result = resolve(id);
        return result.feeds.find(row => !row.issue && !result.shared.includes(row.station)
            && !result.conflicts.includes(row.station) && !failed(row.station))?.station ?? "";
    }
    // Resolve one slate at a time, including a detached board on another day.
    // A protected game must keep the same eligibility after the final whistle.
    function listenable(ids, publicRows, source) {
        const result = {};
        const main = source === games;
        const all = main ? slate : Object.values(source);
        const lookup = main ? mainLookup : slateLookup(all, catalog.source.clubs.matches(all));
        const keys = Object.keys(overrides);
        for (const id of ids) {
            const game = publicRows[id];
            if (!game || (!game.masked && (game.stale || game.state === "Partial"
                    || (!game.live && game.status !== "scheduled"))))
                continue;
            const key = keys.length ? Identity.matchingKeys(id, source, keys)[0] : "";
            const match = resolveOn(source[id], lookup, overrides[key]);
            if (match.feeds.some(feed => !feed.issue && !failed(feed.station)
                    && !match.shared.includes(feed.station) && !match.conflicts.includes(feed.station)))
                result[id] = true;
        }
        return result;
    }
    function confidence(feed) {
        return Discovery.confidence(feed);
    }
    // Only remember the ID. Restore from the current spoiler-filtered
    // results after visiting another page or switching player sizes.
    property string onAirId: ""
    // Use today's snapshot even while Scores is browsing a different date.
    // Reading the cached assignments never expands the club request queue.
    readonly property var onAir: owner.liveMode && app.page === 3 && !app.compact
        ? Discovery.discover(publicListings, id => identifyFeeds(resolveToday(id)), catalog.scorePins ?? []) : []
    // Discovery and station search need only the identity and availability
    // of each feed. Build detailed picker notes only on the full report path.
    function identifyFeeds(result) {
        for (const row of result.feeds) {
            row.name = catalog.stations[row.station]?.name ?? "";
            row.failed = failed(row.station);
            row.review = !!row.issue || result.shared.includes(row.station) || result.conflicts.includes(row.station);
        }
        return result;
    }
    function reportToday(id) {
        return catalog.dateKey ? describe(liveGames[id], liveRows[id], () => resolveToday(id)) : report(id);
    }
    function report(id) {
        return describe(games[id], rows[id], () => resolve(id));
    }
    function describe(game, publicGame, lookup) {
        // A disappearing control must not reveal that a protected game ended.
        if (!game || !publicGame || (!publicGame.masked && !publicGame.live && publicGame.status !== "scheduled"))
            return {feeds: [], summary: "", missing: ""};
        const result = identifyFeeds(lookup());
        const sideNames = {home: "Home", away: "Away", national: "National"};
        const lines = [];
        for (const row of result.feeds) {
            const team = row.side === "home" ? game.b : row.side === "away" ? game.a : "";
            const reason = row.reason === "Team radio" ? "Usual station · unconfirmed"
                         : row.reason === "Team listing" ? "Bundled team listing"
                         : row.reason === "UK radio slot" ? "UK time slot · unconfirmed" : row.reason;
            row.description = [sideNames[row.side], catalog.teams[team]?.name, reason].filter(Boolean).join("  ·  ");
            row.note = [row.issue === "region" ? qsTr("Marked by you · Region blocked.")
                        : row.issue === "program" ? qsTr("Marked by you · Different program.") : "",
                        row.failed ? app.stationHealth.label(row.station) || qsTr("Unavailable") : "",
                        result.conflicts.includes(row.station) ? "Saved choice differs from the listing." : "",
                        result.shared.includes(row.station) ? "Also listed for an overlapping game." : "",
                        Broadcasts.restriction(game, row.station)].filter(Boolean).join(" ");
            row.caption = [sideNames[row.side], row.name, reason].filter(Boolean).join("  ·  ");
            lines.push(row.caption);
            if (row.note)
                lines.push(row.note);
        }
        const missing = Discovery.explainGap(publicGame, result);
        if (missing)
            lines.push(missing);
        return {feeds: result.feeds, summary: lines.join("\n"), missing};
    }
    function pinnedEntry(id) {
        const game = liveRows[id];
        if (!game || !catalog.scorePins.includes(id)
                || (!game.masked && (game.stale || game.state === "Partial")))
            return null;
        const feeds = reportToday(id).feeds.filter(Discovery.usable);
        return feeds.length ? {game, feeds} : null;
    }
    function tunePinned(id, station) {
        // Revalidate the exact ID and station after any intervening refresh.
        const entry = pinnedEntry(id);
        if (!entry?.feeds.some(feed => feed.station === station))
            return;
        if (listen(id, station, "once", false, true))
            app.overlay = "";
    }
    function listenOnAir(id) {
        if (!Discovery.live(liveRows[id]))
            return;
        const feeds = reportToday(id).feeds;
        if (!feeds.some(Discovery.usable))
            return;
        if (feeds.length === 1)
            listen(id, feeds[0].station, "once", false, true);
        else {
            // The full station picker is scoped to the main scoreboard.
            catalog.dateKey = "";
            if (Discovery.live(rows[id]))
                app.openRelatedPanel("Broadcasts", id);
        }
    }
    function openBroadcasts(id) {
        const feeds = report(id).feeds;
        if (feeds.length === 1 && !feeds[0].failed && !feeds[0].review)
            playBroadcast(id, feeds[0].station);
        else if (feeds.length) {
            app.openRelatedPanel("Broadcasts", id);
        }
    }
    function playBroadcast(id, station) {
        if (!report(id).feeds.some(option => option.station === station))
            return;
        if (listen(id, station, "once", false))
            app.overlay = "";
    }
    function preferences(id) {
        app.openRelatedPanel("Pairing", id);
    }
    function withoutOverride(id) {
        const copy = Object.assign({}, overrides);
        for (const key of Identity.matchingKeys(id, games, Object.keys(overrides)))
            delete copy[key];
        return copy;
    }
    // Collect only station IDs from today's team-side assignments. Include
    // every game regardless of status so a protected final changes nothing.
    function listedForTeam(team) {
        const today = Object.values(liveGames);
        const clubs = catalog.source.clubs;
        const listings = clubs.matches(today);
        const stations = [];
        for (const game of today) {
            if (game.a !== team && game.b !== team)
                continue;
            const side = game.a === team ? "away" : "home";
            const baseball = catalog.source.radioCache[game.gameDay]?.rows ?? [];
            const listing = Broadcasts.assignments(game, listings.concat(baseball), Object.keys(clubs.pages))[side];
            if (listing) {
                const labels = Broadcasts.stationLabels(game, side, listing);
                for (const id of Broadcasts.listedStations(labels, catalog.stationIds))
                    if (!stations.includes(id))
                        stations.push(id);
            }
        }
        return stations;
    }
    function saveTeamStation(team, station) {
        if (!catalog.teams[team] || !catalog.stationIds.includes(station))
            return false;
        const copy = Object.assign({}, teamStations, {[team]: station});
        if (!owner.save({teamStations: copy}))
            return false;
        teamStations = copy;
        return true;
    }
    function listenToStation(station) {
        if (!owner.liveMode || !catalog.stationIds.includes(station))
            return;
        if (canReuse(station)) {
            if (owner.player.state === "paused")
                owner.player.togglePlayback();
            return;
        }
        if (!owner.save({stationId: station}))
            return;
        linkedKey = "";
        owner.stationId = station;
        owner.player.tune(station);
    }
    function canReuse(station) {
        return owner.player.ready && !owner.player.service.savedId && !owner.player.service.previewing
            && owner.player.stationId === station
            && !["idle", "error"].includes(owner.player.state);
    }
    function clearStationPreference(key, forTeam) {
        if (forTeam) {
            const copy = Object.assign({}, teamStations);
            delete copy[key];
            if (owner.save({teamStations: copy}))
                teamStations = copy;
        } else {
            const copy = withoutOverride(key);
            if (owner.save({gameStations: copy}))
                overrides = copy;
        }
    }
    function listen(id, station, scope, fromStart, today = false) {
        const source = today ? liveGames : games;
        const game = source[id];
        if (today && scope !== "once")
            return false;
        if (!game || !catalog.stationIds.includes(station) || !["once", "game", game.a, game.b].includes(scope))
            return false;
        const key = Identity.key(id, source);
        const nextGames = scope === "once" ? overrides : withoutOverride(id);
        const nextTeams = Object.assign({}, teamStations);
        if (scope === "game")
            nextGames[key] = station;
        else if (scope !== "once")
            nextTeams[scope] = station;
        const reuse = canReuse(station);
        const hide = fromStart || app.outputs.delayMs > 0 || (reuse && (owner.player.state === "paused" || owner.player.delay > 0));
        const nextProtected = hide && !protectedGames.includes(key) ? protectedGames.concat(key) : protectedGames;
        // Do not tune if the preference and protection cannot be saved together.
        if (!owner.save({teamStations: nextTeams, gameStations: nextGames,
                         protectedGames: nextProtected, stationId: station, gameId: id}))
            return false;
        overrides = nextGames;
        teamStations = nextTeams;
        protectedGames = nextProtected;
        linkedKey = key;
        catalog.pinned = id;
        owner.stationId = station;
        // Reopening the same stream would discard Yakker's rewind history.
        if (!reuse)
            owner.player.tune(station);
        else if (owner.player.state === "paused")
            owner.player.togglePlayback();
        return true;
    }
}
