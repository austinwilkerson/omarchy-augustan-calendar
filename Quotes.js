// Pure date-key lookup for runtime quotes.json loaded by Augustan.qml.
function dateKey(year, month, day) {
    function leap(y) { return y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0); }
    var date = new Date(Date.UTC(year - 1, 11, leap(year) ? 27 : 26) + (month * 40 + day - 1) * 86400000);
    return date.getUTCFullYear() + "-" + ("0" + (date.getUTCMonth() + 1)).slice(-2) + "-" + ("0" + date.getUTCDate()).slice(-2);
}

function forDay(days, year, month, day) {
    if (!days) return null;
    return days[dateKey(year, month, day)] || null;
}
