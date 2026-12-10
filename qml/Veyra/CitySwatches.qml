// Veyra City: colour dots for the panel / box / border colour - the same dots as
// the accent colour (orange follows the palette: the sunset gradient in dusk),
// plus "Standard" (the palette's own grey). Writes the chosen id to `key`.
import QtQuick
import QtQuick.Controls

Row {
    id: swatches
    property string key: "boxColor"
    // Veyra City defaults: large panels and borders orange (sunset in dusk), text boxes standard.
    readonly property string current: veyra.preferences[key] || (key === "boxColor" ? "orange" : key === "borderColor" ? "ocean" : "default")
    spacing: 14
    Repeater {
        model: [{ id: "default", c: "", lightC: "", tip: qsTr("Standard") },
                { id: "orange", c: "#FF8A3D", lightC: "#E56717", tip: Theme.dusk ? qsTr("Sonnenuntergang") : qsTr("Orange") },
                { id: "white", c: "#F3F3F5", lightC: "#1A1E28", tip: Theme.light ? qsTr("Graphit") : qsTr("Weiß") },
                { id: "pink", c: "#E2559C", lightC: "#E2559C", tip: "Vice Pink" },
                { id: "sunset", c: "#F39A52", lightC: "#F39A52", tip: "Sunset Orange" },
                { id: "lavender", c: "#A47FD8", lightC: "#A47FD8", tip: qsTr("Lavendel") },
                { id: "ocean", c: "#4FB3C8", lightC: "#4FB3C8", tip: qsTr("Ozean-Türkis") },
                { id: "peach", c: "#F7B79B", lightC: "#F7B79B", tip: qsTr("Pfirsich") }]
        delegate: Rectangle {
            required property var modelData
            readonly property bool on: swatches.current === modelData.id
            width: 24; height: 24; radius: 12
            // "Standard": the box grey with a diagonal line.
            color: !modelData.c ? Theme.card3
                 : Theme.dusk && modelData.id === "white" ? "#FFF6FB"
                 : Theme.light ? modelData.lightC : modelData.c
            gradient: Theme.dusk && modelData.id === "orange" ? sunset : undefined
            Gradient {
                id: sunset
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.accentFrom }
                GradientStop { position: 1.0; color: Theme.accentTo }
            }
            border.width: 2
            border.color: on ? (Theme.light ? Theme.accent : "#FFFFFF") : (Theme.light ? Theme.stroke2 : "transparent")
            scale: on ? 1.05 : 1
            Behavior on scale { NumberAnimation { duration: Theme.d(400); easing.bezierCurve: Theme.spring } }
            Rectangle {
                visible: !modelData.c
                anchors.centerIn: parent
                width: 2; height: 16
                rotation: 45
                color: Theme.t3
            }
            Rectangle {
                // "Standard" keeps a thin ring so it does not vanish on the grey.
                visible: !modelData.c && !parent.on
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: Theme.stroke2
            }
            // Veyra City: deutlich sichtbare Auswahl - Ring mit Abstand und ein Haken.
            Rectangle {
                visible: parent.on
                anchors.centerIn: parent
                width: parent.width + 9; height: width; radius: width / 2
                color: "transparent"
                border.width: 2
                border.color: Theme.t1
            }
            VIcon {
                visible: parent.on
                anchors.centerIn: parent
                name: "check"; size: 12
                color: (modelData.id === "white" && !Theme.light) || modelData.id === "peach" ? "#1A0D14" : modelData.id === "default" ? Theme.t1 : "#FFFFFF"
            }
            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: veyra.setPreference(swatches.key, modelData.id) }
            ToolTip.visible: hover.hovered
            ToolTip.text: modelData.tip
        }
    }
}
