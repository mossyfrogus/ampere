import QtQuick
import "."

// Explicit inventory of settings exposed by the desktop Settings page.
// Library maintenance actions and device-scoped PEQ are deliberately absent.
Item {
    id: controller
    visible: false
    property var owner
    property bool busy: false
    property bool normalizationPending: false
    property real normalizationPreamp: 0
    property real normalizationMissing: 0
    readonly property var defaults: ({crossfade:4,gapless:true,albumGapless:true,albumCrossfade:false,
        leveling:"track",preamp:0,missing:0,autoplay:true,sleep:0,
        genreVariety:0,musicalSimilarity:1,recommendationAmount:1,familiarity:0,
        albumColors:true,albumIntensity:1,textScale:1,interfaceSpacing:"Comfortable",pageAnim:true})
    readonly property var pages: ({playback:["crossfade","gapless","albumGapless","albumCrossfade","leveling","preamp","missing","autoplay","sleep"],
        smart:["genreVariety","musicalSimilarity","recommendationAmount","familiarity"],
        experience:["albumColors","albumIntensity","textScale","interfaceSpacing","pageAnim"]})
    function current(key) {
        switch(key) {
        case "crossfade": return backend.configuredCrossfade
        case "gapless": return backend.gaplessEnabled
        case "albumGapless": return backend.albumGaplessEnabled
        case "albumCrossfade": return backend.albumCrossfadeEnabled
        case "leveling": return backend.replayGain
        case "preamp": return owner.pendingPreamp
        case "missing": return owner.pendingMissing
        case "autoplay": return backend.autoplayOn
        case "sleep": return owner.sleepMinutes
        }
        if (pages.smart.indexOf(key)>=0) return owner.shuffleOptions[key]
        return Theme[key]
    }
    function changed(key) { return current(key) !== defaults[key] }
    function pageChanged(page) {
        return (pages[page] || []).some(function(key) {
            if (key === "preamp") return changed(key) || backend.rgPreamp !== 0
            if (key === "missing") return changed(key) || backend.rgMissingPreamp !== 0
            return changed(key)
        })
    }
    function resetOne(key) {
        if (busy || !Object.prototype.hasOwnProperty.call(defaults,key)) return
        var value=defaults[key]
        switch(key) {
        case "crossfade": owner.resetCrossfadeMemory(); backend.setPlainCrossfade(value); return
        case "gapless": backend.setGaplessEnabled(value); return
        case "albumGapless": backend.setAlbumGaplessEnabled(value); return
        case "albumCrossfade": backend.setAlbumCrossfadeEnabled(value); return
        case "leveling": backend.setReplayGain(value); return
        // These sliders follow the existing explicit Apply workflow.
        case "preamp": owner.pendingPreamp=value; return
        case "missing": owner.pendingMissing=value; return
        case "autoplay": backend.setAutoplayOn(value); return
        case "sleep": owner.sleepPicked(value); return
        }
        if (pages.smart.indexOf(key)>=0) { owner.setShuffleOption(key,value); return }
        Theme[key]=value
    }
    function resetPage(page) {
        if (busy || !pages[page]) return
        for (var key of pages[page]) if (changed(key)) resetOne(key)
        if (page === "playback") {
            owner.resetCrossfadeMemory()
            queueNormalization()
        }
    }
    function resetAll() {
        if (busy) return
        // Normalization may restart MPD; schedule it only after other writes.
        resetPage("smart"); resetPage("experience"); resetPage("playback")
        Theme.advancedSettings=true
    }
    function queueNormalization() {
        if (backend.rgPreamp === 0 && backend.rgMissingPreamp === 0) return
        normalizationPreamp=0; normalizationMissing=0
        normalizationPending=true; busy=true
        settle.start()
    }
    Timer {
        id: settle; interval:100; repeat:true
        onTriggered: {
            if (backend.settingsWritesBusy()) return
            if (controller.normalizationPending) {
                controller.normalizationPending=false
                backend.applyNormalization(controller.normalizationPreamp,controller.normalizationMissing)
            } else { stop();controller.busy=false }
        }
    }
}
