import QtQuick
import QtTest
import "../../qml"
TestCase {
 id: testCase
 name: "LibraryBrowseCollection"
 visible: true; when: windowShown; width: 1440; height: 800
 LibraryBrowseCollection { id: wall; anchors.fill: parent }
 SignalSpy { id: opened; target: wall; signalName: "openAlbum" }
 function test_international_index_and_persistent_selection() {
  wall.albums=[{album:'Alpha',path:'a'},{album:'Étoile',path:'e'},{album:'東京',path:'t'},{album:'123',path:'n'}]
  wait(20)
  verify(wall.availableLetters.Other)
  compare(Theme.browseAlphaBucket('Борис'),'Other')
  compare(Theme.browseAlphaBucket('東京'),'Other')
  compare(Theme.browseAlphaBucket('Étoile'),'Other')
  compare(Theme.browseAlphaBucket('123'),'#')
  wall.jump('Other');compare(wall.currentIndex,1);compare(wall.selectedLetter,'Other')
  wall.jump('A');compare(wall.selectedLetter,'A')
 }
 function test_jump_and_responsive_bounds() {
  var rows=[]
  for(var i=0;i<90;i++) rows.push({album:(i<45?'Alpha ':'Zebra ')+i,artist:'Artist',path:'album/'+i})
  wall.albums=rows;wait(50)
  verify(wall.availableLetters.A);verify(wall.availableLetters.Z);verify(!wall.availableLetters.B)
  wall.jump('Z');compare(wall.currentIndex,45);verify(wall.contentY>0)
  width=720;height=400;wall.compact=true;wait(50)
  wall.jump('A');compare(wall.currentIndex,0)
  compare(wall.contentY,0)
 }
}
