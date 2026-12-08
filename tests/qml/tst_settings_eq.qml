import "../../qml"
import QtQuick
import QtTest
TestCase {
 id: testCase
 name: "SettingsEQ"
 when: windowShown
 visible: true
 width: 1200; height: 900
 property var eq: provider
    QtObject {
        id: provider
        property var bands: [
            {node: "ls", type: "LS", freq: 80, gain: 0, q: 0.71},
            {node: "p1", type: "PK", freq: 64, gain: 0, q: 1.0},
            {node: "p2", type: "PK", freq: 125, gain: 0, q: 1.0},
            {node: "p3", type: "PK", freq: 250, gain: 0, q: 1.0},
            {node: "p4", type: "PK", freq: 500, gain: 0, q: 1.0},
            {node: "p5", type: "PK", freq: 1000, gain: 0, q: 1.0},
            {node: "p6", type: "PK", freq: 2000, gain: 0, q: 1.0},
            {node: "p7", type: "PK", freq: 4000, gain: 0, q: 1.0},
            {node: "p8", type: "PK", freq: 8000, gain: 0, q: 1.0},
            {node: "hs", type: "HS", freq: 10000, gain: 0, q: 0.71}
        ]
        property string sinkLabel: "M Series Line Out"
        property bool enabled: true
        property bool dirty: false
        property var variants: ["Default"]
        property string activeVariant: "Default"
        property string effectiveVariant: "Default"
        property bool autoGenre: false
        property var genreAssignments: ({})
        signal errorOccurred(string message)
        function saveProfileAs(name) { return true }
        function importFile(url) { return true }
        function setAutoGenre(value) {}
        function assignGenre(genre,variant) {}
        function unassignGenre(genre) {}
        property var presetNames: []
        property real toneBass: 0
        property real toneTreble: 0
        property real balance: 0
        property real preamp: 0
        property var lastBand: ({})
        property int bandSetCount: 0
        property bool publishBandChanges: false
        property real lastBass: 0
        property real lastTreble: 0
        property real lastBalance: 0
        property real lastPreamp: 0
        signal changed()
        signal deviceChanged()
        function responseCurve(count) {
            var result = []
            for (var i = 0; i < count; ++i)
                result.push(0)
            return result
        }
        property var lastType: ({})
        function setBandType(index, type) {
            lastType={index:index,type:type}
            const updated=bands.slice()
            updated[index]=Object.assign({},updated[index],{type:type==="LSQ"?"LS":type==="HSQ"?"HS":type})
            bands=updated
            changed()
        }
        function setEnabled(value) {}
        function addBand() {}
        function removeBand(index) {}
        function applyPreset(name) {}
        function importAutoEq(text) {}
        function saveProfile() {}
        function selectVariant(name) {}
        function newVariant(name) {}
        function deleteVariant(name) {}
        function setToneBass(value) { lastBass = value }
        function setToneTreble(value) { lastTreble = value }
        function setBalance(value) { lastBalance = value }
        function setPreamp(value) { lastPreamp = value }
        function setBand(index, frequency, gain, q) {
            lastBand = {index: index, frequency: frequency, gain: gain, q: q}
            bandSetCount += 1
            if (publishBandChanges) {
                const updated = bands.slice()
                updated[index] = Object.assign({}, updated[index], {freq: frequency, gain: gain, q: q})
                bands = updated
                changed()
            }
        }
    }

 Flickable {
  id: viewport
  width: testCase.width; height: testCase.height
  contentWidth: width; contentHeight: view.height
  clip: true
  SettingsEqView { id: view; width: viewport.width; height: implicitHeight }
 }
 function init() {
  testCase.width=1126
  testCase.height=900
  viewport.contentY=0
  view.extraControls=false
  wait(0)
 }
 function test_balance_percentage_conversion() {
  const editor=findChild(view,"eqNumber_Balance")
  compare(editor.validator.bottom,-100)
  compare(editor.validator.top,100)
  for (const percent of [-100,-37,0,42,100]) {
   editor.text=String(percent)
   editor.editingFinished()
   fuzzyCompare(provider.lastBalance,percent/100,0.00001)
   provider.balance=percent/100
   compare(editor.text,String(percent))
  }
  provider.balance=0
 }
 function test_main_controls_are_visible_above_graph() {
  const graph=findChild(view,"settingsEqGraph")
  for (const title of ["Preamp · dB","Balance","Bass · dB","Treble · dB"]) {
   const editor=findChild(view,"eqNumber_"+title)
   verify(editor.visible)
   verify(editor.mapToItem(view,0,editor.height).y<=graph.mapToItem(view,0,0).y)
  }
  compare(view.extraControls,false)
 }
 function test_all_band_editors_address_their_own_band() {
  view.selected=0
  for(let i=0;i<provider.bands.length;i++) {
   const band=provider.bands[i]
   for(const edit of [{name:"Frequency",value:1800,key:"frequency"},{name:"Gain",value:2.5,key:"gain"},{name:"Q",value:1.4,key:"q"}]) {
    const editor=findChild(view,"eqBand"+edit.name+"_"+i)
    verify(editor.visible)
    editor.text=String(edit.value)
    editor.editingFinished()
    compare(provider.lastBand.index,i)
    compare(provider.lastBand[edit.key],edit.value)
    if(edit.key!=="frequency")compare(provider.lastBand.frequency,band.freq)
    if(edit.key!=="gain")compare(provider.lastBand.gain,band.gain)
    if(edit.key!=="q")compare(provider.lastBand.q,band.q)
   }
  }
 }
 function test_band_rows_align_and_wrap_without_overflow() {
  const rows=findChild(view,"eqBandRows")
  for(const width of [1126,484,360]) {
   testCase.width=width;wait(50)
   verify(rows.width<=width)
   let previousBottom=0
   for(let i=0;i<provider.bands.length;i++) {
    const row=findChild(view,"eqBandRow_"+i)
    compare(row.x,0)
    compare(row.width,rows.width)
    verify(row.y>=previousBottom)
    previousBottom=row.y+row.height
    compare(row.wrapped,width<460)
    for(let name of ["Frequency","Gain","Q"]) {
     const field=findChild(view,"eqBand"+name+"_"+i).parent
     verify(field.x>=0)
     verify(field.x+field.width<=row.width+1)
     verify(field.width>=90)
     const first=findChild(view,"eqBand"+name+"_0").parent
     fuzzyCompare(field.x,first.x,.1)
     fuzzyCompare(field.width,first.width,.1)
    }
   }
  }
 }
 function test_band_keyboard_edits_keep_focus_after_provider_updates() {
  const originalBands=provider.bands
  const editor=findChild(view,"eqBandGain_3")
  provider.publishBandChanges=true
  try {
   editor.forceActiveFocus()
   verify(editor.activeFocus)
   const initial=provider.bands[3].gain
   keyClick(Qt.Key_Up)
   wait(0)
   compare(provider.bands[3].gain,initial+.5)
   compare(findChild(view,"eqBandGain_3"),editor)
   verify(editor.activeFocus)
   keyClick(Qt.Key_Up)
   wait(0)
   compare(provider.bands[3].gain,initial+1)
   compare(editor.text,(initial+1).toFixed(1))
   compare(findChild(view,"eqBandGain_3"),editor)
   verify(editor.activeFocus)
  } finally {
   provider.publishBandChanges=false
   provider.bands=originalBands
   provider.changed()
  }
 }
 function test_taller_graph_scrolls_normally() {
  const graph=findChild(view,"settingsEqGraph")
  for(const width of [1126,484]) {
   testCase.width=width;wait(50)
   compare(graph.height,width<700?300:360)
   viewport.contentY=0;wait(0)
   const initial=graph.mapToItem(viewport,0,0).y
   viewport.contentY=580;wait(0)
   fuzzyCompare(graph.mapToItem(viewport,0,0).y,initial-580,.1)
   viewport.contentY=700;wait(0)
   fuzzyCompare(graph.mapToItem(viewport,0,0).y,initial-700,.1)
  }
 }
 function test_scrolled_last_row_remains_editable() {
  testCase.height=480;wait(50)
  viewport.contentY=viewport.contentHeight-viewport.height;wait(0)
  const graph=findChild(view,"settingsEqGraph")
  const editor=findChild(view,"eqBandGain_9")
  verify(editor.mapToItem(viewport,0,0).y>=0)
  verify(editor.mapToItem(viewport,0,editor.height).y<=viewport.height)
  const originalBands=provider.bands
  provider.publishBandChanges=true
  try {
   mouseClick(editor)
   verify(editor.activeFocus)
   keyClick(Qt.Key_Up);wait(0)
   keyClick(Qt.Key_Up);wait(0)
   compare(provider.lastBand.index,9)
   compare(provider.bands[9].gain,originalBands[9].gain+1)
   compare(findChild(view,"eqBandGain_9"),editor)
   verify(editor.activeFocus)
  } finally {
   provider.publishBandChanges=false
   provider.bands=originalBands
   provider.changed()
  }
 }
 function test_profile_and_graph_layout() {
  const profile=findChild(view,"eqProfileSelector"), graph=findChild(view,"settingsEqGraph")
  verify(profile!==null);verify(graph!==null)
  compare(view.ticks.length,25)
  verify(graph.width<=view.width)
  testCase.width=500;wait(50)
  verify(graph.width<=500)
  verify(view.implicitHeight>graph.height)
 }
 function test_grouped_editor_resynchronizes_after_external_update() {
  const originalBands=provider.bands
  const editor=findChild(view,"eqBandFrequency_2")
  verify(editor!==null)
  editor.parent.commit(99)
  const changed=provider.bands.slice()
  changed[2]=Object.assign({},changed[2],{freq:321})
  provider.bands=changed;provider.changed();wait(0)
  compare(editor.text,"321")
  provider.bands=originalBands;provider.changed()
 }
 function test_every_band_has_working_filter_types() {
  const originalBands=provider.bands
  try {
   for(let i=0;i<provider.bands.length;i++) {
    const selector=findChild(view,"eqBandType_"+i)
    verify(selector!==null)
    for(let type of ["LSQ","HSQ","PK"]) {
     selector.forceActiveFocus()
     keyClick(Qt.Key_Home)
     for(let step=0;step<selector.model.indexOf(type);step++) keyClick(Qt.Key_Down)
     wait(0)
     compare(provider.lastType.index,i)
     compare(provider.lastType.type,type)
     compare(view.typeAlias(provider.bands[i].type),type)
     compare(findChild(view,"eqBandType_"+i),selector)
    }
   }
  } finally {
   provider.bands=originalBands;provider.changed()
  }
 }
 function test_filter_aliases_and_external_selection_sync() {
  const originalBands=provider.bands
  const selector=findChild(view,"eqBandType_0")
  try {
   for(let alias of ["LS","LSQ","HS","HSQ","PK"]) {
    const changed=provider.bands.slice()
    changed[0]=Object.assign({},changed[0],{type:alias})
    provider.bands=changed;provider.changed();wait(0)
    compare(selector.currentText,view.typeAlias(alias))
   }
  } finally {
   provider.bands=originalBands;provider.changed()
  }
 }
 function test_graph_has_forty_db_span_and_inverse_drag_mapping() {
  const graph=findChild(view,"settingsEqGraph")
  fuzzyCompare(graph.gy(20),graph.topPad,.001)
  fuzzyCompare(graph.gy(-20),graph.topPad+graph.plotHeight,.001)
  for(let gain of [-20,-18,-10,0,10,18,20])
   fuzzyCompare(graph.gainAtY(graph.gy(gain)),gain,.001)
  const editor=findChild(view,"eqBandGain_2")
  compare(editor.parent.minimum,-18)
  compare(editor.parent.maximum,18)
 }
}
