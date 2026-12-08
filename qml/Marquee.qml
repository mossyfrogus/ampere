import QtQuick
import "."

// Reveal overflowing text at a relaxed reading speed, then return and pause.
Item {
    id: root
    property string text: ""
    property color color: Theme.text
    property int pixelSize: 16
    property int weight: Font.Normal
    property real letterSpacing: 0
    property bool scrollingEnabled: true
    readonly property real overflow: Math.max(0, t.implicitWidth - width)
    readonly property real textWidth: Math.min(t.implicitWidth, width)
    readonly property int baseReadingDuration: Math.max(1500, Math.round(overflow * 35))
    // Retain the slower reading pass and quick return.
    readonly property int readingDuration: Math.round(baseReadingDuration / 0.85)
    readonly property int endPause: 3000
    // 20% more cycles than the previous doubled-pause cadence. Account for
    // the shorter end hold when calculating the remaining beginning rest.
    readonly property int startPause:
        Math.round((2 * (baseReadingDuration + 5000) + readingDuration + 4200 + 300) / 1.2)
        - readingDuration - endPause - 300
    clip: true
    implicitHeight: t.implicitHeight

    function resetScroll() {
        motion.stop()
        t.x = 0
        if (visible && scrollingEnabled && Theme.pageAnim && width > 0 && overflow > 0)
            motion.start()
    }
    onTextChanged: Qt.callLater(resetScroll)
    onWidthChanged: Qt.callLater(resetScroll)
    onOverflowChanged: Qt.callLater(resetScroll)
    onVisibleChanged: Qt.callLater(resetScroll)
    onScrollingEnabledChanged: Qt.callLater(resetScroll)
    Component.onCompleted: Qt.callLater(resetScroll)
    Connections {
        target: Theme
        function onPageAnimChanged() { root.resetScroll() }
    }

    Text {
        id: t
        objectName: "marqueeText"
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        color: root.color
        font.family: Theme.font
        font.pixelSize: root.pixelSize
        font.weight: root.weight
        font.letterSpacing: root.letterSpacing
    }
    SequentialAnimation {
        id: motion
        loops: Animation.Infinite
        PauseAnimation { duration: root.startPause }
        NumberAnimation {
            target: t; property: "x"
            from: 0; to: -root.overflow
            duration: root.readingDuration
        }
        PauseAnimation { duration: root.endPause }
        NumberAnimation {
            target: t; property: "x"
            to: 0; duration: 300; easing.type: Easing.OutCubic
        }
    }
}
