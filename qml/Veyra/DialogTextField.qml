// Shared dialog presentation; extracted without changing geometry or motion.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    property string placeholder: ""
    property alias text: field.text
    property alias validator: field.validator
    property alias echoMode: field.echoMode
    function focusEditor() {
        field.forceActiveFocus()
        field.selectAll()
    }
    signal edited(string text)
    // Every keystroke. editingFinished alone needs Enter or a focus change: typing a
    // value and clicking 连接 (which takes no focus) or closing the dialog lost it.
    signal typed(string text)
    implicitHeight: 30
    radius: 9
    color: Theme.tint(0.04)
    border.width: 1
    border.color: field.activeFocus ? Theme.accent : Theme.stroke
    TextInput {
        id: field
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.t1
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsBody
        selectByMouse: true
        onEditingFinished: parent.edited(text)
        onTextEdited: parent.typed(text)
    }
    // Veyra City: ein Klick irgendwo außerhalb des Feldes beendet die Eingabe (wie bei den
    // Zahlenfeldern der Regler) - danach gehen Tastenkürzel wie V sofort wieder.
    // Kein Loader: der Handler darf nicht gelöscht werden, während er gerade den Fokus abgibt.
    TapHandler {
        parent: field.Window.window ? field.Window.window.contentItem : field
        enabled: field.activeFocus
        gesturePolicy: TapHandler.DragThreshold
        onPressedChanged: if (pressed && field.activeFocus) {
            const p = field.mapFromItem(parent, point.position.x, point.position.y)
            if (field.contains(p)) return
            // Nur abgeben, solange das Feld den Fokus noch hat: klickt man direkt in ein
            // anderes Eingabefeld, behält dieses seinen Fokus.
            field.focus = false
            if (field.Window.window) field.Window.window.contentItem.forceActiveFocus()
        }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 10
        visible: field.text.length === 0
        text: parent.placeholder
        color: Theme.t3
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsBody
    }
}
