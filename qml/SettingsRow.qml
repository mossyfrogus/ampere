import QtQuick
import QtQuick.Layouts
import "."
Item {
    id: row
    objectName: "settingsRow_" + title
    opacity: helpOwner && typeof helpOwner.rowAtRestVisible === "function"
             ? (helpOwner.rowAtRestVisible(row, y, height) ? 1 : 0) : 1
    enabled: opacity > 0
    Accessible.ignored: opacity === 0
    property string title: ""
    property string resetKey: ""
    property var resetController: helpOwner ? helpOwner.resetController : null
    property string help: ""
    property var helpOwner: null
    property bool stacked: width < 500
    default property alias controls: values.data
    implicitHeight: (stacked ? labelRow.height + values.implicitHeight + 8 : Math.max(labelRow.height, values.implicitHeight)) + 16 * Theme.spacingScale
    Layout.fillWidth: true
    RowLayout {
        id: labelRow
        x: 0; y: stacked ? 0 : (parent.height-height)/2
        width: stacked ? parent.width : Math.max(100,parent.width-values.width-24)
        spacing: 0
        Text { text: row.title; color: Theme.text; font.family: Theme.font; font.pixelSize: 15 * Theme.textScale; wrapMode: Text.WordWrap; Layout.maximumWidth: labelRow.width-(helpIcon.visible?32:0)-(resetButton.visible?32:0) }
        SettingsHelp { id: helpIcon; visible: row.help!==""; explanation: row.help; owner: row.helpOwner }
        SettingsResetButton {
            id: resetButton
            objectName: "reset_" + row.resetKey
            visible: row.resetKey !== "" && row.resetController !== null
            enabled: visible && !row.resetController.busy && row.resetController.changed(row.resetKey)
            settingTitle: row.title
            onClicked: row.resetController.resetOne(row.resetKey)
        }
        Item { Layout.fillWidth: true }
    }
    RowLayout {
        id: values
        anchors.right: parent.right
        y: row.stacked ? labelRow.height+8 : (parent.height-height)/2
        width: Math.min(implicitWidth, parent.width)
        spacing: 16
    }
}
