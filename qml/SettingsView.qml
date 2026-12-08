import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtCore
import "."

// Design authority: design/SPEC.md, Settings decisions 2026-11-16;
// canonical settings-2026-11-16/refinement-2/index.html.
Item {
    id: view
    objectName: "settingsView"
    property alias resetController: resets
    SettingsResetController { id:resets; owner:view }
    function resetCrossfadeMemory() { prefs.lastCrossfade=4 }
    property string resetScope: "all"
    function requestReset(scope) { resetScope=scope; resetDialog.open() }
    Dialog {
        id:resetDialog; objectName:"settingsResetDialog"
        anchors.centerIn: parent
        width:Math.min(420,view.width-32)
        implicitHeight:240
        palette.windowText:Theme.text
        palette.text:Theme.text
        palette.buttonText:Theme.text
        modal:true; title:view.resetScope === "all" ? "Reset to defaults?" : "Reset this page?"
        standardButtons:Dialog.Reset | Dialog.Cancel
        onReset: { close(); if(view.resetScope === "all") resets.resetAll(); else resets.resetPage(view.resetScope) }
        contentItem: Label {
            text:"Restore " + (view.resetScope === "all" ? "desktop settings" : "this page’s settings") + " to their defaults? PEQ, your library and queue are kept. Resetting volume adjustments may pause playback."
            wrapMode:Text.WordWrap; color:Theme.text; font.family:Theme.font
        }
        background:Rectangle { color:"#191919";radius:8;border.color:"#444444" }
    }
    property int sleepMinutes: 0
    property string activeCategory: "playback"
    property var pinnedHelp: null
    property var libStats: ({})
    property real pendingPreamp: backend.rgPreamp
    property real pendingMissing: backend.rgMissingPreamp
    property string libraryStatus: ""
    signal sleepPicked(int minutes)
    signal openDoctor()
    readonly property bool eqOpen: activeCategory === "eq"
    readonly property bool compact: width < 900
    readonly property real edge: compact ? 24 : 32
    readonly property real roomWidth: Math.min(width-edge*2, 1450)
    readonly property real railWidth: compact ? 160 : 210
    readonly property real gutter: compact ? 24 : 40
    readonly property bool defaultsSelected: shuffleOptions.genreVariety===0 && shuffleOptions.musicalSimilarity===1 && shuffleOptions.recommendationAmount===1 && shuffleOptions.familiarity===0
    Settings {
        id: prefs
        category: "settings-design"
        property int lastCrossfade: 4
    }
    readonly property var shuffleOptions: backend.smartShuffleOptions || ({genreVariety:0,musicalSimilarity:1,recommendationAmount:1,familiarity:0})
    function setShuffleOption(key, value) {
        var options = Object.assign({}, shuffleOptions)
        options[key] = value
        backend.setSmartShuffleOptions(options)
    }
    function rowAtRestVisible(item, rowY, rowHeight) {
        // Keep the initial fold clean; user scrolling retains ordinary clipping.
        if (scroll.contentY > 0.5 || view.width <= 0 || view.height <= 0) return true
        var top = item.mapToItem(scroll, 0, 0).y
        return top >= 0 && top + rowHeight <= scroll.height - 8
    }
    function closeHelp() { if (pinnedHelp) pinnedHelp.dismiss(); pinnedHelp=null }
    function chooseCategory(category) { closeHelp(); activeCategory=category; scroll.contentY=0 }
    function reloadStats() { libStats=backend.stats() }
    Component.onCompleted: reloadStats()
    onVisibleChanged: { if (visible) { reloadStats(); backend.requestLibrarySummary() } else closeHelp() }
    onActiveCategoryChanged: closeHelp()
    Connections {
        target: Theme
        function onAdvancedSettingsChanged() { if (!Theme.advancedSettings && ["smart","library"].indexOf(view.activeCategory)>=0) view.chooseCategory("playback") }
    }
    Connections {
        target: backend
        function onDatabaseUpdated() { view.reloadStats(); view.libraryStatus="Library refreshed." }
        function onLibraryStatsChanged() { view.reloadStats() }
    }
    component Section: Text {
        id: sectionLabel
        opacity: view.rowAtRestVisible(sectionLabel, y, height) ? 1 : 0
        Layout.fillWidth: true
        Layout.topMargin: 24
        Layout.bottomMargin: 4
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 17 * Theme.textScale
        font.weight: Font.DemiBold
    }
    component Note: Text {
        id: noteLabel
        opacity: view.rowAtRestVisible(noteLabel, y, height) ? 1 : 0
        Layout.fillWidth: true
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: 13 * Theme.textScale
        wrapMode: Text.WordWrap
        lineHeight: 1.4
    }
    Item {
        id: room
        anchors.top:parent.top; anchors.topMargin:64
        anchors.bottom:parent.bottom
        x:(view.width-view.roomWidth)/2
        width:view.roomWidth
        Flickable {
            id: navigationScroll
            objectName:"settingsNavigationScroller"
            width:view.railWidth; height:parent.height
            contentWidth:width; contentHeight:side.height+48
            interactive:contentHeight>height
            clip:true
            boundsBehavior:Flickable.StopAtBounds
            Column {
                id: side
                objectName: "settingsNavigation"
                y:24
                width: view.railWidth
                spacing: 0
                Behavior on width { enabled: Theme.pageAnim; NumberAnimation { duration:450; easing.type:Easing.OutCubic } }
                Row { spacing:8; BrandMark { width:24; height:24; opacity:0.75 } Text { anchors.verticalCenter:parent.verticalCenter; text:"AMPERE"; color:Theme.textDim; font.family:Theme.font; font.pixelSize:11; font.letterSpacing:2 } }
                Text { text:"Settings"; color:Theme.text; font.family:Theme.font; font.pixelSize:view.compact?32:44; font.weight:Font.Light; height:view.compact?76:100 }
                Item {
                    width:side.width
                    height:260
                    Column {
                        width:parent.width
                Repeater {
                    model: [{key:"playback",title:"Playback"},{key:"eq",title:"PEQ"},{key:"smart",title:"Smart Shuffle"},{key:"experience",title:"Experience"},{key:"library",title:"Library & system"}]
                    delegate: SettingsTextButton {
                        required property var modelData
                        width: side.width
                        height: 52
                        visible: Theme.advancedSettings || ["playback","eq","experience"].indexOf(modelData.key)>=0
                        text: modelData.title
                        font.pixelSize: (view.compact?18:22)*Theme.textScale
                        font.weight:Font.Light
                        restingColor: view.activeCategory===modelData.key ? Theme.text : Theme.textDim
                        onClicked:view.chooseCategory(modelData.key)
                        Rectangle { height:1; width:Math.min(parent.width,parent.contentItem.implicitWidth); anchors.bottom:parent.bottom; anchors.bottomMargin:7; color:Theme.primary; visible:view.activeCategory===modelData.key }
                    }
                }
                    }
                }
                Item { width:1; height:44 }
                Text { text:"CONTROLS"; color:Theme.textDim; font.family:Theme.font; font.pixelSize:11; font.letterSpacing:2 }
                Column {
                    width:side.width; spacing:4
                    Repeater {
                        model:["Advanced","Simple"]
                        delegate: SettingsTextButton {
                            required property string modelData
                            id: depthChoice
                            objectName: "settingsDepth" + modelData
                            text:modelData; width:side.width; height:44
                            readonly property bool selected: Theme.advancedSettings === (modelData === "Advanced")
                            Accessible.role: Accessible.RadioButton
                            Accessible.checked: selected
                            Accessible.name: modelData + " controls"
                            contentItem: Text {
                                text:depthChoice.text
                                font.family:Theme.font
                                font.pixelSize:(depthChoice.selected ? 15 : 12)*Theme.textScale
                                font.weight:Font.Normal
                                color:depthChoice.selected ? Theme.primary : Theme.textDim
                                verticalAlignment:Text.AlignVCenter
                            }
                            onClicked:Theme.advancedSettings=modelData==="Advanced"
                        }
                    }
                }
                SettingsTextButton {
                    objectName:"resetAllSettings";text:"Reset to defaults";width:side.width
                    enabled:!resets.busy
                    font.pixelSize:13*Theme.textScale
                    onClicked:view.requestReset("all")
                }
            }
        }
        Flickable {
            id:scroll
            objectName:"settingsScroller"
            x:view.railWidth+view.gutter
            width:parent.width-x; height:parent.height
            contentWidth:width; contentHeight:content.height+72
            clip:true
            boundsBehavior:Flickable.StopAtBounds
            ScrollBar.vertical:ScrollBar { policy:ScrollBar.AsNeeded }
            ColumnLayout {
                id: content
                x: 0
                y:24
                width: scroll.width
                spacing: 0
                Behavior on x { enabled:Theme.pageAnim; NumberAnimation { duration:450; easing.type:Easing.OutCubic } }
                Text {
                    Layout.fillWidth:true
                    text: ({playback:"Playback",eq:"Parametric EQ",smart:"Smart Shuffle",experience:"Experience",library:"Library & system"})[view.activeCategory] || "Settings"
                    color:Theme.text; font.family:Theme.font; font.pixelSize:view.compact?26:32; font.weight:Font.Light
                    Layout.bottomMargin:12
                }
                RowLayout {
                    Layout.fillWidth:true
                    Note { text:({playback:"Shape transitions, volume and what plays next.",eq:"Shape the sound for your listening device.",smart:"Choose how Smart Shuffle recommends music from your library.",experience:"Set the appearance and movement of the app.",library:"Manage your music library and application."})[view.activeCategory] || ""; Layout.fillWidth:true }
                    SettingsTextButton { objectName:"resetSettingsPage"; visible:resets.pages[view.activeCategory] !== undefined; text:"Reset page"; enabled:!resets.busy && resets.pageChanged(view.activeCategory); onClicked:view.requestReset(view.activeCategory) }
                }
                RowLayout {
                    objectName: "settingsResetKey"
                    visible: resets.pages[view.activeCategory] !== undefined
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    spacing: 6
                    BrandMark { Layout.preferredWidth:24; Layout.preferredHeight:24; opacity:0.65 }
                    Text {
                        text:"Reset setting to default"
                        color:Theme.textDim; font.family:Theme.font
                        font.pixelSize:12*Theme.textScale
                        wrapMode:Text.WordWrap
                        Layout.fillWidth:true
                    }
                }
                Loader {
                    visible: view.eqOpen
                    active: view.eqOpen
                    Layout.fillWidth: true
                    Layout.topMargin: 18
                    Layout.preferredHeight: item ? item.implicitHeight : 0
                    source: "SettingsEqView.qml"
                }
                ColumnLayout {
                    visible:view.activeCategory==="playback"
                    Layout.fillWidth:true; spacing:0
                    Section { text:"Transitions" }
                    SettingsRow {
                        resetKey:"crossfade";title:"Cross fade"; help:"Blend the end of one song into the beginning of the next."; helpOwner:view
                        Item {
                            id: fadeReveal
                            Layout.preferredWidth: backend.configuredCrossfade>0 ? Math.min(228,content.width-112) : 0
                            implicitHeight:44
                            clip:true
                            opacity:backend.configuredCrossfade>0?1:0
                            enabled:backend.configuredCrossfade>0
                            Behavior on Layout.preferredWidth { enabled:Theme.pageAnim; NumberAnimation { duration:400; easing.type:Easing.InOutCubic } }
                            Behavior on opacity { enabled:Theme.pageAnim; NumberAnimation { duration:300 } }
                            SettingsSlider { width:Math.min(228,content.width-112); value:backend.configuredCrossfade>0?backend.configuredCrossfade:prefs.lastCrossfade; from:1;to:12;defaultValue:4;unit:"s";accessibleName:"Cross fade duration"; onEdited:value=>{prefs.lastCrossfade=value;backend.setPlainCrossfade(value)} }
                        }
                        SettingsToggle { text:"Cross fade"; on:backend.configuredCrossfade>0; onToggledByUser:value=>{if(!value && backend.configuredCrossfade>0)prefs.lastCrossfade=backend.configuredCrossfade;backend.setPlainCrossfade(value?prefs.lastCrossfade:0)} }
                    }
                    SettingsRow {
                        visible:Theme.advancedSettings; resetKey:"gapless";title:"Gapless playback"; help:"Joins tracks without an added pause when crossfade is off."; helpOwner:view
                        SettingsToggle { objectName:"gaplessPlaybackToggle"; text:"Gapless playback"; on:backend.gaplessEnabled; onToggledByUser:value=>backend.setGaplessEnabled(value) }
                    }
                    Note { visible:Theme.advancedSettings; text:"Gapless off adds a half-second pause when crossfade is off." }
                    Note { visible:Theme.advancedSettings && backend.gapPauseStatus!==""; text:backend.gapPauseStatus }
                    Section { visible:Theme.advancedSettings; text:"Album playback" }
                    Note { visible:Theme.advancedSettings; text:"Used when you press Play on an album and listen in order without shuffle." }
                    SettingsRow {
                        visible:Theme.advancedSettings; resetKey:"albumGapless";title:"Gapless album playback"; help:"Plays consecutive album tracks without an added pause."; helpOwner:view
                        SettingsToggle { objectName:"albumGaplessToggle"; text:"Gapless album playback"; on:backend.albumGaplessEnabled; onToggledByUser:value=>backend.setAlbumGaplessEnabled(value) }
                    }
                    SettingsRow {
                        visible:Theme.advancedSettings; resetKey:"albumCrossfade";title:"Crossfade album tracks"; help:"Blends album tracks using your crossfade duration instead of a gapless join or pause."; helpOwner:view
                        SettingsToggle { objectName:"albumCrossfadeToggle"; text:"Crossfade album tracks"; on:backend.albumCrossfadeEnabled; onToggledByUser:value=>backend.setAlbumCrossfadeEnabled(value) }
                    }
                    Note { visible:Theme.advancedSettings && backend.albumCrossfadeEnabled; text:backend.configuredCrossfade>0 ? "Album crossfade uses your crossfade duration." : "Album crossfade uses 4 seconds while ordinary crossfade is off." }
                    SettingsRow { visible:Theme.advancedSettings; title:"Volume adjustment on crossfade"; help:"Matches transition loudness while protecting against clipping.";helpOwner:view; SettingsChoice { model:["Level match"]; enabled:false } }
                    Note { visible:Theme.advancedSettings; text:"Crossfade level matching is planned for later development." }
                    Section { visible:Theme.advancedSettings; text:"Normalize volume" }
                    SettingsRow {
                        visible:Theme.advancedSettings; resetKey:"leveling";title:"Leveling mode";help:"Matches individual songs or preserves an album’s loudness differences.";helpOwner:view
                        SettingsChoice { model:["Track","Album","Auto","Off"]; currentIndex:Math.max(0,["track","album","auto","off"].indexOf(backend.replayGain)); onActivated:index=>backend.setReplayGain(["track","album","auto","off"][index]) }
                    }
                    SettingsRow { visible:Theme.advancedSettings;resetKey:"preamp";title:"Volume adjustment";help:"Raises or lowers the leveled playback volume.";helpOwner:view; SettingsSlider { value:view.pendingPreamp;from:-15;to:15;defaultValue:0;unit:"dB";accessibleName:"Volume adjustment";onEdited:value=>view.pendingPreamp=value } }
                    SettingsRow { visible:Theme.advancedSettings;resetKey:"missing";title:"Unanalyzed song adjustment";help:"Adjusts the volume of songs without loudness measurements.";helpOwner:view; SettingsSlider { value:view.pendingMissing;from:-15;to:15;defaultValue:0;unit:"dB";accessibleName:"Unanalyzed song adjustment";onEdited:value=>view.pendingMissing=value } }
                    RowLayout {
                        visible:Theme.advancedSettings;Layout.fillWidth:true
                        Note { text:"Applying volume adjustments pauses playback.";Layout.fillWidth:true }
                        SettingsTextButton { text:"Apply";enabled:view.pendingPreamp!==backend.rgPreamp||view.pendingMissing!==backend.rgMissingPreamp;onClicked:backend.applyNormalization(view.pendingPreamp,view.pendingMissing) }
                    }
                    Section { text:"Continuation" }
                    SettingsRow { resetKey:"autoplay";title:"Autoplay";help:"Continues with new songs when your queue ends.";helpOwner:view;SettingsToggle { text:"Autoplay";on:backend.autoplayOn;onToggledByUser:value=>backend.setAutoplayOn(value) } }
                    SettingsRow { resetKey:"sleep";title:"Sleep timer";help:"Pauses playback after the selected time.";helpOwner:view;SettingsChoice { model:["Off","15 min","30 min","60 min","90 min"];currentIndex:Math.max(0,[0,15,30,60,90].indexOf(view.sleepMinutes));onActivated:index=>view.sleepPicked([0,15,30,60,90][index]) } }
                }
                ColumnLayout {
                    visible:view.activeCategory==="smart";Layout.fillWidth:true;spacing:0
                    Section { text:"Customization" }
                    Repeater {
                        model:[{name:"Genre variety",key:"genreVariety",help:"Controls how broadly recommendations range across genres."},{name:"Musical similarity",key:"musicalSimilarity",help:"Controls how closely recommendations match your selected music’s energy and tempo."},{name:"Recommendation amount",key:"recommendationAmount",help:"Controls how often recommendations appear between your selected songs."},{name:"Familiarity",key:"familiarity",help:"Balances familiar favorites with songs you rarely play."}]
                        delegate:SettingsRow { required property var modelData;resetKey:modelData.key;title:modelData.name;help:modelData.help;helpOwner:view;SettingsChoice { model:["Low","Medium","High","Extreme"];currentIndex:view.shuffleOptions[modelData.key];Layout.rightMargin:view.compact?20:40;onActivated:index=>view.setShuffleOption(modelData.key,index) } }
                    }
                    Note { text:"Applies the next time Smart Shuffle is started; your selected songs are retained.";Layout.topMargin:16 }
                }
                ColumnLayout {
                    visible:view.activeCategory==="experience";Layout.fillWidth:true;spacing:0
                    Section { text:"Appearance" }
                    SettingsRow { resetKey:"albumColors";title:"Album colors";help:"Uses album artwork colors instead of Ampere’s turquoise palette.";helpOwner:view;SettingsToggle { text:"Album colors";on:Theme.albumColors;onToggledByUser:value=>Theme.albumColors=value } }
                    SettingsRow { visible:Theme.advancedSettings;resetKey:"albumIntensity";title:"Album color intensity";help:"Adjusts how strongly album colors tint the background.";helpOwner:view; SettingsSlider { enabled:Theme.albumColors;opacity:enabled?1:.45;value:Math.round(Theme.albumIntensity*100);from:0;to:150;defaultValue:100;unit:"%";editablePercent:true;accessibleName:"Album color intensity";onEdited:value=>Theme.albumIntensity=value/100 } }
                    SettingsRow { resetKey:"textScale";title:"Text size";help:"Adjusts text size throughout the app.";helpOwner:view;SettingsChoice { model:["Default","Larger","Largest"];currentIndex:Theme.textScale>1.2?2:Theme.textScale>1?1:0;onActivated:index=>Theme.textScale=[1,1.15,1.3][index] } }
                    SettingsRow { visible:Theme.advancedSettings;resetKey:"interfaceSpacing";title:"Interface spacing";help:"Adjusts spacing in lists and menus.";helpOwner:view;SettingsChoice { model:["Compact","Comfortable","Spacious"];currentIndex:Math.max(0,["Compact","Comfortable","Spacious"].indexOf(Theme.interfaceSpacing));onActivated:index=>Theme.interfaceSpacing=["Compact","Comfortable","Spacious"][index] } }
                    SettingsRow { resetKey:"pageAnim";title:"Interface animations";help:"Animates page changes and expanding controls.";helpOwner:view;SettingsToggle { text:"Interface animations";on:Theme.pageAnim;onToggledByUser:value=>Theme.pageAnim=value } }
                }
                ColumnLayout {
                    visible:view.activeCategory==="library";Layout.fillWidth:true;spacing:0
                    Note { Layout.topMargin:28;text:(view.libStats.songs||0)+" songs · "+(view.libStats.albums||0)+" albums · "+(view.libStats.artists||0)+" artists" }
                    Section { text:"Library care" }
                    SettingsRow { title:"Library Doctor";help:"Checks your library for duplicates and missing information.";helpOwner:view;SettingsTextButton { text:"Open";onClicked:view.openDoctor() } }
                    SettingsRow { title:"Refresh library";help:"Looks for added, removed or changed music files.";helpOwner:view;SettingsTextButton { text:"Refresh";onClicked:{view.libraryStatus="Refresh requested…";backend.updateDatabase()} } }
                    Section { text:"Application" }
                    SettingsRow { title:"Clear media caches";help:"Rebuilds cached artwork, waveforms and artist information.";helpOwner:view;SettingsTextButton { text:"Clear";onClicked:{backend.clearCaches();view.libraryStatus="Cache clearing requested."} } }
                    Note { text:view.libraryStatus;visible:text!=="" }
                    Note { text:"Ampere "+backend.version;Layout.topMargin:24 }
                }
            }
        }
    }
}
