import QtQuick
import QtTest
import "../../qml"

TestCase {
    id: testCase
    name: "QueuePaneWindow"
    when: windowShown
    visible: true
    width: 720
    height: 720
    property var backend: provider
    QtObject {
        id: provider
        property var queue: []
        property int visibleQueuePlayPos: 0
        property int queueLength: queue.length
        property int queueRemainingCount: queue.length - visibleQueuePlayPos - 1
        property real queueRemainingSeconds: 0
        property bool repeat: false
        property bool single: false
        property bool autoplayOn: false
        property bool djOn: false
        property bool smartMixOn: false
        property string moodRadioOn: ""
        property int lastPlayed: -1
        signal songChanged()
        function playPosition(pos) { lastPlayed = pos }
        function removePosition(pos) {}
        function trimPlayed() {}
        function clearQueue() {}
        function saveQueueAs() { return true }
    }
    QueuePane {
        id: pane
        anchors.fill: parent
    }
    function test_largeQueueCapsAndActionsKeepRealPosition() {
        provider.visibleQueuePlayPos = 750
        provider.queue = Array.from({length:2001}, function(_, i) {
            return {pos:i, id:i+100, file:"song"+i, title:"Track "+i, artist:"Artist", duration:200}
        })
        var list = findChild(pane, "queuePaneList")
        tryCompare(list, "count", 50)
        compare(list.model[0].pos, 750)
        compare(list.model[49].pos, 799)
        list.positionViewAtBeginning()
        tryVerify(function() { return list.itemAtIndex(0) !== null })
        var row = list.itemAtIndex(0)
        row.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(provider.lastPlayed, 750)
        pane.filterText = "Track 799"
        tryCompare(list, "count", 1)
        compare(list.model[0].pos, 799)
        pane.filterText = ""
        provider.visibleQueuePlayPos = 2000
        tryCompare(list, "count", 50)
        compare(list.model[49].pos, 2000)
        provider.queue = []
    }
}
