import QtQuick

// Retain decoded cover requests independently of virtualized playlist cards.
// Errors are terminal too: missing artwork must not hold the page forever.
Item {
    id: root
    property var files: []
    property int revision: 0
    readonly property bool ready: {
        var changed = revision
        if (images.count !== files.length) return false
        for (var i = 0; i < images.count; ++i) {
            var image = images.itemAt(i)
            if (!image || image.status === Image.Loading || image.status === Image.Null)
                return false
        }
        return true
    }
    visible: false
    Repeater {
        id: images
        model: root.files
        onItemAdded: root.revision++
        onItemRemoved: root.revision++
        delegate: Image {
            required property string modelData
            source: "image://art/" + encodeURIComponent(modelData)
            // Match MediaArtwork options as well as URL and decode size.
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(1024, 1024)
            asynchronous: true
            cache: true
            onStatusChanged: root.revision++
        }
    }
}
