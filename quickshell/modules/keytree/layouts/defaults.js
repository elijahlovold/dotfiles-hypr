.pragma library

// Built-in values for KeytreeConfig.layout: what a key left out of the
// config gets (the config's own values always win). KeytreePanel merges
// them in one place and hands the result to the views as `layoutConfig`,
// so views and layouts/*.js read every key without fallbacks of their own.

var layout = {
    type: "ring",
    ringThreshold: 12,
    ringScale: 1,
    nodeScale: 1,
    fontScale: 1,
    hex: { tileSize: 62, gap: 9, ringDelay: 120 },
    hang: { length: 190, centerDrop: 150, swing: 0.16, bounce: 0.55 },
    tree: { trunk: 210, canopy: 420, thickness: 3.5, fork: 0.42, foliage: true }
};

// `cfg` over `layout`, one level deep for the per-layout tables.
function merge(cfg) {
    const out = Object.assign({}, layout, cfg);
    for (const k of ["hex", "hang", "tree"])
        out[k] = Object.assign({}, layout[k], cfg[k] ?? {});
    return out;
}
