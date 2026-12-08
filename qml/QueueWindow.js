.pragma library

// SPEC.md, November 24 queue display cap. Keep daemon positions intact:
// a display index is never a playback/removal identity.
function rows(queue, playPos) {
    var visible = (queue || []).filter(function(song) {
        return !(song.file && song.file.charAt(0) === "/")
    })
    var start = 0
    for (var i = 0; i < visible.length; ++i) {
        if (visible[i].pos === playPos) {
            start = i
            break
        }
    }
    start = Math.min(start, Math.max(0, visible.length - 50))
    return visible.slice(start, start + 50)
}
