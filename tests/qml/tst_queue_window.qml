import QtQuick
import QtTest
import "../../qml/QueueWindow.js" as QueueWindow

TestCase {
    name: "QueueWindow"
    function test_capUsesActualPositionsAfterHiddenBridges() {
        var queue = Array.from({length:120}, function(_, i) {
            return {pos:i, id:i+500, file:i % 3 === 0 ? "/bridge" : "song"+i}
        })
        var rows = QueueWindow.rows(queue, 31)
        compare(rows.length, 50)
        compare(rows[0].pos, 31)
        compare(rows[0].id, 531)
        verify(rows.every(function(row) { return row.file.charAt(0) !== "/" }))
        compare(queue.length, 120)
    }
    function test_smallEmptyAndMissingPlayhead() {
        compare(QueueWindow.rows([], 0).length, 0)
        var queue = [{pos:4,file:"a"}, {pos:5,file:"b"}]
        compare(QueueWindow.rows(queue, 5).length, 2)
        compare(QueueWindow.rows(queue, -1).length, 2)
    }
}
