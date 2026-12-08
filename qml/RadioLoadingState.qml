import QtQuick
import "."

// Approved: design/proposals/radio-loading-2026-11-17/index.html.
Item {
    id: state
    property bool busy: false
    property bool restoring: false
    property string statusText: ""
    property string seedTitle: ""
    property string seedArtist: ""
    Accessible.role: Accessible.StaticText
    Accessible.name: headline.text + ". " + detail.text
    Column {
        anchors.centerIn: parent
        width: Math.max(0, parent.width - 32)
        spacing: 14
        Item {
            width: 30; height: 44
            anchors.horizontalCenter: parent.horizontalCenter
            visible: state.busy
            Canvas {
                id: ring
                width: 30; height: 30
                property color ink: Theme.primary
                onInkChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()
                    ctx.lineWidth = 2
                    ctx.strokeStyle = Qt.alpha(ink, .18)
                    ctx.beginPath(); ctx.arc(15, 15, 13, 0, 2 * Math.PI); ctx.stroke()
                    ctx.strokeStyle = ink
                    ctx.beginPath(); ctx.arc(15, 15, 13, -Math.PI / 2, -Math.PI / 6); ctx.stroke()
                }
                RotationAnimator on rotation {
                    from: 0; to: 360; duration: 1600; loops: Animation.Infinite
                    running: state.visible && state.busy && Theme.pageAnim
                }
            }
        }
        Text {
            id: headline
            width: parent.width
            text: state.restoring ? "Restoring your previous queue"
                : state.busy ? "Finding songs for your radio" : "Couldn’t build this radio"
            color: Theme.washInk; font.family: Theme.font; font.pixelSize: 21
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
        Text {
            id: detail
            width: parent.width
            text: state.restoring ? "Your previous listening session will return shortly."
                : state.busy ? "From " + state.seedTitle + (state.seedArtist ? " · " + state.seedArtist : "")
                : state.statusText || "Exit Radio Queue to return to your music."
            color: Theme.washMuted; font.family: Theme.font; font.pixelSize: 13
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
}
