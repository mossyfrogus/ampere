import QtQuick
import QtTest
import "../../qml"
TestCase {
 id: testCase
 name: "SearchE1"
 when: windowShown
 visible: true; width: 1440; height: 960
 property var backend: provider
 QtObject {
  id: provider
  property var recentSearches: [{kind:"artist",name:"Aurora",path:""}]
  property var likedFiles: []
  property bool libraryReady: true
  property int plays: 0
  property int remembered: 0
  signal quickSearchReady(string query, var result)
  signal quickSearchFailed(string query, int serial, string reason)
  signal artistBioReady(string artist, var info)
  signal artistPortraitsReady(var keys)
  signal lyricsIndexChanged()
  function requestArtistBio(name) { artistBioReady(name,{portrait:"cached-portrait"}) }
  function requestQuickSearch(query, serial) { quickSearchReady(query,{serial:serial,hits:[{file:"test.flac",title:"Artemis",artist:"Aurora"}],artists:[{name:"Aurora",path:""}],albums:[],suggestions:[]}) }
  function playSearchSong(track) { plays++;return true }
  function rememberSearchMedia(item) { remembered++ }
 }
 SearchPage { id: page; anchors.fill: parent; provider: provider }
 SignalSpy { id: played; target: page; signalName: "songPlayed" }
 function init() { played.clear();page.query="";provider.plays=0;provider.remembered=0;wait(20) }
 function test_typing_keeps_recent_collection() {
  page.query="aurora";wait(250)
  compare(provider.remembered,0);compare(provider.plays,0)
  compare(page.recentItems.length,1)
  var engine=findChild(page,"searchEngine");compare(engine.allHits.length,1)
  page.query="";page.clearResults();compare(page.recentItems.length,1)
 }
 function test_artist_portrait_batch_and_fallback() {
  var engine=findChild(page,"searchEngine")
  engine.portraitKeys=({})
  compare(engine.artistArtwork("Travis Scott","album.flac"),"")
  provider.artistPortraitsReady({"Travis Scott":"verified-key"})
  compare(engine.artistArtwork("Travis Scott","album.flac"),"image://art/portrait:verified-key")
  engine.portraitRequests=({"Missing Artist":true})
  provider.artistBioReady("Missing Artist",{"portrait":""})
  compare(engine.artistArtwork("Missing Artist","album.flac"),"image://art/album.flac")
 }
 function test_chosen_media_uses_specific_actions() {
  page.activate("song",{file:"test.flac",title:"Artemis"});compare(provider.plays,1);compare(played.count,1)
  page.activate("artist",{name:"Aurora",path:""});compare(provider.remembered,1);compare(played.count,1)
 }
 function test_compact_columns_remain_inside_page() {
  width=720;height=580;wait(20)
  var recents=findChild(page,"recentSearchCollection")
  var point=recents.mapToItem(page,0,0)
  verify(point.x>=0);verify(point.x+recents.width<=page.width)
  width=1440;height=960
 }
 function test_cached_recent_portraits_survive_reopening() {
  var engine=findChild(page,"searchEngine")
  page.visible=false;wait(0)
  engine.portraitKeys=({})
  // A previous request must not suppress rehydration when reopening.
  engine.portraitRequests=({"Aurora":true})
  page.visible=true
  tryCompare(engine,"portraitKeys",{"Aurora":"cached-portrait"})
 }
 function test_00_cached_portrait_arrives_after_component_setup() {
  var engine=findChild(page,"searchEngine")
  compare(engine.portraitKeys.Aurora,"cached-portrait")
 }
 SignalSpy { id: escaped; target: page; signalName: "escapeRequested" }
 function test_escape_from_recent_artist_exits_search() {
  escaped.clear()
  var row=findChild(page,"recentSearchItem")
  row.forceActiveFocus();keyClick(Qt.Key_Escape)
  compare(escaped.count,1)
 }
 function findScroll(item) {
  if (!item.visible) return null
  if (item.contentY !== undefined && item.contentHeight !== undefined) return item
  for (var child of item.children || []) { var found=findScroll(child); if(found) return found }
  return null
 }
 function test_query_reveals_results_after_scrolling_recents() {
  var old=provider.recentSearches
  provider.recentSearches=Array.from({length:20},function(_,i){return {kind:"song",file:"recent"+i,title:"Recent "+i}})
  wait(0)
  var scroll=findScroll(page)
  verify(scroll!==null)
  scroll.contentY=600
  compare(scroll.contentY,600)
  page.query="pomme"
  wait(250)
  var engine=findChild(page,"searchEngine")
  compare(engine.allHits.length,1)
  var resultY=findChild(page,"searchSuggestions").mapToItem(page,0,0).y
  provider.recentSearches=old
  verify(resultY>=0,"Search results are above viewport: "+resultY)
 }
 function test_enter_reveals_results_after_scrolling() {
  var old=provider.recentSearches
  provider.recentSearches=Array.from({length:20},function(_,i){return {kind:"song",file:"recent"+i,title:"Recent "+i}})
  page.query="pomme";wait(250)
  var scroll=findScroll(page);scroll.contentY=600
  page.expandAll();wait(0)
  var resultY=findChild(page,"searchSuggestions").mapToItem(page,0,0).y
  provider.recentSearches=old
  verify(resultY>=0,"Expanded results are above viewport: "+resultY)
 }

}
