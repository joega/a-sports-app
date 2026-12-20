.pragma library

// Match Yakker's picker across fields, regardless of word order.
const countries = {US: "United States USA", CA: "Canada", GB: "United Kingdom UK", IE: "Ireland"};

function matches(stations, ids, filter, query) {
    const terms = query.trim().toLowerCase().split(/\s+/).filter(Boolean);
    return ids.filter(id => {
        const s = stations[id];
        if (!s || (filter !== "All" && filter !== "Favorites" && s.category !== filter.toLowerCase()))
            return false;
        const detail = [s.name, s.call, s.city, s.country, countries[s.country], s.category].join(" ").toLowerCase();
        return terms.every(term => detail.includes(term));
    });
}
