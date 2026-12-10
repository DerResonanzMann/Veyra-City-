// The number beside a slider. A click turns it into a text field in place
// (field request 2026-10-05: "所有的调整参数的滑条，要可以点击数字直接输入"):
// Enter or leaving the field applies the typed value through the slider, so the
// range clamp, inputScale and the owner's onMoved are the slider's own; Esc cancels.
import QtQuick

Item {
    id: valueText
    // The VSlider this number belongs to; without one the text is plain.
    property Item slider: null
    property string text: ""
    property color color: Theme.t1
    property int pixelSize: Theme.fsSmall
    property int horizontalAlignment: Text.AlignRight
    readonly property bool editable: slider !== null && slider.editable !== false && slider.enabledControl !== false
    readonly property bool editing: editor.visible
    // Veyra City: steht im Text der Wert des Reglers (mit Einheit davor/dahinter), zeigt das Feld
    // den echten Wert mit den Nachkommastellen des Reglers (2) - und schon während des Ziehens,
    // nicht erst beim Loslassen. Andere Texte ("Aus", "Auto", umgerechnete Werte) bleiben wie sie sind.
    property bool autoFormat: true
    // Einheiten, bei denen Kommastellen keinen Sinn ergeben.
    readonly property var wholeUnits: /^\s*(px|fps|hz|ms|kbps|mbps|kb|mb|gb|bit|p|k|frames?|bilder|stk)\b/i
    readonly property string shownText: {
        if (!autoFormat || slider === null || slider.inputScale === undefined) return text
        const m = /^(\s*)([+\-\u2212]?)(\d+(?:[.,]\d+)?)(.*)$/.exec(text)
        if (!m) return text
        const shownNum = Number((m[2] === "" || m[2] === "+" ? "" : "-") + m[3].replace(",", "."))
        const frac = m[3].split(/[.,]/)[1]
        const tol = 0.5 * Math.pow(10, -(frac ? frac.length : 0)) + 1e-6
        const model = slider.value * slider.inputScale
        if (!isFinite(shownNum) || Math.abs(shownNum - model) > tol) return text
        const dec = wholeUnits.test(m[4]) ? 0 : Math.max(0, slider.inputDecimals)
        const live = (slider.displayedValue !== undefined ? slider.displayedValue : slider.value) * slider.inputScale
        const num = Math.abs(live).toFixed(dec)
        const neg = live < 0 && Number(num) !== 0
        const sign = neg ? (m[2] === "\u2212" ? "\u2212" : "-") : (m[2] === "+" ? "+" : "")
        return m[1] + sign + num + m[4]
    }
    // Veyra City: eintippbare Zahlen bekommen ein kleines Eingabefeld.
    implicitWidth: label.implicitWidth + (editable ? 14 : 0)
    implicitHeight: Math.max(label.implicitHeight, 20)

    function focusInput() {
        if (!editor.visible) return
        input.forceActiveFocus()
        input.selectAll()
    }
    function openEditor() {
        if (!editable) return
        // Veyra City: the real value, not rounded to the display decimals (15.6 stays 15.6).
        input.text = Number((slider.value * slider.inputScale).toFixed(Math.max(slider.inputDecimals, 4))).toString()
        editor.visible = true
        if (valueText.Window.window) valueText.Window.window.requestActivate()
        focusInput()
    }
    // Owned Qt.Tool windows (e.g. FullscreenBar) activate asynchronously on Windows;
    // re-focus once activation completes so main & numpad typing always lands in the box (#471).
    Connections {
        target: valueText.Window.window
        enabled: editor.visible
        function onActiveChanged() {
            if (valueText.Window.window && valueText.Window.window.active && editor.visible)
                valueText.focusInput()
        }
    }
    function closeEditor(apply) {
        if (!editor.visible) return
        const heldFocus = input.activeFocus
        editor.visible = false
        // Hiding a TextInput does not clear its focus. The window's shortcut
        // filter still treats that hidden item as typing after Enter/Escape.
        // A focus-loss commit must not steal focus from the next input.
        input.focus = false
        if (heldFocus && valueText.Window.window)
            valueText.Window.window.contentItem.forceActiveFocus()
        if (apply) {
            const raw = input.text.trim().replace(",", ".")
            const typed = Number(raw)
            if (raw.length > 0 && isFinite(typed)) {
                const lo = Math.min(slider.from, slider.to)
                const hi = slider.typedMax !== undefined ? slider.typedMax : Math.max(slider.from, slider.to)   // Veyra City
                slider.commitValue(Math.max(lo, Math.min(hi, typed / slider.inputScale)))
            }
        }
    }

    Rectangle {
        visible: valueText.editable && !editor.visible
        anchors.fill: parent
        anchors.topMargin: 1; anchors.bottomMargin: 1
        radius: 6
        color: hover.hovered ? Theme.tint(0.12) : (Theme.light ? Theme.tint(0.06) : Qt.rgba(0, 0, 0, 0.28))
        border.width: 1
        border.color: hover.hovered ? Theme.accent : Theme.stroke2
        Behavior on border.color { ColorAnimation { duration: Theme.d(150) } }
    }
    Text {
        id: label
        objectName: "vslider-value"
        anchors.fill: parent
        anchors.leftMargin: valueText.editable ? 7 : 0
        anchors.rightMargin: valueText.editable ? 7 : 0
        visible: !editor.visible
        text: valueText.shownText
        color: valueText.color
        font.family: Theme.fontMono
        font.pixelSize: valueText.pixelSize
        horizontalAlignment: valueText.horizontalAlignment
        verticalAlignment: Text.AlignVCenter
    }
    HoverHandler { id: hover; enabled: valueText.editable; cursorShape: Qt.IBeamCursor }
    // Veyra City: Maus über dem Zahlenfeld + Enter = direkt eintippen.
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: hover.hovered && valueText.editable && !valueText.editing
        onActivated: valueText.openEditor()
    }
    TapHandler {
        enabled: valueText.editable
        gesturePolicy: TapHandler.WithinBounds
        onTapped: valueText.openEditor()
    }
    Rectangle {
        id: editor
        objectName: "vslider-value-editor"
        visible: false
        z: 10
        // At least wide enough for "-250.00"; grows to the left over the slider.
        width: Math.max(valueText.width, 58)
        height: 24
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        radius: 6
        color: Theme.dialog
        border.width: 1
        border.color: Theme.accent
        TextInput {
            id: input
            objectName: "vslider-value-input"
            anchors.fill: parent
            anchors.leftMargin: 6; anchors.rightMargin: 6
            verticalAlignment: TextInput.AlignVCenter
            horizontalAlignment: TextInput.AlignRight
            color: Theme.t1
            font.family: Theme.fontMono
            font.pixelSize: Theme.fsSmall
            selectByMouse: true
            clip: true
            inputMethodHints: Qt.ImhFormattedNumbersOnly
            Keys.onReturnPressed: valueText.closeEditor(true)
            Keys.onEnterPressed: valueText.closeEditor(true)
            Keys.onEscapePressed: valueText.closeEditor(false)
            // Typing must not reach the window's seek / volume shortcuts.
            Keys.onShortcutOverride: event => event.accepted = true
            onActiveFocusChanged: if (!activeFocus && editor.visible && (!valueText.Window.window || valueText.Window.window.active)) valueText.closeEditor(true)
        }
    }
    Loader {
        active: valueText.editing
        sourceComponent: TapHandler {
            parent: valueText.Window.window ? valueText.Window.window.contentItem : valueText
            enabled: valueText.editing
            gesturePolicy: TapHandler.DragThreshold
            onPressedChanged: if (pressed) {
                const p = editor.mapFromItem(parent, point.position.x, point.position.y)
                if (!editor.contains(p)) valueText.closeEditor(true)
            }
        }
    }
}
