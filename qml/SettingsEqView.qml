import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import "."

// Approved Settings EQ composition. The device-scoped EqManager remains the
// sole owner of filters, response calculation, profile persistence and audio.
Item {
    id: view
    implicitHeight: content.implicitHeight
    property int selected: 1
    property var bands: eq.bands
    property string status: ""
    property bool frequencyLocked: false
    property var pinnedHelp: null
    property bool extraControls: false
    readonly property var band: bands[selected] || ({freq: 1000, gain: 0, q: 1, type: "PK"})
    readonly property bool compact: width < 700
    readonly property var ticks: [20,30,40,50,60,80,100,150,200,300,400,500,600,800,1000,1500,2000,3000,4000,5000,6000,8000,10000,15000,20000]
    readonly property var majorTicks: [20,50,100,200,500,1000,2000,5000,10000,20000]
    readonly property var regions: [
        {lo:20,hi:80,name:"Sub bass"}, {lo:80,hi:300,name:"Mid bass"},
        {lo:300,hi:1000,name:"Lower mid"}, {lo:1000,hi:6000,name:"Upper mid"},
        {lo:6000,hi:10000,name:"Treble"}, {lo:10000,hi:20000,name:"Air"}]
    function typeAlias(type) { return type === "LS" || type === "LSQ" ? "LSQ" : type === "HS" || type === "HSQ" ? "HSQ" : "PK" }
    function frequencyLabel(hz) { return hz >= 1000 ? Number((hz / 1000).toFixed(2)) + " kHz" : Math.round(hz) + " Hz" }
    function updateBandAt(index, key, value) {
        let b = view.bands[index]
        if (!b) return
        eq.setBand(index, key === "freq" ? value : b.freq,
                   key === "gain" ? value : b.gain, key === "q" ? value : b.q)
    }
    onBandsChanged: { selected = Math.min(selected, Math.max(0, bands.length - 1)); plot.requestPaint() }
    onVisibleChanged: if (!visible) { if(pinnedHelp){pinnedHelp.dismiss();pinnedHelp=null} profiles.popup.close(); saveDialog.close(); presetChoice.popup.close() }
    Connections {
        target: eq
        function onChanged() { view.bands = eq.bands; plot.requestPaint() }
        function onDeviceChanged() { view.selected = 1; view.status = ""; view.bands = eq.bands; plot.requestPaint() }
        function onErrorOccurred(message) { view.status = message }
    }

    component TextAction: Button {
        id: action
        padding: 0
        implicitHeight: 44
        font.family: Theme.font
        font.pixelSize: 14
        background: Rectangle { color: "transparent"; border.width: action.visualFocus ? 1 : 0; border.color: Theme.primary; radius: 3 }
        contentItem: Text { text: action.text; font: action.font; verticalAlignment: Text.AlignVCenter; color: !action.enabled ? Theme.washFaint : action.hovered ? Theme.primary : Theme.text; elide: Text.ElideRight }
    }
    component Choice: ComboBox {
        id: choice
        implicitHeight: 44
        implicitWidth: 190
        font.family: Theme.font
        font.pixelSize: 15
        padding: 0
        rightPadding: 22
        background: Rectangle { color: "transparent"; border.width: choice.visualFocus ? 1 : 0; border.color: Theme.primary; radius: 3 }
        contentItem: Text { text: choice.displayText; font: choice.font; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; color: choice.hovered ? Theme.primary : Theme.text }
        indicator: Canvas {
            x: choice.width - 16; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 8
            onPaint: { let c=getContext("2d"); c.clearRect(0,0,width,height);c.strokeStyle=Theme.washMuted;c.lineWidth=1.3;c.beginPath();c.moveTo(1,1);c.lineTo(6,6);c.lineTo(11,1);c.stroke() }
        }
        delegate: ItemDelegate {
            width: choice.width; text: modelData; font: choice.font
            contentItem: Text { text: modelData; font: choice.font; color: parent.hovered ? Theme.primary : Theme.text; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
            background: Rectangle { radius: 4; color: parent.highlighted || parent.hovered ? Qt.alpha(Theme.primary,.10) : "transparent" }
        }
        popup: Popup {
            y: choice.height + 4; width: Math.max(choice.width,180); padding: 6
            implicitHeight: Math.min(contentItem.implicitHeight + 12, 320)
            background: Rectangle { color: Theme.surface; radius: 8; border.width: 1; border.color: Theme.washHair }
            contentItem: ListView { clip: true; implicitHeight: contentHeight; model: choice.popup.visible ? choice.delegateModel : null; currentIndex: choice.highlightedIndex; ScrollIndicator.vertical: ScrollIndicator {} }
        }
    }
    component NumberField: Item {
        id: field
        property string title: ""
        property string suffix: ""
        property string help: ""
        property bool dense: false
        property bool underline: true
        property bool showLabel: true
        HoverHandler { id: fieldHover }
        property string editorName: "eqNumber_" + title
        property string accessibleTitle: title
        property real value: 0
        property real minimum: 0
        property real maximum: 100
        property real step: 1
        property int decimals: 0
        signal edited(real value)
        onValueChanged: editor.text = value.toFixed(decimals)
        implicitWidth: 170
        implicitHeight: !showLabel ? 40 : dense ? (help !== "" ? 72 : 58) : 76
        function commit(n) { if (isFinite(n)) edited(Math.max(minimum,Math.min(maximum,n))); editor.text=field.value.toFixed(field.decimals) }
        Row {
            visible: field.showLabel
            spacing: 2
            Text { text: field.title; font.family: Theme.font; font.pixelSize: 13; color: Theme.washMuted; anchors.verticalCenter: parent.verticalCenter }
            SettingsHelp { owner: view; explanation: field.help; visible: field.help !== "" }
        }
        TextField {
            id: editor
            objectName: field.editorName
            anchors.left: parent.left; anchors.right: steppers.left; anchors.bottom: parent.bottom
            height: 40; padding: 0; rightPadding: 4 + (field.suffix ? suffixLabel.implicitWidth + 2 : 0)
            text: field.value.toFixed(field.decimals)
            font.family: Theme.font; font.pixelSize: field.dense ? 17 : 22; font.weight: Font.Light
            color: field.enabled ? Theme.text : Theme.washFaint
            Text {
                id: suffixLabel
                text: field.suffix
                visible: text !== ""
                x: Math.min(editor.contentWidth + 2, editor.width - implicitWidth)
                anchors.verticalCenter: parent.verticalCenter
                font: editor.font
                color: editor.color
            }
            selectByMouse: true
            Accessible.name: field.accessibleTitle
            validator: DoubleValidator { bottom: field.minimum; top: field.maximum; decimals: field.decimals; notation: DoubleValidator.StandardNotation; locale: "C" }
            background: Rectangle { color: "transparent" }
            onEditingFinished: field.commit(Number(text))
            Keys.onUpPressed: field.commit(field.value + field.step)
            Keys.onDownPressed: field.commit(field.value - field.step)
            Keys.onEscapePressed: { text=field.value.toFixed(field.decimals); focus=false }
        }
        Column {
            id: steppers
            anchors.right: parent.right; anchors.bottom: parent.bottom
            width: 28
            Repeater {
                model: [1,-1]
                delegate: Button {
                    required property int modelData
                    width: 28; height: 20; padding: 0
                    opacity: field.underline || fieldHover.hovered || editor.activeFocus || activeFocus ? 1 : 0.25
                    Accessible.name: (modelData > 0 ? "Increase " : "Decrease ") + field.accessibleTitle
                    onClicked: field.commit(field.value + modelData * field.step)
                    background: Rectangle { color: "transparent"; border.width: parent.visualFocus ? 1 : 0; border.color: Theme.primary }
                    contentItem: Canvas {
                        onPaint: { let c=getContext("2d");c.clearRect(0,0,width,height);c.strokeStyle=Theme.washMuted;c.lineWidth=1.4;c.beginPath();c.moveTo(width/2-4,height/2+modelData*2);c.lineTo(width/2,height/2-modelData*2);c.lineTo(width/2+4,height/2+modelData*2);c.stroke() }
                    }
                }
            }
        }
        Rectangle { visible: field.underline; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: editor.activeFocus ? Theme.primary : Theme.washHair }
    }

    ColumnLayout {
        id: content
        width: parent.width
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            spacing: view.compact ? 16 : 24
            Choice {
                id: profiles
                objectName: "eqProfileSelector"
                Layout.preferredWidth: view.compact ? 150 : 220
                Layout.minimumWidth: 90
                Layout.fillWidth: view.compact
                model: eq.variants
                currentIndex: Math.max(0, model.indexOf(eq.effectiveVariant))
                displayText: eq.effectiveVariant + (eq.dirty ? " ·" : "")
                Accessible.name: "PEQ profile"
                onActivated: { eq.selectVariant(currentText); view.status = "" }
            }
            TextAction { text: "Save profile"; onClicked: { profileName.text=""; view.status=""; saveDialog.open() } }
            TextAction { text: "Import"; onClicked: importDialog.open() }
            Item { Layout.fillWidth: true; Layout.minimumWidth: 0; visible: !view.compact }
            SettingsToggle { on: eq.enabled; text: "Parametric EQ"; onToggledByUser: value => eq.setEnabled(value) }
        }
        Text {
            Layout.fillWidth: true
            text: eq.sinkLabel || "Current output"
            font.family: Theme.font; font.pixelSize: 12; color: Theme.washMuted
            elide: Text.ElideRight
        }
        Text {
            Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.topMargin: visible ? 10 : 0
            visible: view.status !== ""
            text: view.status; wrapMode: Text.WordWrap
            font.family: Theme.font; font.pixelSize: 13; color: Theme.washMuted
            Accessible.role: Accessible.AlertMessage
        }
        GridLayout {
            objectName: "eqMainControls"
            Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.topMargin: 14
            columns: view.width < 600 ? 2 : 4
            columnSpacing: view.compact ? 16 : 32; rowSpacing: 12
            NumberField { Layout.fillWidth: true; Layout.minimumWidth: 0; dense: true; title: "Preamp · dB"; help: "Adjusts overall PEQ level to provide headroom."; value: eq.preamp; minimum: -24; maximum: 12; decimals: 1; step: .5; onEdited: value => eq.setPreamp(value) }
            NumberField { Layout.fillWidth: true; Layout.minimumWidth: 0; dense: true; title: "Balance"; suffix: "%"; help: "Output balance: −100 is full left, 0 is centered, and 100 is full right."; value: eq.balance * 100; minimum: -100; maximum: 100; decimals: 0; step: 1; onEdited: value => eq.setBalance(value / 100) }
            NumberField { Layout.fillWidth: true; Layout.minimumWidth: 0; dense: true; title: "Bass · dB"; help: "Boosts or reduces the low frequencies."; value: eq.toneBass; minimum: -8; maximum: 8; decimals: 1; step: .5; onEdited: value => eq.setToneBass(value) }
            NumberField { Layout.fillWidth: true; Layout.minimumWidth: 0; dense: true; title: "Treble · dB"; help: "Boosts or reduces the high frequencies."; value: eq.toneTreble; minimum: -8; maximum: 8; decimals: 1; step: .5; onEdited: value => eq.setToneTreble(value) }
        }
        Item {
            id: graph
            objectName: "settingsEqGraph"
            Layout.fillWidth: true; Layout.minimumWidth: 0
            Layout.preferredHeight: view.compact ? 300 : 360
            Layout.topMargin: 8
            property real leftPad: 40
            property real plotWidth: width - leftPad - 16
            property real topPad: 32
            property real plotHeight: height - 84
            function fx(f) { return leftPad + Math.log10(f/20)/3*plotWidth }
            function gy(g) { return topPad + plotHeight/2 - g/20*plotHeight/2 }
            function gainAtY(y) { return (topPad + plotHeight/2 - y)*40/plotHeight }
            Canvas {
                id: plot
                anchors.fill: parent
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    let c=getContext("2d");c.clearRect(0,0,width,height)
                    c.font="11px \""+Theme.font+"\"";c.lineWidth=1
                    for(let region of view.regions) {
                        if(view.band.freq>=region.lo && view.band.freq<=region.hi) {
                            c.fillStyle=Qt.alpha(Theme.primary,.045)
                            c.fillRect(graph.fx(region.lo),graph.topPad,graph.fx(region.hi)-graph.fx(region.lo),graph.plotHeight)
                        }
                    }
                    for(let f of view.ticks) {
                        let major=view.majorTicks.indexOf(f)>=0, x=graph.fx(f)
                        c.strokeStyle=Qt.alpha(Theme.text,major?.11:.045)
                        c.beginPath();c.moveTo(x,graph.topPad);c.lineTo(x,graph.topPad+graph.plotHeight);c.stroke()
                        if(graph.plotWidth>=900 || major) {
                            let label=f>=1000?f/1000+"k":String(f), tw=c.measureText(label).width
                            c.fillStyle=Theme.washMuted;c.fillText(label,Math.min(width-tw,Math.max(0,x-tw/2)),height-33)
                        }
                    }
                    for(let db=-20;db<=20;db+=10) {
                        let y=graph.gy(db);c.strokeStyle=Qt.alpha(Theme.text,db===0?.24:.09)
                        c.beginPath();c.moveTo(graph.leftPad,y);c.lineTo(width-16,y);c.stroke()
                        c.fillStyle=Theme.washMuted;c.fillText((db>0?"+":"")+db,0,y+4)
                    }
                    let points=eq.responseCurve(240)
                    if(points.length>1) {
                        c.beginPath()
                        for(let i=0;i<points.length;i++) { let x=graph.leftPad+i/(points.length-1)*graph.plotWidth,y=graph.gy(Math.max(-20,Math.min(20,points[i])));if(i===0)c.moveTo(x,y);else c.lineTo(x,y) }
                        c.lineJoin="round";c.strokeStyle=Qt.alpha(Theme.bgLow,.9);c.lineWidth=5;c.stroke()
                        c.strokeStyle=eq.enabled?Theme.primary:Theme.washFaint;c.lineWidth=2.5;c.stroke()
                        c.lineTo(width-16,graph.gy(0));c.lineTo(graph.leftPad,graph.gy(0));c.closePath();c.fillStyle=Qt.alpha(Theme.primary,.045);c.fill()
                    }
                    c.font="10px \""+Theme.font+"\"";c.fillStyle=Theme.washMuted
                    for(let region of view.regions) { let label=region.name,x=(graph.fx(region.lo)+graph.fx(region.hi))/2;c.fillText(label,x-c.measureText(label).width/2,height-7) }
                }
            }
            Repeater {
                model: view.bands.length
                delegate: Item {
                    required property int index
                    readonly property var modelData: view.bands[index]
                    x: graph.fx(modelData.freq)-14; y: graph.gy(Math.max(-20,Math.min(20,modelData.gain)))-14
                    width: 28; height: 28
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button; Accessible.name: "Select band " + (index+1)
                    Keys.onReturnPressed: view.selected=index
                    Keys.onSpacePressed: view.selected=index
                    Rectangle { anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: view.selected===index ? Theme.primary : Theme.bgLow; border.width: 1.5; border.color: Theme.primary }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onPressed: view.selected=index
                        onPositionChanged: mouse => {
                            if(!pressed)return
                            let point=mapToItem(graph,mouse.x,mouse.y)
                            let f=view.frequencyLocked?modelData.freq:20*Math.pow(10,3*(point.x-graph.leftPad)/graph.plotWidth)
                            let gain=graph.gainAtY(point.y)
                            eq.setBand(index,f,gain,modelData.q)
                        }
                    }
                }
            }
        }
        ColumnLayout {
            id: bandRows
            objectName: "eqBandRows"
            Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.topMargin: 16
            spacing: 0
            readonly property bool wrapped: width < 460
            readonly property real gap: view.compact ? 12 : 24
            readonly property real bandWidth: view.compact ? 52 : 72
            readonly property real typeWidth: view.compact ? 104 : 200
            readonly property real numericWidth: wrapped ? (width-2*gap)/3 : Math.min(180,(width-bandWidth-typeWidth-4*gap)/3)
            readonly property real numericStart: wrapped ? 0 : width-3*numericWidth-2*gap
            Item {
                visible: !bandRows.wrapped
                Layout.fillWidth:true
                implicitHeight:32
                Text { text:"Band"; color:Theme.textDim; font.family:Theme.font; font.pixelSize:12 }
                Text { x:bandRows.bandWidth+bandRows.gap; text:"Filter"; color:Theme.textDim; font.family:Theme.font; font.pixelSize:12 }
                Repeater {
                    model:["Frequency · Hz","Gain · dB","Q"]
                    Text {
                        required property int index
                        required property string modelData
                        x:bandRows.numericStart+index*(bandRows.numericWidth+bandRows.gap)
                        text:modelData; color:Theme.textDim; font.family:Theme.font; font.pixelSize:12
                    }
                }
            }
            Repeater {
                model: view.bands.length
                delegate: Item {
                    id: bandRow
                    required property int index
                    readonly property var modelData: view.bands[index]
                    readonly property bool wrapped: bandRows.wrapped
                    readonly property real gap: bandRows.gap
                    readonly property real bandWidth: bandRows.bandWidth
                    readonly property real typeWidth: bandRows.typeWidth
                    readonly property real numericStart: bandRows.numericStart
                    readonly property real numericWidth: bandRows.numericWidth
                    readonly property real numericY: wrapped ? 48 : 10
                    objectName: "eqBandRow_" + index
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    implicitHeight: wrapped ? 118 : 60
                    TextAction {
                        x: 0; y: bandRow.wrapped ? 0 : 8; width: bandRow.bandWidth
                        text: "Band " + (bandRow.index + 1)
                        font.pixelSize: view.compact ? 12 : 14
                        Accessible.name: "Select band " + (bandRow.index + 1)
                        Accessible.checkable: true
                        Accessible.checked: view.selected === bandRow.index
                        contentItem: Text { text: parent.text; font: parent.font; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; color: view.selected === bandRow.index || parent.hovered ? Theme.primary : Theme.washMuted }
                        onClicked: view.selected = bandRow.index
                    }
                    Choice {
                        objectName: "eqBandType_" + bandRow.index
                        x: bandRow.bandWidth + bandRow.gap; y: bandRow.wrapped ? 0 : 8
                        width: bandRow.typeWidth
                        model: ["PK", "LSQ", "HSQ"]
                        currentIndex: model.indexOf(view.typeAlias(bandRow.modelData.type))
                        displayText: view.compact ? currentText : currentText + " · " + (currentText === "PK" ? "Bell" : currentText === "LSQ" ? "Low shelf" : "High shelf")
                        Accessible.name: "Band " + (bandRow.index + 1) + " filter type"
                        onActivated: eq.setBandType(bandRow.index, currentText)
                    }
                    NumberField { showLabel: bandRow.wrapped; underline: false; x: bandRow.numericStart + 0 * (bandRow.numericWidth + bandRow.gap); y: bandRow.numericY; width: bandRow.numericWidth; dense: true; title: "Frequency · Hz"; editorName: "eqBandFrequency_" + bandRow.index; accessibleTitle: "Band " + (bandRow.index + 1) + " frequency in Hz"; value: bandRow.modelData.freq; minimum: 20; maximum: 20000; onEdited: value => view.updateBandAt(bandRow.index, "freq", value) }
                    NumberField { showLabel: bandRow.wrapped; underline: false; x: bandRow.numericStart + 1 * (bandRow.numericWidth + bandRow.gap); y: bandRow.numericY; width: bandRow.numericWidth; dense: true; title: "Gain · dB"; editorName: "eqBandGain_" + bandRow.index; accessibleTitle: "Band " + (bandRow.index + 1) + " gain in dB"; value: bandRow.modelData.gain; minimum: -18; maximum: 18; decimals: 1; step: .5; onEdited: value => view.updateBandAt(bandRow.index, "gain", value) }
                    NumberField { showLabel: bandRow.wrapped; underline: false; x: bandRow.numericStart + 2 * (bandRow.numericWidth + bandRow.gap); y: bandRow.numericY; width: bandRow.numericWidth; dense: true; title: "Q"; editorName: "eqBandQ_" + bandRow.index; accessibleTitle: "Band " + (bandRow.index + 1) + " Q"; value: bandRow.modelData.q; minimum: .1; maximum: 12; decimals: 2; step: .1; onEdited: value => view.updateBandAt(bandRow.index, "q", value) }
                    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: Theme.washHair }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.topMargin: 26; spacing: 20
            TextAction { text: "Add band"; onClicked: {eq.addBand(); view.selected=Math.max(0,view.bands.length-2)} }
            TextAction { text: "Remove band"; enabled: view.selected > 0 && view.selected < view.bands.length-1 && view.bands.length>3; onClicked: eq.removeBand(view.selected) }
            TextAction { text: "Reset"; onClicked: eq.applyPreset("Flat") }
            Item { Layout.fillWidth: true }
            Text { text: view.typeAlias(view.band.type)==="LSQ"?"Low shelf":view.typeAlias(view.band.type)==="HSQ"?"High shelf":"Bell"; font.family: Theme.font; font.pixelSize: 12; color: Theme.washMuted }
        }
        TextAction { visible: Theme.advancedSettings; text: view.extraControls ? "Additional PEQ controls −" : "Additional PEQ controls +"; onClicked: view.extraControls=!view.extraControls }
        // Existing capabilities remain available under Advanced, below the
        // approved primary instrument rather than competing with the graph.
        ColumnLayout {
            visible: Theme.advancedSettings && view.extraControls
            Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.topMargin: 24; spacing: 16
            Flow {
                Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 24
                Choice { id: presetChoice; model: eq.presetNames; displayText: "Presets"; Accessible.name: "PEQ preset"; onActivated: eq.applyPreset(currentText) }
                TextAction { text: view.frequencyLocked ? "Frequency locked" : "Frequency free"; onClicked: view.frequencyLocked=!view.frequencyLocked }
            }
            RowLayout {
                Layout.fillWidth: true
                Text { text: "Automatic genre profiles"; font.family: Theme.font; font.pixelSize: 14; color: Theme.text }
                Item { Layout.fillWidth: true }
                SettingsToggle { text: "Automatic genre profiles"; on: eq.autoGenre; onToggledByUser: value => eq.setAutoGenre(value) }
            }
            RowLayout {
                Layout.fillWidth: true; Layout.minimumWidth: 0; visible: eq.autoGenre
                TextField { id: genreName; Layout.fillWidth: true; Layout.minimumWidth: 0; placeholderText: "Genre folder (for example, Rock)"; font.family: Theme.font; color: Theme.text; background: Rectangle { color: "transparent"; border.width: 1; border.color: Theme.washHair; radius: 4 } }
                TextAction { text: "Assign profile"; enabled: genreName.text.trim()!==""; onClicked: {eq.assignGenre(genreName.text.trim(),eq.effectiveVariant); genreName.text=""} }
            }
            Repeater {
                model: eq.autoGenre ? Object.keys(eq.genreAssignments) : []
                delegate: RowLayout {
                    required property string modelData
                    Layout.fillWidth: true
                    Text { Layout.fillWidth: true; Layout.minimumWidth: 0; text: modelData + " · " + eq.genreAssignments[modelData]; font.family: Theme.font; font.pixelSize: 13; color: Theme.washMuted; elide: Text.ElideRight }
                    TextAction { text: "Remove"; onClicked: eq.unassignGenre(modelData) }
                }
            }
            TextAction { text: "Delete profile"; enabled: eq.variants.length > 1; onClicked: deleteDialog.open() }

        }
    }
    Dialog {
        id: saveDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(400, parent ? parent.width-32 : 400)
        modal: true; title: "Save PEQ profile"
        background: Rectangle { color: Theme.surface; radius: 8; border.width: 1; border.color: Theme.washHair }
        header: Text { text: saveDialog.title; padding: 24; font.family: Theme.font; font.pixelSize: 20; color: Theme.text }
        ColumnLayout {
            width: parent.width; spacing: 12
            TextField { id: profileName; Layout.fillWidth: true; Layout.minimumWidth: 0; placeholderText: "Profile name"; maximumLength: 80; font.family: Theme.font; color: Theme.text; selectByMouse: true; background: Rectangle { color: "transparent"; border.width: 1; border.color: Theme.washHair; radius: 4 } }
            Text { Layout.fillWidth: true; Layout.minimumWidth: 0; text: "Save a new profile, or update the current one."; wrapMode: Text.WordWrap; font.family: Theme.font; font.pixelSize: 13; color: Theme.washMuted }
            Text { Layout.fillWidth: true; visible: view.status!==""; text: view.status; wrapMode: Text.WordWrap; font.family: Theme.font; font.pixelSize: 13; color: Theme.primary; Accessible.role: Accessible.AlertMessage }
            RowLayout {
                Layout.fillWidth: true
                TextAction { text: "Update current"; onClicked: {eq.saveProfile(); if(!eq.dirty){view.status="Profile saved";saveDialog.close()}} }
                Item { Layout.fillWidth: true }
                TextAction { text: "Cancel"; onClicked: saveDialog.close() }
                TextAction { text: "Save new"; enabled: profileName.text.trim()!==""; onClicked: {if(eq.saveProfileAs(profileName.text)){view.status="Profile saved";saveDialog.close()}} }
            }
        }
    }
    Dialog {
        id: deleteDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: "Delete " + eq.effectiveVariant + "?"
        standardButtons: Dialog.Cancel | Dialog.Ok
        onAccepted: eq.deleteVariant(eq.effectiveVariant)
        background: Rectangle { color: Theme.surface; radius: 8; border.color: Theme.washHair; border.width: 1 }
    }
    FileDialog {
        id: importDialog
        title: "Import PEQ adjustments"
        nameFilters: ["AutoEq parametric text (*.txt)"]
        onAccepted: { if(eq.importFile(selectedFile)){view.status="Imported adjustments · Save profile to keep them";view.selected=1} }
    }
}
