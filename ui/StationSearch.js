.pragma library

// Match Yakker's picker across fields, regardless of word order.
const countries = {US: "United States USA", CA: "Canada", GB: "United Kingdom UK England", IE: "Ireland"};

function matches(stations, ids, filter, query, favorites = [], favoritesOnly = false) {
    const terms = query.trim().toLowerCase().split(/\s+/).filter(Boolean);
    const first = [], rest = [];
    for (const id of ids) {
        const s = stations[id];
        if (!s || (filter !== "All" && s.category !== filter.toLowerCase()))
            continue;
        const detail = [s.name, s.call, s.city, s.country, countries[(s.country || "").toUpperCase()], s.category, s.website?.split(/[?#]/)[0]].join(" ").toLowerCase();
        if (!terms.every(term => detail.includes(term)))
            continue;
        if (favorites.includes(id))
            first.push(id);
        else if (!favoritesOnly)
            rest.push(id);
    }
    return first.concat(rest);
}
