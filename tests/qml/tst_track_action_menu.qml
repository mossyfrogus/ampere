import QtQuick
import QtTest
import "../../qml"
TestCase {
 id: testCase; name: "TrackActionMenuBehavior"; when: windowShown
 visible: true; width: 720; height: 600
 property var backend: QtObject {
  property var likedFiles: []
  property var playlists: ["Night Drive"]
  property string lastFile: ""
  property string lastPlaylist: ""
  function playNext(file) { lastFile=file }
  function queuePath(file) { lastFile=file }
  function toggleLike(file) { lastFile=file }
  function moreLikeThis(file) { lastFile=file }
  function addToPlaylist(name, files) { lastPlaylist=name; lastFile=files[0] }
 }
 TrackActionMenu { id: actions; trackData: ({file:"exact/track.flac"}) }
 SignalSpy { id: played; target: actions; signalName: "playNow" }
 function init() { actions.openAt(testCase,30,30); wait(0) }
 function cleanup() { actions.item.close() }
 function test_keyboard_activation_and_escape() {
  verify(actions.item.minimal)
  keyClick(Qt.Key_Return); compare(played.count,1)
  actions.openAt(testCase,30,30); wait(0)
  keyClick(Qt.Key_Escape); compare(actions.item.opened,false)
 }
 function test_playlist_page_preserves_target_and_back() {
  keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); keyClick(Qt.Key_Down)
  keyClick(Qt.Key_Return); compare(actions.page,"playlist")
  compare(actions.item.currentIndex,0)
  verify(actions.item.opened)
  actions.item.choose(0); compare(actions.page,"")
  actions.item.choose(3); actions.item.choose(1)
  compare(backend.lastPlaylist,"Night Drive")
  compare(backend.lastFile,"exact/track.flac")
 }
}
