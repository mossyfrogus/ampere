import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "."
RowLayout {
    id: control
    property real value: 0
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property real defaultValue: 0
    property string unit: ""
    property string accessibleName: ""
    property bool editablePercent: false
    signal edited(real value)
    spacing: 12
    implicitWidth: 228
    implicitHeight: 44
    Slider {
        id: slider
        Layout.fillWidth: true
        Layout.minimumWidth: 90
        Layout.preferredWidth: 160
        implicitHeight: 44
        from: control.from; to: control.to; stepSize: control.stepSize
        value: control.value
        Accessible.name: control.accessibleName
        onMoved: control.edited(value)
        background: Item {
            x: slider.leftPadding; y: slider.topPadding + slider.availableHeight / 2 - 6
            width: slider.availableWidth; height: 12
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: "#77777380" }
            Rectangle { x: 6 + (parent.width-12) * ((control.defaultValue-control.from)/(control.to-control.from)) - width/2; width:12; height:12; radius:6; color:"#969592" }
        }
        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition*(slider.availableWidth-width)
            y: slider.topPadding + (slider.availableHeight-height)/2
            width: 14; height: 14; radius: 7
            color: Math.abs(slider.value-control.defaultValue)<.0001 ? "#969592" : Theme.primary
            border.width: slider.activeFocus ? 2 : 0; border.color: Theme.text
        }
    }
    TextField {
        id: readout
        objectName: "settingsPercentReadout"
        property bool editing: false
        Layout.preferredWidth: control.editablePercent ? 62 : 52
        implicitHeight: 36
        readOnly: !control.editablePercent
        selectByMouse: control.editablePercent
        Binding { target: readout; property: "text"; when: !readout.editing; value: control.value.toFixed(control.stepSize < 1 ? 1 : 0) + " " + control.unit }
        color: Theme.text; font.family: Theme.font; font.pixelSize: 14 * Theme.textScale
        horizontalAlignment: Text.AlignRight
        Accessible.name: control.accessibleName + " value"
        background: Rectangle { color: "transparent"; border.color: readout.activeFocus ? Theme.primary : "transparent"; border.width: 1; radius: 3 }
        function commit() {
            if (!control.editablePercent || !editing) return
            var raw=text.replace(/%/g, "").trim()
            var n=raw==="" ? control.defaultValue : Number(raw)
            editing=false
            if (isFinite(n)) control.edited(Math.max(control.from,Math.min(control.to,n)))
            focus=false
        }
        onEditingFinished: commit()
        Keys.onEscapePressed: { editing=false; focus=false }
        onActiveFocusChanged: { if (activeFocus && control.editablePercent) { editing=true; text=control.value.toFixed(0); selectAll() } else if (!activeFocus && editing) commit() }
    }
}
