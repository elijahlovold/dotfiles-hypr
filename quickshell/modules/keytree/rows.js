.pragma library

// Keeps a ListModel of ids in step with a JS list, for Repeaters over
// things that come and go one at a time (HangView's strings, ShaderSpokes'
// per-node effects). A numeric or array model rebuilds every delegate on
// each change; editing the rows in place only creates and destroys the
// delegates whose ids actually came or went.

// Make `model`'s `role` column read `ids` (unique), in order: rows whose id
// is gone are removed, new ids inserted where they belong.
function sync(model, role, ids) {
    const keep = new Set(ids);
    for (let i = model.count - 1; i >= 0; i--)
        if (!keep.has(model.get(i)[role]))
            model.remove(i);
    for (let i = 0; i < ids.length; i++) {
        if (i < model.count && model.get(i)[role] === ids[i])
            continue;
        let j = i + 1;
        while (j < model.count && model.get(j)[role] !== ids[i])
            j++;
        if (j < model.count) {
            model.move(j, i, 1);
        } else {
            const row = {};
            row[role] = ids[i];
            model.insert(i, row);
        }
    }
}
