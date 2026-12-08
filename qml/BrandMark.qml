import QtQuick

// Shared C1a identity. Small raster uses the optically opened diagonal.
Image {
    width: 28
    height: 28
    source: width <= 32 ? "assets/ampere-mark-small.png" : "assets/ampere-mark.png"
    sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    Accessible.ignored: true
}
