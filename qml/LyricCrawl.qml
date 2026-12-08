import QtQuick
import "."
Item {
    id: crawl
    property bool animate: true
    property real activeSize: 32
    property real previousSize: 18
    property int displayedIndex: -1
    property string currentText: ""
    property string previousText: ""
    property string departingText: ""
    property real progress: 1
    readonly property bool transitioning: motion.running
    readonly property real activeY: previousSize * 1.3 + 6
    height: activeY + activeSize * 2.6
    clip: true
    function reset() {
        motion.stop()
        displayedIndex = -1
        currentText = ""; previousText = ""; departingText = ""
        progress = 1
    }
    function present(index, previous, current, allowMotion) {
        if (index === displayedIndex && current === currentText && previous === previousText) return
        var sequential = index === displayedIndex + 1 && displayedIndex >= 0
        motion.stop()
        departingText = currentText
        displayedIndex = index
        previousText = previous
        currentText = current
        progress = 1
        if (animate && allowMotion && sequential && current.length > 0) {
            progress = 0
            motion.start()
        }
    }
    onAnimateChanged: if (!animate) { motion.stop(); progress = 1 }
    NumberAnimation {
        id: motion
        target: crawl; property: "progress"; from: 0; to: 1
        duration: 320; easing.type: Easing.InOutCubic
    }
    Text {
        width: parent.width
        text: crawl.transitioning ? crawl.departingText : crawl.previousText
        y: crawl.transitioning ? crawl.activeY * (1-crawl.progress) : 0
        font.pixelSize: crawl.transitioning ? crawl.activeSize + (crawl.previousSize-crawl.activeSize)*crawl.progress : crawl.previousSize
        font.family: Theme.font
        color: crawl.transitioning ? Qt.rgba(0.95-0.27*crawl.progress,0.95-0.25*crawl.progress,0.96-0.24*crawl.progress,1) : "#aeb2b7"
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        maximumLineCount: crawl.transitioning && crawl.progress < 0.5 ? 2 : 1
        elide: Text.ElideRight
    }
    Text {
        objectName: "quietRoomActiveLyric"
        width: parent.width
        text: crawl.currentText
        y: crawl.activeY + crawl.activeSize * 1.5 * (1-crawl.progress)
        opacity: crawl.progress
        font.pixelSize: crawl.activeSize
        font.family: Theme.displayFont
        font.weight: Font.Medium
        color: "#f3f3f5"
        style: Text.Outline; styleColor: "#80000000"
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
}
