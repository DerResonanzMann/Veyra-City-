import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Veyra City [138]: kurze Einführungs-Tour beim Start - erklärt in acht Schritten, was wo ist.
// [141]: Teil der Kurzanleitung (Startseite). Startet von selbst, bis "Beim nächsten Mal nicht mehr anzeigen"
// angehakt ist (Einstellung "cityTourDone"); über das ?-Symbol im Reiter GTA VI jederzeit wieder. Am Ende geht
// es auf Wunsch mit der Capture-Anleitung weiter (signal continueToCapture).
Popup {
    id: tour
    objectName: "city-tour"
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    padding: 0
    modal: true
    dim: false
    focus: true
    closePolicy: Popup.CloseOnEscape
    popupType: Popup.Item
    background: null

    property int stepIndex: 0
    // Haken "Beim nächsten Mal nicht mehr anzeigen" - wird beim Schließen gespeichert.
    property bool dontShowAgain: false
    signal continueToCapture()
    readonly property var steps: [
        { icon: "★", title: qsTr("Willkommen bei Veyra City"),
          text: qsTr("Veyra City verbessert dein GTA-VI-Bild live: Bildqualität, Looks, Effekte, Aufnahme und GIFs – alles in einem Fenster. Diese kurze Tour zeigt dir das Wichtigste.") },
        { icon: "▶", title: qsTr("Quelle verbinden"),
          text: qsTr("Über die Quelle oben links verbindest du deine Capture-Karte oder einen Stream. Sobald ein Bild da ist, wirken alle Einstellungen sofort.") },
        { icon: "✦", title: qsTr("Bildqualität"),
          text: qsTr("Im Reiter „Bildqualität“ stellst du Frame-Generation, Super-Resolution und Entrauschen ein. Die Leiste links springt direkt zu jeder Station.") },
        { icon: "☀", title: qsTr("GTA VI: Looks und Effekte"),
          text: qsTr("Im Reiter „GTA VI“ wählst du die Vice-City-Looks mit einem Klick. Dazu kommen Effekte wie Bloom, Lichtstrahlen und Linsenreflexe – und der Fahndungs-Look, der auf die Polizei-Sterne reagiert. Auch hier springt die Leiste links zu jedem Bereich.") },
        { icon: "◐", title: qsTr("Vorher / Nachher vergleichen"),
          text: qsTr("Im Bereich „Vergleich“ siehst du mit „Teilen“ Original und verbessertes Bild nebeneinander. Die Linie lässt sich ziehen, drehen und automatisch verschieben. Taste V gedrückt halten zeigt kurz das Original.") },
        { icon: "●", title: qsTr("Aufnahme, Screenshot und GIF"),
          text: qsTr("Die Leiste oben: Screenshot, Aufnahme, Sofortwiederholung und GIF – jeweils mit Auflösung, Quer- oder Hochformat (9:16 für Shorts, TikTok, Reels) und Rahmen-Anzeige.") },
        { icon: "≡", title: qsTr("Leistung im Blick"),
          text: qsTr("Unten siehst du Bildrate, GPU-Last und Verarbeitungszeit. Mit „Leistungsdiagnose“ prüfst du, ob alles flüssig läuft.") },
        { icon: "✔", title: qsTr("Los geht's"),
          text: qsTr("Die Tour kannst du jederzeit über das ?-Symbol im Reiter „GTA VI“ wieder öffnen. Viel Spaß in Vice City!") }
    ]
    readonly property var step: steps[Math.max(0, Math.min(stepIndex, steps.length - 1))]
    readonly property bool last: stepIndex >= steps.length - 1

    function start() {
        stepIndex = 0
        dontShowAgain = veyra.preferences.cityTourDone === true
        if (!visible) open()
    }
    function finish() {
        close()
    }
    onClosed: if ((veyra.preferences.cityTourDone === true) !== dontShowAgain) veyra.setPreference("cityTourDone", dontShowAgain)

    // Beim ersten Start einmal von selbst, kurz nachdem das Fenster steht.
    Timer {
        id: firstStart
        interval: 1500
        onTriggered: if (veyra.preferences.cityTourDone !== true && !tour.visible) tour.start()
    }
    Component.onCompleted: if (veyra.preferences.cityTourDone !== true) firstStart.start()

    contentItem: Item {
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.55)
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: wheel => wheel.accepted = true }
        }
        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(480, parent.width - 40)
            implicitHeight: cardCol.implicitHeight + 40
            height: implicitHeight
            radius: Theme.rCard
            color: Theme.card
            border.width: 1
            border.color: Theme.accent
            ColumnLayout {
                id: cardCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 20
                spacing: 12
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        implicitWidth: 40; implicitHeight: 40; radius: 20
                        color: Theme.accentSoft
                        border.width: 1; border.color: Theme.accent
                        Text {
                            anchors.centerIn: parent
                            text: tour.step.icon
                            color: Theme.accent
                            font.family: Theme.fontUi; font.pixelSize: 18; font.weight: Font.Bold
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: qsTr("Schritt %1 von %2").arg(tour.stepIndex + 1).arg(tour.steps.length)
                            color: Theme.t3
                            font.family: Theme.fontUi; font.pixelSize: 11
                        }
                        Text {
                            Layout.fillWidth: true
                            text: tour.step.title
                            color: Theme.t1
                            wrapMode: Text.Wrap
                            font.family: Theme.fontUi; font.pixelSize: 18; font.weight: Font.Bold
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: tour.step.text
                    color: Theme.t2
                    wrapMode: Text.Wrap
                    lineHeight: 1.15
                    font.family: Theme.fontUi; font.pixelSize: Theme.fsBody
                }
                // Punkte: wo man in der Tour ist (klickbar).
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 6
                    Repeater {
                        model: tour.steps.length
                        delegate: Rectangle {
                            required property int index
                            width: index === tour.stepIndex ? 18 : 8; height: 8; radius: 4
                            color: index === tour.stepIndex ? Theme.accent : Theme.tint(0.25)
                            Behavior on width { NumberAnimation { duration: Theme.d(150) } }
                            TapHandler { onTapped: tour.stepIndex = parent.index }
                        }
                    }
                }
                // Haken: beim nächsten Start nicht mehr von selbst zeigen.
                Item {
                    objectName: "city-tour-dont-show"
                    Layout.fillWidth: true
                    implicitHeight: 22
                    Row {
                        spacing: 8
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle {
                            width: 18; height: 18; radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: tour.dontShowAgain ? Theme.accent : "transparent"
                            border.width: 1
                            border.color: tour.dontShowAgain || dontHover.hovered ? Theme.accent : Theme.stroke2
                            Text {
                                anchors.centerIn: parent
                                visible: tour.dontShowAgain
                                text: "\u2714"
                                color: "white"
                                font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.Bold
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("Beim nächsten Mal nicht mehr anzeigen")
                            color: Theme.t2
                            font.family: Theme.fontUi; font.pixelSize: Theme.fsBody
                        }
                    }
                    HoverHandler { id: dontHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: tour.dontShowAgain = !tour.dontShowAgain }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    VButton {
                        objectName: "city-tour-skip"
                        visible: !tour.last
                        text: qsTr("Überspringen")
                        ghost: true
                        onClicked: tour.finish()
                    }
                    Item { Layout.fillWidth: true }
                    VButton {
                        objectName: "city-tour-back"
                        visible: tour.stepIndex > 0
                        text: qsTr("Zurück")
                        onClicked: tour.stepIndex = Math.max(0, tour.stepIndex - 1)
                    }
                    // Am Ende: weiter mit der Capture-Anleitung (Capture-Karte einrichten, wie bisher die Kurzanleitung).
                    VButton {
                        objectName: "city-tour-capture"
                        visible: tour.last
                        text: qsTr("Capture-Karte einrichten")
                        onClicked: { tour.close(); tour.continueToCapture() }
                    }
                    VButton {
                        objectName: "city-tour-next"
                        text: tour.last ? qsTr("Fertig") : qsTr("Weiter")
                        primary: true
                        onClicked: {
                            if (tour.last) tour.finish()
                            else tour.stepIndex = tour.stepIndex + 1
                        }
                    }
                }
            }
        }
    }
}
