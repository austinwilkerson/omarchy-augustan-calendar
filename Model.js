// Civil date arithmetic uses UTC ordinals so daylight saving cannot shift dates.
var months = ['Petras','Jacobus','Ionus','Andreas','Philippos','Bartholomeus','Matteus','Judas','Simonus','Thomas'];
function isLeapYear(year) { return year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0); }
function yearStart(year) { return Date.UTC(year - 1, 11, isLeapYear(year) ? 27 : 26); }
function parts(date) {
    var civil = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate());
    var year = date.getFullYear();
    if (civil >= yearStart(year + 1)) year++;
    var offset = Math.floor((civil - yearStart(year)) / 86400000);
    return {year: year, monthIndex: Math.floor(offset / 40), day: offset % 40 + 1};
}
function daysInMonth(year, month) { return month === 9 ? (isLeapYear(year + 1) ? 6 : 5) : 40; }
function gregorian(year, month, day) {
    var utc = new Date(yearStart(year) + (month * 40 + day - 1) * 86400000);
    return new Date(utc.getUTCFullYear(), utc.getUTCMonth(), utc.getUTCDate(), 12);
}
function time(date) {
    var seconds = Math.floor((date.getHours()*3600000 + date.getMinutes()*60000 + date.getSeconds()*1000 + date.getMilliseconds()) / 864);
    function pad(n) { return ('0' + n).slice(-2); }
    return Math.floor(seconds/10000) + ':' + pad(Math.floor(seconds/100)%100) + ':' + pad(seconds%100);
}
var weekdays = ['Primeday','Biday','Triday','Quartaday','Pentaday','Hexaday','Septeday','Octoday','Noveday','Deceday'];
var headings = ['Prime','Bi','Tri','Quarta','Penta','Hexa','Septe','Octo','Nove','Dece'];
var formats = ['date-time','date-seconds','weekday-time','weekday-seconds','time','date-week-year','numeric','date-percent','percent'];
function formatIndex(value) { var i = formats.indexOf(value); return i < 0 ? 0 : i; }
function nextFormat(value) { return formats[(formatIndex(value)+1)%formats.length]; }
function dayFraction(date) { return (date.getHours()*3600000+date.getMinutes()*60000+date.getSeconds()*1000+date.getMilliseconds())/86400000; }
function percent(date, formatNumber) {
    var value = Math.min(99.9, Math.round(dayFraction(date)*1000)/10);
    return (formatNumber ? formatNumber(value, 1) : value.toFixed(1)) + '%';
}
var monthSystems = {
    disciple: months,
    numerical: ['Primember','Biember','Triember','Quartember','Pentember','Hexember','September','Octember','November','December'],
    seasonal: ['Winterma','Frostma','Springma','Bloomma','Greenma','Summama','Heatma','Harvestma','Autumnma','Coldma']
};
function monthName(index, system) { return (monthSystems[system] || months)[index]; }
// Unified WCAG 2.1 AA surface-aware theme colors across Android, Omarchy, and Web.
function themeColor(theme, isDark) {
    var palette = isDark === true
        ? {Spirit:'#A8C875', Soul:'#7BB4E0', Mind:'#C2A0E4', Body:'#E2B17D'}
        : {Spirit:'#4A6B11', Soul:'#256395', Mind:'#663399', Body:'#9A5B1A'};
    return palette[theme] || 'transparent';
}
function quoteAttribution(quote) {
    if (!quote) return '';
    var author = quote.author ? String(quote.author).trim() : '';
    var source = quote.source ? String(quote.source).trim() : '';
    if (!source) return author;
    if (!author) return source;
    if (source.indexOf(author) === 0) return source;
    return author + ' · ' + source;
}
function label(date, format, system, formatNumber) {
    var p = parts(date), t = time(date), shortTime = t.slice(0, -3), name = monthName(p.monthIndex, system);
    var w = p.monthIndex === 9 ? ['Feast','Soul','Mind','Body','Christmas','Leap Day'][p.day - 1] : weekdays[(p.day - 1) % 10];
    var dayText = formatNumber ? formatNumber(p.day) : String(p.day);
    var yearText = formatNumber ? formatNumber(p.year) : String(p.year);
    var d = name + ' ' + dayText;
    switch (format) {
    case 'date-seconds': return d + ' ' + t;
    case 'weekday-time': return w + ' ' + shortTime;
    case 'weekday-seconds': return w + ' ' + t;
    case 'time': return shortTime;
    case 'date-week-year': return dayText + ' ' + name + ' ' + (p.monthIndex === 9 ? '' : ('W' + ('0' + (p.monthIndex * 4 + Math.floor((p.day - 1) / 10) + 1)).slice(-2) + ' ')) + yearText;
    case 'numeric': return p.year + '-' + ('0' + (p.monthIndex + 1)).slice(-2) + '-' + ('0' + p.day).slice(-2) + ' ' + shortTime;
    case 'date-percent': return d + ' ' + percent(date, formatNumber);
    case 'percent': return percent(date, formatNumber);
    default: return d + ' ' + shortTime;
    }
}
function nextTickMs(date, format, panelOpen) {
    var ms = date.getHours()*3600000 + date.getMinutes()*60000 + date.getSeconds()*1000 + date.getMilliseconds();
    if (format === 'date-seconds' || format === 'weekday-seconds') {
        return 864 - (ms % 864) + 2;
    }
    if (!panelOpen && format === 'date-week-year') {
        var nextMidnight = new Date(date.getFullYear(), date.getMonth(), date.getDate() + 1, 0, 0, 0, 10);
        return Math.max(1000, Math.min(86400000, nextMidnight.getTime() - date.getTime()));
    }
    return 86400 - (ms % 86400) + 5;
}
function theme(month, day) {
    if (month === 9) return ['Spirit','Soul','Mind','Body','',''][day - 1] || '';
    return ({0:'Spirit',4:'Soul',5:'Mind',9:'Body'})[(day - 1) % 10] || '';
}
// Fixed Augustan observances follow the supplied 2024 pocket calendar.
function holidays(month, day) {
    var names = [];
    if (month < 9 && day === 1) names.push('High Holy Day');
    var fixed = {'0:11':'Epiphany','2:40':'Crucifixion Remembered','3:1':'Easter and Passover','4:11':'Pentecost','9:1':'Feast of the Christ','9:4':'Christmas Eve','9:5':'Christmas','9:6':'Leap Day'};
    if (fixed[month + ':' + day]) names.push(fixed[month + ':' + day]);
    return names;
}
function yearProgress(date) {
    var p = parts(date);
    return (p.monthIndex * 40 + p.day - 1 + dayFraction(date)) / (isLeapYear(p.year + 1) ? 366 : 365);
}
function stepMonth(year, month, delta) {
    var total = year * 10 + month + delta;
    return {year: Math.floor(total / 10), month: ((total % 10) + 10) % 10};
}
// Neutralize HTML/markup tags before passing dynamic strings into shared tooltip sinks,
// without HTML-entity double-escaping '&' (Omarchy 4.5 PanelToolTip renders Text.PlainText).
function plain(value) {
    return String(value).replace(/<[^>]*>/g, '').replace(/[<>]/g, '');
}
