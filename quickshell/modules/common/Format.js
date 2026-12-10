.pragma library

// Shared text formatting for popups. Import with
//   import "../common/Format.js" as Format
// (or "../../common/Format.js" one level deeper).

function pad2(n) {
    return n < 10 ? "0" + n : String(n);
}

// 1536 -> "1.5K", 123456789 -> "118M" (binary units, compact: tiles/gauges).
function bytes(b) {
    const units = ["B", "K", "M", "G", "T", "P"];
    let v = Number(b) || 0, i = 0;
    while (v >= 1024 && i < units.length - 1) {
        v /= 1024;
        i++;
    }
    return (v >= 100 || i === 0 ? Math.round(v) : v.toFixed(1)) + units[i];
}

// 1536 -> "1.5 KB", 123456789 -> "118 MB" (binary units, spelled out: prose).
function bytesLong(n) {
    const units = ["B", "KB", "MB", "GB", "TB"];
    let i = 0;
    n = n ?? 0;
    while (n >= 1024 && i < units.length - 1) {
        n /= 1024;
        i++;
    }
    return (i === 0 ? n : n.toFixed(n < 10 ? 1 : 0)) + " " + units[i];
}

// Local date as "yyyy-MM-dd".
function isoDate(d) {
    return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate());
}

// Seconds -> "m:ss", or "h:mm:ss" from an hour up.
function clock(sec) {
    sec = Math.max(0, Math.floor(sec));
    const h = Math.floor(sec / 3600), m = Math.floor(sec / 60) % 60, s = sec % 60;
    return (h > 0 ? h + ":" + pad2(m) : m) + ":" + pad2(s);
}
