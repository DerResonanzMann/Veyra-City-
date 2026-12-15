// 专业模式 · 列表视图, rebuilt from the design (pages-pro.js + pages.css .pro).
//
// The design's grid: 1fr | 376px columns, rows auto | 1fr | auto, gap 10,
// padding 14. The inspector spans rows 2-3 on the right; the three meters sit
// under the video with room for the active rate-policy explanation.
//
// The chain order is fixed (SR → NR layers → protect → HDR → 补帧) and is NOT
// reorderable here: the user's reason was that dragging breaks the pipeline for
// beginners. Node mode is where free arrangement lives, and it is a separate page
// reached through the view toggle (which confirms first, per the design).
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import "EffectSupport.js" as Support
import "CityLooks.js" as Looks
import QtQuick.Shapes
import QtQuick.Effects

VPage {
    id: root
    property real topChromeInset: 0
    readonly property bool nrWarmingUp: nrWarmup.active
    dragStripHeight: (head.compact ? 92 : 56) + root.topChromeInset
    property alias videoBackgroundHost: videoArea
    signal requestPage(string page)
    signal requestDialog(string key)
    signal requestFullscreen()
    signal requestGuide()
    signal requestDiagnostics()
    signal requestCityTour()   // Veyra City [138]: Einführungs-Tour (Main.qml)
    signal requestSettingsSection(string sec)
    signal requestNrTuning(int nodeIndex, string initialTab)
    property bool controllerPanelAvailable: false
    property bool controllerPanelOpen: false
    signal requestControllerPanel()
    // Fullscreen quick-adjust (Home, Main.qml): only the inspector is shown, moved
    // to the left of the picture, cut out of the native video window.
    property bool overlay: false
    property bool onboardingActive: false
    property bool playlistActionEnabled: true
    function saveOnboardingView() {
        return { tab: tab, scroll: inspFlick.contentY, fgOpen: fgCard.open,
                 flowOpen: fgFlowGroup.expanded, compareMode: veyra.compareMode, split: veyra.compareSplit }
    }
    function restoreOnboardingView(view, finished) {
        onboardingSweep.stop()
        onboardingCloseMenu()
        // Veyra City [145]: auf- und zugeklappte Bereiche wieder so, wie sie vorher waren.
        for (const k in onboardingPrefs) if (veyra.preferences[k] !== onboardingPrefs[k]) veyra.setPreference(k, onboardingPrefs[k])
        onboardingPrefs = ({})
        fgCard.open = view.fgOpen
        fgFlowGroup.expanded = view.flowOpen
        if (finished === true) {
            // Mit "Fertig" beendet: Pro-Modus, Reiter GTA VI oben beim Vergleich, Vergleich an (Linie in der Mitte).
            if (veyra.compareMode !== 2) veyra.compareMode = 2
            veyra.setCompareSplit(0.5)
            tab = "gta"
            inspFlick.contentY = inspFlick.originY
            return
        }
        if (view.compareMode !== undefined && veyra.compareMode !== view.compareMode) veyra.compareMode = view.compareMode
        if (view.split !== undefined) veyra.setCompareSplit(view.split)
        tab = view.tab
        inspFlick.contentY = view.scroll
    }
    // Veyra City [145]: Einstellungen, die die Kurzanleitung zum Zeigen umstellt (auf-/zugeklappt), mit
    // ihrem vorherigen Wert - beim Schließen wieder zurück.
    property var onboardingPrefs: ({})
    function onboardingPrefDefault(k) { return k.startsWith("gtaFold_") || k === "gtaOpenExperimental" || k === "gtaOpenComic" ? false : true }
    // Veyra City [145]: das Menü, das die Kurzanleitung gerade aufgeklappt zeigt (Leiste oben).
    property Item onboardingMenu: null
    function onboardingCloseMenu() {
        if (onboardingMenu) onboardingMenu.tourMenu(false)
        onboardingMenu = null
    }
    // Veyra City [144]: Vorführung des Vergleichs während der Kurzanleitung - Teilen an, die Linie wandert.
    Timer {
        id: onboardingSweep
        interval: 33
        repeat: true
        property real t: 0
        onTriggered: {
            t += interval / 1000
            veyra.setCompareSplit(0.5 + 0.32 * Math.sin(t * 1.6))
        }
    }
    function showOnboardingStep(step) {
        const changedTab = tab !== step.tab
        tab = step.tab
        // Veyra City [144]: Karten und Gruppen aufklappen, die der Schritt zeigt (step.prefs), und beim
        // Vergleich die Vorführung starten (step.compare).
        if (step.prefs) for (const k in step.prefs) {
            const cur = veyra.preferences[k] !== undefined ? veyra.preferences[k] : onboardingPrefDefault(k)
            if (!(k in onboardingPrefs)) { const saved = onboardingPrefs; saved[k] = cur; onboardingPrefs = saved }
            if (cur !== step.prefs[k]) veyra.setPreference(k, step.prefs[k])
        }
        // [145]: Menüs der Leiste kurz aufgeklappt zeigen (step.menu).
        const menuItem = step.menu ? onboardingFind(step.menu) : null
        if (menuItem !== onboardingMenu) {
            onboardingCloseMenu()
            if (menuItem && menuItem.tourMenu) { onboardingMenu = menuItem; Qt.callLater(() => { if (root.onboardingMenu === menuItem) menuItem.tourMenu(true) }) }
        }
        if (step.compare) {
            if (veyra.compareMode !== 2) veyra.compareMode = 2
            if (!onboardingSweep.running) onboardingSweep.start()
        } else if (onboardingSweep.running) {
            onboardingSweep.stop()
        }
        if (step.target === "fg" || step.target === "dedup") fgCard.open = true
        if (step.target === "dedup") fgFlowGroup.expanded = true
        if (changedTab || step.target === "fg") inspFlick.contentY = inspFlick.originY
        // Veyra City: Zwischenbilder liegen jetzt unter Bildqualität -> dorthin scrollen.
        if (step.target === "fg" || step.target === "dedup")
            Qt.callLater(() => { inspFlick.contentY = Math.max(0, Math.min(fgCol.y - 4, Math.max(0, inspFlick.contentHeight - inspFlick.height))) })
    }
    // Veyra City [144]: Ziele der Kurzanleitung über ihren Namen finden (einmal gesucht, dann gemerkt):
    //   name          objectName
    //   label:X       Zeile (VRow) mit dem Namen X       text:X   Text X        sub:X   Zwischenüberschrift X
    //   row:name      die Zeile (VRow), in der das Element sitzt
    //   ...^          je ^ eine Ebene höher (z. B. die ganze Zeile mit Haken, Regler und Pfeil)
    property var onboardingCache: ({})
    function onboardingFind(key) {
        const cached = onboardingCache[key]
        if (cached && cached.parent) return cached
        let k = key, up = 0, row = false, mode = "name"
        while (k.endsWith("^")) { ++up; k = k.slice(0, -1) }
        if (k.startsWith("row:")) { row = true; k = k.slice(4) }
        if (k.startsWith("label:")) { mode = "label"; k = qsTr(k.slice(6)) }
        else if (k.startsWith("text:")) { mode = "text"; k = qsTr(k.slice(5)) }
        else if (k.startsWith("sub:")) { mode = "sub"; k = qsTr(k.slice(4)) }
        const match = item => mode === "label" ? (item.isRow === true && item.label === k)
                            : mode === "text" ? (item.text === k && item.font !== undefined && item.isRow === undefined)
                            : mode === "sub" ? (item.citySubHeadMarker === true && item.title === k)
                            : item.objectName === k
        const find = item => {
            if (!item) return null
            if (match(item)) return item
            const kids = item.children || []
            for (let i = 0; i < kids.length; ++i) { const r = find(kids[i]); if (r) return r }
            return null
        }
        let it = find(root)
        if (it && row) { let p = it; while (p && p.isRow !== true) p = p.parent; if (p) it = p }
        for (let i = 0; i < up && it; ++i) it = it.parent
        if (it) onboardingCache[key] = it
        return it
    }
    function inBody(item) {
        for (let p = item; p; p = p.parent) if (p === body) return true
        return false
    }
    function onboardingTarget(key) {
        if (key === "gta-sections") return { item: gtaStrip }
        if (key === "video") return { item: videoArea }
        // [145]: das gerade gezeigte Menü der Leiste.
        if (key === "menu:open") return { item: onboardingMenu ? onboardingMenu.tourMenuItem : null }
        // [145]: group:schalter - die ganze Effekt-Gruppe: Kopfzeile mit dem Schalter und alles darunter.
        if (key.startsWith("group:")) {
            const sw = onboardingFind(key.slice(6))
            const head = sw ? sw.parent : null
            if (!head) return null
            const kids = head.parent ? head.parent.children : []
            let bodyItem = null
            for (let i = 0, seen = false; i < kids.length; ++i) {
                if (kids[i] === head) { seen = true; continue }
                if (seen && kids[i].visible && kids[i].height > 2) { bodyItem = kids[i]; break }
            }
            return { item: head, viewport: inspFlick, also: bodyItem ? [bodyItem] : [] }
        }
        if (key.startsWith("gta-") || key.startsWith("pro-") || key.indexOf(":") > 0) {
            const it = onboardingFind(key)
            return it ? { item: it, viewport: inBody(it) ? inspFlick : null } : null
        }
        if (key === "fg") return { item: insp }
        if (key === "timing") return { item: meters }
        const items = { "sr": srCard.headerItem, "nr": nrStage.headerItem,
                        "hdr": hdrCard.headerItem, "dedup": dedupRow }
        return { item: items[key], viewport: inspFlick }
    }
    readonly property bool hdrMeterObserved: visible && tab === "display" && displayCol.hdrMeterObserved
    onHdrMeterObservedChanged: veyra.observeHdrCoverage(hdrMeterObserved)
    function overlayContains(x, y) {
        const hit = item => x >= item.x && x <= item.x + item.width && y >= item.y && y <= item.y + item.height
        return overlay && hit(insp)
    }
    // Leaving the page (or switching to the node editor) disarms region drawing;
    // showing it replays the GPU bars' staggered entrance (M27).
    onVisibleChanged: {
        if (!visible && !onboardingActive && veyra.protectionDrawShape.length > 0) veyra.beginProtectionDraw("")
        if (visible) armBars()
    }

    // M27 .bar u: width 0 -> value over .8s --spring-soft, bar i starting at
    // 120 + i*60 ms after the page shows; later readings move without the delay.
    property bool barsArmed: false
    property bool barsSettled: false
    function armBars() { barsSettled = false; barsArmed = false; barsArmTimer.restart() }
    Timer { id: barsArmTimer; interval: 16; onTriggered: { root.barsArmed = true; barsSettleTimer.restart() } }
    Timer { id: barsSettleTimer; interval: 1600; onTriggered: root.barsSettled = true }
    Component.onCompleted: armBars()

    // M31: switching tabs redraws the tab's cards one after another
    // (pages-pro.js render(true): 460 ms, i*30 ms, y 10).
    Component { id: staggerComp; VRise.Stagger {} }
    function stagger(col, step, span, dy) {
        if (Theme.reduced || onboardingActive || !col) return
        let i = 0
        for (let k = 0; k < col.children.length; ++k) {
            const c = col.children[k]
            if (!c.visible || c.motionDy === undefined) continue
            staggerComp.createObject(root, { target: c, delay: i * step, span: span, dy: dy }).start()
            ++i
        }
    }
    // Veyra City: der Reiter "补帧" ist in "画质" aufgegangen; alte Aufrufe mit "fg" landen dort.
    onTabChanged: {
        if (tab === "fg") { tab = "quality"; return }
        if (tab === "color") { tab = "quality"; Qt.callLater(root.scrollToColour); return }
        staggerTab()
    }
    function scrollToColour() {
        inspFlick.contentY = Math.max(0, Math.min(colourSection.y - 4, Math.max(0, inspFlick.contentHeight - inspFlick.height)))
    }
    function staggerTab() { Qt.callLater(() => stagger(tab === "quality" ? qualityCol : tab === "fg" ? fgCol
                                           : tab === "color" ? colourPanel.sectionColumn
                                           : tab === "gta" ? gtaCol : tab === "audio" ? audioCol : displayCol, 30, 460, 10)) }

    // M30: the NR layer card that was just added pops in; the number is reset
    // shortly after so a later rebuild of the list does not pop it again.
    property int popLayer: -1
    property int popBeauty: -1
    Timer { id: popReset; interval: 900; onTriggered: { root.popLayer = -1; root.popBeauty = -1 } }
    function markPop(number) { popLayer = number; popReset.restart() }
    function markBeautyPop(number) { popBeauty = number; popReset.restart() }

    // Design's st.tab: quality / fg / color / audio / display.
    property string tab: "quality"
    property int selectedEffect: -1
    // The list cards in processing order. Smart SR runs anti-aliasing behind the
    // SR / NR / beauty group instead of in front of SR (compileChainExecutionPlan).
    readonly property bool smartSrOrder: veyra.smartSrRunning === true && veyra.nodeMode !== 1
    function processingOrder(chain, smartSr) {
        if (!smartSr) return chain
        const last = ["video-hdr", "exclusion", "frame-generation"]
        const rest = chain.filter(n => n.type !== "aa")
        let at = rest.findIndex(n => last.indexOf(n.type) >= 0)
        if (at < 0) at = rest.length
        return rest.slice(0, at).concat(chain.filter(n => n.type === "aa"), rest.slice(at))
    }
    // 处理顺序 "点击定位": switch to the chip's tab, open its card and scroll
    // the inspector so the card sits at the top.
    function locateNode(chip) {
        selectedEffect = chip.index
        let target = ""
        if (chip.type === "frame-generation") { tab = "quality"; target = "list-fg-group" }
        else if (chip.type === "color") { tab = "quality"; target = "list-colour-section" }
        else {
            tab = "quality"
            if (chip.type === "sr") target = "list-sr"
            else if (chip.type === "aa") target = "list-anti-alias"
            else if (chip.type === "video-denoise") target = "list-video-denoise"
            else if (chip.type === "video-hdr") target = "list-video-hdr"
            else if (chip.type === "protection") { nrStage.open = true; target = "list-global-protection" }
            else if (chip.type === "beauty") {
                beautyStage.open = true
                let ordinal = 0
                for (const n of veyra.chain) { if (n.type === "beauty") ++ordinal; if (n.index === chip.index) break }
                target = "beauty-card-" + ordinal
            }
            else if (chip.type === "nr") {
                nrStage.open = true
                let ordinal = 0
                for (const n of veyra.chain) { if (n.type === "nr") ++ordinal; if (n.index === chip.index) break }
                target = "nr-card-" + ordinal
            }
        }
        Qt.callLater(() => {
            const find = item => {
                if (!item) return null
                if (target.length > 0 && item.objectName === target) return item
                for (let i = 0; i < item.children.length; ++i) { const r = find(item.children[i]); if (r) return r }
                return null
            }
            const card = target.length > 0 ? find(body) : null
            if (card && card.open !== undefined) card.open = true
            if (card && card.flash !== undefined) card.flash()
            const y = card ? card.mapToItem(body, 0, 0).y - 4 : 0
            inspFlick.contentY = Math.max(0, Math.min(y, Math.max(0, inspFlick.contentHeight - inspFlick.height)))
        })
    }
    onSelectedEffectChanged: {
        veyra.selectedNrLayer = selectedEffect
        veyra.selectedColourLayer = selectedEffect
    }

    // The NR layer card wraps the shared editor (NrLayerEditor.qml).
    // 显示同步 and 输出上限 (1.4.4 PresentationSettings), shared by the list 补帧
    // page and the node editor's output box (ProPage.PresentationRows).
    component PresentationRows: ProPresentationRows {}    // A performance orb: a ring filled to `fraction` (green under 70 %, amber
    // under 100 %, red above), the value in the middle, the label under it.
    // Shared with the node page as ProPage.PerfOrb.
    // Veyra City: Platzhalter-Karte im Reiter GTA VI.
    // Veyra City: kleiner Pfeil-Knopf neben einem Symbol - klappt eine Auswahl auf (Auflösung, Länge).
    // Veyra City [153]: im Vollbild zeigt Main.qml die Aufnahme-Leiste (die Mitte des Kopfs: Screenshot,
    // Aufnahme, Sofortwiederholung, GIF …) in einem eigenen Fenster über dem Video. hostCaptureBar(fläche)
    // hängt die Leiste dorthin, hostCaptureBar(null) zurück in den Kopf (mit ihren alten Bindungen).
    readonly property Item captureBar: centerActions
    function hostCaptureBar(host) {
        if (host) {
            if (centerActions.parent === host) return
            centerActions.parent = host
            centerActions.x = 12
            centerActions.y = Math.round((host.height - centerActions.height) / 2)
        } else if (centerActions.parent !== head) {
            centerActions.parent = head
            centerActions.y = Qt.binding(() => head.compact ? 40 : 0)
            centerActions.x = Qt.binding(() => head.compact ? 0
                : Math.max(sourceInfo.minimumNeeded, Math.min((head.width - centerActions.implicitWidth) / 2,
                                                              actionViewport.x - centerActions.implicitWidth - 16)))
        }
    }
    component MiniDrop: Rectangle {
        id: md
        property string tip: ""
        property string title: ""
        property var options: []      // [{ id, label }]
        property string current: ""
        // Veyra City: optionale zweite Gruppe im selben Menü (z. B. Bildrate), mit eigener Überschrift.
        property string extraTitle: ""
        property var extraOptions: []
        property string extraCurrent: ""
        // Veyra City: optionale dritte Gruppe (z. B. GIF-Bildrate); erscheint nicht im Knopf-Text.
        property string extra2Title: ""
        property var extra2Options: []
        property string extra2Current: ""
        // Veyra City: optionale vierte Gruppe (z. B. GIF-Format 16:9 / 9:16) und ein Zusatz im Knopf-Text.
        property string extra3Title: ""
        property var extra3Options: []
        property string extra3Current: ""
        property string labelSuffix: ""
        // Veyra City: Schalter und Aktionen am Ende des Menüs ([{ id, label, checked }]; checked fehlt = Aktion).
        property string togglesTitle: ""
        property var toggles: []
        signal toggledItem(string id)
        signal picked(string id)
        signal pickedExtra(string id)
        signal pickedExtra2(string id)
        signal pickedExtra3(string id)
        // Veyra City [145]: die Kurzanleitung zeigt das Menü aufgeklappt (über ihrer Abdunklung).
        readonly property Item tourMenuItem: mdMenu.visible ? mdMenu.contentItem : null
        // [149]: solange die Anleitung das Menü zeigt, schließt es sich nicht bei einem Klick daneben - sonst
        // fing das Menü den Klick auf "Weiter" ab (es schloss sich, die Anleitung blieb beim selben Schritt).
        function tourMenu(on) {
            if (on) { mdMenu.z = 1200; mdMenu.closePolicy = Popup.NoAutoClose; mdMenu.openAt(md, "down") }
            else { if (mdMenu.visible) mdMenu.close(); mdMenu.z = 0; mdMenu.closePolicy = Popup.CloseOnEscape | Popup.CloseOnPressOutside }
        }
        function withToggles(list) {
            if (!md.toggles.length) return list
            const head = md.togglesTitle.length ? [{ sep: true }, { head: md.togglesTitle }] : [{ sep: true }]
            return list.concat(head).concat(md.toggles.map(t => ({ label: t.label, checked: t.checked === true, group: 9, id: t.id })))
        }
        // Veyra City: zeigt die gewählte Einstellung direkt im Knopf (z. B. "1080p · 30 fps").
        readonly property string currentLabel: {
            const o = md.options.find(x => x.id === md.current)
            const e = md.extraOptions.find(x => x.id === md.extraCurrent)
            const a = o ? (o.short || o.label) : ""
            const b = e && md.extraCurrent !== "0" ? (e.short || e.label) : ""
            const ab = b.length ? a + " · " + b : a
            return md.labelSuffix.length ? ab + " · " + md.labelSuffix : ab
        }
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: mdRow.implicitWidth + 14
        Layout.preferredHeight: Theme.ctlHeight
        implicitWidth: mdRow.implicitWidth + 14
        implicitHeight: Theme.ctlHeight
        radius: Theme.rCtl
        color: mdHover.hovered || mdMenu.visible ? Theme.card3 : Theme.card2
        border.width: 1
        border.color: mdHover.hovered || mdMenu.visible ? Theme.accent : Theme.stroke2
        Row {
            id: mdRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: md.currentLabel.length > 0
                text: md.currentLabel
                color: mdHover.hovered ? Theme.t1 : Theme.t2
                font.family: Theme.fontUi; font.pixelSize: 11; font.weight: Font.DemiBold
            }
            VIcon { anchors.verticalCenter: parent.verticalCenter; name: "down"; size: 11; color: mdHover.hovered ? Theme.t1 : Theme.t2 }
        }
        HoverHandler { id: mdHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: mdMenu.openAt(md, "down") }
        ToolTip.visible: mdHover.hovered && !mdMenu.visible
        ToolTip.text: md.tip + (md.currentLabel.length ? " · " + md.currentLabel : "")
        VMenu {
            id: mdMenu
            title: md.title
            items: {
                const main = md.options.map(o => ({ label: o.label, checked: o.id === md.current, group: 0, id: o.id }))
                if (!md.extraOptions.length) return md.withToggles(main)
                const two = main.concat([{ sep: true }, { head: md.extraTitle }])
                           .concat(md.extraOptions.map(o => ({ label: o.label, checked: o.id === md.extraCurrent, group: 1, id: o.id })))
                if (!md.extra2Options.length) return md.withToggles(two)
                const three = two.concat([{ sep: true }, { head: md.extra2Title }])
                          .concat(md.extra2Options.map(o => ({ label: o.label, checked: o.id === md.extra2Current, group: 2, id: o.id })))
                const four = !md.extra3Options.length ? three
                           : three.concat([{ sep: true }, { head: md.extra3Title }])
                                  .concat(md.extra3Options.map(o => ({ label: o.label, checked: o.id === md.extra3Current, group: 3, id: o.id })))
                return md.withToggles(four)
            }
            onPicked: (i, o) => {
                if (!o || o.id === undefined) return
                if (o.group === 9) md.toggledItem(o.id)
                else if (o.group === 3) md.pickedExtra3(o.id)
                else if (o.group === 2) md.pickedExtra2(o.id)
                else if (o.group === 1) md.pickedExtra(o.id)
                else md.picked(o.id)
            }
        }
    }
    // Veyra City: Auflösungen für Aufnahmen und Screenshots (Bildhöhe; 0 = wie das gezeigte Bild).
    readonly property var cityResolutions: [{ id: "0", label: qsTr("Original") }, { id: "480", label: "480p" }, { id: "720", label: "720p" },
                                            { id: "900", label: "900p" }, { id: "1080", label: "1080p" },
                                            { id: "1440", label: "1440p" }, { id: "2160", label: "4K (2160p)" }]
    // Veyra City: GIF aus der Sofortwiederholung - Laenge, Groesse und Bildrate (gespeichert).
    readonly property int gifSeconds: Math.max(3, Math.min(10, Number(veyra.preferences.gifSeconds || 5)))
    readonly property int gifHeight: Number(veyra.preferences.gifHeight || 480)
    readonly property int gifFps: Number(veyra.preferences.gifFps || 15)
    // Der Vergleich (gtaSplit) meldet, ob die Linie gerade passend zum GIF laeuft. Dann wartet ein Klick
    // auf GIF, bis die Linie mitten in ihrer Vorher-Pause steht - so beginnt und endet das GIF dort.
    property bool gifLoopActive: false
    property bool gifLoopWaiting: false
    function requestGif() {
        if (gifLoopWaiting) { gifLoopWaiting = false; gifWaitTimeout.stop(); veyra.saveGif("pro-button-now"); return }
        if (gifLoopActive) { gifLoopWaiting = true; gifWaitTimeout.restart(); return }
        veyra.saveGif("pro-button")
    }
    function startLoopGif() { gifLoopWaiting = false; gifWaitTimeout.stop(); veyra.saveGif("pro-loop") }
    onGifLoopActiveChanged: if (!gifLoopActive && gifLoopWaiting) startLoopGif()
    // Sicherheitsnetz: spaetestens nach zwei Durchgaengen wird gespeichert.
    Timer { id: gifWaitTimeout; interval: (root.gifSeconds * 2 + 2) * 1000; onTriggered: if (root.gifLoopWaiting) root.startLoopGif() }
    // Veyra City: Format quer/hoch - unabhängig von der Auflösung (hoch: die Auflösung ist die kurze Seite,
    // 4K hoch = 2160×3840). Gilt für Aufnahme/Sofortwiederholung, Screenshot und GIF.
    readonly property var cityFormats: [{ id: "h", label: qsTr("16:9 Querformat"), short: "16:9" },
                                        { id: "v", label: qsTr("9:16 Hochformat (Shorts, TikTok, Reels)"), short: "9:16" }]
    readonly property bool verticalFrameOn: veyra.preferences.verticalFrame === true
    // Rahmen im Bild je Ziel und "Ausschnitt in die Mitte" am Ende der Auflösungs-Menüs.
    function frameToggles(key, fallback) {
        return [{ id: "center", label: qsTr("Hochformat-Ausschnitt in die Mitte") }]
    }
    function frameToggle(key, fallback, id) {
        if (id === "center") { veyra.centerVerticalFrame(); return }
        const on = veyra.preferences[key] === undefined ? fallback : veyra.preferences[key] === true
        veyra.setPreference(key, !on)
        if (!on && !root.verticalFrameOn) veyra.setPreference("verticalFrame", true)
    }
    // Veyra City: senkrechte Trennlinie zwischen den Bereichen der Kopfzeile
    // (Ansicht | Screenshot | Aufnahme | Sofortwiederholung | GIF & Format | virtuelle Kamera).
    component HeadSep: Rectangle {
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        implicitWidth: 2
        implicitHeight: 26
        radius: 1
        color: Theme.tint(0.5)
    }
    // Veyra City: Rahmen-Symbol am Ende der Gruppen Screenshot, Aufnahme und GIF - zeigt/versteckt den Rahmen
    // dieses Ziels im Bild (leuchtet, solange er zu sehen ist). Das Symbol bei Liste/Knoten schaltet alle aus/an.
    component FrameToggle: VButton {
        property string key: ""
        property bool fallback: false
        property string what: ""
        readonly property bool targetOn: veyra.preferences[key] === undefined ? fallback : veyra.preferences[key] === true
        readonly property bool shown: root.verticalFrameOn && targetOn
        iconName: "scan"
        text: ""
        icon: true
        primary: shown
        tip: shown ? qsTr("Rahmen für %1 ausblenden").arg(what) : qsTr("Rahmen für %1 im Bild zeigen").arg(what)
        Accessible.name: tip
        onClicked: {
            if (shown) { veyra.setPreference(key, false); return }
            veyra.setPreference(key, true)
            if (!root.verticalFrameOn) veyra.setPreference("verticalFrame", true)
        }
    }
    // Veyra City: Quer-/Hochformat direkt umschalten (vor dem Rahmen-Symbol jeder Gruppe). Das Symbol zeigt
    // das aktuelle Format als kleines Rechteck - liegend = 16:9, stehend = 9:16 (leuchtet im Hochformat).
    component OrientToggle: Rectangle {
        id: ot
        property string key: ""
        property string what: ""
        readonly property bool vertical: veyra.preferences[key] === true
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: Theme.ctlHeight
        implicitHeight: Theme.ctlHeight
        radius: Theme.rCtl
        color: ot.vertical ? Theme.accent : (otHover.hovered ? Theme.card3 : Theme.card2)
        border.width: ot.vertical ? 0 : 1
        border.color: otHover.hovered ? Theme.tint(0.22) : Theme.stroke2
        scale: otTap.pressed ? 0.95 : 1.0
        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
        Rectangle {
            anchors.centerIn: parent
            width: ot.vertical ? 10 : 17
            height: ot.vertical ? 17 : 10
            radius: 2
            color: "transparent"
            border.width: 2
            border.color: ot.vertical ? Theme.accentInk : Theme.t1
            Behavior on width { NumberAnimation { duration: Theme.d(Theme.durFast) } }
            Behavior on height { NumberAnimation { duration: Theme.d(Theme.durFast) } }
        }
        HoverHandler { id: otHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: otTap; gesturePolicy: TapHandler.WithinBounds; onTapped: veyra.setPreference(ot.key, !ot.vertical) }
        ToolTip.visible: otHover.hovered
        ToolTip.text: ot.vertical ? qsTr("%1: Hochformat 9:16 – klicken für Querformat 16:9").arg(ot.what)
                                  : qsTr("%1: Querformat 16:9 – klicken für Hochformat 9:16 (Shorts, TikTok, Reels)").arg(ot.what)
        Accessible.name: ToolTip.text
        Accessible.role: Accessible.Button
    }
    component GtaSoon: Rectangle {
        id: soon
        property string glyph: "palette"
        property color hue: Theme.accent
        property string name: ""
        property string note: ""
        Layout.fillWidth: true
        implicitHeight: soonRow.implicitHeight + 20
        radius: Theme.rCard
        color: Theme.card2
        border.width: Theme.boxBorder
        border.color: Theme.stroke
        RowLayout {
            id: soonRow
            anchors.left: parent.left; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 12; anchors.rightMargin: 12
            spacing: 12
            Rectangle {
                implicitWidth: 30; implicitHeight: 30; radius: 8
                color: Qt.rgba(soon.hue.r, soon.hue.g, soon.hue.b, 0.18)
                VIcon { anchors.centerIn: parent; name: soon.glyph; size: 15; color: soon.hue }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: soon.name; color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 13; font.weight: Font.DemiBold }
                Text { Layout.fillWidth: true; text: soon.note; color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11; wrapMode: Text.Wrap }
            }
            Rectangle {
                implicitWidth: soonTag.implicitWidth + 16; implicitHeight: 22; radius: 11
                color: Theme.accentSoft
                Text { id: soonTag; anchors.centerIn: parent; text: qsTr("Kommt bald"); color: Theme.accent; font.family: Theme.fontUi; font.pixelSize: 11; font.weight: Font.DemiBold }
            }
        }
    }
    // Veyra City: kleines Häkchen-Feld, schaltet einen einzelnen Effekt an/aus.
    component EffectCheck: Rectangle {
        id: echeck
        property bool checked: true
        property bool dimmed: false       // Gruppe ist aus: Häkchen bleibt bedienbar, wirkt aber blasser
        property string tip: ""
        signal toggled(bool on)
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 16; implicitHeight: 16
        radius: 4
        opacity: dimmed ? 0.55 : 1
        color: checked ? Theme.accent : (echeckHover.hovered ? Theme.tint(0.12) : "transparent")
        border.width: checked ? 0 : 1.5
        border.color: echeckHover.hovered ? Theme.accent : Theme.stroke2
        VIcon { anchors.centerIn: parent; visible: echeck.checked; name: "check"; size: 12; strokeWidth: 3; color: "#FFFFFF" }
        HoverHandler { id: echeckHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: echeck.toggled(!echeck.checked) }
        ToolTip.visible: echeckHover.hovered
        ToolTip.text: (echeck.checked ? qsTr("%1 ausschalten") : qsTr("%1 einschalten")).arg(echeck.tip)
    }
    // Veyra City: kleiner Pfeil im Kasten zum Auf-/Zuklappen einer Gruppe.
    // Veyra City: eine Regler-Zeile für Linse & Lichter und Experimentell - Häkchen (eigener Effekt) oder
    // Einrückung (Feinregler, folgt dem Häkchen des Effekts), Name, Regler. `looks` ist die Looks-Karte.
    // Veyra City: Auf-/Zuklapp-Knopf in einer Karte (wie bei Bildqualität). Zugeklappt wird die Karte so niedrig,
    // dass nur ihre erste Zeile (Titel, Schalter) zu sehen ist (die Karte schneidet den Rest ab). Zustand in den Einstellungen.
    component CardFold: CollapseBox {
        id: fold
        property string prefKey: ""
        readonly property bool folded: prefKey !== "" && veyra.preferences[prefKey] === true
        open: !fold.folded
        Layout.alignment: Qt.AlignVCenter
        onClicked: veyra.setPreference(fold.prefKey, !fold.folded)
    }
    // Veyra City: kleine Zwischenüberschrift in einer Karte (Titel, Hinweis, Linie).
    component CitySubHead: ColumnLayout {
        id: subHead
        readonly property bool citySubHeadMarker: true
        property string title: ""
        property string hint: ""
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 2
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: subHead.title; color: Theme.accent; font.family: Theme.fontUi; font.pixelSize: 11; font.weight: Font.DemiBold; font.capitalization: Font.AllUppercase; font.letterSpacing: 0.6 }
            Text { Layout.fillWidth: true; text: subHead.hint; color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10; elide: Text.ElideRight }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.stroke; opacity: 0.6 }
    }
    component CityFxLine: RowLayout {
        id: fxl
        property var looks: null
        property var spec: ({})
        property var groups: []
        readonly property int ownBit: spec.bit !== undefined && spec.bit >= 0 ? spec.bit : (spec.follow !== undefined ? spec.follow : -1)
        readonly property bool groupOff: looks ? groups.some(b => looks.isOff(b)) : false
        // Veyra City: Haken als Wert (spec.toggle, 1 = an) statt Bit - z. B. Einsatzlicht und Kampf-FX.
        // spec.followToggle: Feinregler folgen dem Haken ihres Effekts.
        readonly property bool hasToggle: !!spec.toggle
        readonly property bool toggleOn: looks && hasToggle ? looks.fxValue(spec.toggle) > 0.5 : true
        readonly property bool followOn: looks && spec.followToggle ? looks.fxValue(spec.followToggle) > 0.5 : true
        readonly property bool on: looks ? (ownBit < 0 || !looks.isOff(ownBit)) && toggleOn && followOn && !groupOff && (spec.alsoOn === undefined || spec.alsoOn) : false
        readonly property real current: looks ? looks.fxValue(spec.key) : 0
        readonly property bool hasCheck: (spec.bit !== undefined && spec.bit >= 0) || hasToggle
        // Veyra City: Effekte mit Feinreglern (spec.sub) bekommen rechts einen Pfeil-Kasten; die Feinregler
        // (spec.under) sind darunter eingerückt und nur aufgeklappt sichtbar. Zustand in den Einstellungen.
        readonly property bool subOpen: looks !== null && !!spec.sub && looks.fxOpen(spec.sub)
        visible: !spec.under || (looks !== null && looks.fxOpen(spec.under))
        Layout.fillWidth: true
        Layout.leftMargin: spec.under ? 24 : 0
        spacing: 8
        EffectCheck {
            visible: fxl.hasCheck
            // Veyra City: Name oben, Regler darunter - Haken und Pfeil stehen auf Höhe des Namens.
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: 6
            checked: fxl.hasToggle ? fxl.toggleOn : (fxl.looks ? !fxl.looks.isOff(fxl.ownBit) : true)
            dimmed: fxl.groupOff || (fxl.spec.alsoOn !== undefined && !fxl.spec.alsoOn)
            tip: fxl.spec.label || ""
            onToggled: on => {
                if (fxl.hasToggle) veyra.setColourParameter(fxl.spec.toggle, on ? 1 : 0)
                else fxl.looks.setOn(fxl.ownBit, on)
            }
        }
        Item { visible: !fxl.hasCheck; implicitWidth: 16; implicitHeight: 16; Layout.alignment: Qt.AlignTop }
        VRow {
            objectName: "gta-lens-" + (fxl.spec.key || "")
            Layout.fillWidth: true
            label: fxl.spec.label || ""
            hint: fxl.spec.tip || ""
            bullet: !!fxl.spec.under   // Veyra City: Feinregler mit Stern davor
            value: fxl.current.toFixed(fxl.spec.whole ? 0 : 2)
            enabled: !fxl.spec.base || (fxl.looks !== null && fxl.looks.fxValue(fxl.spec.base) > 0)
            opacity: enabled && fxl.on ? 1 : 0.45
            VSlider {
                implicitWidth: 150
                from: fxl.spec.from !== undefined ? fxl.spec.from : 0
                to: fxl.spec.to !== undefined ? fxl.spec.to : 1
                stepSize: fxl.spec.whole ? (fxl.spec.step || 1) : 0
                // [149]: ohne eigene Angabe darf man bis 100 eintippen (das Programm begrenzt auf den echten
                // Bereich des Effekts) - neue Regler müssen das nicht mehr einzeln bekommen.
                inputMax: fxl.spec.inputMax !== undefined ? fxl.spec.inputMax : (fxl.spec.whole ? NaN : 100)
                center: from < 0; showCenterFill: from < 0
                value: fxl.current
                resettable: true; defaultValue: fxl.looks ? fxl.looks.fxDefault(fxl.spec.key) : 0
                detent: fxl.spec.detent !== undefined ? fxl.spec.detent : NaN
                onMoved: v => veyra.setColourParameter(fxl.spec.key, fxl.spec.whole ? Math.round(v / (fxl.spec.step || 1)) * (fxl.spec.step || 1) : Math.round(v * 100) / 100)
            }
        }
        // Veyra City: Test-Knopf (spec.test) - löst den Effekt ohne Erkennung aus, solange er an ist (wird nicht gespeichert).
        Rectangle {
            id: testPill
            visible: !!fxl.spec.test
            objectName: "gta-test-" + (fxl.spec.test || "")
            // spec.pulse: Knopf statt Schalter - jeder Klick zählt den Wert hoch und löst den Effekt einmal aus
            // (wie ein Schuss), auch schnell hintereinander. Sonst: an/aus, solange er an ist.
            property bool flash: false
            readonly property bool active: fxl.spec.pulse ? testPill.flash : (fxl.looks !== null && !!fxl.spec.test && fxl.looks.fxValue(fxl.spec.test) > 0.5)
            Timer { id: pillFlash; interval: 160; onTriggered: testPill.flash = false }
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: 4
            implicitWidth: testLabel.implicitWidth + 14; implicitHeight: 20; radius: 10
            color: testPill.active ? Theme.accent : (testHover.hovered ? Theme.tint(0.12) : "transparent")
            border.width: 1
            border.color: testPill.active || testHover.hovered ? Theme.accent : Theme.stroke2
            opacity: fxl.on && fxl.current > 0 ? 1 : 0.45
            Text {
                id: testLabel
                anchors.centerIn: parent
                text: qsTr("Test")
                color: testPill.active ? "white" : Theme.t2
                font.family: Theme.fontUi; font.pixelSize: 10; font.weight: Font.DemiBold
            }
            HoverHandler { id: testHover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    if (fxl.spec.pulse) {
                        veyra.setColourParameter(fxl.spec.test, (Math.round(fxl.looks.fxValue(fxl.spec.test)) + 1) % 1000)
                        testPill.flash = true
                        pillFlash.restart()
                    } else {
                        veyra.setColourParameter(fxl.spec.test, testPill.active ? 0 : 1)
                    }
                }
            }
        }
        CollapseBox {
            visible: !!fxl.spec.sub
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: 3
            open: fxl.subOpen
            onClicked: veyra.setPreference("gtaOpenFx_" + fxl.spec.sub, !fxl.subOpen)
        }
        Item { visible: !fxl.spec.sub; implicitWidth: 22; implicitHeight: 22 }
    }
    // Veyra City [149]: Tastenkürzel klein oben rechts an einem Knopf der Leiste (Screenshot, Aufnahme,
    // Sofortwiederholung, GIF). Ohne Taste unsichtbar.
    component KeyBadge: Rectangle {
        id: keyBadge
        property string key: ""
        visible: key !== ""
        z: 3
        anchors.right: parent.right; anchors.top: parent.top
        anchors.rightMargin: -5; anchors.topMargin: -5
        height: 13; width: Math.max(15, keyBadgeText.implicitWidth + 6); radius: 4
        color: Theme.dialog
        border.width: 1; border.color: Theme.accent
        Text {
            id: keyBadgeText
            anchors.centerIn: parent
            text: keyBadge.key
            color: Theme.t1
            font.family: Theme.fontUi; font.pixelSize: 8; font.weight: Font.DemiBold
        }
    }
    // Veyra City: Farben der GPU-Stufen - jede Stufe eine eigene, klar unterscheidbare Farbe.
    readonly property var cityStageColors: ["#9B7BFF", "#E2559C", "#3FD0C9", "#F39A52", "#4D8DFF", "#F5D04A", "#8A8FA3", "#5ADC82", "#FF5F5F", "#F2F2F7"]
    component CollapseBox: Rectangle {
        id: cbox
        property bool open: true
        // Veyra City: auf freiem Hintergrund (Bereichs-Ueberschriften) mit fester Kartenfarbe darunter,
        // damit der Knopf genauso aussieht wie in den Karten.
        property bool solid: false
        signal clicked()
        implicitWidth: 22; implicitHeight: 22
        radius: 6
        color: cboxHover.hovered ? (solid ? Qt.tint(Theme.card, Theme.tint(0.12)) : Theme.tint(0.12))
             : solid ? Qt.tint(Theme.card, Theme.light ? Theme.tint(0.06) : Qt.rgba(0, 0, 0, 0.28))
             : (Theme.light ? Theme.tint(0.06) : Qt.rgba(0, 0, 0, 0.28))
        border.width: 1
        border.color: cboxHover.hovered ? Theme.accent : Theme.stroke2
        VIcon {
            anchors.centerIn: parent
            name: "down"; size: 13; color: Theme.t1
            rotation: cbox.open ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: Theme.d(200) } }
        }
        HoverHandler { id: cboxHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: cbox.clicked() }
        ToolTip.visible: cboxHover.hovered
        ToolTip.text: cbox.open ? qsTr("Zuklappen") : qsTr("Aufklappen")
    }
    // Veyra City: kleiner Symbol-Knopf auf einer Look-Kachel mit Erklärung beim Drüberfahren.
    component TileIcon: Rectangle {
        id: ticon
        property string icon: ""
        property string tip: ""
        property color hoverColor: Theme.accent
        signal clicked()
        width: 22; height: 22; radius: 6
        color: ticonHover.hovered ? ticon.hoverColor : Qt.rgba(0, 0, 0, 0.62)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, ticonHover.hovered ? 0.9 : 0.45)
        VIcon { anchors.centerIn: parent; name: ticon.icon; size: 14; strokeWidth: 2.2; color: "#FFFFFF" }
        HoverHandler { id: ticonHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: ticon.clicked() }
        ToolTip.visible: ticonHover.hovered
        ToolTip.delay: 250
        ToolTip.text: ticon.tip
    }
    // Veyra City: eine Look-Kachel (Vice-City-Looks, Standard und eigene). Eigene Looks haben oben
    // rechts Symbole zum Duplizieren, Überschreiben und Löschen; Überschreiben und Löschen fragen
    // direkt in der Kachel nach ("BIST DU DIR SICHER?").
    component LookTile: Rectangle {
        id: lookTile
        property string lookId: ""
        property string title: ""
        property string note: ""
        property color from: Theme.accent
        property color to: Theme.accent
        property bool custom: false
        property bool active: false
        property string confirm: ""          // "", "overwrite" oder "delete"
        signal activated()
        signal duplicateRequested()
        signal overwriteRequested()
        signal deleteRequested()
        objectName: "gta-look-" + lookId
        Layout.fillWidth: true
        implicitHeight: confirm !== "" ? 92 : 70
        Behavior on implicitHeight { NumberAnimation { duration: Theme.d(160) } }
        radius: 10
        clip: true
        color: Theme.light ? Theme.tint(0.06) : Qt.rgba(0, 0, 0, 0.22)
        border.width: active || confirm !== "" ? 2 : 1
        border.color: confirm === "delete" ? Theme.err : confirm === "overwrite" ? Theme.warn
            : active ? Theme.accent : (tileHover.hovered ? Theme.stroke2 : Theme.stroke)
        Rectangle {
            id: swatch
            // Farbvorschau des Looks
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 6
            height: 26; radius: 6
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: lookTile.from }
                GradientStop { position: 1.0; color: lookTile.to }
            }
            Row {
                id: iconRow
                anchors.right: parent.right; anchors.rightMargin: 2; anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                HoverHandler { id: iconRowHover }
                // Ausgewählt: deutlicher Haken in einem Akzent-Kreis.
                Rectangle {
                    visible: lookTile.active
                    width: 22; height: 22; radius: 11
                    color: Theme.accent
                    border.width: 2; border.color: "#FFFFFF"
                    VIcon { anchors.centerIn: parent; name: "check"; size: 13; strokeWidth: 3; color: "#FFFFFF" }
                    HoverHandler { id: activeHover }
                    ToolTip.visible: activeHover.hovered
                    ToolTip.text: qsTr("Dieser Look ist aktiv")
                }
                TileIcon {
                    visible: lookTile.custom && lookTile.confirm === ""
                    icon: "dup"; tip: qsTr("Duplizieren - legt eine Kopie dieses Looks an")
                    onClicked: lookTile.duplicateRequested()
                }
                TileIcon {
                    visible: lookTile.custom && lookTile.confirm === ""
                    icon: "import"; tip: qsTr("Überschreiben - speichert die aktuellen Einstellungen in diesen Look")
                    hoverColor: Theme.warn
                    onClicked: lookTile.confirm = "overwrite"
                }
                TileIcon {
                    visible: lookTile.custom && lookTile.confirm === ""
                    icon: "trash"; tip: qsTr("Löschen - entfernt diesen Look")
                    hoverColor: Theme.err
                    onClicked: lookTile.confirm = "delete"
                }
            }
        }
        Column {
            visible: lookTile.confirm === ""
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 8
            spacing: 1
            Text { text: lookTile.title; color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight; width: parent.width }
            Text { text: lookTile.note; color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10; elide: Text.ElideRight; width: parent.width }
        }
        // Nachfrage direkt in der Kachel.
        Column {
            visible: lookTile.confirm !== ""
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 8
            spacing: 5
            Text {
                width: parent.width
                text: qsTr("BIST DU DIR SICHER?")
                color: lookTile.confirm === "delete" ? Theme.err : Theme.warn
                font.family: Theme.fontUi; font.pixelSize: 11; font.weight: Font.Bold
                elide: Text.ElideRight
            }
            Row {
                spacing: 6
                VButton {
                    text: lookTile.confirm === "delete" ? qsTr("Ja, löschen") : qsTr("Ja, überschreiben")
                    primary: lookTile.confirm !== "delete"; danger: lookTile.confirm === "delete"
                    implicitHeight: 24; fontSize: 11
                    onClicked: {
                        const what = lookTile.confirm
                        lookTile.confirm = ""
                        if (what === "delete") lookTile.deleteRequested()
                        else lookTile.overwriteRequested()
                    }
                }
                VButton {
                    text: qsTr("Nein"); ghost: true
                    implicitHeight: 24; fontSize: 11
                    onClicked: lookTile.confirm = ""
                }
            }
        }
        HoverHandler { id: tileHover; cursorShape: lookTile.confirm === "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
        TapHandler {
            enabled: lookTile.confirm === ""
            // Wo der Klick angefangen hat: ein Klick auf ein Symbol blendet die Symbole aus
            // (Nachfrage), beim Loslassen ist die Symbolleiste dann schon kleiner.
            property bool pressOnIcons: false
            onPressedChanged: if (pressed) {
                const p = iconRow.mapFromItem(lookTile, point.position.x, point.position.y)
                pressOnIcons = iconRow.contains(p) || lookTile.confirm !== ""
            }
            onTapped: point => {
                // Klicks auf die Symbole oben rechts wählen den Look nicht aus (und schalten
                // einen aktiven Look nicht aus - das hat beim Überschreiben alles auf 0 gesetzt).
                if (pressOnIcons || lookTile.confirm !== "") return
                lookTile.activated()
            }
        }
        ToolTip.visible: tileHover.hovered && lookTile.confirm === "" && !iconRowHover.hovered
        ToolTip.delay: 500
        ToolTip.text: lookTile.active ? qsTr("Klicken zum Ausschalten") : qsTr("Look anwenden")
    }
    // Veyra City: Zwischenüberschrift im Reiter Bildqualität.
    component CitySection: ColumnLayout {
        id: citySec
        readonly property bool citySectionMarker: true
        property string title: ""
        property string hint: ""
        property bool first: false
        // Veyra City: jeder Bereich laesst sich mit dem Pfeil rechts zuklappen. Versteckt wird alles bis
        // zum naechsten Bereich; per Binding (when), damit die eigenen Sichtbarkeits-Regeln der Karten
        // beim Aufklappen wieder gelten.
        property bool collapsed: false
        property var hideBindings: null
        // false: kein Zuklappen des ganzen Bereichs - die Karte darunter hat ihren eigenen Knopf (CardFold).
        property bool foldable: true
        Layout.fillWidth: true
        Layout.topMargin: first ? 4 : 18
        Layout.bottomMargin: 2
        spacing: 2
        Component { id: citySecHide; Binding { property: "visible"; value: false; restoreMode: Binding.RestoreBindingOrValue } }
        function hasSectionChild(item) {
            const kids = item.children || []
            for (let i = 0; i < kids.length; ++i) if (kids[i].citySectionMarker === true) return true
            return false
        }
        function sectionTargets() {
            const out = []
            const walk = (container, start) => {
                const kids = container.children
                for (let i = start; i < kids.length; ++i) {
                    const k = kids[i]
                    if (k.citySectionMarker === true) return true
                    if (hasSectionChild(k)) { if (walk(k, 0)) return true; continue }
                    out.push(k)
                }
                return false
            }
            const p = citySec.parent
            if (!p) return out
            let idx = -1
            for (let i = 0; i < p.children.length; ++i) if (p.children[i] === citySec) { idx = i; break }
            if (idx >= 0) walk(p, idx + 1)
            return out
        }
        function toggleCollapsed() {
            if (!hideBindings) {
                hideBindings = []
                for (const target of sectionTargets())
                    hideBindings.push(citySecHide.createObject(citySec, { target: target, when: Qt.binding(() => citySec.collapsed) }))
            }
            collapsed = !collapsed
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: citySec.title.toUpperCase()
                color: Theme.accent
                font.family: Theme.fontUi
                font.pixelSize: 15
                font.weight: Font.Bold
                font.letterSpacing: 1.8
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (citySec.foldable) citySec.toggleCollapsed() }
            }
            Rectangle { Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter; implicitHeight: 2; radius: 1; color: Theme.stroke2 }
            CollapseBox { visible: citySec.foldable; solid: true; open: !citySec.collapsed; Layout.alignment: Qt.AlignVCenter; onClicked: citySec.toggleCollapsed() }
        }
        Text {
            visible: citySec.hint.length > 0
            text: citySec.hint
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: 13
        }
    }
    component PerfOrb: ProPerfOrb {}
    // The three orbs every performance readout shows: total processing time
    // against the source frame budget, GPU utilization, and whether the output
    // keeps up with its target rate.
    component PerfOrbs: ProPerfOrbs {}
    // The status light: 1.4.4's 当前状态 (正常 / 补帧调度降档 / 输出未达标 /
    // 输入帧率不足 …) as a glowing strip with the detail beside it.
    component StatusLight: ProStatusLight {}

    component StatusSummary: ProStatusSummary {}

    component NrLayerCard: VAccordion {
        id: card
        required property var layerData
        property int layerNumber: 1
        property int layerCount: 1
        property bool nrFirst: false
        signal edited(int nodeIndex, string key, double amount)
        signal enabledEdited(int nodeIndex, bool enabled)
        signal duplicateRequested(int nodeIndex)
        signal removeRequested(int nodeIndex)
        signal resetRequested(int nodeIndex)
        signal orderEdited(bool enabled)
        objectName: "nr-card-" + layerNumber
        Layout.fillWidth: true
        glyph: "wand"; hue: Theme.accent
        compactHeader: true
        popIn: layerNumber === root.popLayer
        title: (layerData.residualStack ? qsTr("NR 残差层 ") : qsTr("NR 层 ")) + layerNumber
        // .lnum: the layer number where a stage card has its icon.
        headerLeadingActions: Rectangle {
            implicitWidth: 22; implicitHeight: 22; radius: 7
            color: Qt.rgba(1, 138 / 255, 61 / 255, 0.16)
            Text {
                anchors.centerIn: parent
                text: card.layerNumber
                color: Theme.accent
                font.family: Theme.fontMono; font.pixelSize: 11
                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
            }
        }
        headerActions: VButton {
            objectName: "nr-card-more-" + card.layerNumber
            icon: true; ghost: true; iconName: "dup"
            implicitWidth: 26; implicitHeight: 26
            tip: qsTr("复制 · 恢复默认 · 删除")
            onClicked: { nrLayerMenu.layer = card; nrLayerMenu.openAt(this, "down") }
        }
        readonly property var timing: veyra.nodeTimings[String(layerData.id)] || ({})
        readonly property string timingText: timing.state === "measured" ? timing.ms.toFixed(2) + " ms"
                                           : timing.state === "pending" ? (root.nrWarmingUp && layerData.runtime === 4 ? qsTr("准备中") : qsTr("等待样本"))
                                           : timing.state === "failed" ? qsTr("启用失败") : ""
        summary: (layerData.residualStack ? qsTr("叠加强度 ") + layerData.stackStrength.toFixed(2)
                                        : nrEditor.sizeLabel + qsTr(" · 强度 ") + layerData.intensity.toFixed(2))
                 + (layerData.enabled && (!layerData.residualStack || layerData.stackHasBase)
                    ? (timingText.length > 0 ? " · " + timingText : "") : qsTr(" · 已旁路"))
        on: layerData.enabled
        onToggled: on => enabledEdited(layerData.index, on)
        NrLayerEditor {
            id: nrEditor
            Layout.fillWidth: true
            layerData: card.layerData
            layerCount: card.layerCount
            nrFirst: card.nrFirst
            onEdited: (i, k, v) => card.edited(i, k, v)
            onDuplicateRequested: i => card.duplicateRequested(i)
            onRemoveRequested: i => card.removeRequested(i)
            onResetRequested: i => card.resetRequested(i)
            onOrderEdited: e => card.orderEdited(e)
            onOpenTuningRequested: (i, tab) => root.requestNrTuning(i, tab)
        }
    }

    // A beauty layer: the shared editor (BeautyEditor.qml) under a numbered header.
    component BeautyLayerCard: VAccordion {
        id: card
        required property var layerData
        property int layerNumber: 1
        objectName: "beauty-card-" + layerNumber
        Layout.fillWidth: true
        glyph: "heart"; hue: "#FF8FBF"
        compactHeader: true
        popIn: layerNumber === root.popBeauty
        title: qsTr("美颜层 ") + layerNumber
        headerLeadingActions: Rectangle {
            implicitWidth: 22; implicitHeight: 22; radius: 7
            color: Qt.rgba(1, 143 / 255, 191 / 255, 0.16)
            Text {
                anchors.centerIn: parent
                text: card.layerNumber
                color: "#FF8FBF"
                font.family: Theme.fontMono; font.pixelSize: 11
                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
            }
        }
        headerActions: RowLayout {
            spacing: 2
            VButton {
                objectName: "beauty-card-more-" + card.layerNumber
                icon: true; ghost: true; iconName: "dup"
                implicitWidth: 26; implicitHeight: 26
                tip: qsTr("复制 · 移动 · 恢复默认 · 删除")
                onClicked: { beautyLayerMenu.layer = card; beautyLayerMenu.openAt(this, "down") }
            }
            VButton {
                objectName: "beauty-card-delete-" + card.layerNumber
                icon: true; ghost: true; iconName: "trash"
                implicitWidth: 26; implicitHeight: 26
                tip: qsTr("删除这一层")
                onClicked: root.confirmRemoveLayer(card,
                                                   () => veyra.removeEffect(card.layerData.index))
            }
        }
        readonly property var timing: veyra.nodeTimings[String(layerData.index + 2)] || ({})
        readonly property string timingText: timing.state === "measured" ? timing.ms.toFixed(2) + " ms"
                                           : timing.state === "pending" ? qsTr("等待样本") : ""
        summary: layerData.summary + (layerData.enabled && timingText.length > 0 ? " · " + timingText : "")
        on: layerData.enabled
        onToggled: on => veyra.setBeautyParameterAt(layerData.index, "enabled", on ? 1 : 0)
        BeautyEditor {
            Layout.fillWidth: true
            namePrefix: "list-beauty-" + card.layerNumber
            params: card.layerData
            showDetection: false
            onEdited: (key, amount) => veyra.setBeautyParameterAt(card.layerData.index, key, amount)
            onPresetPicked: preset => veyra.applyBeautyPreset(card.layerData.index, preset)
        }
    }

    // .addlayer: the dashed button at the bottom of a layered stage (NR, beauty).
    component AddLayerButton: ProAddLayerButton {}

    // Source and output belong together; the transport stays clear for seeking.
    Item {
        id: head
        objectName: "pro-header"
        visible: !root.overlay
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 14 + root.topChromeInset
        FontMetrics { id: actionMetrics; font.family: Theme.fontUi; font.pixelSize: Theme.fsBody; font.weight: Font.Medium }
        readonly property real expandedActionsWidth:
            modeSwitch.implicitWidth
            + (25 + 24 + actionMetrics.advanceWidth(qsTr("截图")))
            + (9 + 7 + 24 + actionMetrics.advanceWidth(recordLabel.text))
            + (actionMetrics.advanceWidth(qsTr("虚拟摄像机")) + 6 + 34)
            + (actionMetrics.advanceWidth(qsTr("即时回放")) + 6 + 34)
            + (veyra.replayEnabled ? (25 + 24 + actionMetrics.advanceWidth(replayBtn.text) + 8) : 0)
            + (25 + 24 + actionMetrics.advanceWidth("GIF …") + 8) + (actionMetrics.advanceWidth("10 s · 1080p · 9:16") + 40)
            + Theme.ctlHeight + 8
            + 7 * (Theme.ctlHeight + 8)
            + 5 * (2 + 8 + 8)
            + 32 + (root.controllerPanelAvailable ? 40 : 0) + 32
            + (25 + 24 + actionMetrics.advanceWidth(qsTr("自动配置")))
            + (68 + Math.min(180, actionMetrics.advanceWidth(presetBtn.text)))
            + 8 * 8
        readonly property bool compactActions: width < 1080 || width - expandedActionsWidth < 400
        readonly property bool compact: width < 972 || width - headActions.implicitWidth - centerActions.implicitWidth < 360
        height: compact ? 72 : 32

        RowLayout {
            id: sourceInfo
            objectName: "pro-source-info"
            anchors.left: parent.left
            anchors.top: parent.top
            width: head.compact ? head.width : Math.max(0, centerActions.x - 16)
            readonly property real minimumNeeded: 0
            height: 32
            spacing: 8
            clip: true
            readonly property real loadingSpace: sourceLoading.visible ? sourceLoading.implicitWidth + spacing : 0
            // Reserve a readable floor for sourceBtn (68px chrome + 96px text), full formatTag, loading, and trailing spacer before showing outputTag.
            readonly property real minFormatSpace: formatTag.visible ? formatTag.implicitWidth + spacing : 0
            readonly property real outputNeededWidth: 164 + minFormatSpace + loadingSpace + spacing + outputTag.implicitWidth + spacing
            readonly property real reservedOtherFull:
                (formatTag.visible ? formatTag.implicitWidth + spacing : 0)
                + loadingSpace
                + (outputTag.visible ? outputTag.implicitWidth + spacing : 0)
                + spacing
            readonly property real maxPossibleSourceText: Math.max(0, width - 68 - loadingSpace
                - (outputTag.visible ? outputTag.implicitWidth + spacing : 0)
                - (formatTag.visible ? spacing : 0) - spacing)
            readonly property real sourceFloor: Math.max(32, Math.min(96, maxPossibleSourceText))

            // pages-pro.js data-srcbtn: what is playing, with a chevron for the menu.
            VButton {
                id: sourceBtn
                objectName: "pro-source-button"
                iconName: veyra.sourceKind === "ps5" ? "gamepad" : veyra.sourceKind === "moonlight" ? "cast" : veyra.sourceKind === "xbox" ? "gamepad" : veyra.sourceKind === "screen" ? "monitor"
                        : veyra.sourceKind === "image" ? "image" : veyra.sourceKind === "file" ? "film" : "video"
                text: veyra.sourceTitle.length > 0 ? veyra.sourceTitle : qsTr("片源")
                tip: text
                maxTextWidth: Math.max(sourceInfo.sourceFloor,
                    Math.min(260, sourceInfo.width - 68 - sourceInfo.reservedOtherFull))
                Layout.maximumWidth: Math.max(68, sourceInfo.width)
                trailingIcon: "down"
                onClicked: sourceMenu.openAt(this, "down")
            }
            // "1080p60 · YUY2 · SDR": reported values only.
            VTag {
                id: formatTag
                objectName: "pro-format-tag"
                text: veyra.sourceFormatText.length > 0 ? veyra.sourceFormatText : qsTr("未打开")
                visible: veyra.openingSource !== true || veyra.sourceFormatText.length > 0
                elideText: true
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: implicitWidth
                Layout.maximumWidth: implicitWidth
                ToolTip.visible: formatHover.hovered && formatTag.truncated
                ToolTip.text: text
                HoverHandler { id: formatHover }
            }
            Item {
                id: sourceLoading
                objectName: "pro-source-loading"
                visible: veyra.openingSource === true || veyra.captureEnhancementLoading === true
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Math.max(68, Math.min(144, loadingLabel.implicitWidth, sourceInfo.width * 0.36))
                implicitHeight: loadingLabel.implicitHeight + 3 + loadingProgress.height

                Text {
                    id: loadingLabel
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    text: veyra.captureEnhancementLoading === true ? qsTr("正在准备增强") : qsTr("正在打开")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                Basic.ProgressBar {
                    id: loadingProgress
                    objectName: "pro-source-loading-progress"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 4
                    padding: 0
                    indeterminate: true
                    Accessible.name: loadingLabel.text
                    background: Rectangle { radius: 2; color: Theme.stroke2 }
                    contentItem: Item {
                        clip: true
                        Rectangle {
                            width: parent.width * 0.42
                            height: parent.height
                            radius: 2
                            color: Theme.accent
                            x: Theme.reduced ? (parent.width - width) / 2
                                             : travel * (parent.width + width) - width
                            property real travel: 0
                            NumberAnimation on travel {
                                from: 0; to: 1
                                duration: 1450
                                loops: Animation.Infinite
                                running: loadingProgress.visible && !Theme.reduced
                            }
                        }
                    }
                }
                ToolTip.visible: loadingHover.hovered && loadingLabel.truncated
                ToolTip.text: loadingLabel.text
                HoverHandler { id: loadingHover }
            }
            VTag {
                id: outputTag
                objectName: "pro-output-summary"
                visible: veyra.outputSummary.length > 0
                    && sourceInfo.width >= sourceInfo.outputNeededWidth
                text: qsTr("输出 ") + veyra.outputSummary.replace("x", "×")
                elideText: true
                Layout.minimumWidth: 0
                Layout.maximumWidth: implicitWidth
                ToolTip.visible: outputHover.hovered && outputTag.truncated
                ToolTip.text: text
                HoverHandler { id: outputHover }
            }
            Item { Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 0 }
        }

        Flickable {
            id: actionViewport
            objectName: "pro-header-actions"
            anchors.right: parent.right
            y: head.compact ? 40 : 0
            width: Math.max(0, Math.min(head.compact ? head.width - centerActions.implicitWidth - 8 : head.width, headActions.implicitWidth))
            height: 32
            contentWidth: headActions.implicitWidth
            contentHeight: height
            flickableDirection: Flickable.HorizontalFlick
            interactive: contentWidth > width
            boundsBehavior: Flickable.StopAtBounds
            clip: interactive
            ScrollBar.horizontal: VScrollBar { }
        }
        RowLayout {
            id: headActions
            parent: actionViewport.contentItem
            width: implicitWidth
            height: actionViewport.height
            spacing: 8

            VButton {
                objectName: "pro-record-settings"
                icon: true; ghost: true; iconName: "settings"
                tip: qsTr("录制、回放与虚拟摄像机设置")
                onClicked: root.requestSettingsSection("record")
            }
            ControllerPanelButton {
                objectName: "pro-controller-panel"
                visible: root.controllerPanelAvailable
                icon: true
                iconName: "gamepad"
                ghost: !root.controllerPanelOpen
                tip: qsTr("手柄控制与键鼠映射（Ctrl+Alt+F1）")
                onClicked: root.requestControllerPanel()
            }
            VButton {
                objectName: "pro-guide"
                icon: true; ghost: true; iconName: "info"
                tip: qsTr("画质与采集速查指南")
                onClicked: root.requestGuide()
            }
            VButton {
                objectName: "pro-autotune"
                iconName: "sparkles"
                text: head.compactActions ? "" : qsTr("自动配置")
                icon: head.compactActions
                tip: qsTr("自动配置：实际跑几套补帧方案，按结果推荐")
                onClicked: root.requestDialog("autotune")
            }
            VButton {
                id: presetBtn
                iconName: "layers"
                trailingIcon: "down"
                text: qsTr("预设：") + veyra.currentPresetName
                tip: text
                maxTextWidth: head.compactActions ? 110 : 180
                onClicked: presetMenu.openAt(this, "down")
            }
        }
        // Veyra City: view toggle, screenshot, recording, virtual camera and replay
        // in the middle of the header (the remaining actions stay on the right).
        RowLayout {
            id: centerActions
            objectName: "pro-header-center"
            y: head.compact ? 40 : 0
            height: 32
            spacing: 8
            x: head.compact ? 0
               : Math.max(sourceInfo.minimumNeeded, Math.min((head.width - implicitWidth) / 2,
                                                             actionViewport.x - implicitWidth - 16))
            // View toggle. Choosing 节点 asks first, because switching rebuilds the
            // whole processing chain (design note: 切换需要确认，会重建处理链).
            VSeg {
                id: modeSwitch
                objectName: "pro-mode-switch"
                options: [{ id: "list", label: qsTr("列表"), icon: "list" }, { id: "node", label: qsTr("节点"), icon: "nodes" }]
                current: veyra.nodeMode === 1 ? "node" : "list"
                onPicked: id => {
                    const target = id === "node" ? 1 : 0
                    if (target === veyra.nodeMode) { if (target === 1) root.requestPage("node"); return }
                    switchDialog.targetMode = target
                    switchDialog.open()
                }
            }
            // Veyra City: Hochformat-Rahmen 9:16 im Bild zeigen (außen abgedunkelt; im Rahmen ziehen = verschieben).
            VButton {
                id: verticalFrameButton
                objectName: "pro-vertical-frame"
                iconName: "scan"
                text: ""
                icon: true
                primary: root.verticalFrameOn
                tip: root.verticalFrameOn ? qsTr("Alle Rahmen im Bild ausblenden")
                                          : qsTr("Rahmen im Bild zeigen – welche, schaltest du mit dem Rahmen-Symbol am Ende jeder Gruppe. Hochformat: im Rahmen ziehen verschiebt (rastet in der Mitte ein), Doppelklick setzt in die Mitte")
                Accessible.name: tip
                onClicked: veyra.setPreference("verticalFrame", !root.verticalFrameOn)
            }
            HeadSep { objectName: "pro-sep-view" }
            // Veyra City: folder button with a small badge, so it is clear which folder it opens.
            VButton {
                id: screenshotFolderButton
                objectName: "pro-screenshot-folder"
                iconName: "folder"
                text: ""
                icon: true
                tip: qsTr("Screenshot-Ordner öffnen")
                Accessible.name: screenshotFolderButton.tip
                onClicked: veyra.openScreenshotDirectory()
                Rectangle {
                    width: 13; height: 13; radius: 6.5
                    anchors.right: parent.right; anchors.rightMargin: 4
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                    color: parent.color
                    VIcon { anchors.centerIn: parent; name: "camera"; size: 10; strokeWidth: 2.4; color: Theme.accent }
                }
            }
            VButton {
                id: screenshotButton
                objectName: "pro-screenshot"
                iconName: "camera"
                text: ""
                icon: true
                // Veyra City: the hotkey is shown in the tooltip.
                tip: qsTr("Screenshot speichern") + " · " + (veyra.shortcuts.screenshot || qsTr("keine Taste"))
                Accessible.name: screenshotButton.tip
                onClicked: veyra.takeScreenshot()
                KeyBadge { key: veyra.shortcuts.screenshot || "" }   // [149]
            }
            MiniDrop {
                objectName: "pro-screenshot-resolution"
                title: qsTr("Screenshot-Auflösung")
                tip: qsTr("Screenshot-Auflösung")
                options: root.cityResolutions
                current: String(veyra.preferences.screenshotHeight || 0)
                onPicked: id => veyra.setPreference("screenshotHeight", Number(id))
                extraTitle: qsTr("Format")
                extraOptions: root.cityFormats
                extraCurrent: veyra.preferences.screenshotVertical === true ? "v" : "h"
                onPickedExtra: id => veyra.setPreference("screenshotVertical", id === "v")
                toggles: root.frameToggles("frameScreenshot", false)
                onToggledItem: id => root.frameToggle("frameScreenshot", false, id)
            }
            OrientToggle { objectName: "pro-orient-screenshot"; key: "screenshotVertical"; what: qsTr("Screenshot") }
            FrameToggle { objectName: "pro-frame-screenshot"; key: "frameScreenshot"; fallback: false; what: qsTr("Screenshot") }
            HeadSep { objectName: "pro-sep-screenshot" }
            // Veyra City: folder button with a small badge, so it is clear which folder it opens.
            VButton {
                id: recordFolderButton
                objectName: "pro-record-folder"
                iconName: "folder"
                text: ""
                icon: true
                tip: qsTr("Aufnahme-Ordner öffnen (Aufnahmen und Sofortwiederholungen)")
                Accessible.name: recordFolderButton.tip
                onClicked: veyra.openRecordingDirectory()
                Rectangle {
                    width: 13; height: 13; radius: 6.5
                    anchors.right: parent.right; anchors.rightMargin: 4
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                    color: parent.color
                    Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: Theme.err }
                }
            }
            // Recording: the red dot pulses while the file is open, and a
            // three second countdown runs before the engine is asked to open
            // it. The countdown is an interface animation; the file itself is
            // owned by the engine. The header row is a layout, so this control
            // uses Layout.alignment instead of anchors.
            Rectangle {
                id: recordControl
                objectName: "pro-record-control"
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: recordLabel.busy ? recordRow.implicitWidth + 24 : Theme.ctlHeight
                Layout.preferredHeight: Theme.ctlHeight
                implicitWidth: recordRow.implicitWidth + 24
                implicitHeight: Theme.ctlHeight
                radius: Theme.rCtl
                color: recordMouse.containsMouse ? Theme.card3 : Theme.card2
                border.width: 1
                border.color: (veyra.recording || recordControl.countdown > 0) ? Theme.err : Theme.stroke2
                KeyBadge { key: veyra.shortcuts.record || "" }   // [149]
                property int countdown: 0
                // Elapsed recording time, m:ss (h:mm:ss after an hour).
                readonly property string elapsed: {
                    const total = Math.max(0, Math.floor((veyra.recordingState && veyra.recordingState.seconds) || 0))
                    const h = Math.floor(total / 3600), m = Math.floor(total / 60) % 60, s = total % 60
                    const two = n => (n < 10 ? "0" : "") + n
                    return h > 0 ? h + ":" + two(m) + ":" + two(s) : two(m) + ":" + two(s)
                }
                readonly property bool saving: !veyra.recording && !!(veyra.recordingState && veyra.recordingState.finishing)
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                Behavior on border.color { ColorAnimation { duration: Theme.d(Theme.durFast) } }

                Row {
                    id: recordRow
                    anchors.centerIn: parent
                    spacing: 7
                    Rectangle {
                        id: recordDot
                        width: 9; height: 9; radius: 4.5
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.err
                        SequentialAnimation on opacity {
                            running: recordDot.visible && !Theme.reduced && (veyra.recording || recordControl.countdown > 0)
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.25; duration: veyra.recording ? 700 : 380; easing.type: Easing.InOutQuad }
                            NumberAnimation { to: 1.0; duration: veyra.recording ? 700 : 380; easing.type: Easing.InOutQuad }
                        }
                    }
                    Text {
                        id: recordLabel
                        // Veyra City: just the red dot while idle; the label comes back for the
                        // countdown, while recording (elapsed time) and while saving.
                        readonly property bool busy: veyra.recording || recordControl.countdown > 0 || recordControl.saving
                        visible: busy
                        width: head.compactActions ? Math.min(96, implicitWidth) : implicitWidth
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: recordControl.countdown > 0 ? qsTr("录制 %1 秒").arg(recordControl.countdown)
                              : veyra.recording ? qsTr("停止 %1").arg(recordControl.elapsed)
                              : recordControl.saving ? qsTr("保存中…") : qsTr("录制")
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        font.weight: Font.Medium
                    }
                }
                ToolTip.visible: recordMouse.containsMouse && (!recordLabel.busy || recordLabel.truncated)
                ToolTip.text: recordLabel.busy ? recordLabel.text : qsTr("Aufnahme starten (3 s Countdown)") + " · " + (veyra.shortcuts.record || qsTr("keine Taste"))
                MouseArea {
                    id: recordMouse
                    objectName: "pro-record-mouse"
                    anchors.fill: parent
                    enabled: veyra.hasSource && !recordControl.saving
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (veyra.recording) { veyra.stopRecording("pro-button"); recordControl.countdown = 0; recordTick.stop(); return }
                        if (recordControl.countdown > 0) { recordControl.countdown = 0; recordTick.stop(); return }
                        recordControl.countdown = 3
                        recordTick.restart()
                    }
                }
                // The countdown number pops on every tick.
                NumberAnimation {
                    id: recordPop
                    target: recordLabel
                    property: "scale"
                    from: 1.18
                    to: 1.0
                    duration: Theme.d(Theme.durFast)
                    easing: Theme.spring
                }
                Timer {
                    id: recordTick
                    interval: 1000
                    repeat: true
                    onTriggered: {
                        if (!veyra.hasSource) { recordControl.countdown = 0; stop(); return }
                        recordControl.countdown -= 1
                        recordPop.restart()
                        if (recordControl.countdown <= 0) {
                            recordControl.countdown = 0
                            recordTick.stop()
                            veyra.startRecording("pro-button")
                        }
                    }
                }
            }
            MiniDrop {
                objectName: "pro-record-resolution"
                title: qsTr("Aufnahme-Auflösung")
                tip: qsTr("Aufnahme-Auflösung (Aufnahmen und Sofortwiederholung)")
                options: root.cityResolutions
                current: String(veyra.preferences.recordHeight || 0)
                onPicked: id => veyra.setPreference("recordHeight", Number(id))
                extra2Title: qsTr("Format")
                extra2Options: root.cityFormats
                extra2Current: veyra.preferences.recordVertical === true ? "v" : "h"
                onPickedExtra2: id => veyra.setPreference("recordVertical", id === "v")
                labelSuffix: veyra.preferences.recordVertical === true ? "9:16" : ""
                toggles: root.frameToggles("frameRecord", true)
                onToggledItem: id => root.frameToggle("frameRecord", true, id)
                // Veyra City: Bildrate für Aufnahmen und Sofortwiederholung im selben Menü.
                extraTitle: qsTr("Bildrate")
                extraOptions: [{ id: "0", label: qsTr("Original") }, { id: "15", label: "15 fps" }, { id: "30", label: "30 fps" },
                               { id: "45", label: "45 fps" }, { id: "60", label: "60 fps" }]
                extraCurrent: String(veyra.preferences.recordFps || 0)
                onPickedExtra: id => veyra.setPreference("recordFps", Number(id))
            }
            OrientToggle { objectName: "pro-orient-record"; key: "recordVertical"; what: qsTr("Aufnahme") }
            FrameToggle { objectName: "pro-frame-record"; key: "frameRecord"; fallback: true; what: qsTr("Aufnahme und Sofortwiederholung") }
            HeadSep { objectName: "pro-sep-record" }
            RowLayout {
                objectName: "pro-replay-control"
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
                // Veyra City: always the small clock icon and the switch, no label;
                // rechts neben der Laengen-Auswahl.
                VIcon { name: "clock"; size: 14; color: veyra.replayEnabled ? Theme.accent : Theme.t2 }
                Text {
                    visible: false
                    text: qsTr("即时回放")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsBody
                }
                VSwitch {
                    objectName: "pro-replay-toggle"
                    checked: veyra.replayEnabled
                    onToggled: checked => veyra.setPreference("replayEnabled", checked)
                }
                HoverHandler { id: replayHover }
                ToolTip.visible: replayHover.hovered
                ToolTip.text: qsTr("Sofortwiederholung: hält die letzten Sekunden bereit")
            }
            // Instant replay (#103): while the buffer is on, the time it holds;
            // a click saves it, as the replay shortcut does.
            VButton {
                id: replayBtn
                objectName: "pro-replay-save"
                visible: veyra.replayEnabled
                readonly property var replay: veyra.replayState || ({})
                readonly property int held: Math.max(0, replay.seconds || 0)
                iconName: "clock"
                // Veyra City: clock and the held time; the rest is in the tooltip.
                readonly property string heldText: Math.floor(held / 60) + ":" + (held % 60 < 10 ? "0" : "") + held % 60
                text: replay.saving ? "…" : heldText
                tip: replay.saving ? qsTr("Wiederholung wird gespeichert …")
                     : qsTr("Wiederholung speichern · letzte %1 (%2)").arg(heldText).arg(veyra.shortcuts.replay || qsTr("keine Taste"))
                enabled: !replay.saving && held > 0
                onClicked: veyra.saveReplay("pro-button")
                KeyBadge { key: veyra.shortcuts.replay || "" }   // [149]
            }
            MiniDrop {
                objectName: "pro-replay-length"
                title: qsTr("回放长度")
                tip: qsTr("回放长度")
                options: [{ id: "15", label: qsTr("15 秒") }, { id: "30", label: qsTr("30 秒") }, { id: "60", label: qsTr("1 分钟") },
                          { id: "120", label: qsTr("2 分钟") }, { id: "300", label: qsTr("5 分钟") }, { id: "600", label: qsTr("10 分钟") }]
                current: String(veyra.replaySeconds)
                onPicked: id => veyra.setPreference("replaySeconds", Number(id))
            }
            HeadSep { objectName: "pro-sep-replay" }
            // Veyra City: GIF aus der Sofortwiederholung. Klick = die letzten Sekunden als GIF speichern;
            // mit "Passend fürs GIF" (Vergleich) wartet der Knopf auf den Anfang des Durchgangs.
            VButton {
                id: gifBtn
                objectName: "pro-gif-save"
                readonly property var gs: veyra.gifState || ({})
                readonly property bool busy: gs.busy === true
                iconName: "film"
                // Mit "Passend fürs GIF" leuchtet der Knopf in der Akzentfarbe: hier klicken.
                primary: root.gifLoopActive && !busy
                text: busy || root.gifLoopWaiting ? "GIF …" : "GIF"
                enabled: veyra.replayEnabled && !busy
                tip: !veyra.replayEnabled ? qsTr("GIF braucht die Sofortwiederholung – bitte einschalten")
                     : busy ? qsTr("GIF wird erstellt …")
                     : root.gifLoopWaiting ? qsTr("Wartet, bis die Linie bei „Vorher“ steht – nochmal klicken = sofort speichern")
                     : root.gifLoopActive ? qsTr("GIF speichern · ein ganzer Durchgang Vorher → Nachher → Vorher (%1 s)").arg(root.gifSeconds)
                     : qsTr("GIF speichern · letzte %1 s").arg(root.gifSeconds)
                onClicked: root.requestGif()
                KeyBadge { key: veyra.shortcuts.gif || "" }   // [149]
            }
            MiniDrop {
                objectName: "pro-gif-settings"
                title: qsTr("GIF-Länge")
                tip: qsTr("GIF-Einstellungen")
                options: [{ id: "3", label: qsTr("%1 s").arg(3) }, { id: "5", label: qsTr("%1 s").arg(5) }, { id: "10", label: qsTr("%1 s").arg(10) }]
                current: String(root.gifSeconds)
                onPicked: id => veyra.setPreference("gifSeconds", Number(id))
                extraTitle: qsTr("Größe")
                extraOptions: [{ id: "360", label: "360p" }, { id: "480", label: "480p" }, { id: "720", label: "720p" }, { id: "1080", label: "1080p" }]
                extraCurrent: String(root.gifHeight)
                onPickedExtra: id => veyra.setPreference("gifHeight", Number(id))
                extra2Title: qsTr("Bildrate")
                extra2Options: [{ id: "5", label: "5 fps" }, { id: "10", label: "10 fps" }, { id: "15", label: "15 fps" },
                                { id: "20", label: "20 fps" }, { id: "25", label: "25 fps" }, { id: "30", label: "30 fps" }]
                extra2Current: String(root.gifFps)
                onPickedExtra2: id => veyra.setPreference("gifFps", Number(id))
                // Veyra City: Hochformat - "Größe" ist dann die kurze Seite (480p -> 480×854).
                extra3Title: qsTr("Format")
                extra3Options: root.cityFormats
                extra3Current: veyra.preferences.gifVertical === true ? "v" : "h"
                onPickedExtra3: id => veyra.setPreference("gifVertical", id === "v")
                labelSuffix: veyra.preferences.gifVertical === true ? "9:16" : ""
                toggles: root.frameToggles("frameGif", false)
                onToggledItem: id => root.frameToggle("frameGif", false, id)
            }
            OrientToggle { objectName: "pro-orient-gif"; key: "gifVertical"; what: "GIF" }
            FrameToggle { objectName: "pro-frame-gif"; key: "frameGif"; fallback: false; what: "GIF" }
            HeadSep { objectName: "pro-sep-gif" }
            RowLayout {
                objectName: "pro-virtual-camera-control"
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
                // Veyra City: always the small camera icon and the switch, no label.
                VIcon { name: "video"; size: 14; color: veyra.virtualCameraEnabled ? Theme.accent : Theme.t2 }
                Text {
                    visible: false
                    text: qsTr("虚拟摄像机")
                    color: veyra.virtualCameraEnabled ? Theme.accent : Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsBody
                }
                VSwitch {
                    objectName: "pro-virtual-camera-toggle"
                    checked: veyra.virtualCameraEnabled
                    onToggled: enabled => veyra.setVirtualCameraEnabled(enabled)
                }
                HoverHandler { id: cameraHover }
                ToolTip.visible: cameraHover.hovered
                ToolTip.text: qsTr("Virtuelle Kamera (z. B. für OBS oder Discord)")
            }
            // Veyra City [154]: Bildrate im Vollbild an/aus (dieselbe Einstellung wie Einstellungen -> Anzeige und F10).
            HeadSep { objectName: "pro-sep-fps" }
            RowLayout {
                objectName: "pro-fullscreen-fps-control"
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
                Item {
                    implicitWidth: fpsLabel.implicitWidth
                    implicitHeight: 18
                    Text {
                        id: fpsLabel
                        anchors.centerIn: parent
                        text: "FPS"
                        color: veyra.preferences.fullscreenFrameStats ? Theme.accent : Theme.t2
                        font.family: Theme.fontUi; font.pixelSize: 11; font.weight: Font.DemiBold
                    }
                    KeyBadge { key: veyra.shortcuts.fullscreenStats || ""; anchors.rightMargin: -14; anchors.topMargin: -9 }
                }
                VSwitch {
                    objectName: "pro-fullscreen-fps-toggle"
                    checked: !!veyra.preferences.fullscreenFrameStats
                    onToggled: on => veyra.setPreference("fullscreenFrameStats", on)
                }
                HoverHandler { id: fpsHover }
                ToolTip.visible: fpsHover.hovered
                ToolTip.text: qsTr("Bildrate im Vollbild anzeigen (SUB, OUT und 1% LOW im Bild)")
            }
            // Veyra City [144]: Kurzanleitung - zeigt nur die Veyra-City-Teile (nicht die Capture-Karte).
            HeadSep { objectName: "pro-sep-tour" }
            Rectangle {
                objectName: "pro-city-tour-head"
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Theme.ctlHeight; implicitHeight: Theme.ctlHeight
                radius: Theme.ctlHeight / 2
                color: headTourHover.hovered ? Theme.accent : "transparent"
                border.width: 1
                border.color: Theme.accent
                Text {
                    anchors.centerIn: parent
                    text: "?"
                    color: headTourHover.hovered ? "white" : Theme.accent
                    font.family: Theme.fontUi; font.pixelSize: 14; font.weight: Font.Bold
                }
                HoverHandler { id: headTourHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.requestCityTour() }
                ToolTip.visible: headTourHover.hovered
                ToolTip.text: qsTr("Kurzanleitung: die Veyra-City-Funktionen erklärt")
            }
        }
    }

    // One geometry contract for this layout and Main's native video HWND.
    // These are available before the first layout pass when a source is opened.
    readonly property bool metersCollapsed: !root.onboardingActive && !!veyra.preferences.proMetersCollapsed
    readonly property real videoColumnWidth: Math.max(1, root.width - root.inspectorWidth - 14 * 2 - 10)
    readonly property real expandedMetersHeight: Math.max(176, stageGrid.implicitHeight + 66)
    readonly property real compactMetersHeight: 56
    readonly property real metersGap: 12
    readonly property real metersHeight: metersCollapsed ? compactMetersHeight : expandedMetersHeight
    readonly property real pictureSpace: root.height - 14 * 2 - root.topChromeInset - head.height - 10 - transport.height
    readonly property bool showMeters: root.onboardingActive || pictureSpace >= metersHeight + metersGap + 80
    readonly property real videoCardHeight: Math.max(transport.height + 1,
        pictureSpace + transport.height - (showMeters ? metersHeight + metersGap : 0))
    readonly property rect videoViewport: Qt.rect(14, 14 + root.topChromeInset + head.height + 10,
        root.videoColumnWidth, root.videoCardHeight - transport.height)

    // --- video + transport bar -------------------------------------------
    Rectangle {
        id: vwrap
        visible: !root.overlay
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.top: head.bottom
        anchors.topMargin: 10
        width: root.videoColumnWidth
        height: root.videoCardHeight
        radius: Theme.rCard
        color: Theme.card
        border.width: Theme.boxBorder
        border.color: Theme.stroke
        clip: true

        // The native video window sits over the top of this; the bar is its foot.
        Item {
            id: videoArea
            objectName: "videoArea"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: parent.height - transport.height
            // Drawing an NR protection region: the native video window lets the
            // pointer through, so this catches the drag; the outline itself is
            // drawn by the bridge on a layered child of the video window.
            MouseArea {
                id: protectionDraw
                objectName: "pro-protection-draw"
                anchors.fill: parent
                enabled: false // Main.qml owns mask input on every page and in fullscreen.
                visible: enabled
                cursorShape: Qt.CrossCursor
                preventStealing: true
                property point start
                // Fractions of the video host, whatever the page layout is.
                function hostFraction(x, y) {
                    const content = protectionDraw.Window.contentItem
                    let host = null
                    for (let i = 0; content && i < content.children.length; ++i)
                        if (content.children[i].objectName === "videoHost") host = content.children[i]
                    const p = protectionDraw.mapToItem(content, x, y)
                    if (!host || host.width <= 0 || host.height <= 0) return Qt.point(x / width, y / height)
                    return Qt.point((p.x - host.x) / host.width, (p.y - host.y) / host.height)
                }
                onPressed: mouse => { start = hostFraction(mouse.x, mouse.y) }
                onPositionChanged: mouse => {
                    const p = hostFraction(mouse.x, mouse.y)
                    veyra.updateProtectionDraw(start.x, start.y, p.x, p.y)
                }
                onReleased: mouse => {
                    const p = hostFraction(mouse.x, mouse.y)
                    veyra.commitProtectionDraw(start.x, start.y, p.x, p.y)
                }
            }
            // 分屏对比: drag the divider (the presenter draws it) across the picture.
            MouseArea {
                objectName: "pro-compare-drag"
                anchors.fill: parent
                enabled: veyra.compareMode === 2 && veyra.protectionDrawShape.length === 0
                visible: enabled
                readonly property real lineAngle: Number(veyra.preferences.compareAngle || 0) % 180
                cursorShape: lineAngle < 30 || lineAngle > 150 ? Qt.SplitHCursor : lineAngle > 60 && lineAngle < 120 ? Qt.SplitVCursor : Qt.SizeAllCursor
                preventStealing: true
                // Veyra City: waagerecht geteilt zaehlt die Hoehe.
                function drag(mouse) {
                    const p = protectionDraw.hostFraction(mouse.x, mouse.y)
                    veyra.setCompareSplitAtPoint(p.x, p.y)
                }
                onPressed: mouse => drag(mouse)
                onPositionChanged: mouse => { if (pressed) drag(mouse) }
            }
            // Veyra City: Hochformat-Rahmen verschieben - im Rahmen drücken und ziehen. Ein Druck außerhalb
            // geht an die Trennlinie des Vergleichs weiter.
            MouseArea {
                objectName: "pro-vertical-frame-drag"
                anchors.fill: parent
                enabled: root.verticalFrameOn && veyra.hasSource && veyra.protectionDrawShape.length === 0
                visible: enabled
                hoverEnabled: true
                preventStealing: true
                property real lastX: 0
                property bool inside: false
                function insideFrame(mouse) {
                    const r = veyra.verticalFrameHostRect()
                    if (!r || r.length < 4) return false
                    const p = protectionDraw.hostFraction(mouse.x, mouse.y)
                    return p.x >= r[0] && p.x <= r[2] && p.y >= r[1] && p.y <= r[3]
                }
                cursorShape: inside || pressed ? Qt.SizeHorCursor : veyra.compareMode === 2 ? Qt.SplitHCursor : Qt.ArrowCursor
                onPositionChanged: mouse => {
                    if (!pressed) { inside = insideFrame(mouse); return }
                    const p = protectionDraw.hostFraction(mouse.x, mouse.y)
                    veyra.moveVerticalFrame(p.x - lastX, false)
                    lastX = p.x
                }
                onPressed: mouse => {
                    if (!insideFrame(mouse)) { mouse.accepted = false; return }
                    lastX = protectionDraw.hostFraction(mouse.x, mouse.y).x
                }
                onReleased: veyra.moveVerticalFrame(0, true)
                onCanceled: veyra.moveVerticalFrame(0, true)
                onDoubleClicked: veyra.centerVerticalFrame()
                onExited: inside = false
            }
            Shortcut {
                sequence: "Escape"
                enabled: root.visible && !root.onboardingActive && (!root.shell || !root.shell.fullscreen) &&
                         veyra.protectionDrawShape.length > 0
                onActivated: veyra.beginProtectionDraw("")
            }
            Text {
                anchors.centerIn: parent
                visible: !veyra.hasSource
                text: veyra.statusText
                color: Theme.t3
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsH3
            }
        }

        // Transport controls; source/output details are in the header.
        Item {
            id: transport
            objectName: "pro-transport"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            readonly property bool compact: width < 520
            height: compact ? 68 : 34
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            // Veyra City: Kapsel hinter der Leiste.
            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: -6; anchors.rightMargin: -6; anchors.topMargin: 1; anchors.bottomMargin: 1
                radius: transport.compact ? 14 : height / 2
                color: Theme.tint(0.045)
                border.width: 1
                border.color: Theme.stroke
            }
            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.rightMargin: transport.compact ? 0 : playbackActions.width + 10
                height: 34
                spacing: 10
                Item {
                    visible: veyra.timelineSeekable && !veyra.liveTimeshift.available
                    implicitWidth: 22; implicitHeight: 28
                    VIcon { anchors.centerIn: parent; name: "skipback"; size: 16; strokeWidth: 2.2; color: prevHover.hovered ? Theme.t1 : Theme.t2 }
                    HoverHandler { id: prevHover; cursorShape: Qt.PointingHandCursor }
                    ToolTip.visible: prevHover.hovered; ToolTip.text: qsTr("上一集"); ToolTip.delay: 350
                    TapHandler { onTapped: veyra.playAdjacentTrack(-1) }
                }
                Rectangle {
                    implicitWidth: 32; implicitHeight: 32
                    radius: 16
                    scale: playHover.hovered ? 1.08 : 1.0
                    Behavior on scale { NumberAnimation { duration: Theme.d(140) } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#A47FD8" }
                        GradientStop { position: 0.5; color: "#E2559C" }
                        GradientStop { position: 1.0; color: "#F39A52" }
                    }
                    VIcon {
                        anchors.centerIn: parent
                        name: (veyra.running && !veyra.paused) ? "pause" : "play"
                        size: 16
                        strokeWidth: 2.4
                        color: "#FFFFFF"
                    }
                    HoverHandler { id: playHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: veyra.togglePlayPause() }
                }
                Ps5StreamStopButton {
                    backend: veyra
                    implicitWidth: 28; implicitHeight: 28
                    onRequestStop: root.requestDialog("ps5-stop")
                }
                Item {
                    visible: veyra.timelineSeekable && !veyra.liveTimeshift.available
                    implicitWidth: 22; implicitHeight: 28
                    VIcon { anchors.centerIn: parent; name: "skipfwd"; size: 16; strokeWidth: 2.2; color: nextHover.hovered ? Theme.t1 : Theme.t2 }
                    HoverHandler { id: nextHover; cursorShape: Qt.PointingHandCursor }
                    ToolTip.visible: nextHover.hovered; ToolTip.text: qsTr("下一集"); ToolTip.delay: 350
                    TapHandler { onTapped: veyra.playAdjacentTrack(1) }
                }
                Text {
                    text: veyra.positionText
                    color: Theme.t1
                    font.family: Theme.fontMono
                    font.pixelSize: 14
                    font.weight: Font.Bold
                }
                Item {
                    id: proSeekArea
                    objectName: "pro-seek"
                    Layout.fillWidth: true
                    implicitHeight: 14
                    Rectangle {
                        id: proSeekRail
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: proSeekMouse.containsMouse || proSeekArea.scrubbing ? 6 : 4
                        Behavior on height { NumberAnimation { duration: Theme.d(140) } }
                        radius: height / 2
                        color: Theme.tint(0.12)
                        // Veyra City: Fortschritt im Verlauf Lavendel - Pink - Orange (ueber die ganze Leiste verteilt).
                        Item {
                            width: parent.width * proSeekArea.frac
                            height: parent.height
                            clip: true
                            Rectangle {
                                width: proSeekRail.width
                                height: parent.height
                                radius: height / 2
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "#A47FD8" }
                                    GradientStop { position: 0.5; color: "#E2559C" }
                                    GradientStop { position: 1.0; color: "#F39A52" }
                                }
                            }
                        }
                    }
                    // Press or drag anywhere on the rail: the picture follows the
                    // pointer (a seek every 120 ms) and lands on release.
                    property bool scrubbing: false
                    property real scrubFrac: 0
                    readonly property real frac: scrubbing ? scrubFrac : Math.max(0, Math.min(1, veyra.progress))
                    Rectangle {
                        readonly property bool big: proSeekMouse.containsMouse || proSeekArea.scrubbing
                        width: big ? 14 : 8; height: width; radius: width / 2
                        Behavior on width { NumberAnimation { duration: Theme.d(140) } }
                        color: "#FFFFFF"
                        border.width: big ? 3 : 0
                        border.color: "#E2559C"
                        anchors.verticalCenter: parent.verticalCenter
                        x: proSeekArea.frac * proSeekArea.width - width / 2
                        visible: veyra.timelineSeekable
                    }
                    Timer {
                        id: proScrubSeek
                        // Restarted on every move, so it fires only once the drag settles
                        // (see CineBar.qml for why overlapping seeks break playback).
                        interval: 250
                        onTriggered: if (proSeekArea.scrubbing) veyra.seekTo(veyra.timelineSeconds(proSeekArea.scrubFrac))
                    }
                    MouseArea {
                        id: proSeekMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: veyra.timelineSeekable
                        cursorShape: Qt.PointingHandCursor
                        preventStealing: true
                        function fracAt(x) { return Math.max(0, Math.min(1, x / Math.max(1, proSeekArea.width))) }
                        onPressed: mouse => { proSeekArea.scrubFrac = fracAt(mouse.x); proSeekArea.scrubbing = true }
                        onPositionChanged: mouse => {
                            if (!proSeekArea.scrubbing) return
                            proSeekArea.scrubFrac = fracAt(mouse.x)
                            proScrubSeek.restart()
                        }
                        onReleased: mouse => {
                            proScrubSeek.stop()
                            const target = veyra.timelineSeconds(fracAt(mouse.x))
                            proSeekArea.scrubbing = false
                            veyra.seekTo(target)
                        }
                        onCanceled: { proScrubSeek.stop(); proSeekArea.scrubbing = false }
                    }
                }
                Text {
                    text: veyra.durationText
                    visible: !veyra.liveTimeshift.available
                    color: Theme.t2
                    font.family: Theme.fontMono
                    font.pixelSize: 14
                    font.weight: Font.Bold
                }
                VButton {
                    objectName: "pro-return-live"
                    visible: veyra.liveTimeshift.available
                    ghost: true
                    text: qsTr("回到直播")
                    onClicked: veyra.returnToLive()
                }
            }
            RowLayout {
                id: playbackActions
                objectName: "pro-transport-actions"
                anchors.right: parent.right
                y: transport.compact ? 34 : 0
                height: 34
                spacing: 10
                PlaybackRateButton { objectName: "pro-playback-rate" }
                Item {
                    objectName: "pro-rotate"
                    implicitWidth: 30; implicitHeight: 30
                    enabled: veyra.hasSource
                    opacity: enabled ? 1 : 0.4
                    VIcon { anchors.centerIn: parent; name: "rotatecw"; size: 19; strokeWidth: 2.2; color: rotHover.hovered ? Theme.t1 : Theme.t2 }
                    HoverHandler { id: rotHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: veyra.rotatePictureClockwise() }
                    ToolTip.visible: rotHover.hovered
                    ToolTip.text: qsTr("顺时针旋转 90°（已旋转 %1°）").arg(veyra.previewRotation)
                    Accessible.role: Accessible.Button
                    Accessible.name: ToolTip.text
                }
                VTag {
                    objectName: "pro-fg-tag"
                    visible: veyra.hasSource
                    kind: veyra.fgEnabled ? "acc" : ""
                    text: veyra.fgEnabled ? veyra.fgMultiplier + "X" : qsTr("补帧关")
                }
                // Subtitle and audio-track menus (field request 2026-10-01), the same menus as the
                // 极简 pill's, beside the fullscreen button.
                component BarButton: Item {
                    id: barBtn
                    property string glyph: ""
                    property string tip: ""
                    property bool highlighted: false
                    signal tapped()
                    implicitWidth: 30; implicitHeight: 30
                    VIcon {
                        anchors.centerIn: parent
                        name: barBtn.glyph
                        size: 19
                        strokeWidth: 2.2
                        color: barBtn.highlighted ? Theme.warn : barHover.hovered ? Theme.t1 : Theme.t2
                    }
                    HoverHandler { id: barHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: barBtn.tapped() }
                    ToolTip.visible: barHover.hovered
                    ToolTip.text: barBtn.tip
                }
                BarButton {
                    id: proCcButton
                    objectName: "pro-subtitles"
                    glyph: "cc"
                    tip: qsTr("字幕与实时翻译")
                    visible: veyra.hasSource
                    onTapped: proCcMenu.openAt(proCcButton, "up")
                }
                BarButton {
                    id: proAudioButton
                    objectName: "pro-audio-tracks"
                    glyph: proAudioMenu.captureSource ? "vol" : "music"
                    tip: proAudioMenu.buttonLabel
                    highlighted: proAudioMenu.monitorOff
                    visible: veyra.hasSource && (!veyra.isCapture || proAudioMenu.captureSource)
                    onTapped: proAudioMenu.openAt(proAudioButton, "up")
                }
                BarButton {
                    id: proPlaylistButton
                    objectName: "pro-playlist"
                    glyph: "list"
                    tip: qsTr("播放列表")
                    enabled: root.playlistActionEnabled
                    Accessible.role: Accessible.Button
                    Accessible.name: tip
                    Accessible.onPressAction: if (enabled) proPlaylistButton.tapped()
                    onTapped: veyra.showPlaylist()
                }
                // Fullscreen, at the picture's bottom-right corner where players put it.
                Item {
                    objectName: "pro-fullscreen"
                    implicitWidth: 30; implicitHeight: 30
                    VIcon { anchors.centerIn: parent; name: "max"; size: 19; strokeWidth: 2.2; color: fullHover.hovered ? Theme.t1 : Theme.t2 }
                    HoverHandler { id: fullHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.requestFullscreen() }
                    ToolTip.visible: fullHover.hovered
                    ToolTip.text: qsTr("全屏（双击画面 / F11）· 全屏后按 %1 打开快速调节").arg("Home")
                }
            }
        }
    }

    // --- meters (at least 176px, three cards; collapsible to a 54px bar) --
    RowLayout {
        id: meters
        objectName: "pro-meters-expanded"
        visible: !root.overlay && root.showMeters && !root.metersCollapsed
        anchors.left: vwrap.left
        anchors.top: vwrap.bottom
        anchors.topMargin: root.metersGap
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        width: vwrap.width
        spacing: 10

        // Card 1: signal chain. Reported values only.
        // A narrow picture column (wide inspector, small window) drops this card
        // first, so the stage timings beside it keep room to read.
        Rectangle {
            id: meter1
            visible: meters.width >= 850
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 192
            // Use pixel widths in the same range as the minimum. A ratio
            // below the minimum is clamped and would squeeze the other cards.
            Layout.preferredWidth: 210
            radius: Theme.rCard
            color: Theme.card
            border.width: Theme.boxBorder
            border.color: Theme.stroke
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    VEyebrow { Layout.fillWidth: true; text: qsTr("信号") }
                    // 刷新显示器状态: Windows HDR, refresh rate and variable refresh are
                    // read on events only (startup, a display or monitor change, the
                    // 可变刷新 switch turned on); this asks the driver again.
                    Item {
                        implicitWidth: 22; implicitHeight: 22
                        VButton {
                            objectName: "pro-display-refresh"
                            anchors.fill: parent
                            visible: !veyra.displayChecking
                            icon: true; ghost: true; iconName: "refresh"; tip: qsTr("刷新显示器状态")
                            onClicked: veyra.recheckDisplay()
                        }
                        VSpinner { anchors.centerIn: parent; visible: veyra.displayChecking }
                    }
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 14
                    rowSpacing: 4
                    Text { text: qsTr("输入"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                    Text {
                        Layout.fillWidth: true
                        text: veyra.sourceSummary.length > 0
                              ? veyra.sourceSummary + " · " + veyra.sourceFps.toFixed(2)
                              : "—"
                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                        horizontalAlignment: Text.AlignRight
                    }
                    Text { text: qsTr("输出"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                    Text {
                        Layout.fillWidth: true
                        text: veyra.outputSummary.length > 0 ? veyra.outputSummary : "—"
                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                        horizontalAlignment: Text.AlignRight
                    }
                    Text { text: qsTr("光流"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                    Text {
                        Layout.fillWidth: true
                        text: veyra.flowBackend.length > 0 ? veyra.flowBackend : qsTr("未执行")
                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                        horizontalAlignment: Text.AlignRight
                    }
                    Text { text: qsTr("色彩"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                    Text {
                        Layout.fillWidth: true
                        text: veyra.colorStatus.length > 0 ? veyra.colorStatus : "—"
                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }
                    // The shown monitor: the video's while playing, otherwise the window's.
                    Text { text: qsTr("系统 HDR"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                    Text {
                        objectName: "pro-display-hdr"
                        Layout.fillWidth: true
                        text: veyra.displayHdr > 0 ? qsTr("开") : veyra.displayHdr === 0 ? qsTr("关") : qsTr("未知")
                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                        horizontalAlignment: Text.AlignRight
                    }
                    Text { text: qsTr("可变刷新"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                    Text {
                        objectName: "pro-display-vrr"
                        Layout.fillWidth: true
                        text: veyra.vrrSummary + (veyra.displayRefreshHz > 0 ? " · " + veyra.displayRefreshHz.toFixed(0) + " Hz" : "")
                        color: veyra.vrrState >= 4 ? Theme.ok : Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }
                    // Network / server playback (#48): buffer, download speed, reconnects.
                    Text { visible: veyra.networkActive; text: qsTr("网络"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                    Text {
                        objectName: "pro-network-summary"
                        visible: veyra.networkActive
                        Layout.fillWidth: true
                        text: veyra.networkSummary
                        color: veyra.networkHolding ? Theme.warn : Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                        horizontalAlignment: Text.AlignRight
                        // The card is narrow: the three figures wrap instead of losing the last one.
                        wrapMode: Text.WordWrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // Card 2: per-stage GPU cost. Only stages the engine actually timed are
        // listed; a stage with no measurement is drawn as unmeasured.
        Rectangle {
            id: meter2
            objectName: "pro-meter-stages"
            readonly property var stageRows: veyra.stageTimings
            // Too narrow for label, bar and value side by side in two columns: the
            // bars and the budget note go, the values stay.
            readonly property bool narrow: width < 380
            clip: true
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 300
            radius: Theme.rCard
            color: Theme.card
            border.width: Theme.boxBorder
            border.color: Theme.stroke
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 5
                RowLayout {
                    Layout.fillWidth: true
                    VEyebrow { text: qsTr("GPU 阶段耗时 · 最近一秒平均"); Layout.fillWidth: true }
                    Text {
                        visible: !meter2.narrow
                        text: qsTr("预算 ") + veyra.stageBudgetMs.toFixed(1) + qsTr(" ms / 源帧")
                        color: Theme.t3
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                    }
                }
                // Compact 1-line signal fallback when narrow window hides the left Signal card.
                RowLayout {
                    visible: !meter1.visible
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: Theme.t3
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        text: (veyra.sourceSummary.length > 0 ? veyra.sourceSummary + " · " + veyra.sourceFps.toFixed(0) + "p" : "—")
                              + (veyra.colorStatus.length > 0 ? " · " + veyra.colorStatus : "")
                              + (veyra.displayRefreshHz > 0 ? " · " + Math.round(veyra.displayRefreshHz) + "Hz" : "")
                    }
                }
                // Switch to one column when two complete translated readings do not fit.
                GridLayout {
                    id: stageGrid
                    objectName: "pro-stage-grid"
                    // The label column fits the longest stage name in the interface
                    // language (52px held two Chinese characters; translations run longer).
                    FontMetrics { id: stageLabelMetrics; font.family: Theme.fontUi; font.pixelSize: Theme.fsSmall }
                    readonly property real stageLabelWidth: {
                        let w = 52
                        for (const r of meter2.stageRows) w = Math.max(w, Math.ceil(stageLabelMetrics.advanceWidth(r.label || "")) + 6)
                        return w
                    }
                    // The value column fits "000.0 ms" and the unmeasured word in the interface
                    // language (a fixed 48px let the English "Not measured" run out of the card).
                    FontMetrics { id: stageValueMetrics; font.family: Theme.fontMono; font.pixelSize: 11 }
                    readonly property real stageValueWidth: Math.min(120, Math.ceil(Math.max(stageValueMetrics.advanceWidth("000.0 ms"), stageValueMetrics.advanceWidth(qsTr("未测量")))) + 2)
                    Layout.fillWidth: true
                    columns: meter2.width - 28 >= 2 * (stageLabelWidth + stageValueWidth + 16) + 16 ? 2 : 1
                    columnSpacing: 16
                    rowSpacing: 6
                    flow: GridLayout.TopToBottom
                    rows: Math.max(1, Math.ceil(meter2.stageRows.length / columns))
                // The model is the row count, not the list: the list is a new array on
                // every snapshot, and a list model rebuilt the rows each time, so every
                // bar restarted from 0 (the 0 / 5.8 / 0 / 5.8 flicker in the field).
                Repeater {
                    model: meter2.stageRows.length
                    delegate: RowLayout {
                        id: stageRow
                        required property int index
                        readonly property var modelData: meter2.stageRows[index] || ({ label: "", ms: 0, fraction: 0, measured: false, color: "transparent" })
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: 8
                        Text {
                            Layout.preferredWidth: stageGrid.stageLabelWidth
                            Layout.minimumWidth: Math.min(stageGrid.stageLabelWidth, Math.max(0, stageRow.width - stageGrid.stageValueWidth - 16))
                            text: modelData.label
                            color: Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsSmall
                            elide: Text.ElideRight
                        }
                        Item {
                            Layout.fillWidth: true
                            visible: !meter2.narrow
                            implicitHeight: 5
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 5
                                radius: 9
                                color: Theme.tint(0.09)
                                Rectangle {
                                    objectName: "stage-bar-fill"
                                    width: root.barsArmed ? Math.round(parent.width * (root.barsSettled ? liveFraction.value : Math.max(0, Math.min(1, modelData.fraction)))) : 0
                                    height: parent.height
                                    radius: 9
                                    color: root.cityStageColors[stageRow.index % root.cityStageColors.length]
                                    VTelemetryValue {
                                        id: liveFraction
                                        targetValue: Math.max(0, Math.min(1, modelData.fraction))
                                        animate: root.barsSettled && stageRow.visible && !Theme.reduced
                                        duration: 800
                                    }
                                    Behavior on width { enabled: stageRow.visible && !root.barsSettled; SequentialAnimation {
                                        PauseAnimation { duration: root.barsSettled ? 0 : Theme.d(120 + stageRow.index * 60) }
                                        NumberAnimation { duration: Theme.d(800); easing.bezierCurve: Theme.springSoft } } }
                                }
                            }
                        }
                        Text {
                            Layout.preferredWidth: stageRow.parent ? stageRow.parent.stageValueWidth : 48
                            Layout.minimumWidth: Math.min(stageGrid.stageValueWidth, stageRow.width * 0.54)
                            elide: Text.ElideRight
                            text: modelData.measured ? modelData.ms.toFixed(1) + " ms" : modelData.sdk ? qsTr("SDK 内部") : qsTr("未测量")
                            HoverHandler { id: stageValueHover }
                            ToolTip.visible: stageValueHover.hovered && (modelData.measured || modelData.sdk === true)
                            // Built only while hovered: modelData is a new map every snapshot.
                            ToolTip.text: !stageValueHover.hovered ? ""
                                : modelData.sdk && !modelData.measured
                                ? qsTr("XeSS 在 SDK 内部生成帧，Veyra 无法单独计时这一步")
                                : modelData.label + " · " + qsTr("平均 ") + modelData.ms.toFixed(2) + " ms · P95 " + (modelData.p95 || 0).toFixed(2) + qsTr(" ms（最近一秒）")
                            color: modelData.measured ? Theme.t1 : Theme.t3
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // Card 3: frame rate and cadence.
        Rectangle {
            id: meter3
            readonly property bool wide: width >= 380
            clip: true
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 230
            radius: Theme.rCard
            color: Theme.card
            border.width: Theme.boxBorder
            border.color: Theme.stroke
            ColumnLayout {
                id: meter3Content
                anchors.fill: parent
                anchors.margins: 12
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            VEyebrow { text: qsTr("帧率与节奏") }
                            Item { Layout.fillWidth: true }
                        }

                        // Three compact columns: submit rate, true DXGI scanout rate, and
                        // true scanout 1% low (never mixed with submission intervals).
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 1
                                Text {
                                    objectName: "fps-submit"
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: veyra.submitFpsKnown ? veyra.submitFps.toFixed(1) : qsTr("未测")
                                    color: veyra.submitFpsKnown ? Theme.t1 : Theme.t3
                                    font.family: Theme.fontMono
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: veyra.submitFpsLabel
                                    color: Theme.t3
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10
                                }
                            }
                            Rectangle { implicitWidth: 1; implicitHeight: 22; color: Theme.stroke2 }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 1
                                HoverHandler { id: scanoutFpsHover }
                                ToolTip.visible: scanoutFpsHover.hovered && veyra.scanoutFpsHint.length > 0
                                ToolTip.text: veyra.scanoutFpsHint
                                Text {
                                    objectName: "fps-scanout"
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: veyra.scanoutFpsKnown ? (veyra.scanoutEstimated ? "≈ " : "") + veyra.scanoutFps.toFixed(1) : "—"
                                    color: veyra.scanoutFpsKnown ? Theme.accent : Theme.t3
                                    font.family: Theme.fontMono
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: qsTr("上屏")
                                    color: Theme.t3
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10
                                }
                            }
                            Rectangle { implicitWidth: 1; implicitHeight: 22; color: Theme.stroke2 }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 1
                                HoverHandler { id: lowFpsHover }
                                ToolTip.visible: lowFpsHover.hovered && veyra.scanoutLowFpsHint.length > 0
                                ToolTip.text: veyra.scanoutLowFpsHint
                                Text {
                                    objectName: "fps-low1"
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: veyra.scanoutLowFpsKnown ? (veyra.scanoutEstimated ? "≈ " : "") + veyra.scanoutLowFps.toFixed(1) : "—"
                                    color: veyra.scanoutLowFpsKnown ? Theme.t1 : Theme.t3
                                    font.family: Theme.fontMono
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: qsTr("1% low")
                                    color: Theme.t3
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10
                                }
                            }
                        }
                        // Frame-time line (design .spark): submit interval over the last
                        // 12 s, the dashed line is the source frame budget.
                        Canvas {
                            id: spark
                            objectName: "fps-sparkline"
                            visible: meter3.wide
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            readonly property var points: veyra.frameTimes
                            onPointsChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            Connections { target: Theme; function onPaletteNameChanged() { spark.requestPaint() } }
                            Connections { target: Theme; function onAccentChanged() { spark.requestPaint() } }
                            onPaint: {
                                const g = getContext("2d"); g.reset()
                                const pts = points || []
                                const budget = veyra.stageBudgetMs
                                if (pts.length < 2) return
                                let lo = budget > 0 ? budget : pts[0], hi = lo
                                for (const v of pts) { lo = Math.min(lo, v); hi = Math.max(hi, v) }
                                const pad = Math.max(0.5, (hi - lo) * 0.2); lo -= pad; hi += pad
                                const y = v => height - 2 - (v - lo) / (hi - lo) * (height - 4)
                                if (budget > 0) {
                                    g.strokeStyle = Theme.tint(0.14); g.lineWidth = 1; g.setLineDash([3, 3])
                                    g.beginPath(); g.moveTo(0, y(budget)); g.lineTo(width, y(budget)); g.stroke(); g.setLineDash([])
                                }
                                const x = i => i / 47 * width + (48 - pts.length) / 47 * width
                                const grad = g.createLinearGradient(0, 0, 0, height)
                                grad.addColorStop(0, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)); grad.addColorStop(1, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0))
                                g.beginPath(); pts.forEach((v, i) => i ? g.lineTo(x(i), y(v)) : g.moveTo(x(i), y(v)))
                                g.lineTo(x(pts.length - 1), height); g.lineTo(x(0), height); g.closePath(); g.fillStyle = grad; g.fill()
                                g.beginPath(); pts.forEach((v, i) => i ? g.lineTo(x(i), y(v)) : g.moveTo(x(i), y(v)))
                                g.strokeStyle = Theme.accent; g.lineWidth = 1.5; g.stroke()
                            }
                        }
                        GridLayout {
                            visible: meter3.wide
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 14
                            rowSpacing: 3
                            Text { text: qsTr("进程内待呈现"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                            Text {
                                Layout.fillWidth: true
                                text: veyra.queuedFramesKnown ? veyra.queuedFrames.toFixed(0) + qsTr(" 帧") : qsTr("未测")
                                color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                horizontalAlignment: Text.AlignRight
                            }
                            Text { text: qsTr("跳过源帧"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                            Text {
                                Layout.fillWidth: true
                                text: String(veyra.skippedFrames)
                                color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                        PerfOrbs { visible: !meter3.wide; size: 44; spacing: 8; onDiagnosticsRequested: root.requestDiagnostics() }
                    }
                    PerfOrbs { visible: meter3.wide; size: 50; Layout.alignment: Qt.AlignVCenter; onDiagnosticsRequested: root.requestDiagnostics() }
                }
                StatusSummary { Layout.fillWidth: true }
            }
            // Veyra City: Leistungsdiagnose direkt von hier starten - oben rechts in der Karte, in der Akzentfarbe.
            VButton {
                objectName: "pro-start-diagnostics"
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 8
                anchors.rightMargin: 10
                z: 2
                text: qsTr("性能诊断")
                primary: true
                implicitHeight: 22
                onClicked: root.requestDiagnostics()
            }
        }
    }

    // Collapsed single-row telemetry bar (54 px): frees ~125-145 px of vertical
    // viewport space while keeping FPS triad, signal/status, and all 3 PerfOrbs.
    Rectangle {
        id: metersCompactBar
        objectName: "pro-meters-compact"
        visible: !root.overlay && root.showMeters && root.metersCollapsed
        anchors.left: vwrap.left
        anchors.top: vwrap.bottom
        anchors.topMargin: root.metersGap
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        width: vwrap.width
        radius: Theme.rCard
        color: Theme.card
        border.width: Theme.boxBorder
        border.color: Theme.stroke
        clip: true

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            anchors.topMargin: 5
            anchors.bottomMargin: 5
            spacing: 10

            // 1. Core FPS triad: submit / true scanout / true 1% low avg.
            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 8
                ColumnLayout {
                    spacing: 0
                    Text {
                        objectName: "pro-compact-fps-submit"
                        text: veyra.submitFpsKnown ? veyra.submitFps.toFixed(1) : qsTr("未测")
                        color: veyra.submitFpsKnown ? Theme.t1 : Theme.t3
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                    }
                    Text {
                        text: veyra.submitFpsLabel
                        color: Theme.t3
                        font.family: Theme.fontUi
                        font.pixelSize: 9
                    }
                }
                Rectangle { implicitWidth: 1; implicitHeight: 22; color: Theme.stroke2 }
                ColumnLayout {
                    spacing: 0
                    HoverHandler { id: compactScanoutHover }
                    ToolTip.visible: compactScanoutHover.hovered && veyra.scanoutFpsHint.length > 0
                    ToolTip.text: veyra.scanoutFpsHint
                    Text {
                        objectName: "pro-compact-fps-scanout"
                        text: veyra.scanoutFpsKnown ? (veyra.scanoutEstimated ? "≈ " : "") + veyra.scanoutFps.toFixed(1) : "—"
                        color: veyra.scanoutFpsKnown ? Theme.accent : Theme.t3
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                    }
                    Text {
                        text: qsTr("上屏")
                        color: Theme.t3
                        font.family: Theme.fontUi
                        font.pixelSize: 9
                    }
                }
                Rectangle { implicitWidth: 1; implicitHeight: 22; color: Theme.stroke2 }
                ColumnLayout {
                    spacing: 0
                    HoverHandler { id: compactLowHover }
                    ToolTip.visible: compactLowHover.hovered && veyra.scanoutLowFpsHint.length > 0
                    ToolTip.text: veyra.scanoutLowFpsHint
                    Text {
                        objectName: "pro-compact-fps-low1"
                        text: veyra.scanoutLowFpsKnown ? (veyra.scanoutEstimated ? "≈ " : "") + veyra.scanoutLowFps.toFixed(1) : "—"
                        color: veyra.scanoutLowFpsKnown ? Theme.t1 : Theme.t3
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                    }
                    Text {
                        text: qsTr("1% low")
                        color: Theme.t3
                        font.family: Theme.fontUi
                        font.pixelSize: 9
                    }
                }
            }

            Rectangle { implicitWidth: 1; implicitHeight: 28; color: Theme.stroke2 }

            // 2. Signal summary + live status light.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        objectName: "pro-compact-signal"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        color: Theme.t2
                        text: {
                            let parts = []
                            if (veyra.sourceSummary.length > 0)
                                parts.push(veyra.sourceSummary + " · " + veyra.sourceFps.toFixed(2))
                            if (veyra.outputSummary.length > 0 && veyra.outputSummary !== veyra.sourceSummary)
                                parts.push("→ " + veyra.outputSummary)
                            if (veyra.colorStatus.length > 0)
                                parts.push(veyra.colorStatus)
                            if (veyra.displayRefreshHz > 0)
                                parts.push((veyra.vrrState >= 4 ? "VRR " : "") + veyra.displayRefreshHz.toFixed(0) + " Hz")
                            return parts.length > 0 ? parts.join(" · ") : "—"
                        }
                    }
                    Item {
                        visible: metersCompactBar.width >= 600
                        implicitWidth: 18; implicitHeight: 18
                        VButton {
                            objectName: "pro-compact-display-refresh"
                            anchors.fill: parent
                            visible: !veyra.displayChecking
                            icon: true; ghost: true; iconName: "refresh"; tip: qsTr("刷新显示器状态")
                            onClicked: veyra.recheckDisplay()
                        }
                        VSpinner { anchors.centerIn: parent; visible: veyra.displayChecking }
                    }
                }
                ProStatusLight {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    maximumLines: 1
                }
            }

            Rectangle {
                visible: metersCompactBar.width >= 520
                implicitWidth: 1; implicitHeight: 28; color: Theme.stroke2
            }

            // 3. All three live performance orbs preserved on the right.
            PerfOrbs {
                objectName: "pro-compact-perf-orbs"
                visible: metersCompactBar.width >= 520
                size: 36
                showLabels: false
                spacing: 8
                Layout.alignment: Qt.AlignVCenter
                onDiagnosticsRequested: root.requestDiagnostics()
            }
        }
    }

    // Center pull-tab straddling the top edge of the bottom telemetry panel
    // (2 px clear below vwrap, never overlapping videoArea / native HWND).
    Rectangle {
        id: metersToggleTab
        objectName: "pro-meters-toggle"
        visible: !root.overlay && root.showMeters && !root.onboardingActive
        z: 6
        anchors.horizontalCenter: vwrap.horizontalCenter
        anchors.top: vwrap.bottom
        anchors.topMargin: 2
        width: 54
        height: 15
        radius: 7.5
        color: metersToggleHover.hovered ? Theme.card3 : Theme.card2
        border.width: 1
        border.color: metersToggleHover.hovered ? Theme.accent : Theme.stroke2
        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
        Behavior on border.color { ColorAnimation { duration: Theme.d(Theme.durFast) } }

        VIcon {
            anchors.centerIn: parent
            name: "down"
            size: 11
            color: metersToggleHover.hovered ? Theme.t1 : Theme.t2
            rotation: root.metersCollapsed ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: Theme.d(180); easing.type: Easing.OutCubic } }
        }
        HoverHandler { id: metersToggleHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            onTapped: veyra.setPreference("proMetersCollapsed", !root.metersCollapsed)
        }
        ToolTip.visible: metersToggleHover.hovered
        ToolTip.delay: 300
        ToolTip.text: root.metersCollapsed ? qsTr("展开监控面板") : qsTr("收起监控面板")
        Accessible.role: Accessible.Button
        Accessible.name: root.metersCollapsed ? qsTr("展开监控面板") : qsTr("收起监控面板")
        Accessible.onPressAction: veyra.setPreference("proMetersCollapsed", !root.metersCollapsed)
    }

    // --- inspector (376px by default, rows 2-3) ----------------------------
    // The panel can be widened by dragging the gap between it and the picture
    // (field request 2026-10-05); the width is remembered, a double click on the
    // gap returns to the design's 376px. It never goes narrower than that, and
    // the picture keeps at least 640px, where the meters under it still read.
    readonly property real inspectorMax: Math.max(376, root.width - 14 * 2 - 10 - 640)
    property real inspectorDrag: -1
    readonly property real inspectorWidth: Math.max(376, Math.min(inspectorMax,
        inspectorDrag >= 0 ? inspectorDrag : Number(veyra.preferences.listInspectorWidth || 376)))
    MouseArea {
        id: inspectorSplit
        objectName: "pro-inspector-split"
        visible: !root.overlay
        x: insp.x - 10
        y: insp.y
        width: 10
        height: insp.height
        cursorShape: Qt.SplitHCursor
        hoverEnabled: true
        preventStealing: true
        property real pressX: 0
        property real pressWidth: 0
        onPressed: mouse => {
            pressX = mapToItem(root, mouse.x, 0).x
            pressWidth = root.inspectorWidth
            root.inspectorDrag = pressWidth
        }
        onPositionChanged: mouse => {
            if (!pressed) return
            root.inspectorDrag = Math.max(376, Math.min(root.inspectorMax, pressWidth - (mapToItem(root, mouse.x, 0).x - pressX)))
        }
        onReleased: {
            const width = Math.round(root.inspectorWidth)
            root.inspectorDrag = -1
            veyra.setPreference("listInspectorWidth", width)
        }
        onCanceled: root.inspectorDrag = -1
        onDoubleClicked: veyra.setPreference("listInspectorWidth", 376)
        // A hairline handle while the pointer is on the gap.
        Rectangle {
            anchors.centerIn: parent
            width: 3
            height: 36
            radius: 1.5
            color: inspectorSplit.pressed ? Theme.accent : Theme.tint(0.28)
            opacity: inspectorSplit.containsMouse || inspectorSplit.pressed ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.d(150) } }
        }
        // Beside the pointer: the attached tip sat at the top of this full-height strip.
        ToolTip {
            visible: inspectorSplit.containsMouse && !inspectorSplit.pressed
            delay: 600
            x: -implicitWidth - 6
            y: inspectorSplit.mouseY + 16
            text: qsTr("拖动调整参数面板宽度 · 双击还原")
        }
    }
    Rectangle {
        id: insp
        objectName: "pro-inspector"
        readonly property bool videoCover: root.overlay
        property real coverRadius: radius
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.top: head.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        width: root.overlay ? 376 : root.inspectorWidth
        radius: Theme.rCard
        color: Theme.card
        border.width: Theme.boxBorder
        border.color: Theme.stroke
        clip: true
        // Quick-adjust: the same panel on the left edge of the fullscreen picture.
        states: State {
            name: "overlay"
            when: root.overlay
            AnchorChanges { target: insp; anchors.right: undefined; anchors.left: root.left; anchors.top: root.top }
            PropertyChanges { target: insp; anchors.leftMargin: 16; anchors.topMargin: 16; anchors.bottomMargin: 16 }
        }
        // A click on the panel's own background is not a click on the picture.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: wheel => wheel.accepted = true }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: root.tab === "color" ? insp.border.width : 0
            anchors.rightMargin: root.tab === "color" ? insp.border.width : 0
            spacing: 0

            // .insp-tabs: five tabs, equal width, 30px, radius 9.
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 8
                spacing: 2
                Repeater {
                    model: [
                        { id: "quality", label: qsTr("画质") },
                        { id: "gta", label: "GTA VI" },
                        { id: "audio", label: qsTr("声音") },
                        { id: "display", label: qsTr("显示") }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitWidth: tabLabel.implicitWidth + 10
                        implicitHeight: Math.max(30, tabLabel.implicitHeight + 8)
                        radius: 9
                        color: root.tab === modelData.id ? Theme.card3
                             : tabHover.hovered ? Theme.tint(0.05) : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                        Text {
                            id: tabLabel
                            width: Math.max(1, parent.width - 6)
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: modelData.label
                            color: root.tab === modelData.id ? Theme.t1 : Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsBody
                            font.weight: Font.Medium
                        }
                        HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.tab = modelData.id }
                    }
                }
            }


            // Body. Each tab shows the controls the engine actually has; where the
            // engine has no control yet, the panel says so instead of offering one
            // that would do nothing.
            // Veyra City: Live-Bildpipeline als senkrechte Leiste links neben den Einstellungen -
            // die Stationen stehen gedreht untereinander (wie Reiter), Klick springt zur Station.
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 2
                Flickable {
                    id: chainStrip
                    objectName: "pro-processing-order"
                    visible: root.tab === "quality"
                    Layout.fillHeight: true
                    Layout.topMargin: 8
                    Layout.leftMargin: 6
                    implicitWidth: 24
                    contentHeight: chainStripCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property bool hasBudget: veyra.chainTotalMsKnown === true && veyra.stageBudgetMs > 0
                    readonly property real headroom: hasBudget ? (veyra.stageBudgetMs - veyra.chainTotalMs) : 0
                    Column {
                        id: chainStripCol
                        width: chainStrip.width
                        spacing: 4
                        // Kopf: Eingang (Aufloesung); beim Drueberfahren Name der Leiste und Reserve.
                        Item {
                            width: 24
                            height: inStripLabel.implicitWidth + 18
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.height; height: 22; radius: 11
                                rotation: 90
                                color: "transparent"
                                border.width: 1
                                border.color: chainStrip.hasBudget ? (chainStrip.headroom < 0 ? Theme.err : chainStrip.headroom < 2.0 ? Theme.warn : Theme.accent) : Theme.stroke
                                Text {
                                    id: inStripLabel
                                    anchors.centerIn: parent
                                    text: veyra.sourceSummary && veyra.sourceSummary.length > 0 ? veyra.sourceSummary : qsTr("输入")
                                    color: Theme.t2
                                    font.family: Theme.fontUi
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                }
                            }
                            HoverHandler { id: chainHeadHover }
                            ToolTip.visible: chainHeadHover.hovered
                            ToolTip.text: qsTr("实时画质管线") + (chainStrip.hasBudget ? " · " + (chainStrip.headroom >= 0 ? qsTr("余量 %1 ms").arg(chainStrip.headroom.toFixed(1)) : qsTr("超预算 %1 ms").arg(Math.abs(chainStrip.headroom).toFixed(1))) : "") + ((veyra.flowBackend || "").length > 0 ? " · " + qsTr("光流：") + veyra.flowBackend : "")
                        }
                        Repeater {
                            model: root.processingOrder(veyra.chain, root.smartSrOrder)
                            delegate: Item {
                                id: stripItem
                                required property var modelData
                                readonly property var nodeTiming: (veyra.nodeTimings || ({}))[String(modelData.id)] || ({})
                                readonly property string msBadge: nodeTiming.state === "measured" ? (" " + Number(nodeTiming.ms).toFixed(1) + "ms") : ""
                                width: 24
                                height: stripLabel.implicitWidth + 18
                                opacity: modelData.enabled ? 1.0 : 0.4
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.height; height: 22; radius: 11
                                    rotation: 90
                                    color: stripHover.hovered ? Theme.tint(0.12) : Theme.card3
                                    border.width: 1
                                    border.color: stripItem.nodeTiming.state === "failed" ? Theme.err : stripHover.hovered ? Theme.accent : Theme.stroke
                                    Text {
                                        id: stripLabel
                                        anchors.centerIn: parent
                                        text: stripItem.modelData.label + stripItem.msBadge
                                        color: Theme.t1
                                        font.family: Theme.fontUi
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                        font.strikeout: !stripItem.modelData.enabled
                                    }
                                }
                                HoverHandler { id: stripHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: root.locateNode(stripItem.modelData) }
                            }
                        }
                    }
                }

                // Veyra City [138]: dieselbe senkrechte Leiste für den Reiter GTA VI - ein Klick springt zum Bereich,
                // der Bereich, in dem man gerade ist, leuchtet. Oben das ?-Symbol für die Einführungs-Tour.
                Flickable {
                    id: gtaStrip
                    objectName: "pro-gta-sections"
                    visible: root.tab === "gta"
                    Layout.fillHeight: true
                    Layout.topMargin: 8
                    Layout.leftMargin: 6
                    implicitWidth: 24
                    contentHeight: gtaStripCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property var sections: [
                        { id: "gta-sec-compare", label: qsTr("Vergleich") },
                        { id: "gta-sec-looks", label: qsTr("Looks") },
                        { id: "gta-sec-hud", label: qsTr("HUD-Schutz") },
                        { id: "gta-sec-wanted", label: qsTr("Fahndung") },
                        { id: "gta-sec-combat", label: qsTr("Kampf-FX") },
                        { id: "gta-sec-drive", label: qsTr("Fahr-Look") },
                        { id: "gta-sec-cinema", label: qsTr("Kino & Foto") }
                    ]
                    property string current: "gta-sec-compare"
                    function sectionItem(name) {
                        const find = item => {
                            if (!item) return null
                            if (item.objectName === name) return item
                            for (let i = 0; i < item.children.length; ++i) { const r = find(item.children[i]); if (r) return r }
                            return null
                        }
                        return find(gtaCol)
                    }
                    // Veyra City [145]: ein Klick klappt den Bereich auch auf, falls er zugeklappt ist.
                    readonly property var folds: ({ "gta-sec-looks": "gtaFold_looks", "gta-sec-hud": "gtaFold_hud",
                                                    "gta-sec-wanted": "gtaFold_wanted", "gta-sec-combat": "gtaFold_combat" })
                    property string pendingJump: ""
                    function jump(name) {
                        const fold = folds[name]
                        if (fold && veyra.preferences[fold] === true) veyra.setPreference(fold, false)
                        current = name
                        pendingJump = name
                        scrollTo(name)
                        gtaJump.restart()   // nach dem Aufklappen ist die Höhe neu - noch einmal hinscrollen
                    }
                    function scrollTo(name) {
                        const it = sectionItem(name)
                        if (!it || !it.visible) return
                        const y = it.mapToItem(body, 0, 0).y - 4
                        inspFlick.contentY = Math.max(0, Math.min(y, Math.max(0, inspFlick.contentHeight - inspFlick.height)))
                        current = name
                    }
                    Timer { id: gtaJump; interval: 80; onTriggered: { gtaStrip.scrollTo(gtaStrip.pendingJump); gtaStrip.pendingJump = "" } }
                    function track() {
                        if (root.tab !== "gta" || gtaJump.running) return
                        let best = sections[0].id
                        for (const s of sections) {
                            const it = sectionItem(s.id)
                            if (it && it.visible && it.mapToItem(body, 0, 0).y <= inspFlick.contentY + 24) best = s.id
                        }
                        current = best
                    }
                    Connections {
                        target: inspFlick
                        function onContentYChanged() { gtaTrack.restart() }
                    }
                    Timer { id: gtaTrack; interval: 60; onTriggered: gtaStrip.track() }
                    Column {
                        id: gtaStripCol
                        width: gtaStrip.width
                        spacing: 4
                        // [149]: das ?-Symbol für die Kurzanleitung sitzt nur noch oben in der Leiste.
                        Repeater {
                            model: gtaStrip.sections
                            delegate: Item {
                                id: gtaStripItem
                                required property var modelData
                                readonly property bool active: gtaStrip.current === modelData.id
                                width: 24
                                height: gtaStripLabel.implicitWidth + 18
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.height; height: 22; radius: 11
                                    rotation: 90
                                    color: gtaStripItem.active ? Qt.tint(Theme.card3, Theme.accentSoft) : gtaStripHover.hovered ? Theme.tint(0.12) : Theme.card3
                                    border.width: 1
                                    border.color: gtaStripItem.active || gtaStripHover.hovered ? Theme.accent : Theme.stroke
                                    Text {
                                        id: gtaStripLabel
                                        anchors.centerIn: parent
                                        text: gtaStripItem.modelData.label
                                        color: gtaStripItem.active ? Theme.t1 : Theme.t2
                                        font.family: Theme.fontUi
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                    }
                                }
                                HoverHandler { id: gtaStripHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: gtaStrip.jump(gtaStripItem.modelData.id) }
                            }
                        }
                    }
                }

                Flickable {
                    id: inspFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.topMargin: 8
                    contentHeight: body.implicitHeight
                    clip: true
                    ScrollBar.vertical: VScrollBar {
                        id: inspectorScroll
                        objectName: "pro-inspector-scrollbar"
                        wide: root.tab === "color" || root.tab === "quality"
                    }

                    ColumnLayout {
                        id: body
                        // CSS thin scrollbars consume 10px on the reference host;
                        // reserve their gutter instead of drawing over the colour card.
                        width: parent.width - 20 - ((root.tab === "quality" || (root.tab === "color" && inspectorScroll.size < 1)) ? inspectorScroll.implicitWidth : 0)
                        x: 10
                        spacing: 6

                        // Veyra City: Bildqualität in Bereiche geteilt - KI-Tools, Bildaufbereitung, Farbe.
                        CitySection { title: qsTr("KI-Tools"); hint: qsTr("Frame-Generation, Super-Resolution, Bildverbesserung"); first: true; foldable: false; visible: root.tab === "quality" }

                        // --- 补帧 -------------------------------------------------
                        // pages-pro.js fg tab: one 补帧 card with its switch ("始终在所有
                        // 画质效果之后"), the optical-flow and presentation groups nested
                        // as sub-panels. Backend choices share the node editor's
                        // bridge contract; FSR 4 requests never silently become 3.1.
                        ColumnLayout {
                            id: fgCol
                            Layout.fillWidth: true
                            spacing: 6
                            visible: root.tab === "quality"   // Veyra City: unter Bildqualität
                            objectName: "list-fg-group"

                            VAccordion {
                                id: fgCard
                                objectName: "list-fg-card"
                                readonly property var backendOption: veyra.fgBackendChoices.find(o => o.id === veyra.fgBackendName)
                                instantExpansion: root.onboardingActive
                                Layout.fillWidth: true
                                glyph: "layers"
                                hue: "#3DDC84"
                                title: qsTr("AI 补帧")
                                summary: !switchAvailable ? Support.reason(veyra, "frame-generation") :
                                         qsTr("始终在所有画质效果之后") + (veyra.fgEnabled
                                         ? " · " + veyra.fgMultiplier + "X " + Support.fgBackendShortLabel(backendOption)
                                         : qsTr(" · 已关闭"))
                                switchObjectName: "list-fg-enabled"
                                switchAvailable: veyra.fgEnabled || Support.available(veyra, "frame-generation")
                                headerActions: Row {
                                    spacing: 4
                                    VTag {
                                        visible: (veyra.fgEffectiveBadge || "").length > 0
                                        text: veyra.fgEffectiveBadge || ""
                                        kind: "warn"
                                    }
                                    VTag {
                                        visible: veyra.running === true && veyra.applying !== true && veyra.fgEnabled === true && veyra.fgActive === false
                                        text: qsTr("未生效")
                                        kind: "warn"
                                    }
                                }
                                on: veyra.fgEnabled
                                onToggled: on => veyra.fgEnabled = on
                                open: true   // Veyra City: Frame-Generation startet aufgeklappt

                                VRow {
                                    label: qsTr("补帧方式")
                                    hint: veyra.fgProviderText
                                    VSelect {
                                        id: fgBackendSelect
                                        objectName: "list-fg-backend"
                                        options: veyra.fgBackendChoices
                                        value: (fgCard.backendOption || options[0] || {}).label || ""
                                        displayValue: Support.fgBackendShortLabel(selectedOption) || value
                                        onPicked: id => veyra.fgBackendName = id
                                    }
                                }
                                AnrDownloadRow {}
                                VRow {
                                    label: qsTr("补帧运动来源")
                                    visible: veyra.fgBackendName !== "vfg"
                                    hint: veyra.amdFlowObjectForcesMotion ? qsTr("AMD 前景稳流已选用光流") :
                                        qsTr("XeSS 默认零运动；FSR 仍有自身的光流计算")
                                    VSeg {
                                        objectName: "list-fg-motion"
                                        enabled: !veyra.amdFlowObjectForcesMotion
                                        options: [{id:"0",label:qsTr("零运动")},{id:"1",label:qsTr("光流")}]
                                        current: String(veyra.fgMotionSource)
                                        onPicked: id => veyra.fgMotionSource = Number(id)
                                    }
                                }
                                VRow {
                                    label: qsTr("倍率")
                                    // 档位与作者原版一致（只有数字档）；自动选择由下方独立开关控制。
                                    hint: veyra.fgDisplayHint.length > 0 ? veyra.fgDisplayHint : veyra.fgMaxMultiplier + qsTr("X 为上限")
                                    hintColor: veyra.fgDisplayHint.length > 0 ? Theme.warn : Theme.t3
                                    VSeg {
                                        visible: veyra.fgBackendName !== "vfg"
                                        options: veyra.fgMultiplierChoices
                                        current: String(veyra.fgMultiplier)
                                        onPicked: id => veyra.fgMultiplier = parseInt(id)
                                    }
                                    VSelect {
                                        objectName: "list-vfg-multiplier"
                                        visible: veyra.fgBackendName === "vfg"
                                        options: veyra.fgMultiplierChoices
                                        value: String(veyra.fgMultiplier) + "X"
                                        onPicked: id => veyra.fgMultiplier = Number(id)
                                    }
                                }
                                VRow {
                                    label: qsTr("性能优化版")
                                    visible: veyra.fgBackendName === "vfg"
                                    enabled: !veyra.vfgPerfOptimizedLocked && veyra.vfgPerfOptimizedAvailable
                                    opacity: enabled ? 1 : 0.72
                                    hint: veyra.vfgPerfOptimizedLocked
                                        ? qsTr("AMD 显卡固定使用性能优化版（DirectML + HLSL 缓存引擎），不支持关闭")
                                        : !veyra.vfgPerfOptimizedAvailable
                                            ? qsTr("未检测到 DirectML / ONNX Runtime 运行组件，当前自动回退原版 CUDA VFG")
                                            : veyra.vfgPerfOptimized
                                                ? qsTr("默认开启 · 高/中档使用 DirectML + HLSL 缓存引擎（3X 及以上大幅提速、免补丁调节光流分辨率）；关闭可回到原版 CUDA VFG")
                                                : qsTr("已关闭 · 当前使用原版 NVIDIA CUDA VFG；开启后高/中档将改用 DirectML + HLSL 缓存引擎提速")
                                    VSwitch {
                                        objectName: "list-vfg-perf-optimized"
                                        checked: veyra.vfgPerfOptimized
                                        enabled: !veyra.vfgPerfOptimizedLocked && veyra.vfgPerfOptimizedAvailable
                                        onToggled: checked => veyra.vfgPerfOptimized = checked
                                    }
                                }
                                VRow {
                                    label: qsTr("DLSS 性能模式")
                                    visible: veyra.fgBackendName === "dlss"
                                    enabled: veyra.dlssgLiteAvailable
                                    opacity: enabled ? 1 : 0.5
                                    hint: veyra.dlssgLiteHint
                                    VSwitch {
                                        objectName: "list-dlssg-lite"
                                        checked: veyra.dlssgLite
                                        onToggled: checked => veyra.dlssgLite = checked
                                    }
                                }
                                VRow {
                                    label: qsTr("VFG 补帧画质")
                                    visible: veyra.fgBackendName === "vfg"
                                    hint: veyra.vfgPerfOptimizedLocked
                                        ? qsTr("AMD 显卡当前支持 VFG 高档与中档（DirectML + HLSL 性能优化版）")
                                        : qsTr("高：边缘最稳（30→60 推荐）· 混合：关键帧高画质、过渡帧省性能（3X/4X 推荐）· 中 / 低：显卡吃紧时用")
                                    VSelect {
                                        objectName: "list-vfg-quality"
                                        options: veyra.vfgQualityChoices
                                        value: {
                                            const cur = String(veyra.vfgQuality)
                                            const hit = options.find(o => o.id === cur)
                                            return hit ? hit.label : (options[0] ? options[0].label : "")
                                        }
                                        onPicked: id => veyra.vfgQuality = Number(id)
                                    }
                                }
                                Rectangle {
                                    objectName: "list-vfg-ada-lock-banner"
                                    visible: veyra.fgBackendName === "vfg" && !!veyra.vfgAdaMediumLocked
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    Layout.bottomMargin: 4
                                    implicitHeight: listVfgAdaLockCol.implicitHeight + 16
                                    radius: Theme.rCtl
                                    color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, Theme.light ? 0.13 : 0.14)
                                    border.width: 1
                                    border.color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, Theme.light ? 0.40 : 0.42)
                                    ColumnLayout {
                                        id: listVfgAdaLockCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 4
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            VIcon { name: "alert"; size: 13; color: Theme.warn }
                                            Text {
                                                Layout.fillWidth: true
                                                text: qsTr("已记录 VFG 中档显存故障锁")
                                                color: Theme.warn
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fsBody
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }
                                            VButton {
                                                objectName: "list-vfg-ada-clear-lock"
                                                text: qsTr("清除锁低记录")
                                                ghost: true
                                                onClicked: if (veyra.clearVfgAdaMediumLock) veyra.clearVfgAdaMediumLock()
                                            }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: qsTr("此前检测到当前显卡和驱动运行 VFG 中档时触发 CUDA 显存访问错误，已自动避开中档（保留高档或改用低档）。更新驱动或重启显卡设备后可清除记录重试。")
                                            color: Theme.t2
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fsSmall
                                        }
                                    }
                                }
                                Rectangle {
                                    objectName: "list-vfg-ada-caution-banner"
                                    visible: veyra.fgBackendName === "vfg" && !!veyra.isAdaGpu && !veyra.vfgAdaMediumLocked && ((veyra.vfgQuality === 1 && !(veyra.vfgPerfOptimized && veyra.vfgPerfOptimizedAvailable)) || veyra.vfgQuality === 3 || veyra.vfgQuality === 5)
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    Layout.bottomMargin: 4
                                    implicitHeight: listVfgAdaCautionCol.implicitHeight + 16
                                    radius: Theme.rCtl
                                    color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, Theme.light ? 0.10 : 0.11)
                                    border.width: 1
                                    border.color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, Theme.light ? 0.32 : 0.34)
                                    ColumnLayout {
                                        id: listVfgAdaCautionCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 3
                                        RowLayout {
                                            spacing: 6
                                            VIcon { name: "info"; size: 13; color: Theme.warn }
                                            Text {
                                                text: qsTr("RTX 40（Ada）VFG 中档兼容提示")
                                                color: Theme.warn
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fsBody
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: qsTr("NVIDIA VFG SDK 1.3.0 的中档模型在部分 RTX 40 冷启动驱动状态下可能触发 CUDA 700 显存故障。建议优先选用「高」「高+低」或「低」档；若中档异常，可在设备管理器重启显卡设备或重启 Veyra 后改用高/低档。")
                                            color: Theme.t2
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fsSmall
                                        }
                                    }
                                }
                                Rectangle {
                                    objectName: "list-fg-effective-banner"
                                    visible: (veyra.fgEffectiveBadge || "").length > 0
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    Layout.bottomMargin: 4
                                    implicitHeight: fgEffCol.implicitHeight + 16
                                    radius: Theme.rCtl
                                    color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, Theme.light ? 0.13 : 0.14)
                                    border.width: 1
                                    border.color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, Theme.light ? 0.40 : 0.42)
                                    ColumnLayout {
                                        id: fgEffCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 3
                                        RowLayout {
                                            spacing: 6
                                            VIcon { name: "alert"; size: 13; color: Theme.warn }
                                            Text {
                                                text: veyra.fgEffectiveBadge || ""
                                                color: Theme.warn
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fsBody
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: veyra.fgEffectiveDetail || ""
                                            color: Theme.t2
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fsSmall
                                        }
                                    }
                                }
                                VRow {
                                    label: qsTr("VFG 渲染分辨率")
                                    visible: veyra.fgBackendName === "vfg" && (veyra.vfgQuality === 1 || veyra.vfgQuality === 3 || veyra.vfgQuality === 5)
                                    hint: qsTr("提高「中」档内部运动计算分辨率（默认 540p）：720p/864p 可显著消除树叶与文字模糊且低占用；1080p 适合慢镜头，极快镜头下可能缩小运动捕捉范围（支持 RTX 30 / 40 / 50 与 AMD 显卡）")
                                    VSelect {
                                        objectName: "list-vfg-flow-resolution"
                                        options: [
                                            {id:"540", label:qsTr("540p（默认）")},
                                            {id:"720", label:qsTr("720p（高清节能）")},
                                            {id:"864", label:qsTr("864p（推荐甜点）")},
                                            {id:"1080", label:qsTr("1080p（极致清晰）")}
                                        ]
                                        value: {
                                            const cur = String(veyra.vfgFlowResolution)
                                            const hit = options.find(o => o.id === cur)
                                            return hit ? hit.label : options[0].label
                                        }
                                        onPicked: id => veyra.vfgFlowResolution = Number(id)
                                    }
                                }
                                VRow {
                                    label: qsTr("VFG 渲染分辨率")
                                    visible: veyra.fgBackendName === "vfg" && veyra.vfgQuality === 2
                                    readonly property bool nativeDmlScale: veyra.vfgPerfOptimized && veyra.vfgPerfOptimizedAvailable
                                    hint: nativeDmlScale
                                        ? qsTr("调节「高」档内部光流短边（性能优化版原生支持，无需修改二进制）：540p 为原画质默认；480p/384p 可显著降低显卡负载")
                                        : qsTr("实验选项：降低「高」档内部光流短边以节省显卡占用（默认 540p 原画质；如发现果冻或鬼影请切回 540p 默认）")
                                    VSelect {
                                        objectName: "list-vfg-high-flow-resolution"
                                        options: parent.nativeDmlScale ? [
                                            {id:"540", label:qsTr("540p（默认）")},
                                            {id:"480", label:qsTr("480p（节能推荐）")},
                                            {id:"448", label:qsTr("448p（省显卡）")},
                                            {id:"416", label:qsTr("416p（轻载）")},
                                            {id:"384", label:qsTr("384p（极速）")}
                                        ] : [
                                            {id:"540", label:qsTr("540p（默认）")},
                                            {id:"480", label:qsTr("480p（节能 · 实验）")},
                                            {id:"448", label:qsTr("448p（省显卡 · 实验）")}
                                        ]
                                        value: {
                                            const cur = String(veyra.vfgHighFlowResolution)
                                            const hit = options.find(o => o.id === cur)
                                            return hit ? hit.label : options[0].label
                                        }
                                        onPicked: id => veyra.vfgHighFlowResolution = Number(id)
                                    }
                                }
                                VRow {
                                    objectName: "list-fg-smooth"
                                    visible: veyra.fgEnabled && veyra.fgBackendName === "vfg"
                                    label: qsTr("补帧丝滑")
                                    hint: qsTr("默认关闭。与「60→30（智能兼容）」去重绑定，开启后自动切换；仅采集卡 2X 补帧生效：游戏自身掉帧导致帧对拉长时临时补 3X 让画面均匀，代价是约增加 16.7 ms 延迟，拉长帧对会多生成一帧。")
                                    VSwitch {
                                        objectName: "list-fg-smooth-switch"
                                        checked: veyra.fgSmooth === true
                                        onToggled: v => { veyra.fgSmooth = v }
                                    }
                                }
                                VRow {
                                    visible: veyra.fgEnabled
                                    enabled: veyra.fgBackendName !== "xess"
                                    opacity: enabled ? 1 : 0.45
                                    label: qsTr("画面边缘修补")
                                    hint: qsTr("默认关闭 · 高速移动时修补画面四周刚进出画面的内容（重影、错位块），纯 VFG 下采用超轻边缘算法不占光流引擎。XeSS 补帧不支持。")
                                    VSwitch {
                                        objectName: "list-fg-border-guard"
                                        checked: veyra.edgeRepair
                                        onToggled: checked => veyra.edgeRepair = checked
                                    }
                                }
                                VSubGroup {
                                    id: fgFlowGroup
                                    objectName: "list-fg-flow-group"
                                    instantExpansion: root.onboardingActive
                                    Layout.fillWidth: true
                                    Layout.topMargin: 6
                                    label: qsTr("运动追踪（光流）与边缘保护")
                                    count: veyra.opticalFlowChoice === 1 ? 7 : 4
                                    expanded: true
                                    VRow {
                                        label: qsTr("光流算法")
                                        hint: qsTr("补帧与画质增强共用 · 每帧只算一次")
                                        VSelect {
                                            objectName: "list-flow-choice"
                                            options: [Support.option(veyra,"0","NVIDIA NVOF","flow0"),Support.option(veyra,"1","AMD FidelityFX","flow1")]
                                            value: options[veyra.opticalFlowChoice]?.label ?? (veyra.opticalFlowChoice === 2 ? qsTr("GPU DIS 已移除，请重选") : qsTr("未知配置"))
                                            onPicked: id => veyra.setOpticalFlowChoice(Number(id))
                                        }
                                    }
                                    VRow {
                                        label: qsTr("人物边缘防重影（边缘神盾）")
                                        hint: qsTr("减少 DLSS / FSR / ANR 及光流模式 XeSS 补帧时的人物边缘撕裂与果冻感（VFG 无需开启）")
                                        VSwitch {
                                            objectName: "list-edge-aegis"
                                            checked: veyra.edgeAegis
                                            onToggled: checked => veyra.edgeAegis = checked
                                        }
                                    }
                                    VRow {
                                        label: qsTr("AMD 光流省性能档")
                                        hint: qsTr("降低动态计算分辨率（约省 50% 光流耗时），4K 仅开画质增强或显卡吃紧时开可明显减掉帧")
                                        visible: veyra.opticalFlowChoice === 1
                                        VSwitch {
                                            objectName: "list-amd-half"
                                            checked: veyra.amdFlowHalf
                                            onToggled: checked => veyra.amdFlowHalf = checked
                                        }
                                    }
                                    VRow {
                                        label: qsTr("建筑/周期纹理稳流")
                                        hint: qsTr("多尺度金字塔仿射平面 + 48px 平滑滤波与 1/4 分辨率 XeSS 运动场，免着色器编译等待，推荐用于第三人称人物头肩与围栏/玻璃幕墙等重复纹理")
                                        visible: veyra.opticalFlowChoice === 1
                                        VSwitch {
                                            objectName: "list-amd-flow-pyramid"
                                            checked: veyra.amdFlowPyramid
                                            onToggled: checked => veyra.amdFlowPyramid = checked
                                        }
                                    }
                                    VRow {
                                        label: qsTr("AMD 前景稳流")
                                        hint: qsTr("在平滑稳流基础上叠加前景轮廓分割与深度分离（object-8），进一步压低背景拖影；首次启用需编译前景着色器，编译期间自动以平滑稳流过渡")
                                        visible: veyra.opticalFlowChoice === 1
                                        VSwitch {
                                            objectName: "list-amd-flow-object"
                                            checked: veyra.amdFlowObject
                                            onToggled: checked => veyra.amdFlowObject = checked
                                        }
                                    }
                                    VRow {
                                        label: qsTr("运动估算质量")
                                        VSeg {
                                            objectName: "list-flow-quality"
                                            options: [{ id: "0", label: qsTr("性能") }, { id: "1", label: qsTr("平衡") }, { id: "2", label: qsTr("质量") }]
                                            current: String(veyra.flowQuality)
                                            onPicked: id => veyra.flowQuality = Number(id)
                                        }
                                    }
                                    DedupModeRow { id: dedupRow; backend: veyra; namePrefix: "list" }
                                }
                                NvidiaLowLatencyEditor { namePrefix: "list" }
                                VRow {
                                    visible: !veyra.nvidiaLowLatencyAvailable
                                    label: qsTr("低延迟队列")
                                    // XeSS owns Present for its generated frames, so the
                                    // presenter turns the queue off (VideoPresenter.cpp).
                                    hint: veyra.presentationOwned ? qsTr("XeSS 自行调度呈现，此项当前不生效，选择会保留") : qsTr("减少处理排队")
                                    VSwitch {
                                        objectName: "list-low-queue"
                                        checked: veyra.fgLowQueue
                                        onToggled: checked => veyra.fgLowQueue = checked
                                    }
                                }
                                // Veyra City: Frame-Generation-Schutz gehört in die Frame-Generation-Karte.
                                HudProtectControl {
                                    objectName: "list-hud-protect"
                                    namePrefix: "list"
                                    expanded: veyra.hudAllEffects || veyra.hudLock || veyra.hudProtect > 0
                                              || veyra.subtitleHold === true || veyra.fgAntiFlicker === true
                                }
                            }
                        }

                        // --- 画质 -------------------------------------------------
                        ColumnLayout {
                            id: qualityCol
                            Layout.fillWidth: true
                            spacing: 6
                            visible: root.tab === "quality"

                            // The design builds the inspector from accordion cards, not
                            // flat rows: an icon, a title, a live summary line, a switch
                            // and a chevron, with nested groups inside.
                            VAccordion {
                                id: srCard
                                objectName: "list-sr"
                                Layout.fillWidth: true
                                glyph: "sparkles"
                                hue: "#4F7BFF"
                                title: qsTr("AI 超分辨率")
                                switchAvailable: Support.available(veyra, "sr")
                                headerActions: VTag {
                                    visible: veyra.running === true && veyra.applying !== true && veyra.srEnabled === true && veyra.srActive === false
                                    text: veyra.srUnscaled4kNotice === true ? qsTr("当前源已是 4K，未放大") : qsTr("直通未生效")
                                    kind: "warn"
                                }
                                summary: !switchAvailable ? Support.reason(veyra, "sr") : (veyra.srEnabled ? (veyra.srBackendChoices?.find(o => o.id === veyra.srAlgorithmOf(veyra.videoSrQuality))?.label || qsTr("RTX 视频超分")) : qsTr("已关闭"))
                                         + " · " + veyra.srTargetLabel
                                         + (supersampleShown ? "→" + (veyra.srOutput === 1 ? qsTr("片源尺寸") : ["", "", "2K", "4K", "5K", "6K", "7K"][veyra.srOutput]) : "")
                                         + (dualShown ? "→" + (veyra.srPrescale >= 150 ? (veyra.srPrescale - 100) + "%" : ["", "720p", "900p", "1080p", "1440p"][veyra.srPrescale]) + "→" + ["", "2K", "4K", "8K", "5K", "6K", "7K"][veyra.dualSrTargetIndex] : "")
                                         + (rtxVideoSr ? " · " + veyra.srQualityLabel(veyra.videoSrQuality, false) + (dualShown ? " / " + secondLabel : "")
                                            : dualShown ? " · " + qsTr("第二次 %1").arg(secondLabel) : "")
                                // Base target, then the supersample shrink (RTX Video SR), or the double SR
                                // reduction and second target while double SR is on (any algorithm), then the
                                // tier and the second algorithm. Each kept value is hidden while its mode is off.
                                readonly property bool rtxVideoSr: veyra.srAlgorithmOf(veyra.videoSrQuality).startsWith("rtx")
                                readonly property bool deblur: veyra.srAlgorithmOf(veyra.videoSrQuality) === "rtx-db"
                                readonly property bool supersampleShown: !deblur && !veyra.dualSrEnabled && veyra.srOutput > 0 && rtxVideoSr
                                readonly property bool dualShown: !deblur && veyra.dualSrEnabled && veyra.srPrescale > 0
                                    && veyra.srAlgorithmOf(veyra.dualSrQuality) !== "rtx-db"
                                // "高码率 超高" for an RTX family, the algorithm name for DLSS SR / FSR.
                                readonly property string secondLabel: veyra.srQualityLabel(veyra.dualSrQuality, true)
                                    || veyra.srBackendChoices?.find(o => o.id === veyra.srAlgorithmOf(veyra.dualSrQuality))?.label || ""
                                on: veyra.srEnabled
                                open: false   // Veyra City: start collapsed
                                onToggled: on => veyra.srEnabled = on

                                VRow {
                                    label: qsTr("超分算法")
                                    VSelect {
                                        objectName: "list-sr-backend"
                                        implicitWidth: 210 // the RTX Video SR family names need more than the default 150
                                        options: veyra.srBackendChoices || []
                                        value: options.find(o => o.id === veyra.srAlgorithmOf(veyra.videoSrQuality))?.label || ""
                                        // Switching between RTX families keeps the tier.
                                        onPicked: id => veyra.videoSrQuality = veyra.srQualityFor(id, veyra.srTierOf(veyra.videoSrQuality))
                                    }
                                }
                                VRow {
                                    label: qsTr("DLSS 模型")
                                    hint: qsTr("K 保留原有模型；M、L 为 DLSS 4.5。L 针对较低输入分辨率，实际画质与耗时取决于片源。")
                                    // Also the model of a DLSS SR second pass under double SR.
                                    visible: veyra.videoSrQuality === 0 || (srCard.dualShown && veyra.dualSrQuality === 0)
                                    enabled: Support.available(veyra, "sr0")
                                    VSelect {
                                        objectName: "list-dlss-sr-model"
                                        options: veyra.dlssSrModelChoices || []
                                        value: options.find(o => o.id === String(veyra.dlssSrModel))?.label || ""
                                        onPicked: id => veyra.dlssSrModel = Number(id)
                                    }
                                }
                                SrStageEditor { Layout.fillWidth: true; namePrefix: "list" }


                            }


                            // .stage: one NR card, its layers inside (pages-pro.js nrStage):
                            // "N 层依次处理 · 每层参数独立", a bar per layer lit when it
                            // runs, the add button at the bottom of the stage.
                            VAccordion {
                                id: nrStage
                                objectName: "list-nr-stage"
                                Layout.fillWidth: true
                                glyph: "wand"
                                hue: Theme.accent
                                title: qsTr("AI 画质增强（NR）")
                                summary: veyra.nrLayers.length > 0 ? veyra.nrLayers.length + qsTr(" 层依次处理 · 每层参数独立") : qsTr("未添加 NR 层")
                                // Master switch (field request 2026-10-02): every layer off
                                // at once; on again brings back the layers that were on.
                                enabledSwitch: veyra.nrLayers.length > 0
                                switchAvailable: Support.available(veyra, "nr")
                                switchObjectName: "list-nr-master"
                                on: veyra.nrAnyEnabled
                                bypassed: veyra.nrLayers.length > 0 && !veyra.nrAnyEnabled
                                onToggled: on => veyra.setAllNrEnabled(on)
                                open: false   // Veyra City: start collapsed
                                headerActions: [
                                    VTag {
                                        visible: veyra.running === true && veyra.applying !== true && veyra.nrAnyEnabled === true && veyra.nrActive === false
                                        text: qsTr("未生效")
                                        kind: "warn"
                                    },
                                    VTag { text: qsTr("Exp."); kind: "exp" },   // Veyra City: kurz, damit der Titel Platz hat
                                    Row {
                                        objectName: "list-nr-count"
                                        spacing: 3
                                        Repeater {
                                            model: veyra.nrLayers
                                            delegate: Rectangle {
                                                required property var modelData
                                                width: 14; height: 4; radius: 3
                                                color: modelData.enabled ? Theme.accent : Theme.tint(0.18)
                                                Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                                            }
                                        }
                                    }
                                ]
                                // AMD NR's first start on an RX 7000 translates every GPU
                                // kernel (minutes on a GPU the shipped cache does not cover).
                                // After a few seconds of waiting, say so, count the wait and
                                // offer to go on without NR; a warm start never shows it.
                                Rectangle {
                                    id: nrWarmup
                                    objectName: "list-nr-warmup"
                                    readonly property bool amdNrOn: veyra.nrLayers.some(l => l.enabled && l.runtime === 4)
                                    readonly property bool active: amdNrOn && (veyra.nrPreparing === true || veyra.captureEnhancementLoading === true)
                                    property int seconds: 0
                                    onActiveChanged: seconds = 0
                                    Timer { interval: 1000; repeat: true; running: nrWarmup.active; onTriggered: nrWarmup.seconds++ }
                                    visible: active && seconds >= 3
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    implicitHeight: warmupCol.implicitHeight + 20
                                    radius: 10
                                    color: Theme.accentSoft
                                    border.width: 1
                                    border.color: Theme.accentGlow
                                    ColumnLayout {
                                        id: warmupCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 10
                                        spacing: 6
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            VSpinner {}
                                            Text {
                                                Layout.fillWidth: true
                                                text: qsTr("正在准备 AMD NR · 已等待 %1").arg(veyra.formatTime(nrWarmup.seconds))
                                                color: Theme.t1
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fsSmall
                                                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                                                elide: Text.ElideRight
                                            }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: qsTr("首次使用可能要为这张显卡编译 GPU 内核，需要几分钟；完成后自动应用，之后启动约 1 秒。期间显示未应用 NR 的画面。")
                                            color: Theme.t2
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fsSmall
                                            wrapMode: Text.WordWrap
                                        }
                                        VButton {
                                            objectName: "list-nr-warmup-off"
                                            text: qsTr("暂不使用 NR")
                                            ghost: true
                                            onClicked: veyra.setAllNrEnabled(false)
                                        }
                                    }
                                }
                                Repeater {
                                    // Numeric count preserves delegates during slider edits.
                                    model: veyra.nrLayers.length
                                    delegate: NrLayerCard {
                                        id: layerCard
                                        required property int index
                                        Layout.topMargin: 4
                                        layerData: veyra.nrLayers[index]
                                        layerNumber: index + 1
                                        layerCount: veyra.nrLayers.length
                                        nrFirst: veyra.lowLatency
                                        onEdited: (nodeIndex,key,amount) => veyra.setNrLayerParameter(nodeIndex,key,amount)
                                        onEnabledEdited: (nodeIndex,enabled) => veyra.setEffectEnabled(nodeIndex,enabled)
                                        onDuplicateRequested: nodeIndex => { root.markPop(layerNumber + 1); root.selectedEffect = veyra.duplicateNrLayer(nodeIndex) }
                                        onRemoveRequested: nodeIndex => {
                                            if (layerCard.layerData.stackRequired) veyra.removeEffect(nodeIndex)
                                            else root.confirmRemoveLayer(layerCard,
                                                () => layerCard.bye(() => veyra.removeEffect(nodeIndex)))
                                        }
                                        onResetRequested: nodeIndex => destroyConfirm.askReset(layerCard.title, () => veyra.resetNrLayer(nodeIndex))
                                        onOrderEdited: enabled => veyra.lowLatency = enabled
                                    }
                                }

                                // .addlayer: dashed, inside the stage; list mode adds and
                                // toggles layers, never reorders them.
                                AddLayerButton {
                                    objectName: "list-nr-add"
                                    full: veyra.nrLayers.length >= 4
                                    label: qsTr("+  添加 NR 层")
                                    note: full ? qsTr("（最多 4 层）") : qsTr("（加在 NR ") + veyra.nrLayers.length + qsTr(" 之后 · 最多 4 层）")
                                    onAdd: { root.markPop(veyra.nrLayers.length + 1); root.selectedEffect = veyra.addEffect("nr") }
                                }
                                AddLayerButton {
                                    objectName: "list-nr-stack-add"
                                    readonly property bool hasBase: veyra.nrLayers.some(layer => layer.enabled && !layer.residualStack)
                                    full: veyra.nrLayers.length >= 4 || !hasBase
                                    label: qsTr("+  添加 NR 残差层")
                                    note: veyra.nrLayers.length >= 4 ? qsTr("（最多 4 层）")
                                          : !hasBase ? "（" + qsTr("请先启用上方的原 NR 层") + "）"
                                          : qsTr("（加在 NR ") + veyra.nrLayers.length + qsTr(" 之后 · 最多 4 层）")
                                    onAdd: { root.markPop(veyra.nrLayers.length + 1); root.selectedEffect = veyra.addEffect("nr", true) }
                                }

                                // Global NR options sit inside the NR stage, beside its layers
                                // (field request 2026-11-07): each runs once over the whole stack.
                                // Stage-5 output stabiliser. Global, not per-layer: it
                                // runs once after the whole NR stack. Default off, and
                                // off means the pass is never even dispatched.
                                VAccordion {
                                    objectName: "list-output-stabiliser"
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    visible: veyra.nodeMode === 0
                                    title: qsTr("输出稳定器 · 抗闪烁")
                                    glyph: "shield"; hue: Theme.accent
                                    summary: veyra.nrHoldStrength > 0
                                             ? qsTr("已开启 · 强度 ") + Math.round(veyra.nrHoldStrength * 100) + "%"
                                             : qsTr("默认关闭 · 只稳住没变化的画面，动的地方不拖影")
                                    on: veyra.nrHoldStrength > 0
                                    onToggled: on => veyra.nrHoldStrength = on ? 0.8 : 0
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("比较源画面与上一帧：没有明显变化的像素沿用上一帧输出，明显变化的位置直接用新结果。") +
                                              qsTr("不重投影、不用光流，所以运动区域不会拖影。放在最后一层 NR 之后、超分与补帧之前。")
                                        wrapMode: Text.WordWrap
                                        color: Theme.t3
                                        font.family: Theme.fontUi; font.pixelSize: 11
                                    }
                                    VRow {
                                        label: qsTr("稳定强度")
                                        hint: qsTr("越高越稳，过高会显得发闷")
                                        visible: veyra.nrHoldStrength > 0
                                        value: Math.round(veyra.nrHoldStrength * 100) + "%"
                                        VSlider {
                                            objectName: "list-hold-strength"
                                            valueFromModel: true // the model keeps its binding after user input
                                            implicitWidth: 110
                                            from: 0.1; to: 1.0; inputScale: 100
                                            value: veyra.nrHoldStrength
                                            onMoved: value => veyra.nrHoldStrength = value
                                        }
                                    }
                                    VRow {
                                        label: qsTr("变化容差")
                                        hint: qsTr("越小越敏感，越大稳得越多")
                                        visible: veyra.nrHoldStrength > 0
                                        value: Number(veyra.nrHoldTolerance).toFixed(3)
                                        VSlider {
                                            objectName: "list-hold-tolerance"
                                            valueFromModel: true // the model keeps its binding after user input
                                            implicitWidth: 110
                                            inputDecimals: 3
                                            from: 0.005; to: 0.10
                                            value: veyra.nrHoldTolerance
                                            onMoved: value => veyra.nrHoldTolerance = value
                                        }
                                    }
                                }

                                // NR inference reuse (src/pipeline/NrReuse.h). Global like the
                                // stabiliser and realtime preview only; default off, and off
                                // builds no reuse pass at all.
                                VAccordion {
                                    objectName: "list-nr-reuse"
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    visible: veyra.nodeMode === 0
                                    title: qsTr("AI 增强省性能模式（隔帧复用）")
                                    glyph: "zap"; hue: Theme.accent
                                    summary: veyra.nrReuseMode === 0
                                             ? qsTr("默认关闭 · 画面变化小时借用上一帧结果，最高省 30–50% 耗时")
                                             : veyra.nrReuseStatus.length > 0 ? veyra.nrReuseStatus
                                             : veyra.nrReuseMode === 1 ? qsTr("已开启 · 自动")
                                             : qsTr("已开启 · 每 ") + veyra.nrReuseMode + qsTr(" 帧复用 1 帧")
                                    on: veyra.nrReuseMode !== 0
                                    onToggled: on => veyra.nrReuseMode = on ? 1 : 0
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("画面变化不大时借用上一帧 AI 增强结果并按运动对齐叠加，大幅降低显卡压力。60fps 以上或 4K 掉帧时推荐开启；高速甩镜头若觉有残影可关闭。导出和暂停单帧始终逐帧完整处理。")
                                        wrapMode: Text.WordWrap
                                        color: Theme.t3
                                        font.family: Theme.fontUi; font.pixelSize: 11
                                    }
                                    VRow {
                                        label: qsTr("复用方式")
                                        hint: qsTr("自动：只在显卡跟不上时启用；手动：按固定比例省性能")
                                        visible: veyra.nrReuseMode !== 0
                                        VSelect {
                                            objectName: "list-nr-reuse-mode"
                                            implicitWidth: 210
                                            options: [
                                                { id: "1", label: qsTr("自动（推荐）") },
                                                { id: "2", label: qsTr("手动 1/2 · 每 2 帧复用 1 帧") },
                                                { id: "3", label: qsTr("手动 1/3 · 每 3 帧复用 1 帧") },
                                                { id: "4", label: qsTr("手动 1/4 · 每 4 帧复用 1 帧") }
                                            ]
                                            value: (options.find(o => o.id === String(veyra.nrReuseMode)) || options[0]).label
                                            onPicked: id => veyra.nrReuseMode = Number(id)
                                        }
                                    }
                                }

                                VRow {
                                    visible: veyra.nodeMode === 0 && veyra.opticalFlowChoice === 1
                                    label: qsTr("AMD 光流省性能档")
                                    hint: qsTr("纯开画质增强时可减半光流分辨率、明显降低 4K 掉帧（与补帧页同步）")
                                    VSwitch {
                                        objectName: "list-nr-amd-half-shortcut"
                                        checked: veyra.amdFlowHalf
                                        onToggled: checked => veyra.amdFlowHalf = checked
                                    }
                                }

                                VAccordion {
                                    objectName: "list-global-protection"
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    visible: veyra.nodeMode===0
                                    title: qsTr("NR 全局保护区域")
                                    glyph: "shield"; hue: Theme.accent
                                    summary: qsTr("区域内排除所有 NR 层")
                                    on: veyra.protectionEnabled
                                    onToggled: on=>veyra.protectionEnabled=on
                                    MaskEditor { namePrefix: "list-protection" }
                                }
                            }


                            // RTX Video HDR: SDR -> HDR before frame generation. Runs
                            // only on an HDR display path; the status says why not.
                            VAccordion {
                                id: hdrCard
                                objectName: "list-video-hdr"
                                Layout.fillWidth: true
                                glyph: "sun"
                                hue: "#E58BD9"
                                title: "RTX Video HDR"
                                switchAvailable: Support.available(veyra, "video-hdr")
                                summary: !switchAvailable ? Support.reason(veyra, "video-hdr") : veyra.videoHdr ? (veyra.videoHdrStatus.length > 0 ? veyra.videoHdrStatus : qsTr("已开启")) : qsTr("已关闭")
                                on: veyra.videoHdr
                                onToggled: on => veyra.videoHdr = on
                                // RTX Video HDR is an SDR -> HDR stage: an HDR source
                                // keeps the native HDR path (and the HDR brightness
                                // management), so there is no "convert HDR sources" switch.
                                Repeater {
                                    model: [{key:"contrast",label:qsTr("对比度"),from:0,to:200,def:125},
                                            {key:"saturation",label:qsTr("饱和度"),from:0,to:200,def:75},
                                            {key:"middleGray",label:qsTr("中灰"),from:10,to:100,def:44},
                                            {key:"peakNits",label:qsTr("峰值亮度 (nit)"),from:400,to:2000,def:1000}]
                                    delegate: VRow {
                                        required property var modelData
                                        enabled: Support.available(veyra, "video-hdr")
                                        opacity: enabled ? 1 : 0.4
                                        label: modelData.label
                                        // modelData.scale turns an integer parameter into a
                                        // readable number (exposure is 1/100 EV); the unit
                                        // lives in the label, so every value stays short
                                        // enough for the rows to line up.
                                        value: modelData.scale
                                            ? (Number(veyra.videoHdrParams[modelData.key] ?? modelData.def) / modelData.scale).toFixed(2)
                                            : String(veyra.videoHdrParams[modelData.key] ?? "—")
                                        VSlider {
                                            objectName: "list-hdr-" + modelData.key
                                            implicitWidth: 120
                                            valueFromModel: true
                                            resettable: true; defaultValue: modelData.def
                                            from: modelData.from; to: modelData.to
                                            value: veyra.videoHdrParams[modelData.key] ?? modelData.def
                                            onMoved: value => veyra.setVideoHdrParameter(modelData.key, Math.round(value))
                                        }
                                    }
                                }
                            }


                            // Beauty: face restore and skin smoothing, after the whole NR group
                            // (and its protection). Layers run in order; one face detection
                            // serves all of them.
                            VAccordion {
                                id: beautyStage
                                objectName: "list-beauty-stage"
                                Layout.fillWidth: true
                                glyph: "heart"
                                hue: "#FF8FBF"
                                title: qsTr("美颜")
                                summary: veyra.beautyLayers.length === 0 ? qsTr("未添加美颜层 · 人脸原画保护与磨皮")
                                         : !veyra.beautyAnyEnabled ? qsTr("已关闭")
                                         : veyra.beautyStatus.length > 0 ? veyra.beautyStatus
                                         : veyra.beautyLayers.length + qsTr(" 层依次处理")
                                enabledSwitch: veyra.beautyLayers.length > 0
                                switchObjectName: "list-beauty-master"
                                on: veyra.beautyAnyEnabled
                                bypassed: veyra.beautyLayers.length > 0 && !veyra.beautyAnyEnabled
                                onToggled: on => veyra.setAllBeautyEnabled(on)
                                headerActions: VTag { text: qsTr("Exp."); kind: "exp" }   // Veyra City: kurz, damit der Titel Platz hat
                                Repeater {
                                    model: veyra.beautyLayers.length
                                    delegate: BeautyLayerCard {
                                        id: beautyCard
                                        required property int index
                                        Layout.topMargin: 4
                                        layerData: veyra.beautyLayers[index]
                                        layerNumber: index + 1
                                    }
                                }
                                AddLayerButton {
                                    objectName: "list-beauty-add"
                                    full: veyra.beautyLayers.length >= 6
                                    label: qsTr("+  添加美颜层")
                                    note: full ? qsTr("（最多 6 层）") : qsTr("（新层默认关闭 · 最多 6 层）")
                                    onAdd: { root.markBeautyPop(veyra.beautyLayers.length + 1); root.selectedEffect = veyra.addEffect("beauty") }
                                }
                                // The detection every layer shares, drawn once for the group.
                                BeautyEditor {
                                    id: beautyDetectionPanel
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    visible: veyra.beautyLayers.length > 0
                                    namePrefix: "list-beauty-detection"
                                    // Only the detection rows: no layer's values here.
                                    params: ({})
                                    detection: veyra.beautyDetection
                                    status: veyra.beautyStatus
                                    detectionOnly: true
                                    onDetectionEdited: (key, amount) => veyra.setBeautyDetection(key, amount)
                                }
                            }


                            CitySection { title: qsTr("Bildaufbereitung"); hint: qsTr("Klassische Filter ohne KI"); foldable: false }

                            VAccordion {
                                objectName: "list-video-denoise"
                                Layout.fillWidth: true
                                glyph: "sparkles"
                                hue: "#62CDB7"
                                title: qsTr("视频降噪")
                                summary: veyra.videoDenoiseEnabled ? qsTr("已开启") : qsTr("已关闭")
                                on: !!veyra.videoDenoiseEnabled
                                onToggled: checked => veyra.videoDenoiseEnabled = checked

                                VideoDenoiseEditor {
                                    Layout.fillWidth: true
                                    namePrefix: "list-denoise"
                                    params: veyra.videoDenoiseParams || ({})
                                    enabled: !!veyra.videoDenoiseEnabled
                                    onEdited: (channel, amount) => veyra.setVideoDenoiseStrength(channel, amount)
                                }
                            }
                            // Spatial anti-aliasing (#53) runs at source size right after the
                            // input conversion, in front of SR, so jaggies are never enlarged.
                            VAccordion {
                                objectName: "list-anti-alias"
                                Layout.fillWidth: true
                                glyph: "type"
                                hue: "#7FD4FF"
                                title: qsTr("抗锯齿")
                                summary: veyra.antiAliasEnabled ? veyra.antiAliasParams.summary : qsTr("已关闭")
                                on: veyra.antiAliasEnabled
                                onToggled: on => veyra.antiAliasEnabled = on
                                AntiAliasEditor {
                                    Layout.fillWidth: true
                                    namePrefix: "list-aa"
                                    params: veyra.antiAliasParams
                                    onEdited: (key, amount) => veyra.setAntiAliasParameter(key, amount)
                                }
                            }


                            // A refused edit explains itself here rather than in a modal.
                            Text {
                                Layout.fillWidth: true
                                visible: !veyra.chainValid
                                text: veyra.chainError
                                color: Theme.err
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fsSmall
                                wrapMode: Text.WordWrap
                            }
                        }

                        // --- 色彩 -------------------------------------------------
                        // The same real-instance editor is used by the node inspector.
                        CitySection { id: colourSection; objectName: "list-colour-section"; title: qsTr("Farbe"); hint: qsTr("Helligkeit, Farben, Kurven, LUT"); foldable: false; visible: root.tab === "quality" }
                        ColourPanel {
                            id: colourPanel
                            Layout.fillWidth: true
                            visible: root.tab === "quality"
                            api: veyra
                            // Veyra City: Hauptschalter & Co. stehen jetzt als "Look-Steuerung" im GTA-VI-Tab.
                            showTop: false
                        }

                        // --- GTA VI (Veyra City) ---------------------------------
                        // Platzhalter: die Bereiche werden nach und nach mit Funktionen gefüllt.
                        ColumnLayout {
                            id: gtaCol
                            objectName: "list-gta"
                            Layout.fillWidth: true
                            spacing: 6
                            visible: root.tab === "gta"

                            // Veyra City [138]: Vergleich als eigener Bereich (vorher in der Karte der Looks).
                            CitySection { objectName: "gta-sec-compare"; title: qsTr("Vergleich"); hint: qsTr("Original und verbessertes Bild nebeneinander"); first: true; foldable: false }
                            Rectangle {
                                id: compareCard
                                objectName: "gta-compare-card"
                                Layout.fillWidth: true
                                implicitHeight: compareBody.implicitHeight + 20
                                radius: Theme.rCard
                                color: Theme.card2
                                border.width: Theme.boxBorder
                                border.color: veyra.compareMode !== 0 ? Theme.accent : Theme.stroke
                                ColumnLayout {
                                    id: compareBody
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: 10
                                    spacing: 8
                                    // Vergleich (vorher im Reiter Anzeige). Veyra City: Text oben, Auswahl darunter - so springt nichts.
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Text { text: qsTr("Vergleich Original / verbessert"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.Wrap
                                            text: qsTr("Teilen: im Bild mit gedrückter linker Maustaste die Trennlinie ziehen (links Original, rechts verbessert). Beim Vergleich pausiert die Frame-Generation.")
                                            color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                                        }
                                        VSeg {
                                            Layout.topMargin: 3
                                            objectName: "gta-compare"
                                            options: [{ id: "0", label: qsTr("Aus") }, { id: "2", label: qsTr("Teilen") }, { id: "1", label: qsTr("Nur Original") }]
                                            current: String(veyra.compareMode)
                                            onPicked: id => veyra.compareMode = Number(id)
                                        }
                                    }
                                    // Veyra City: Teilen - Richtung (senkrecht/waagerecht), Lage der Trennung und Trennlinie im Bild.
                                    ColumnLayout {
                                        id: gtaSplit
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 12
                                        spacing: 4
                                        visible: veyra.compareMode === 2
                                        readonly property bool lineAlways: veyra.preferences.compareLineAlways === true
                                        // Drehung in Grad (0..180): 0 = senkrecht (links Original), 90 = waagerecht (oben Original),
                                        // 180 = senkrecht (rechts Original).
                                        readonly property real angle: Math.max(0, Math.min(180, Number(veyra.preferences.compareAngle || 0)))
                                        // Diagonale: Veyra rechnet im Bild selbst, 45 Grad laeuft also immer genau von Ecke zu Ecke.
                                        readonly property real diag: 45
                                        property bool dragging: false
                                        property real pendingAngle: 0   // zuletzt gezogener Winkel, gespeichert beim Loslassen
                                        // Die Linie erscheint beim Verschieben/Drehen und bleibt, wenn "immer zeigen" an ist.
                                        // Automatisch verschieben zeigt die Linie nicht - nur selbst verschieben/drehen oder "immer zeigen".
                                        function applyStyle() { veyra.setCompareStyle(false, lineAlways || dragging); veyra.setCompareLabels(labels); if (!rotating) veyra.setCompareAngle(angle) }
                                        // Veyra City: Beschriftung beider Seiten (Schalter, gespeichert). Programm auf Deutsch: Vorher/Nachher,
                                        // sonst Before/After (Stil 1 bzw. 2 im Bild).
                                        readonly property bool labelsOn: Number(veyra.preferences.compareLabels || 0) > 0
                                        readonly property int labels: labelsOn ? (String(veyra.uiLanguage || "").startsWith("de") ? 1 : 2) : 0
                                        onLabelsChanged: veyra.setCompareLabels(labels)
                                        onLineAlwaysChanged: applyStyle()
                                        onDraggingChanged: applyStyle()
                                        // Veyra City: Linie automatisch hin und her (0 = aus). Ein Durchgang dauert 40 s / Geschwindigkeit:
                                        // 0,2 = 200 s, 1 = 40 s, 5 = 8 s, 10 = 4 s.
                                        property real sweepSpeed: 0
                                        property real sweepPos: 0.5
                                        property int sweepDir: 1
                                        // Pause am Ende (Sekunden, gespeichert): die Linie bleibt am Rand kurz stehen.
                                        readonly property real sweepPause: veyra.preferences.comparePause !== undefined ? veyra.preferences.comparePause : 0
                                        property real pauseLeft: 0
                                        // Veyra City: Passend fürs GIF - ein ganzer Durchgang Vorher -> Nachher -> Vorher dauert
                                        // genau so lang wie das GIF: je 15 % stehen, je 35 % laufen. Das GIF beginnt und endet
                                        // mitten in der Vorher-Pause (Linie ganz rechts), dadurch laeuft der Loop nahtlos.
                                        readonly property bool gifSync: veyra.preferences.compareGifSync === true
                                        readonly property bool syncActive: gifSync && !rotate && sweepSpeed > 0 && veyra.compareMode === 2
                                        readonly property real runSpeed: syncActive ? 40 / (root.gifSeconds * 0.35) : sweepSpeed
                                        readonly property real runPause: syncActive ? root.gifSeconds * 0.15 : sweepPause
                                        // Seit wann der Takt gilt: erst nach einem ganzen Durchgang steht ein sauberer Loop bereit.
                                        property double loopSince: 0
                                        onRunSpeedChanged: loopSince = Date.now()
                                        onRunPauseChanged: loopSince = Date.now()
                                        onSyncActiveChanged: { loopSince = Date.now(); root.gifLoopActive = syncActive }
                                        Component.onDestruction: root.gifLoopActive = false
                                        // Veyra City: im Kreis drehen (gespeichert) - statt hin und her dreht sich die Linie um die
                                        // Bildmitte, eine Umdrehung dauert 40 s / Geschwindigkeit; Pause bei jeder Vierteldrehung.
                                        readonly property bool rotate: veyra.preferences.compareRotate === true
                                        readonly property bool rotating: rotate && sweepSpeed > 0 && veyra.compareMode === 2
                                        property real rotAngle: 0
                                        // Erst nach dem Umschalten ausführen: setCompareSplit meldet den Vergleich neu, und "rotating"
                                        // hängt selbst am Vergleich - direkt aufgerufen gab das eine Endlosschleife (Binding loop).
                                        function applyRotating() {
                                            if (rotating) { rotAngle = angle; pauseLeft = 0; sweepPos = 0.5; veyra.setCompareSplit(0.5) }
                                            else veyra.setCompareAngle(angle)
                                        }
                                        onRotatingChanged: Qt.callLater(applyRotating)
                                        // Beim Einschalten beginnt die Linie ganz rechts (nur Vorher zu sehen) und laeuft nach links;
                                        // mit Pause am Ende bleibt sie dort erst kurz stehen.
                                        // Beim Ausschalten springt die Linie zurueck auf die Mitte (Standard).
                                        property real lastSweepSpeed: 0
                                        // Veyra City: Linie nur im Hochformat-Bereich (gespeichert) - sobald Aufnahme, Screenshot
                                        // oder GIF auf Hochformat 9:16 steht, läuft die Linie nur innerhalb dieses Ausschnitts.
                                        readonly property bool anyVertical: veyra.preferences.recordVertical === true
                                            || veyra.preferences.screenshotVertical === true || veyra.preferences.gifVertical === true
                                        readonly property bool verticalOnly: veyra.preferences.compareVerticalOnly === true && anyVertical
                                        // Lage der Linie 0..1 (Vorher ganz rechts = 1) -> Trennung im Bild. Im Hochformat-Bereich
                                        // wird 0..1 auf den Ausschnitt abgebildet (eher waagerechte Linien laufen weiter übers ganze Bild).
                                        function splitFor(p) {
                                            if (!verticalOnly) return p
                                            const r = veyra.verticalCropRange()
                                            if (!r || r.length < 2) return p
                                            const a = angle * Math.PI / 180, c = Math.cos(a), s = Math.sin(a)
                                            if (Math.abs(c) < Math.abs(s)) return p
                                            const k = (Math.abs(c) + Math.abs(s)) * c
                                            const s0 = 0.5 + (r[0] - 0.5) / k, s1 = 0.5 + (r[1] - 0.5) / k
                                            const lo = Math.min(s0, s1), hi = Math.max(s0, s1)
                                            return Math.max(0, Math.min(1, lo + p * (hi - lo)))
                                        }
                                        // Umschalten ohne automatisches Verschieben: Linie in die Mitte des Bereichs.
                                        onVerticalOnlyChanged: if (veyra.compareMode === 2 && sweepSpeed <= 0 && !rotating) veyra.setCompareSplit(splitFor(0.5))
                                        onSweepSpeedChanged: {
                                            if (sweepSpeed > 0) {
                                                if (lastSweepSpeed <= 0 && !rotate) {
                                                    sweepPos = 1; sweepDir = -1; pauseLeft = runPause; loopSince = Date.now()
                                                    veyra.setCompareSplit(splitFor(1))
                                                }
                                            }
                                            else { veyra.setCompareSplit(0.5); sweepPos = 0.5; sweepDir = 1 }
                                            lastSweepSpeed = sweepSpeed
                                        }
                                        Timer {
                                            id: sweepTimer
                                            interval: 16
                                            repeat: true
                                            running: veyra.compareMode === 2 && gtaSplit.sweepSpeed > 0
                                            property double last: 0
                                            onRunningChanged: last = Date.now()
                                            onTriggered: {
                                                const now = Date.now()
                                                const dt = Math.min(0.1, Math.max(0, (now - last) / 1000)); last = now
                                                if (gtaSplit.pauseLeft > 0) {
                                                    const before = gtaSplit.pauseLeft
                                                    gtaSplit.pauseLeft -= dt
                                                    // GIF: mitten in der Vorher-Pause speichern - die letzten Sekunden sind dann
                                                    // genau ein Durchgang von Vorher-Mitte bis Vorher-Mitte.
                                                    const half = gtaSplit.runPause / 2
                                                    if (root.gifLoopWaiting && gtaSplit.syncActive && gtaSplit.sweepPos >= 1
                                                            && before > half && gtaSplit.pauseLeft <= half
                                                            && Date.now() - gtaSplit.loopSince >= root.gifSeconds * 1000)
                                                        root.startLoopGif()
                                                    return
                                                }
                                                if (gtaSplit.rotate) {
                                                    let a = gtaSplit.rotAngle + dt * gtaSplit.runSpeed * 9
                                                    if (gtaSplit.runPause > 0 && Math.floor(a / 90) !== Math.floor(gtaSplit.rotAngle / 90)) {
                                                        a = Math.floor(a / 90) * 90; gtaSplit.pauseLeft = gtaSplit.runPause
                                                    }
                                                    a = a % 360
                                                    gtaSplit.rotAngle = a
                                                    veyra.setCompareAngle(a)
                                                    return
                                                }
                                                let p = gtaSplit.sweepPos + gtaSplit.sweepDir * dt * gtaSplit.runSpeed / 40
                                                if (p >= 1) { p = 1; gtaSplit.sweepDir = -1; gtaSplit.pauseLeft = gtaSplit.runPause }
                                                else if (p <= 0) { p = 0; gtaSplit.sweepDir = 1; gtaSplit.pauseLeft = gtaSplit.runPause }
                                                gtaSplit.sweepPos = p
                                                veyra.setCompareSplit(gtaSplit.splitFor(p))
                                            }
                                        }
                                        onAngleChanged: { if (rotating) rotAngle = angle; veyra.setCompareAngle(angle) }
                                        Component.onCompleted: applyStyle()
                                        // Veyra City: Trennlinie immer zeigen - ganz oben.
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("Trennlinie immer zeigen")
                                            hint: qsTr("Aus = die Linie erscheint nur, wenn du sie selbst verschiebst oder drehst")
                                            VSwitch {
                                                objectName: "gta-compare-line"
                                                checked: gtaSplit.lineAlways
                                                onToggled: checked => veyra.setPreference("compareLineAlways", checked)
                                            }
                                        }
                                        // Veyra City: Beschriftung im Bild - links unten das Original, gleich neben der Linie das Bearbeitete.
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("Beschriftung im Bild")
                                            hint: qsTr("Original in der Ecke, bearbeitet gleich neben der Trennlinie - wandert mit der Linie mit und ist auch in Aufnahmen zu sehen")
                                            VSwitch {
                                                objectName: "gta-compare-labels"
                                                checked: gtaSplit.labelsOn
                                                onToggled: checked => veyra.setPreference("compareLabels", checked ? 1 : 0)
                                            }
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Text { Layout.fillWidth: true; text: qsTr("Richtung"); color: Theme.t2; font.family: Theme.fontUi; font.pixelSize: 12 }
                                            Repeater {
                                                model: [{ a: 0, tip: qsTr("Senkrecht teilen: links Original, rechts verbessert") },
                                                        { a: 90, tip: qsTr("Waagerecht teilen: oben Original, unten verbessert") },
                                                        { a: -1, tip: qsTr("Diagonal teilen: von Ecke zu Ecke") }]
                                                delegate: Rectangle {
                                                    id: dirBtn
                                                    required property var modelData
                                                    readonly property real preset: modelData.a < 0 ? gtaSplit.diag : modelData.a
                                                    readonly property bool active: Math.abs(gtaSplit.angle - preset) < 0.05
                                                    readonly property color ink: active ? Theme.accent : Theme.t2
                                                    implicitWidth: 32; implicitHeight: 26; radius: 7
                                                    color: active ? Theme.accentSoft : dirHover.hovered ? Theme.tint(0.10) : Theme.tint(0.04)
                                                    border.width: 1
                                                    border.color: active || dirHover.hovered ? Theme.accent : Theme.stroke2
                                                    // Symbol: Bildrahmen mit der Linie in der jeweiligen Richtung.
                                                    Rectangle {
                                                        id: dirFrame
                                                        anchors.centerIn: parent
                                                        width: 18; height: 12; radius: 2
                                                        color: "transparent"
                                                        border.width: 1.5; border.color: dirBtn.ink
                                                        clip: true
                                                        Rectangle {
                                                            anchors.centerIn: parent
                                                            width: 1.5
                                                            height: Math.sqrt(dirFrame.width * dirFrame.width + dirFrame.height * dirFrame.height)
                                                            rotation: dirBtn.modelData.a < 0 ? Math.atan2(dirFrame.width, dirFrame.height) * 180 / Math.PI : dirBtn.preset
                                                            color: dirBtn.ink
                                                        }
                                                    }
                                                    HoverHandler { id: dirHover; cursorShape: Qt.PointingHandCursor }
                                                    TapHandler { onTapped: veyra.setPreference("compareAngle", Math.round(dirBtn.preset * 10) / 10) }
                                                    ToolTip.visible: dirHover.hovered
                                                    ToolTip.text: dirBtn.modelData.tip
                                                }
                                            }
                                        }
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("Linienposition")
                                            value: Math.round(veyra.compareSplit * 100) + " %"
                                            VSlider {
                                                implicitWidth: 150
                                                from: 0; to: 100
                                                value: veyra.compareSplit * 100
                                                resettable: true; defaultValue: 50
                                                onMoved: v => veyra.setCompareSplit(v / 100)
                                                onDraggingChanged: gtaSplit.dragging = dragging
                                            }
                                        }
                                        // Veyra City: Linie drehen (0..180 Grad) - rastet ein bei 45 (Ecke zu Ecke), 90 (waagerecht), 135 und 180.
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("Linie drehen")
                                            value: Math.round(gtaAngleSlider.value) + "°"
                                            VSlider {
                                                id: gtaAngleSlider
                                                implicitWidth: 150
                                                from: 0; to: 180
                                                value: gtaSplit.angle
                                                resettable: true; defaultValue: 0
                                                // Fangbereich gross genug, dass man die Punkte beim Ziehen auch trifft (vorher 3 Grad = 1 Pixel).
                                                detentRange: 8
                                                detents: [45, 90, 135, 180]
                                                onMoved: v => {
                                                    gtaSplit.pendingAngle = v
                                                    veyra.setCompareAngle(v)
                                                    if (!dragging) veyra.setPreference("compareAngle", Math.round(v * 10) / 10)
                                                }
                                                onDraggingChanged: {
                                                    if (dragging) gtaSplit.pendingAngle = gtaSplit.angle
                                                    gtaSplit.dragging = dragging
                                                    if (!dragging) veyra.setPreference("compareAngle", Math.round(gtaSplit.pendingAngle * 10) / 10)
                                                }
                                            }
                                        }
                                        // Veyra City: Linie laeuft automatisch hin und her - Geschwindigkeit 0 (aus) bis 10.
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("Automatisch verschieben")
                                            hint: qsTr("Die Linie läuft von selbst hin und her - 0 = aus, höher = schneller")
                                            value: gtaSplit.syncActive ? qsTr("Loop %1 s").arg(root.gifSeconds)
                                                   : gtaSplit.sweepSpeed > 0 ? gtaSplit.sweepSpeed.toFixed(1) : qsTr("Aus")
                                            VSlider {
                                                implicitWidth: 150
                                                from: 0; to: 10
                                                stepSize: 0.1   // rastet in Zehnteln ein - 0,2 / 0,5 usw. trifft man leicht
                                                // Rastpunkte: 0,5 (langsam), 1 (Standard), 2, 3 und 5 (schnell).
                                                detents: [0.5, 1, 2, 3, 5]
                                                detentRange: 0.2
                                                value: gtaSplit.sweepSpeed
                                                resettable: true; defaultValue: 0
                                                onMoved: v => gtaSplit.sweepSpeed = Math.round(v * 10) / 10
                                            }
                                        }
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("Pause am Ende")
                                            hint: qsTr("Die Linie bleibt am Rand kurz stehen, bevor sie zurückläuft - 0 = keine Pause")
                                            value: gtaSplit.runPause > 0 ? qsTr("%1 s").arg(gtaSplit.runPause.toFixed(gtaSplit.syncActive ? 2 : 1)) : qsTr("Aus")
                                            opacity: gtaSplit.sweepSpeed > 0 && !gtaSplit.syncActive ? 1 : 0.45
                                            VSlider {
                                                enabled: !gtaSplit.syncActive
                                                implicitWidth: 150
                                                from: 0; to: 5
                                                stepSize: 0.1
                                                // Rastpunkte: 0,5 / 1 / 2 / 3 Sekunden.
                                                detents: [0.5, 1, 2, 3]
                                                detentRange: 0.15
                                                value: gtaSplit.sweepPause
                                                resettable: true; defaultValue: 0
                                                onMoved: v => veyra.setPreference("comparePause", Math.round(v * 10) / 10)
                                            }
                                        }
                                        // Veyra City: im Kreis drehen statt hin und her (360 Grad) - unter "Pause am Ende".
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("Im Kreis drehen")
                                            hint: qsTr("Statt hin und her dreht sich die Linie rundherum (360°) um die Bildmitte - die Pause gilt bei jeder Vierteldrehung")
                                            opacity: gtaSplit.sweepSpeed > 0 ? 1 : 0.45
                                            VSwitch {
                                                objectName: "gta-compare-rotate"
                                                checked: gtaSplit.rotate
                                                onToggled: checked => veyra.setPreference("compareRotate", checked)
                                            }
                                        }
                                        // Veyra City: Linie nur im 9:16-Ausschnitt (Hochformat bei Aufnahme, Screenshot oder GIF).
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("Nur im Hochformat-Bereich")
                                            hint: gtaSplit.anyVertical
                                                ? qsTr("Die Linie läuft nur innerhalb des 9:16-Ausschnitts von links nach rechts – passend für Shorts, TikTok und Reels")
                                                : qsTr("Wirkt, sobald Aufnahme, Screenshot oder GIF auf Hochformat 9:16 steht")
                                            opacity: gtaSplit.anyVertical ? 1 : 0.45
                                            VSwitch {
                                                objectName: "gta-compare-vertical"
                                                checked: veyra.preferences.compareVerticalOnly === true
                                                onToggled: checked => veyra.setPreference("compareVerticalOnly", checked)
                                            }
                                        }
                                        // Veyra City: Nahtloser Loop (vorher "Passend fürs GIF") - Tempo und Pause passend zur
                                        // GIF-Laenge (oben in der Leiste eingestellt); taugt genauso fuer Aufnahme und Clips.
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("Nahtloser Loop")
                                            hint: qsTr("Tempo und Pause so, dass ein ganzer Durchgang Vorher → Nachher → Vorher genau die eingestellte GIF-Länge dauert – läuft nahtlos im Kreis, für GIF, Aufnahme und Clips. Für ein GIF danach oben in der Leiste auf „GIF“ klicken")
                                            opacity: gtaSplit.sweepSpeed > 0 && !gtaSplit.rotate ? 1 : 0.45
                                            VSwitch {
                                                objectName: "gta-compare-gif"
                                                checked: gtaSplit.gifSync
                                                onToggled: checked => veyra.setPreference("compareGifSync", checked)
                                            }
                                        }
                                        // Veyra City: was als Naechstes zu tun ist, solange "Passend fürs GIF" an ist.
                                        Rectangle {
                                            Layout.fillWidth: true
                                            visible: gtaSplit.gifSync
                                            implicitHeight: gifStep.implicitHeight + 14
                                            radius: Theme.rCtl
                                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                                            border.width: 1
                                            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
                                            RowLayout {
                                                id: gifStep
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                                spacing: 8
                                                VIcon { name: "film"; size: 16; color: Theme.accent; Layout.alignment: Qt.AlignTop }
                                                Text {
                                                    Layout.fillWidth: true
                                                    wrapMode: Text.Wrap
                                                    color: Theme.t1
                                                    font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold
                                                    text: (veyra.gifState || {}).busy === true ? qsTr("GIF wird erstellt …")
                                                        : root.gifLoopWaiting ? qsTr("Gleich geht's los – das GIF wird gespeichert, sobald die Linie bei „Vorher“ ankommt …")
                                                        : gtaSplit.rotate ? qsTr("Funktioniert nur ohne „Im Kreis drehen“")
                                                        : gtaSplit.sweepSpeed <= 0 ? qsTr("Schritt 1: „Automatisch verschieben“ oben einschalten (beliebiger Wert)")
                                                        : !veyra.replayEnabled ? qsTr("GIF braucht die Sofortwiederholung – bitte einschalten")
                                                        : qsTr("Jetzt oben in der Leiste auf „GIF“ klicken – gespeichert wird automatisch genau ein Durchgang Vorher → Nachher → Vorher (%1 s)").arg(root.gifSeconds)
                                                }
                                            }
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 4
                                        spacing: 3
                                        visible: veyra.compareMode !== 0
                                        Text { text: qsTr("Vergleichsbild"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.Wrap
                                            text: qsTr("Wenn NR mit niedriger Latenz zuerst läuft, ist \"Vor Verbesserung\" das hochskalierte Original, kein eigener Super-Resolution-Vergleich")
                                            color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                                        }
                                        VSeg {
                                            Layout.topMargin: 3
                                            objectName: "gta-compare-base"
                                            options: [{ id: "0", label: qsTr("Eingang") }, { id: "1", label: qsTr("Vor Verbesserung") }]
                                            current: veyra.compareBase ? "1" : "0"
                                            onPicked: id => veyra.compareBase = id === "1"
                                        }
                                    }
                                }
                            }
                            CitySection { objectName: "gta-sec-looks"; title: qsTr("Vice-City-Looks"); hint: qsTr("Ein-Klick-Bildstile für GTA VI"); foldable: false }
                            // Veyra City: Vice-City-Looks - fertige Werte für Veyras Farb-Engine (Licht, Farbe,
                            // Effekte, Kurven, Mischer, Farbkorrektur, Licht & Schärfe). Werte in CityLooks.js.
                            // Eigene Looks sind die Farb-Presets der Farbe-Karte (gemeinsamer Speicher).
                            Rectangle {
                                id: gtaLooks
                                objectName: "gta-looks-card"
                                Layout.fillWidth: true
                                implicitHeight: (looksFold.folded ? lookHead.implicitHeight : looksBody.implicitHeight) + 20
                                clip: true
                                radius: Theme.rCard
                                color: Theme.card2
                                border.width: Theme.boxBorder
                                border.color: gtaLooks.current !== "" ? Theme.accent : Theme.stroke
                                readonly property string current: veyra.preferences.gtaLook || ""
                                // Stärke: 0 = aus, 1 = Standard, bis 10. Alte Einstellung (0-100 %) wird übernommen.
                                readonly property real amount: veyra.preferences.gtaLookAmount !== undefined ? veyra.preferences.gtaLookAmount
                                    : (veyra.preferences.gtaLookStrength !== undefined ? veyra.preferences.gtaLookStrength / 100 : 1)
                                readonly property var customLooks: veyra.colourLooks || []
                                readonly property var cs: veyra.colourState || ({})
                                // Effekte einzeln / als Gruppe an-aus (Bits im Farb-Bypass, die Werte bleiben erhalten):
                                // 8 Textur, 9 Klarheit, 10 Dunst, 11 Schärfe, 12 Bloom, 13 Gruppe Effekte, 14 Gruppe Licht & Schärfe,
                                // 15 Gruppe Linse & Lichter, 16 Linsenreflexe, 17 Halo-Flare, 18 Lichtsterne,
                                // 19 Gruppe Experimentell, 20-27 die acht experimentellen Effekte (CityLensPass).
                                readonly property int mask: gtaLooks.cs.groupBypassMask || 0
                                function isOff(bit) { return (gtaLooks.mask & (1 << bit)) !== 0 }
                                function setOn(bit, on) { veyra.setColourOption("groupBypassMask", on ? (gtaLooks.mask & ~(1 << bit)) : (gtaLooks.mask | (1 << bit))) }
                                readonly property bool openEffects: veyra.preferences.gtaOpenEffects !== false
                                readonly property bool openLight: veyra.preferences.gtaOpenLight !== false
                                readonly property bool openLut: veyra.preferences.gtaOpenLut !== false
                                readonly property bool openLens: veyra.preferences.gtaOpenLens !== false
                                readonly property bool openExperimental: veyra.preferences.gtaOpenExperimental === true
                                readonly property bool openComic: veyra.preferences.gtaOpenComic === true   // Veyra City [147]
                                // Feinregler eines Effekts aufgeklappt? (bloom, ghosts, halo, star) - startet zugeklappt.
                                function fxOpen(name) { return veyra.preferences["gtaOpenFx_" + name] === true }
                                readonly property var fxDefaults: ({ sharpen: 0, bloom: 0, bloomThreshold: 0.6 })
                                readonly property var fxPrefs: ({ sharpen: "gtaFxSharpen", bloom: "gtaFxBloom", bloomThreshold: "gtaFxBloomThreshold" })
                                // Linse & Lichter / Experimentell: Standardwerte (wie kColorLensSpecs in ColorSettings.h).
                                readonly property var lensDefaults: ({
                                    lensGhosts: 0, lensGhostThreshold: 0.7,
                                    flareHalo: 0, flareThreshold: 0.85, flareCount: 8, flareDispersal: 0.25, flareSize: 0.33,
                                    flareCaR: 0, flareCaG: 0.01, flareCaB: 0.02,
                                    starburst: 0, starThreshold: 0.8, starRays: 6, starLength: 1, starRotation: 0, starChroma: 0.5,
                                    anamorphic: 0, halation: 0, chromaShift: 0, vignette: 0, grain: 0, godRays: 0, autoExposure: 0,
                                    godRaysSmoothing: 2, godRaysThreshold: 0.7, godRaysLength: 0.6,
                                    anamorphicThreshold: 0.8, sharpenNoise: 0,
                                    policeLights: 25, wantedGlow: 0, wantedTest: 0, policeMode: 3, policeSpeed: 1.2, policeRegular: 0.35, policeReach: 0.5,
                                    elsGlow: 1, elsReach: 1, elsWantedOnly: 0, combatOn: 1, shotPunch: 1, combatLook: 1, hitFx: 1,
                                    elsOn: 1, ampelGlow: 0, ampelOn: 1, shotPunchOn: 1, combatLookOn: 1, hitFxOn: 1,
                                    punchBright: 1, punchContrast: 1, punchShake: 1, punchChroma: 1, punchZoom: 1,
                                    markerFx: 1, markerFxOn: 1, debugPoints: 0,
                                    combatTint: 1, combatContrast: 1, combatDesat: 1, combatVignette: 1, combatGrain: 1,
                                    hitRed: 1, hitDesat: 1, hitBlur: 1, hitChroma: 1, hitBlood: 1,
                                    markerKick: 1, killDesat: 1, killVignette: 1, markerZoom: 1, markerTint: 1,
                                    fovZoom: 0, fovOn: 1, searchSpot: 1, searchGrade: 1, searchVignette: 1,
                                    // Veyra City [147]: Comic (wie kColorLensSpecs)
                                    ink: 0, inkWidth: 1, inkEdge: 0.03, inkTint: 0.3, paint: 0, paintSize: 1.5,
                                    poster: 0, posterLevels: 6, posterSoft: 0.8, comicOn: 1, inkOn: 1, paintOn: 1, posterOn: 1,
                                    // Veyra City [152]: Bloom-Farbe und Explosionslicht
                                    bloomColor: 1, fireLight: 0, fireRadius: 1, fireThreshold: 0.5, fireOn: 1
                                })
                                function fxDefault(key) { return gtaLooks.fxDefaults[key] !== undefined ? gtaLooks.fxDefaults[key] : (gtaLooks.lensDefaults[key] || 0) }
                                function fxValue(key) { return gtaLooks.cs[key] !== undefined ? gtaLooks.cs[key] : gtaLooks.fxDefault(key) }
                                // Alle Werte, die nicht in der Sitzung liegen und deshalb in den Einstellungen gemerkt werden.
                                readonly property var fxPrefsAll: {
                                    const out = Object.assign({}, gtaLooks.fxPrefs)
                                    for (const key in gtaLooks.lensDefaults) out[key] = "gtaFx_" + key
                                    return out
                                }
                                function customIndex(name) {
                                    const l = gtaLooks.customLooks.find(x => x.name === name)
                                    return l ? l.index : -1
                                }
                                function apply(id, k, keepFx) {
                                    k = Math.round(k * 100) / 100
                                    if (id.startsWith("custom:")) {
                                        const index = gtaLooks.customIndex(id.slice(7))
                                        if (index < 0) return
                                        veyra.setPreference("gtaLook", id)
                                        veyra.applyColourLook(index, k)
                                        return
                                    }
                                    const look = Looks.find(id)
                                    veyra.setPreference("gtaLook", look ? id : "")
                                    const values = look ? Looks.scaled(look.values, k) : Object.assign({}, gtaLooks.fxDefaults, Looks.lensOff)
                                    // Nur die Stärke geändert: eigene Effekt-Werte bleiben stehen (nicht auf die des Looks zurück).
                                    if (look && keepFx) for (const key of Looks.fixedKeys) if (key in values) values[key] = gtaLooks.fxValue(key)
                                    // Looks ohne eigene Glättung bekommen den Standard (2) zurück.
                                    if (look && !keepFx && values.godRaysSmoothing === undefined) values.godRaysSmoothing = 2
                                    // Veyra City [147]: Looks ohne Comic schalten Konturen, gemalte Flächen und Farbstufen aus.
                                    if (look && !keepFx) for (const key in Looks.comicOff) if (!(key in values)) values[key] = Looks.comicOff[key]
                                    // Aus: Farbstimmung zurück, auch Schärfe und Bloom.
                                    veyra.applyCityLook(values)
                                    // Veyra City: Effekte, die im Look auf 0 stehen, bekommen keinen Haken (aus); die anderen einen.
                                    if (look && !keepFx) {
                                        let m = gtaLooks.mask
                                        for (const key in Looks.fxBits) {
                                            const bit = 1 << Looks.fxBits[key]
                                            if ((look.values[key] || 0) === 0) m |= bit; else m &= ~bit
                                        }
                                        if (m !== gtaLooks.mask) veyra.setColourOption("groupBypassMask", m)
                                    }
                                }
                                // Licht & Schärfe liegen nicht in der Sitzung: beim Start aus den Einstellungen
                                // setzen, danach jede Änderung (Regler, Look, Farb-Preset) wieder speichern.
                                property bool fxReady: false
                                readonly property int csIndex: gtaLooks.cs.index !== undefined ? gtaLooks.cs.index : -1
                                function restoreFx() {
                                    if (gtaLooks.fxReady || gtaLooks.csIndex < 0) return
                                    const p = veyra.preferences
                                    // Veyra City [133]: neues Profil - den gewählten Look (Standard: Fake-NR-Look Stark) einmal
                                    // ganz anwenden (Farbe, LUT, Effekte); die gespeicherten Effekt-Werte folgen gleich danach.
                                    if (p.cityApplyLookOnStart === true) {
                                        veyra.setPreference("cityApplyLookOnStart", false)
                                        if (gtaLooks.current !== "" && !gtaLooks.current.startsWith("custom:"))
                                            gtaLooks.apply(gtaLooks.current, gtaLooks.amount, false)
                                    }
                                    for (const key in gtaLooks.fxPrefsAll) {
                                        const v = p[gtaLooks.fxPrefsAll[key]]
                                        if (v !== undefined && Math.abs(gtaLooks.fxValue(key) - v) > 1e-4) veyra.setColourParameter(key, v)
                                    }
                                    // Look-Stärke (Multiplikator der Effekte) liegt nicht in der Sitzung.
                                    if (gtaLooks.current !== "" && Math.abs((gtaLooks.cs.effectScale !== undefined ? gtaLooks.cs.effectScale : 1) - gtaLooks.amount) > 1e-4)
                                        veyra.setColourParameter("effectScale", gtaLooks.amount)
                                    // Veyra City: Fahndungs-Look einmalig auf die Standardwerte (Blaulicht 5, zufällige Seite,
                                    // Tempo und Gleichmäßigkeit wie echte Streifenwagen) - danach gelten die eigenen Werte.
                                    if (p.gtaWantedInit !== true) {
                                        for (const key of ["policeLights", "policeMode", "policeSpeed", "policeRegular"])
                                            veyra.setColourParameter(key, gtaLooks.lensDefaults[key])
                                        veyra.setPreference("gtaWantedInit", true)
                                    }
                                    // Veyra City: Einsatzlicht und Kampf-FX einmalig auf Standard (je 1).
                                    if (p.gtaCombatInit !== true) {
                                        for (const key of ["elsGlow", "shotPunch", "combatLook", "hitFx"])
                                            veyra.setColourParameter(key, gtaLooks.lensDefaults[key])
                                        veyra.setPreference("gtaCombatInit", true)
                                    }
                                    // Veyra City [106]: Ampel-Licht und Hitmarker-Effekt einmalig auf Standard (je 1).
                                    if (p.gtaFxInit106 !== true) {
                                        for (const key of ["ampelGlow", "markerFx"])
                                            veyra.setColourParameter(key, gtaLooks.lensDefaults[key])
                                        veyra.setPreference("gtaFxInit106", true)
                                    }
                                    // Veyra City [107]: Ampel-Licht einmalig aus (Einsatzlicht soll nur echte Blaulichter nehmen).
                                    if (p.gtaFxInit107 !== true) {
                                        veyra.setColourParameter("ampelGlow", 0)
                                        veyra.setPreference("gtaFxInit107", true)
                                    }
                                    gtaLooks.fxReady = true
                                }
                                onCsIndexChanged: Qt.callLater(gtaLooks.restoreFx)
                                Component.onCompleted: Qt.callLater(gtaLooks.restoreFx)
                                readonly property var fxNow: Object.keys(gtaLooks.fxPrefsAll).map(k => gtaLooks.fxValue(k))
                                onFxNowChanged: if (gtaLooks.fxReady) fxSave.restart()
                                Timer {
                                    id: fxSave
                                    interval: 700
                                    onTriggered: {
                                        for (const key in gtaLooks.fxPrefsAll) {
                                            const v = Math.round(gtaLooks.fxValue(key) * 10000) / 10000
                                            const pref = gtaLooks.fxPrefsAll[key]
                                            if (veyra.preferences[pref] === undefined || Math.abs(veyra.preferences[pref] - v) > 1e-4) veyra.setPreference(pref, v)
                                        }
                                    }
                                }
                                ColumnLayout {
                                    id: looksBody
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: 10
                                    spacing: 8
                                    // Veyra City: Look-Steuerung (vorher die Karte "Farbe" unter Bildqualität):
                                    // Hauptschalter mit Zurücksetzen, darunter Halten für Original und Vor/Nach NR.
                                    ColumnLayout {
                                        id: lookControl
                                        objectName: "gta-look-control"
                                        Layout.fillWidth: true
                                        spacing: 8
                                        property bool held: false
                                        onHeldChanged: veyra.holdOriginal(held)
                                        onVisibleChanged: if (!visible) held = false
                                        Component.onDestruction: if (held) veyra.holdOriginal(false)
                                        Connections {
                                            target: lookControl.Window.window
                                            function onActiveChanged() {
                                                if (lookControl.Window.window && !lookControl.Window.window.active) lookControl.held = false
                                            }
                                        }
                                        RowLayout {
                                            id: lookHead
                                            Layout.fillWidth: true
                                            spacing: 8
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Text {
                                                    text: qsTr("Look-Steuerung")
                                                    color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 13; font.weight: Font.DemiBold
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: gtaLooks.csIndex < 0 ? qsTr("Kein Farb-Knoten in der Kette")
                                                        : gtaLooks.cs.enabled ? qsTr("Aus = Looks, Farbe und Effekte komplett aus (kostet dann keine Leistung)")
                                                        : qsTr("Ausgeschaltet - die Werte bleiben gespeichert, wirken aber nicht")
                                                    color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                                                    wrapMode: Text.Wrap
                                                }
                                            }
                                            VSwitch {
                                                objectName: "gta-colour-master"
                                                checked: gtaLooks.cs.enabled === true
                                                onToggled: checked => veyra.colorEnabled = checked
                                            }
                                            VButton {
                                                objectName: "gta-colour-reset"
                                                icon: true; ghost: true; iconName: "reset"; implicitWidth: 28; implicitHeight: 28
                                                tip: qsTr("Alles zurücksetzen - Farbe, Licht, Kurven, LUT usw. (Schärfe und Bloom bleiben)")
                                                enabled: gtaLooks.csIndex >= 0
                                                onClicked: {
                                                    if (veyra.resetColourGroup(-1)) veyra.setPreference("gtaLook", "")
                                                }
                                            }
                                            CardFold { id: looksFold; prefKey: "gtaFold_looks" }
                                        }
                                        // Veyra City: direkt unter der Look-Steuerung, im selben Stil (fetter Titel, Hinweis, Schalter rechts).
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Layout.topMargin: 0
                                            spacing: 8
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Text {
                                                    text: qsTr("%1 gedrückt halten für das Original").arg(veyra.shortcuts.hold || "V")
                                                    color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 13; font.weight: Font.DemiBold
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    wrapMode: Text.Wrap
                                                    text: qsTr("Taste unter Einstellungen → Shortcuts ändern")
                                                    color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                                                }
                                            }
                                            VSwitch {
                                                objectName: "gta-hold-compare"
                                                checked: veyra.preferences.holdCompare !== false
                                                onToggled: checked => veyra.setPreference("holdCompare", checked)
                                            }
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            // Halten für Original: gleicher Hintergrund wie Vor NR / Nach NR, vorne die
                                            // Taste (Einstellungen → Shortcuts), hinten das Auge.
                                            Rectangle {
                                                id: holdBtn
                                                objectName: "gta-original-hold"
                                                readonly property string key: veyra.preferences.holdCompare !== false ? (veyra.shortcuts.hold || "") : ""
                                                implicitWidth: holdRow.implicitWidth + 26
                                                implicitHeight: 30
                                                radius: Theme.rCtl
                                                color: Theme.light ? Theme.tint(0.06) : Qt.rgba(0, 0, 0, 0.28)
                                                border.width: 1
                                                border.color: Theme.stroke2
                                                // Innere Fläche wie die gewählte Option: beim Halten mit Akzent-Rand.
                                                Rectangle {
                                                    anchors.fill: parent; anchors.margins: 3
                                                    radius: 7
                                                    color: lookControl.held ? (Theme.light ? Theme.card : Qt.tint(Theme.card3, Theme.accentSoft)) : Theme.tint(0.08)
                                                    opacity: lookControl.held || holdArea.containsMouse ? 1 : 0
                                                    border.width: lookControl.held ? 1 : 0
                                                    border.color: Theme.accent
                                                    Behavior on opacity { NumberAnimation { duration: Theme.d(150) } }
                                                }
                                                Row {
                                                    id: holdRow
                                                    anchors.centerIn: parent
                                                    spacing: 7
                                                    Rectangle {
                                                        visible: holdBtn.key.length > 0
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: Math.max(18, keyText.implicitWidth + 10); height: 18
                                                        radius: 4
                                                        color: Theme.tint(0.06)
                                                        border.width: 1; border.color: Theme.stroke2
                                                        Text {
                                                            id: keyText
                                                            anchors.centerIn: parent
                                                            text: holdBtn.key
                                                            color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 11; font.weight: Font.Bold
                                                        }
                                                    }
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: lookControl.held ? qsTr("Loslassen") : qsTr("Halten für Original")
                                                        color: lookControl.held ? Theme.t1 : Theme.t2
                                                        font.family: Theme.fontUi; font.pixelSize: Theme.fsBody
                                                        font.weight: lookControl.held ? Font.DemiBold : Font.Medium
                                                    }
                                                    VIcon {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        name: "eye"; size: 14
                                                        color: lookControl.held ? Theme.accent : Theme.t2
                                                    }
                                                }
                                                MouseArea {
                                                    id: holdArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    acceptedButtons: Qt.LeftButton
                                                    onPressed: lookControl.held = true
                                                    onReleased: lookControl.held = false
                                                    onCanceled: lookControl.held = false
                                                }
                                                ToolTip.visible: holdArea.containsMouse && !lookControl.held
                                                ToolTip.delay: 500
                                                ToolTip.text: holdBtn.key.length > 0 ? qsTr("Gedrückt halten (oder Taste %1) zeigt das Originalbild").arg(holdBtn.key)
                                                                                     : qsTr("Gedrückt halten zeigt das Originalbild")
                                            }
                                            Item { Layout.fillWidth: true }
                                            VSeg {
                                                objectName: "gta-colour-placement"
                                                options: [{ id: "pre", label: qsTr("Vor NR") }, { id: "post", label: qsTr("Nach NR") }]
                                                current: gtaLooks.cs.afterNr ? "post" : "pre"
                                                onPicked: id => veyra.setColourAfterNr(id === "post")
                                            }
                                        }
                                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.stroke }
                                    }
                                    GridLayout {
                                        objectName: "gta-look-tiles"
                                        Layout.fillWidth: true
                                        columns: 2
                                        columnSpacing: 8; rowSpacing: 8
                                        Repeater {
                                            model: Looks.standard
                                            delegate: LookTile {
                                                required property var modelData
                                                active: gtaLooks.current === lookId
                                                onActivated: gtaLooks.apply(active ? "" : lookId, gtaLooks.amount)
                                                lookId: modelData.id; title: qsTr(modelData.name); note: qsTr(modelData.note)
                                                from: modelData.from; to: modelData.to
                                            }
                                        }
                                    }
                                    // Eigene Looks (aufklappbar): dieselben Presets wie in der Farbe-Karte.
                                    VSubGroup {
                                        id: customGroup
                                        objectName: "gta-custom-looks"
                                        Layout.fillWidth: true
                                        label: qsTr("Eigene Looks")
                                        count: gtaLooks.customLooks.length + Looks.pinned.length
                                        expanded: gtaLooks.current.startsWith("custom:") || Looks.pinned.some(l => l.id === gtaLooks.current)
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.topMargin: 4
                                            spacing: 8
                                            GridLayout {
                                                Layout.fillWidth: true
                                                columns: 2
                                                columnSpacing: 8; rowSpacing: 8
                                                // Veyra City: NR-Look und NR-Look Stark stehen immer zuerst - fest, ohne
                                                // Duplizieren/Überschreiben/Löschen (Werte in CityLooks.js).
                                                Repeater {
                                                    model: Looks.pinned
                                                    delegate: LookTile {
                                                        required property var modelData
                                                        active: gtaLooks.current === lookId
                                                        onActivated: gtaLooks.apply(active ? "" : lookId, gtaLooks.amount)
                                                        lookId: modelData.id; title: qsTr(modelData.name); note: qsTr(modelData.note)
                                                        from: modelData.from; to: modelData.to
                                                    }
                                                }
                                                Repeater {
                                                    model: gtaLooks.customLooks
                                                    delegate: LookTile {
                                                        required property var modelData
                                                        required property int index
                                                        // Verlauf aus den echten Werten des Looks (Schatten → Lichter).
                                                        readonly property var tones: Looks.previewColors(modelData)
                                                        custom: true
                                                        active: gtaLooks.current === lookId
                                                        onActivated: gtaLooks.apply(active ? "" : lookId, gtaLooks.amount)
                                                        lookId: "custom:" + modelData.name
                                                        title: modelData.name
                                                        note: qsTr("Eigener Look") + (modelData.lut ? " · LUT" : "")
                                                        from: tones[0]; to: tones[1]
                                                        onDuplicateRequested: veyra.duplicateColourLook(modelData.index)
                                                        onOverwriteRequested: veyra.saveColourLook(modelData.name, true)
                                                        onDeleteRequested: {
                                                            // [149]: erst alles merken - das Löschen entfernt diese Kachel sofort,
                                                            // danach waren gtaLooks und lookId nicht mehr erreichbar (Fehler im Log).
                                                            const bridge = veyra, wasActive = active, index = modelData.index
                                                            if (bridge.deleteColourLook(index) && wasActive) bridge.setPreference("gtaLook", "")
                                                        }
                                                    }
                                                }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                visible: gtaLooks.customLooks.length === 0
                                                text: qsTr("Noch keine eigenen Looks. Stell das Bild ein und speichere es hier - es erscheint auch bei den Farb-Presets.")
                                                color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                                                wrapMode: Text.Wrap
                                            }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                DialogTextField {
                                                    id: customName
                                                    objectName: "gta-custom-look-name"
                                                    Layout.fillWidth: true
                                                    placeholder: qsTr("Name des neuen Looks")
                                                    Keys.onReturnPressed: customSave.clicked()
                                                }
                                                VButton {
                                                    id: customSave
                                                    objectName: "gta-custom-look-save"
                                                    // Namen, die es schon gibt (eigene oder Standard-Looks), sind gesperrt -
                                                    // Überschreiben geht über das Symbol auf der Kachel.
                                                    readonly property string name: customName.text.trim().slice(0, 48)
                                                    readonly property bool exists: gtaLooks.customLooks.some(l => l.name === name)
                                                    readonly property bool reserved: Looks.looks.some(l => l.name.toLowerCase() === name.toLowerCase() || l.id === name.toLowerCase())
                                                    text: qsTr("Speichern")
                                                    enabled: name.length > 0 && !reserved && !exists && gtaLooks.csIndex >= 0
                                                    onClicked: {
                                                        if (veyra.saveColourLook(name, false)) {
                                                            customName.text = ""
                                                            veyra.setPreference("gtaLook", "custom:" + name)
                                                            veyra.setPreference("gtaLookAmount", 1)
                                                        }
                                                    }
                                                }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: customSave.reserved ? qsTr("Diesen Namen hat schon ein Standard-Look - bitte einen anderen wählen.")
                                                    : customSave.exists ? qsTr("Diesen Namen gibt es schon. Zum Überschreiben das Symbol oben auf der Kachel nutzen.")
                                                    : qsTr("Gespeichert wird alles: Farbe, Effekte, Kurven, LUT, Licht & Schärfe, Linse & Lichter.")
                                                color: customSave.reserved || customSave.exists ? Theme.warn : Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10
                                                wrapMode: Text.Wrap
                                            }
                                            Item { implicitHeight: 2 }
                                        }
                                    }
                                    VRow {
                                        Layout.fillWidth: true
                                        label: qsTr("Stärke")
                                        hint: qsTr("multipliziert Farbe und alle Effekte")
                                        value: gtaLooks.amount.toFixed(2)
                                        enabled: gtaLooks.current !== ""
                                        opacity: enabled ? 1 : 0.45
                                        VSlider {
                                            implicitWidth: 150
                                            from: 0; to: 2
                                            inputMax: 100   // eintippen geht bis 100
                                            value: gtaLooks.amount
                                            liveInterval: 120   // eigene Looks lesen beim Anwenden ihre Datei
                                            resettable: true; defaultValue: 1
                                            // Live im Bild beim Ziehen; gespeichert wird beim Loslassen.
                                            onMoved: v => {
                                                const k = Math.round(v * 100) / 100
                                                gtaLooks.apply(gtaLooks.current, k, true)
                                                if (!dragging) veyra.setPreference("gtaLookAmount", k)
                                            }
                                        }
                                    }
                                    // Veyra City: Effekte, Licht & Schärfe und LUT - jede Gruppe mit dem Pfeil rechts auf- und zuklappbar.
                                    // Die Looks bringen eigene Werte mit; hier lässt sich alles frei nachstellen.
                                    // Veyra City: Ueberschrift ueber allen Effekt-Gruppen (ueber der Trennlinie).
                                    Text {
                                        Layout.topMargin: 6
                                        text: qsTr("Effekte").toUpperCase()
                                        color: Theme.accent
                                        font.family: Theme.fontUi
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        font.letterSpacing: 1.6
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.stroke }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        VIcon { name: "sparkles"; size: 14; color: Theme.accent }
                                        Text { text: qsTr("Details & Tiefe"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Item { Layout.fillWidth: true }
                                        Text { text: qsTr("Textur, Klarheit, Dunst"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10 }
                                        VSwitch {
                                            objectName: "gta-effects-enabled"
                                            checked: !gtaLooks.isOff(13)
                                            onToggled: checked => gtaLooks.setOn(13, checked)
                                        }
                                        CollapseBox { open: gtaLooks.openEffects; onClicked: veyra.setPreference("gtaOpenEffects", !gtaLooks.openEffects) }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        visible: gtaLooks.openEffects
                                        Repeater {
                                            model: [
                                                { key: "texture", label: qsTr("Textur"), tip: qsTr("feine Details"), bit: 8 },
                                                { key: "clarity", label: qsTr("Klarheit"), tip: qsTr("Kontrast in den Mitteltönen"), bit: 9 },
                                                { key: "dehaze", label: qsTr("Dunst entfernen"), tip: qsTr("Schleier weg, mehr Tiefe"), bit: 10 }
                                            ]
                                            delegate: RowLayout {
                                                id: detailLine
                                                required property var modelData
                                                readonly property bool on: !gtaLooks.isOff(modelData.bit) && !gtaLooks.isOff(13)
                                                Layout.fillWidth: true
                                                spacing: 8
                                                EffectCheck {
                                                    checked: !gtaLooks.isOff(detailLine.modelData.bit)
                                                    dimmed: gtaLooks.isOff(13)
                                                    tip: detailLine.modelData.label
                                                    onToggled: on => gtaLooks.setOn(detailLine.modelData.bit, on)
                                                }
                                            VRow {
                                                id: detailRow
                                                readonly property var modelData: detailLine.modelData
                                                readonly property real current: gtaLooks.cs[modelData.key] !== undefined ? gtaLooks.cs[modelData.key] : 0
                                                objectName: "gta-effect-" + modelData.key
                                                Layout.fillWidth: true
                                                label: modelData.label
                                                hint: modelData.tip
                                                value: detailRow.current.toFixed(2)
                                                opacity: detailLine.on ? 1 : 0.45
                                                VSlider {
                                                    implicitWidth: 150
                                                    from: -100; to: 100; center: true; showCenterFill: true
                                                    value: detailRow.current
                                                    resettable: true; defaultValue: 0
                                                    onMoved: v => veyra.setColourParameter(detailRow.modelData.key, Math.round(v * 100) / 100)
                                                }
                                            }
                                            }
                                        }
                                    }
                                    // Schärfe & Kamera (vorher Licht & Schärfe): Gruppe 14
                                    Rectangle { Layout.fillWidth: true; Layout.topMargin: 6; implicitHeight: 1; color: Theme.stroke }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 2
                                        spacing: 6
                                        VIcon { name: "sun"; size: 13; color: Theme.accent }
                                        Text { text: qsTr("Schärfe & Kamera"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold }
                                        Item { Layout.fillWidth: true }
                                        Text { text: qsTr("0 = aus · 1 = Standard"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10 }
                                        VSwitch {
                                            objectName: "gta-light-enabled"
                                            checked: !gtaLooks.isOff(14)
                                            onToggled: checked => gtaLooks.setOn(14, checked)
                                        }
                                        CollapseBox { open: gtaLooks.openLight; onClicked: veyra.setPreference("gtaOpenLight", !gtaLooks.openLight) }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        visible: gtaLooks.openLight
                                        Repeater {
                                            model: [
                                                { key: "sharpen", label: qsTr("Schärfe"), tip: qsTr("Kanten knackiger"), to: 2, inputMax: 100, bit: 11, detent: 1, sub: "sharpen" },
                                                { key: "sharpenNoise", label: qsTr("Rauschschutz"), tip: qsTr("höher = Rauschen in dunklen Bereichen und in der Ferne wird nicht mitgeschärft, echte Kanten bleiben scharf · 0 = aus"), to: 100, whole: true, follow: 11, base: "sharpen", under: "sharpen" },
                                                { key: "fovZoom", label: qsTr("FOV"), tip: qsTr("engeres Sichtfeld: das Bild wird zur Mitte hin vergrößert (in Prozent) · HUD-Ränder werden mit abgeschnitten · 0 = aus"), to: 30, inputMax: 100, detent: 0, toggle: "fovOn" },
                                                { key: "chromaShift", label: qsTr("Aberration"), tip: qsTr("chromatisch: Farbsaum zum Bildrand hin"), to: 2, inputMax: 100, bit: 22, detent: 1 },
                                                { key: "vignette", label: qsTr("Vignette"), tip: qsTr("Ränder etwas dunkler"), to: 2, inputMax: 100, bit: 23, detent: 1 },
                                                { key: "grain", label: qsTr("Filmkorn"), tip: qsTr("feines Rauschen, jedes Bild anders"), to: 2, inputMax: 100, bit: 24, detent: 1 }
                                            ]
                                            delegate: CityFxLine {
                                                required property var modelData
                                                looks: gtaLooks
                                                spec: modelData
                                                groups: [14]
                                            }
                                        }
                                    }
                                    // Linse & Lichter: Gruppe 15 - Auto-Belichtung, Bloom, anamorphe Streifen und Lichtstrahlen
                                    Rectangle { Layout.fillWidth: true; Layout.topMargin: 6; implicitHeight: 1; color: Theme.stroke }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 2
                                        spacing: 6
                                        VIcon { name: "camera"; size: 13; color: Theme.accent }
                                        Text { text: qsTr("Linse & Lichter"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold }
                                        Item { Layout.fillWidth: true }
                                        Text { text: qsTr("0 = aus · 1 = Standard"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10 }
                                        VSwitch {
                                            objectName: "gta-lens-enabled"
                                            checked: !gtaLooks.isOff(15)
                                            onToggled: checked => gtaLooks.setOn(15, checked)
                                        }
                                        CollapseBox { open: gtaLooks.openLens; onClicked: veyra.setPreference("gtaOpenLens", !gtaLooks.openLens) }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        visible: gtaLooks.openLens
                                        Repeater {
                                            model: [
                                                { key: "autoExposure", label: qsTr("Auto-Belichtung"), tip: qsTr("passt sich langsam an hell und dunkel an"), to: 2, inputMax: 100, bit: 27, detent: 1 },
                                                { key: "bloom", label: qsTr("Bloom"), tip: qsTr("Lichter leuchten weich"), to: 2, inputMax: 100, bit: 12, detent: 1, sub: "bloom" },
                                                { key: "bloomThreshold", label: qsTr("Bloom-Schwelle"), tip: qsTr("niedriger = mehr leuchtet"), to: 1, follow: 12, base: "bloom", under: "bloom" },
                                                { key: "bloomColor", label: qsTr("Bloom-Farbe"), tip: qsTr("0 = weißes Leuchten · 1 = in der Farbe des Lichts (rot, orange, blau …)"), to: 1, follow: 12, base: "bloom", under: "bloom" },
                                                { key: "anamorphic", label: qsTr("Anamorphe Streifen"), tip: qsTr("waagerechte Lichtstreifen wie im Kino"), to: 2, inputMax: 100, bit: 20, detent: 1, sub: "streak" },
                                                { key: "anamorphicThreshold", label: qsTr("Streifen-Schwelle"), tip: qsTr("höher = weniger Streifen, nur die hellsten Lichter · über 1 nur noch sehr helle HDR-Lichter"), to: 2, follow: 20, base: "anamorphic", under: "streak" },
                                                { key: "godRays", label: qsTr("Lichtstrahlen"), tip: qsTr("Strahlen von Sonne und hellem Himmel"), to: 2, inputMax: 100, bit: 25, detent: 1, sub: "rays" },
                                                { key: "godRaysThreshold", label: qsTr("Strahlen-Schwelle"), tip: qsTr("höher = weniger Strahlen, nur die hellsten Lichter · über 1 nur noch sehr helle HDR-Lichter"), to: 2, follow: 25, base: "godRays", under: "rays" },
                                                { key: "godRaysLength", label: qsTr("Strahlen-Länge"), tip: qsTr("wie weit die Strahlen zum Licht reichen"), from: 0.1, to: 1, follow: 25, base: "godRays", under: "rays" },
                                                { key: "godRaysSmoothing", label: qsTr("Glättung"), tip: qsTr("etwa Sekunden · 0 = Strahlen folgen sofort · höher = ruhiger"), to: 10, follow: 25, base: "godRays", under: "rays" },
                                                // Veyra City [152]: Explosionslicht (Haken als Wert fireOn, läuft in ColorDetailPass)
                                                { key: "fireLight", label: qsTr("Explosionslicht"), tip: qsTr("Explosionen und Feuer werfen ihr farbiges Licht weit auf Boden, Autos und Wände · 0 = aus · 1 = Standard"), to: 2, inputMax: 100, detent: 1, toggle: "fireOn", sub: "fire" },
                                                { key: "fireRadius", label: qsTr("Radius"), tip: qsTr("wie weit das Licht reicht · 1 = Standard"), from: 0.3, to: 3, detent: 1, base: "fireLight", under: "fire", followToggle: "fireOn" },
                                                { key: "fireThreshold", label: qsTr("Explosionslicht-Schwelle"), tip: qsTr("höher = nur sehr helle Flächen wie Explosionen · niedriger = auch kleineres Feuer"), to: 1, base: "fireLight", under: "fire", followToggle: "fireOn" }
                                            ]
                                            delegate: CityFxLine {
                                                required property var modelData
                                                looks: gtaLooks
                                                spec: modelData
                                                groups: [15]
                                            }
                                        }
                                        // Experimentell: unten in Linse & Lichter, eigener Schalter (19), startet zugeklappt -
                                        // Linsenreflexe, Halo-Flare, Lichtsterne und Halation
                                        Rectangle { Layout.fillWidth: true; Layout.topMargin: 2; implicitHeight: 1; color: Theme.stroke; opacity: 0.6 }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Layout.topMargin: 2
                                            spacing: 6
                                            VIcon { name: "wand"; size: 13; color: Theme.accent }
                                            Text { text: qsTr("Experimentell"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold }
                                            Item { Layout.fillWidth: true }
                                            Text { text: qsTr("kann sich noch ändern"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10 }
                                            VSwitch {
                                                objectName: "gta-experimental-enabled"
                                                opacity: gtaLooks.isOff(15) ? 0.55 : 1
                                                checked: !gtaLooks.isOff(19)
                                                onToggled: checked => gtaLooks.setOn(19, checked)
                                            }
                                            CollapseBox { open: gtaLooks.openExperimental; onClicked: veyra.setPreference("gtaOpenExperimental", !gtaLooks.openExperimental) }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            visible: gtaLooks.openExperimental
                                            Repeater {
                                                model: [
                                                    { key: "lensGhosts", label: qsTr("Linsenreflexe"), tip: qsTr("farbige Flecken von hellen Lichtern"), to: 2, inputMax: 100, bit: 16, detent: 1, sub: "ghosts" },
                                                    { key: "lensGhostThreshold", label: qsTr("Reflexe-Schwelle"), tip: qsTr("niedriger = mehr Lichter spiegeln"), to: 1, follow: 16, base: "lensGhosts", under: "ghosts" },
                                                    { key: "flareHalo", label: qsTr("Halo-Flare"), tip: qsTr("Regenbogen-Ring und Reflexe"), to: 2, inputMax: 100, bit: 17, detent: 1, sub: "halo" },
                                                    { key: "flareThreshold", label: qsTr("Halo-Schwelle"), tip: qsTr("niedriger = mehr Lichter spiegeln"), to: 1, follow: 17, base: "flareHalo", under: "halo" },
                                                    { key: "flareCount", label: qsTr("Anzahl Reflexe"), tip: qsTr("0 = nur der Ring"), to: 16, whole: true, follow: 17, base: "flareHalo", under: "halo" },
                                                    { key: "flareDispersal", label: qsTr("Abstand"), tip: qsTr("Abstand der Reflexe zueinander"), to: 1, follow: 17, base: "flareHalo", under: "halo" },
                                                    { key: "flareSize", label: qsTr("Ring-Größe"), tip: qsTr("Abstand des Rings zur Bildmitte"), to: 1, follow: 17, base: "flareHalo", under: "halo" },
                                                    { key: "flareCaR", label: qsTr("Farbsaum Rot"), tip: qsTr("gleiche Werte = kein Farbsaum"), from: -0.1, to: 0.1, follow: 17, base: "flareHalo", under: "halo" },
                                                    { key: "flareCaG", label: qsTr("Farbsaum Grün"), tip: "", from: -0.1, to: 0.1, follow: 17, base: "flareHalo", under: "halo" },
                                                    { key: "flareCaB", label: qsTr("Farbsaum Blau"), tip: "", from: -0.1, to: 0.1, follow: 17, base: "flareHalo", under: "halo" },
                                                    { key: "starburst", label: qsTr("Lichtsterne"), tip: qsTr("Strahlen um Laternen und Scheinwerfer"), to: 2, inputMax: 100, bit: 18, detent: 1, sub: "star" },
                                                    { key: "starThreshold", label: qsTr("Sterne-Schwelle"), tip: qsTr("niedriger = mehr Lichter strahlen"), to: 1, follow: 18, base: "starburst", under: "star" },
                                                    { key: "starRays", label: qsTr("Strahlen"), tip: qsTr("Anzahl der Strahlen"), from: 4, to: 8, whole: true, step: 2, follow: 18, base: "starburst", under: "star" },
                                                    { key: "starLength", label: qsTr("Länge"), tip: qsTr("1 = Standard"), from: 0.2, to: 3, follow: 18, base: "starburst", detent: 1, under: "star" },
                                                    { key: "starRotation", label: qsTr("Drehung"), tip: qsTr("Grad"), to: 180, whole: true, follow: 18, base: "starburst", under: "star" },
                                                    { key: "starChroma", label: qsTr("Farbsaum"), tip: qsTr("Farbe zum Ende der Strahlen"), to: 1, follow: 18, base: "starburst", under: "star" },
                                                    { key: "halation", label: qsTr("Halation"), tip: qsTr("rötlicher Schimmer um helle Kanten"), to: 2, inputMax: 100, bit: 21, detent: 1 }
                                                ]
                                                delegate: CityFxLine {
                                                    required property var modelData
                                                    looks: gtaLooks
                                                    spec: modelData
                                                    groups: [15, 19]
                                                }
                                            }
                                        }
                                        // Veyra City [147]: Comic (GTA-Artwork-Stil) - unten in Experimentell, eigener Schalter (comicOn,
                                        // ein Wert, kein Bit), startet zugeklappt. Konturen, gemalte Flächen und Farbstufen (CityLensCompose).
                                        Rectangle { Layout.fillWidth: true; Layout.topMargin: 2; implicitHeight: 1; color: Theme.stroke; opacity: 0.6 }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Layout.topMargin: 2
                                            spacing: 6
                                            VIcon { name: "palette"; size: 13; color: Theme.accent }
                                            Text { text: qsTr("Comic"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold }
                                            Item { Layout.fillWidth: true }
                                            Text { text: qsTr("GTA-Artwork-Stil"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10 }
                                            VSwitch {
                                                objectName: "gta-comic-enabled"
                                                opacity: gtaLooks.isOff(15) || gtaLooks.isOff(19) ? 0.55 : 1
                                                checked: gtaLooks.fxValue("comicOn") > 0.5
                                                onToggled: checked => veyra.setColourParameter("comicOn", checked ? 1 : 0)
                                            }
                                            CollapseBox { open: gtaLooks.openComic; onClicked: veyra.setPreference("gtaOpenComic", !gtaLooks.openComic) }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            visible: gtaLooks.openComic
                                            Repeater {
                                                model: [
                                                    { key: "ink", label: qsTr("Konturen"), tip: qsTr("dunkle, gezeichnete Linien an den Kanten wie Tusche · 0 = aus · 1 = Standard · höher = mehr und kräftigere Linien"), to: 2, detent: 1, toggle: "inkOn", followToggle: "comicOn", sub: "ink" },
                                                    { key: "inkWidth", label: qsTr("Linien-Dicke"), tip: qsTr("1 = Standard"), from: 0.5, to: 4, detent: 1, base: "ink", under: "ink", followToggle: "inkOn" },
                                                    { key: "inkEdge", label: qsTr("Konturen-Schwelle"), tip: qsTr("höher = nur deutliche Kanten, weniger Linien in Laub und Rauschen"), from: 0.005, to: 0.3, base: "ink", under: "ink", followToggle: "inkOn" },
                                                    { key: "inkTint", label: qsTr("Linien-Farbe"), tip: qsTr("0 = schwarz · 1 = dunkle Farbe des Bilds"), to: 1, base: "ink", under: "ink", followToggle: "inkOn" },
                                                    { key: "paint", label: qsTr("Gemalte Flächen"), tip: qsTr("glättet Flächen wie gemalt, Kanten bleiben scharf · 0 = aus · 1 = Standard · höher = gröber"), to: 2, detent: 1, toggle: "paintOn", followToggle: "comicOn", sub: "paint" },
                                                    { key: "paintSize", label: qsTr("Pinselgröße"), tip: qsTr("größer = gröbere, flächigere Pinselstriche"), from: 0.5, to: 4, detent: 1, base: "paint", under: "paint", followToggle: "paintOn" },
                                                    { key: "poster", label: qsTr("Farbstufen"), tip: qsTr("harte Licht- und Schattenstufen wie beim Cel-Shading · 0 = aus · 1 = Standard · höher = härter"), to: 2, detent: 1, toggle: "posterOn", followToggle: "comicOn", sub: "poster" },
                                                    { key: "posterLevels", label: qsTr("Anzahl Stufen"), tip: qsTr("weniger = härter"), from: 2, to: 12, whole: true, base: "poster", under: "poster", followToggle: "posterOn" },
                                                    { key: "posterSoft", label: qsTr("Weichheit"), tip: qsTr("0 = harte Kanten zwischen den Stufen"), to: 1, base: "poster", under: "poster", followToggle: "posterOn" }
                                                ]
                                                delegate: CityFxLine {
                                                    required property var modelData
                                                    looks: gtaLooks
                                                    spec: modelData
                                                    groups: [15, 19]
                                                }
                                            }
                                        }
                                    }
                                    // LUT
                                    Rectangle { Layout.fillWidth: true; Layout.topMargin: 6; implicitHeight: 1; color: Theme.stroke }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 2
                                        spacing: 6
                                        VIcon { name: "palette"; size: 13; color: Theme.accent }
                                        Text { Layout.fillWidth: true; text: "LUT"; color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold }
                                        // An/aus zum Vergleichen - schaltet den LUT-Teil um (Bypass), die Stärke bleibt.
                                        VSwitch {
                                            objectName: "gta-lut-enabled"
                                            checked: ((gtaLooks.cs.groupBypassMask || 0) & (1 << 6)) === 0
                                            onToggled: checked => {
                                                const m = gtaLooks.cs.groupBypassMask || 0
                                                veyra.setColourOption("groupBypassMask", checked ? (m & ~(1 << 6)) : (m | (1 << 6)))
                                            }
                                        }
                                        CollapseBox { open: gtaLooks.openLut; onClicked: veyra.setPreference("gtaOpenLut", !gtaLooks.openLut) }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        visible: gtaLooks.openLut
                                        VRow {
                                            Layout.fillWidth: true
                                            label: qsTr("LUT-Datei")
                                            VSelect {
                                                objectName: "gta-lut-select"
                                                implicitWidth: 170
                                                value: gtaLooks.cs.lutName ? gtaLooks.cs.lutName : qsTr("Keine")
                                                options: [{ id: "", label: qsTr("Keine LUT") }].concat((veyra.lutLibrary || []).map(n => ({ id: n, label: n })))
                                                onPicked: id => veyra.setColourLut(id)
                                            }
                                        }
                                        VRow {
                                            id: lutRow
                                            readonly property real current: gtaLooks.cs.lutStrength !== undefined ? gtaLooks.cs.lutStrength : 100
                                            readonly property real defaultStrength: {
                                                const p = (veyra.colourParameters || []).find(x => x.name === "lutStrength")
                                                return p && p.defaultValue !== undefined ? p.defaultValue : 100
                                            }
                                            Layout.fillWidth: true
                                            label: qsTr("LUT-Stärke")
                                            value: lutRow.current.toFixed(2)
                                            enabled: !!gtaLooks.cs.lutName
                                            opacity: enabled ? 1 : 0.45
                                            VSlider {
                                                implicitWidth: 150
                                                from: 0; to: 100
                                                value: lutRow.current
                                                resettable: true; defaultValue: lutRow.defaultStrength
                                                onMoved: v => veyra.setColourParameter("lutStrength", Math.round(v * 100) / 100)
                                            }
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            VButton {
                                                objectName: "gta-lut-import"
                                                text: qsTr(".cube importieren…"); ghost: true
                                                onClicked: veyra.importLutDialog()
                                            }
                                            Item { Layout.fillWidth: true }
                                            VSeg {
                                                options: [{ id: "0", label: "Cineon" }, { id: "1", label: "sRGB" }, { id: "2", label: "PQ" }]
                                                current: String(gtaLooks.cs.lutInputSpace !== undefined ? gtaLooks.cs.lutInputSpace : 1)
                                                onPicked: id => veyra.setColourOption("lutInputSpace", Number(id))
                                            }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("Ein Look stellt Licht, Farbe, Effekte, Kurven, Mischer, Farbkorrektur, LUT-Stärke und Licht & Schärfe ein - eigene Werte dort werden ersetzt. Die LUT-Datei und Kalibrieren bleiben (eigene Looks bringen ihre LUT mit). Feinschliff danach unter Bildqualität → Farbe.")
                                        color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }

                            CitySection { objectName: "gta-sec-hud"; title: qsTr("HUD-Schutz"); hint: qsTr("Minimap, Anzeigen und Untertitel scharf halten"); foldable: false }
                            // Veyra City: HUD-Schutz. Eigene Bereiche (max. 4, Grenze der Engine), quellnormiert
                            // gespeichert in prefs "gtaHudRegions"; die eingeschalteten gehen als HUD-Bereiche an die
                            // Frame-Generation. Abgerundet und Dreieck schützen ihren umgebenden Rahmen.
                            Rectangle {
                                id: gtaHud
                                objectName: "gta-hud-card"
                                Layout.fillWidth: true
                                implicitHeight: (hudFold.folded ? gtaHudHead.implicitHeight : gtaHudBody.implicitHeight) + 18
                                clip: true
                                radius: Theme.rCard
                                color: Theme.card2
                                border.width: Theme.boxBorder
                                border.color: gtaHud.on ? Theme.accent : Theme.stroke
                                readonly property bool on: veyra.preferences.gtaHud === true
                                readonly property bool fgPresent: (veyra.chain || []).some(n => n.type === "frame-generation")
                                // Dieselben Farben wie die Akzentfarben (Darstellung).
                                readonly property var colourIds: ["orange", "white", "pink", "sunset", "lavender", "ocean", "peach"]
                                // Dieselben Namen wie im Info-Fenster der Akzentfarben.
                                function colourName(id) {
                                    if (id === "orange") return Theme.dusk ? qsTr("日落渐变") : Theme.light ? qsTr("琥珀橙") : qsTr("橙色")
                                    if (id === "white") return Theme.light ? qsTr("石墨黑") : qsTr("白色光晕")
                                    return ({ pink: "Vice Pink", sunset: "Sunset Orange", lavender: qsTr("Lavendel"), ocean: qsTr("Ozean-Türkis"), peach: qsTr("Pfirsich") })[id] || id
                                }
                                function colourOf(id) { const t = Theme.cityTint(id) || Theme.cityTint("pink"); return Qt.rgba(t[0], t[1], t[2], 1) }
                                // "Abgerundet" ist ein Schalter beim Rechteck (Form "round" = Rechteck mit Rundung).
                                readonly property var shapeOptions: [{ id: "rect", label: qsTr("Rechteck") }, { id: "circle", label: qsTr("Kreis") }, { id: "triangle", label: qsTr("Dreieck") }]
                                // Beim ersten Einschalten: ein Bereich in der Bildmitte.
                                readonly property var defaults: [
                                    { name: qsTr("Bereich %1").arg(1), shape: "rect", cx: 0.5, cy: 0.5, w: 0.25, h: 0.25, scale: 100, radius: 20, color: "pink", on: true }
                                ]
                                // Während ein Regler gezogen wird: nur ein Entwurf (Vorschau im Bild), gespeichert und an
                                // die Engine übergeben wird erst beim Loslassen - sonst baut Veyra bei jedem Schritt neu auf.
                                property var draft: null
                                readonly property var regions: draft ? draft : veyra.preferences.gtaHudRegions !== undefined ? veyra.preferences.gtaHudRegions : defaults
                                property int openIndex: -1
                                property bool applying: false
                                function copy() { return JSON.parse(JSON.stringify(gtaHud.regions)) }
                                function store(list) { veyra.setPreference("gtaHudRegions", list); Qt.callLater(gtaHud.apply) }
                                function edit(index, key, value, live) {
                                    const l = copy()
                                    const r = l[index]
                                    // "Gleichmäßig" aus: Breite wächst nach rechts, Höhe nach oben - die Ecke unten links bleibt stehen.
                                    if (r.sym === false && (key === "w" || key === "h")) {
                                        const s = (r.scale || 100) / 100
                                        if (key === "w") r.cx = clamp01(r.cx + (value - r.w) * s / 2)
                                        else r.cy = clamp01(r.cy - (value - r.h) * s / 2)
                                    }
                                    r[key] = value
                                    if (live) {
                                        gtaHud.draft = l
                                        const n = gtaHud.activeNumber(index)
                                        if (gtaHud.on && n > 0) {
                                            const b = gtaHud.bounds(l[index])
                                            b.shape = l[index].shape; b.radius = l[index].radius
                                            veyra.previewMaskRegion(n - 1, b)
                                        }
                                        return
                                    }
                                    gtaHud.draft = null
                                    store(l)
                                }
                                function clamp01(v) { return Math.max(0, Math.min(1, v)) }
                                function bounds(r) {
                                    const s = (r.scale || 100) / 100
                                    let w = r.w * s, h = r.h * s
                                    const left = clamp01(r.cx - w / 2), right = clamp01(r.cx + w / 2)
                                    const top = clamp01(r.cy - h / 2), bottom = clamp01(r.cy + h / 2)
                                    return { left: left, top: top, right: Math.max(right, left + 0.002), bottom: Math.max(bottom, top + 0.002),
                                             ellipse: r.shape === "circle" || r.shape === "oval" }
                                }
                                function activeNumber(index) {
                                    if (gtaHud.regions[index].on === false) return 0
                                    let n = 0
                                    for (let k = 0; k <= index; ++k) if (gtaHud.regions[k].on !== false) ++n
                                    return n
                                }
                                function apply() {
                                    gtaHud.applying = true
                                    if (!gtaHud.on) {
                                        veyra.setMaskRegions(true, [])
                                        if (veyra.hudProtect === 2) veyra.hudProtect = 0
                                    } else {
                                        veyra.hudProtect = 2
                                        veyra.setMaskRegions(true, gtaHud.regions.filter(r => r.on !== false).map(r => gtaHud.bounds(r)))
                                    }
                                    gtaHud.applying = false
                                }
                                // Beim Start: eingeschalteter HUD-Schutz, aber Veyra steht nicht im Bereichs-Modus
                                // (z. B. nach einem früheren Stand) - die Bereiche einmal neu setzen.
                                Component.onCompleted: if (gtaHud.on && veyra.hudProtect !== 2) Qt.callLater(gtaHud.apply)
                                function nudge(index, dx, dy) {
                                    const l = copy()
                                    l[index].cx = clamp01(l[index].cx + dx); l[index].cy = clamp01(l[index].cy + dy)
                                    store(l)
                                }
                                function add() {
                                    const l = copy()
                                    if (l.length >= 4) return
                                    const used = l.map(r => r.color)
                                    const colour = gtaHud.colourIds.find(c => used.indexOf(c) < 0) || "pink"
                                    l.push({ name: qsTr("Bereich %1").arg(l.length + 1), shape: "rect", cx: 0.5, cy: 0.5, w: 0.25, h: 0.25, scale: 100, radius: 20, color: colour, on: true })
                                    gtaHud.openIndex = l.length - 1
                                    store(l)
                                }
                                function home(r) { return { cx: 0.5, cy: 0.5, w: 0.25, h: 0.25 } }
                                // Zurücksetzen: GTA-Bereiche auf ihre gemessene Lage, eigene Bereiche in die Bildmitte.
                                function resetRegion(index) {
                                    const l = copy()
                                    const g = gtaHud.home(l[index])
                                    l[index].cx = g.cx; l[index].cy = g.cy; l[index].w = g.w; l[index].h = g.h
                                    l[index].scale = 100; l[index].radius = 20
                                    store(l)
                                }
                                function remove(index) { const l = copy(); l.splice(index, 1); gtaHud.openIndex = -1; store(l) }
                                // Ein im Bild verschobener Rahmen wird in die gespeicherten Bereiche übernommen.
                                Connections {
                                    target: veyra
                                    function onProtectionChanged() {
                                        if (gtaHud.applying || !gtaHud.on || veyra.hudProtect !== 2) return
                                        const engine = (veyra.exclusionState && veyra.exclusionState.regions) || []
                                        const l = gtaHud.copy()
                                        const active = []
                                        for (let k = 0; k < l.length; ++k) if (l[k].on !== false) active.push(k)
                                        let changed = false
                                        for (const e of engine) {
                                            const k = active[e.index]
                                            if (k === undefined) continue
                                            const cx = (e.left + e.right) / 2, cy = (e.top + e.bottom) / 2
                                            if (Math.abs(cx - l[k].cx) > 0.001 || Math.abs(cy - l[k].cy) > 0.001) { l[k].cx = cx; l[k].cy = cy; changed = true }
                                        }
                                        if (changed) veyra.setPreference("gtaHudRegions", l)
                                    }
                                }
                                ColumnLayout {
                                    id: gtaHudBody
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.leftMargin: 12; anchors.rightMargin: 12; anchors.topMargin: 8
                                    spacing: 2
                                    VRow {
                                        id: gtaHudHead
                                        label: qsTr("Einschalten")
                                        hint: qsTr("Schützt die Bereiche unten - kein Zeichnen nötig")
                                        RowLayout {
                                            spacing: 8
                                            VSwitch {
                                                objectName: "gta-hud-master"
                                                checked: gtaHud.on
                                                onToggled: checked => { veyra.setPreference("gtaHud", checked); Qt.callLater(gtaHud.apply) }
                                            }
                                            CardFold { id: hudFold; prefKey: "gtaFold_hud" }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        visible: gtaHud.on && !gtaHud.fgPresent
                                        text: qsTr("Schalte die KI-Frame-Generation ein - der HUD-Schutz arbeitet zusammen mit ihr.")
                                        color: Theme.warn
                                        font.family: Theme.fontUi; font.pixelSize: 11
                                        wrapMode: Text.Wrap
                                    }
                                    VRow {
                                        label: qsTr("Bereiche anzeigen")
                                        hint: qsTr("Rahmen mit Nummer im Bild - mit der Maus verschieben")
                                        enabled: gtaHud.on
                                        opacity: enabled ? 1 : 0.45
                                        VSwitch {
                                            objectName: "gta-hud-overlay"
                                            checked: veyra.exclusionOverlayVisible === true
                                            // Die Rahmen gibt es nur im Bereichs-Modus: steht der HUD-Schutz woanders, erst neu setzen.
                                            onToggled: checked => {
                                                if (checked && veyra.hudProtect !== 2) gtaHud.apply()
                                                veyra.exclusionOverlayVisible = checked
                                            }
                                        }
                                    }
                                    VRow {
                                        label: qsTr("Schutzart")
                                        hint: veyra.hudAllEffects ? qsTr("HUD bleibt komplett original - auch ohne Farbe und Schärfe")
                                                                  : qsTr("HUD ohne Zwischenbild-Schlieren, Effekte wirken weiter")
                                        VSeg {
                                            objectName: "gta-hud-scope"
                                            options: [{ id: "fg", label: qsTr("Nur Frame-Gen") }, { id: "all", label: qsTr("Alle Effekte") }]
                                            current: veyra.hudAllEffects ? "all" : "fg"
                                            onPicked: id => veyra.hudAllEffects = (id === "all")
                                        }
                                    }
                                    VRow {
                                        label: qsTr("Untertitel")
                                        hint: qsTr("Eingebrannte Untertitel ohne Schlieren")
                                        VSwitch {
                                            objectName: "gta-hud-subtitles"
                                            checked: veyra.subtitleHold === true
                                            onToggled: checked => veyra.subtitleHold = checked
                                        }
                                    }

                                    // --- Bereiche ---------------------------------------------
                                    Repeater {
                                        // Zahl statt Liste: die Karten bleiben beim Ziehen der Regler bestehen.
                                        model: gtaHud.regions.length
                                        delegate: Rectangle {
                                            id: regionCard
                                            required property int index
                                            readonly property var modelData: gtaHud.regions[index] || ({})
                                            readonly property bool expanded: gtaHud.openIndex === index
                                            readonly property color tone: gtaHud.colourOf(modelData.color)
                                            readonly property int number: gtaHud.activeNumber(index)
                                            Layout.fillWidth: true
                                            Layout.topMargin: 4
                                            implicitHeight: regionCol.implicitHeight + 12
                                            radius: 10
                                            color: Theme.light ? Theme.tint(0.06) : Qt.rgba(0, 0, 0, 0.22)
                                            border.width: 1
                                            border.color: expanded ? tone : Theme.stroke2
                                            opacity: modelData.on === false ? 0.6 : 1
                                            ColumnLayout {
                                                id: regionCol
                                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                                anchors.margins: 6; anchors.leftMargin: 10; anchors.rightMargin: 8
                                                spacing: 4
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 8
                                                    Rectangle {
                                                        implicitWidth: 22; implicitHeight: 22; radius: 11
                                                        color: regionCard.tone
                                                        Text { anchors.centerIn: parent; text: regionCard.number > 0 ? regionCard.number : "–"
                                                               color: regionCard.modelData.color === "white" ? "#1A0D14" : "#FFFFFF"
                                                               font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.Bold }
                                                    }
                                                    DialogTextField {
                                                        Layout.fillWidth: true
                                                        implicitHeight: 28
                                                        text: regionCard.modelData.name
                                                        placeholder: qsTr("Name")
                                                        onEdited: t => { if (t !== regionCard.modelData.name) gtaHud.edit(regionCard.index, "name", t) }
                                                    }
                                                    VSwitch {
                                                        objectName: "gta-hud-on-" + regionCard.index
                                                        checked: regionCard.modelData.on !== false
                                                        onToggled: checked => gtaHud.edit(regionCard.index, "on", checked)
                                                    }
                                                    VButton {
                                                        icon: true; ghost: true; iconName: "sliders"; implicitWidth: 28; implicitHeight: 28
                                                        tip: regionCard.expanded ? qsTr("Einstellungen schließen") : qsTr("Form, Position, Größe und Farbe")
                                                        onClicked: gtaHud.openIndex = regionCard.expanded ? -1 : regionCard.index
                                                    }
                                                    VButton {
                                                        objectName: "gta-hud-lock-" + regionCard.index
                                                        icon: true; ghost: regionCard.modelData.lock !== true; primary: regionCard.modelData.lock === true
                                                        iconName: "lock"; implicitWidth: 28; implicitHeight: 28
                                                        tip: regionCard.modelData.lock === true ? qsTr("Gesperrt - im Bild nicht verschiebbar (zum Entsperren klicken)")
                                                                                               : qsTr("Position sperren - im Bild nicht mehr mit der Maus verschiebbar")
                                                        onClicked: gtaHud.edit(regionCard.index, "lock", regionCard.modelData.lock !== true)
                                                    }
                                                    VButton {
                                                        icon: true; ghost: true; iconName: "reset"; implicitWidth: 28; implicitHeight: 28
                                                        tip: qsTr("Position und Größe zurücksetzen")
                                                        onClicked: gtaHud.resetRegion(regionCard.index)
                                                    }
                                                    VButton {
                                                        icon: true; ghost: true; iconName: "trash"; implicitWidth: 28; implicitHeight: 28
                                                        tip: qsTr("Bereich löschen")
                                                        onClicked: gtaHud.remove(regionCard.index)
                                                    }
                                                }
                                                ColumnLayout {
                                                    visible: regionCard.expanded
                                                    Layout.fillWidth: true
                                                    spacing: 2
                                                    VRow {
                                                        label: qsTr("Form")
                                                        VSeg {
                                                            options: gtaHud.shapeOptions
                                                            current: regionCard.modelData.shape === "oval" ? "circle" : regionCard.modelData.shape === "round" ? "rect" : regionCard.modelData.shape
                                                            onPicked: id => { if (!(id === "rect" && regionCard.modelData.shape === "round")) gtaHud.edit(regionCard.index, "shape", id) }
                                                        }
                                                    }
                                                    VRow {
                                                        label: qsTr("Größe")
                                                        value: Math.round(regionCard.modelData.scale) + "%"
                                                        VSlider {
                                                            implicitWidth: 150
                                                            from: 0; to: 200; stepSize: 1
                                                            detent: 100; detentRange: 4
                                                            value: regionCard.modelData.scale
                                                            resettable: true; defaultValue: 100
                                                            onMoved: v => gtaHud.edit(regionCard.index, "scale", Math.round(v), dragging)
                                                        }
                                                    }
                                                    // Breite / Höhe wachsen vom Mittelpunkt aus in beide Richtungen.
                                                    VRow {
                                                        label: qsTr("Gleichmäßig")
                                                        hint: regionCard.modelData.sym === false
                                                              ? qsTr("Aus: Breite wächst nach rechts, Höhe nach oben - die Ecke unten links bleibt")
                                                              : qsTr("An: Breite und Höhe wachsen vom Mittelpunkt in beide Richtungen")
                                                        VSwitch {
                                                            objectName: "gta-hud-sym-" + regionCard.index
                                                            checked: regionCard.modelData.sym !== false
                                                            onToggled: checked => gtaHud.edit(regionCard.index, "sym", checked)
                                                        }
                                                    }
                                                    VRow {
                                                        label: qsTr("Breite")
                                                        value: ((regionCard.modelData.w || 0) * 100).toFixed(2) + "%"
                                                        VSlider {
                                                            implicitWidth: 150
                                                            from: 0.5; to: 100; stepSize: 0.01
                                                            value: (regionCard.modelData.w || 0) * 100
                                                            resettable: true; defaultValue: gtaHud.home(regionCard.modelData).w * 100
                                                            onMoved: v => gtaHud.edit(regionCard.index, "w", v / 100, dragging)
                                                        }
                                                    }
                                                    VRow {
                                                        label: qsTr("Höhe")
                                                        value: ((regionCard.modelData.h || 0) * 100).toFixed(2) + "%"
                                                        VSlider {
                                                            implicitWidth: 150
                                                            from: 0.5; to: 100; stepSize: 0.01
                                                            value: (regionCard.modelData.h || 0) * 100
                                                            resettable: true; defaultValue: gtaHud.home(regionCard.modelData).h * 100
                                                            onMoved: v => gtaHud.edit(regionCard.index, "h", v / 100, dragging)
                                                        }
                                                    }
                                                    VRow {
                                                        visible: regionCard.modelData.shape === "rect" || regionCard.modelData.shape === "round"
                                                        label: qsTr("Abgerundet")
                                                        hint: qsTr("Ecken des Rechtecks abrunden")
                                                        VSwitch {
                                                            objectName: "gta-hud-round-" + regionCard.index
                                                            checked: regionCard.modelData.shape === "round"
                                                            onToggled: checked => gtaHud.edit(regionCard.index, "shape", checked ? "round" : "rect")
                                                        }
                                                    }
                                                    VRow {
                                                        visible: regionCard.modelData.shape === "round"
                                                        label: qsTr("Rundung")
                                                        value: Math.round(regionCard.modelData.radius) + "%"
                                                        VSlider {
                                                            implicitWidth: 150
                                                            from: 0; to: 50; stepSize: 1
                                                            value: regionCard.modelData.radius
                                                            resettable: true; defaultValue: 20
                                                            onMoved: v => gtaHud.edit(regionCard.index, "radius", Math.round(v), dragging)
                                                        }
                                                    }
                                                    Text {
                                                        Layout.topMargin: 6
                                                        text: qsTr("Position")
                                                        color: Theme.t1
                                                        font.family: Theme.fontUi; font.pixelSize: 13; font.weight: Font.DemiBold
                                                    }
                                                    VRow {
                                                        label: qsTr("Links / Rechts")
                                                        value: ((regionCard.modelData.cx || 0) * 100).toFixed(2) + "%"
                                                        VSlider {
                                                            implicitWidth: 150
                                                            from: 0; to: 100; stepSize: 0.01
                                                            detent: 50; detentRange: 1.5
                                                            value: (regionCard.modelData.cx || 0) * 100
                                                            resettable: true; defaultValue: gtaHud.home(regionCard.modelData).cx * 100
                                                            onMoved: v => gtaHud.edit(regionCard.index, "cx", v / 100, dragging)
                                                        }
                                                    }
                                                    VRow {
                                                        label: qsTr("Oben / Unten")
                                                        value: ((regionCard.modelData.cy || 0) * 100).toFixed(2) + "%"
                                                        VSlider {
                                                            implicitWidth: 150
                                                            from: 0; to: 100; stepSize: 0.01
                                                            detent: 50; detentRange: 1.5
                                                            value: (regionCard.modelData.cy || 0) * 100
                                                            resettable: true; defaultValue: gtaHud.home(regionCard.modelData).cy * 100
                                                            onMoved: v => gtaHud.edit(regionCard.index, "cy", v / 100, dragging)
                                                        }
                                                    }
                                                    VRow {
                                                        label: qsTr("Farbe")
                                                        Row {
                                                            spacing: 12
                                                            Repeater {
                                                                model: gtaHud.colourIds
                                                                delegate: Rectangle {
                                                                    required property string modelData
                                                                    width: 20; height: 20; radius: 10
                                                                    color: gtaHud.colourOf(modelData)
                                                                    // Wie bei den Akzentfarben: Orange als Sonnenuntergang-Verlauf in der Abend-Palette.
                                                                    gradient: Theme.dusk && modelData === "orange" ? swatchSunset : undefined
                                                                    Gradient {
                                                                        id: swatchSunset
                                                                        orientation: Gradient.Horizontal
                                                                        GradientStop { position: 0.0; color: Theme.accentFrom }
                                                                        GradientStop { position: 1.0; color: Theme.accentTo }
                                                                    }
                                                                    // Veyra City: deutlich sichtbare Auswahl - Ring mit Abstand und ein Haken.
                                                                    Rectangle {
                                                                        visible: regionCard.modelData.color === parent.modelData
                                                                        anchors.centerIn: parent
                                                                        width: parent.width + 9; height: width; radius: width / 2
                                                                        color: "transparent"
                                                                        border.width: 2
                                                                        border.color: Theme.t1
                                                                    }
                                                                    VIcon {
                                                                        visible: regionCard.modelData.color === parent.modelData
                                                                        anchors.centerIn: parent
                                                                        name: "check"; size: 12
                                                                        color: (parent.modelData === "white" && !Theme.light) || parent.modelData === "peach" ? "#1A0D14" : parent.modelData === "default" ? Theme.t1 : "#FFFFFF"
                                                                    }
                                                                    HoverHandler { id: swatchHover; cursorShape: Qt.PointingHandCursor }
                                                                    TapHandler { onTapped: gtaHud.edit(regionCard.index, "color", parent.modelData) }
                                                                    ToolTip.visible: swatchHover.hovered
                                                                    ToolTip.text: gtaHud.colourName(modelData)
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 6
                                        Layout.bottomMargin: 2
                                        spacing: 6
                                        VButton {
                                            iconName: "plus"
                                            text: gtaHud.regions.length >= 4 ? qsTr("Maximal 4 Bereiche") : qsTr("Bereich hinzufügen")
                                            enabled: gtaHud.regions.length < 4
                                            onClicked: gtaHud.add()
                                        }
                                    }
                                }
                            }

                            CitySection { id: wantedSection; objectName: "gta-sec-wanted"; title: qsTr("Fahndungs-Look"); hint: qsTr("Reagiert auf die Polizei-Sterne"); foldable: false }
                            // Veyra City: Fahndungs-Look - Gruppe 30. CityWanted erkennt die Fahndungssterne oben rechts
                            // (und die rote/blaue Kompassleiste); Blaulicht am Rand (28) und roter Schimmer bei roten
                            // Sternen (29). Werte liegen in den Farb-Einstellungen wie Linse & Lichter (gtaLooks).
                            Rectangle {
                                id: gtaWanted
                                objectName: "gta-wanted-card"
                                readonly property bool on: !gtaLooks.isOff(30)
                                readonly property bool active: gtaWanted.on && (gtaLooks.fxValue("policeLights") > 0 || gtaLooks.fxValue("wantedGlow") > 0 || gtaLooks.fxValue("elsGlow") > 0 || gtaLooks.fxValue("ampelGlow") > 0)
                                Layout.fillWidth: true
                                implicitHeight: (wantedFold.folded ? gtaWantedHead.implicitHeight : gtaWantedBody.implicitHeight) + 20
                                clip: true
                                radius: Theme.rCard
                                color: Theme.card2
                                border.width: Theme.boxBorder
                                border.color: gtaWanted.active ? Theme.accent : Theme.stroke
                                ColumnLayout {
                                    id: gtaWantedBody
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: 10; anchors.leftMargin: 12; anchors.rightMargin: 12
                                    spacing: 8
                                    RowLayout {
                                        id: gtaWantedHead
                                        Layout.fillWidth: true
                                        spacing: 12
                                        Rectangle {
                                            implicitWidth: 30; implicitHeight: 30; radius: 8
                                            color: Qt.rgba(0.89, 0.33, 0.45, 0.18)
                                            VIcon { anchors.centerIn: parent; name: "alert"; size: 15; color: "#E2559C" }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text { text: qsTr("Fahndungs-Look"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 13; font.weight: Font.DemiBold }
                                            Text { Layout.fillWidth: true; text: qsTr("Erkennt Fahndungssterne (weiß, grau, blinkend, rot) und Kompass - auch vor hellem Himmel"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11; wrapMode: Text.Wrap }
                                        }
                                        VSwitch {
                                            objectName: "gta-wanted-enabled"
                                            checked: gtaWanted.on
                                            onToggled: checked => gtaLooks.setOn(30, checked)
                                        }
                                        CardFold { id: wantedFold; prefKey: "gtaFold_wanted" }
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.stroke }
                                    // Reihenfolge: Position, Stärke, Gleichmäßigkeit, Tempo, Reichweite.
                                    CitySubHead { title: qsTr("Blaulicht am Rand"); hint: qsTr("blinkt rot/blau am Bildrand, solange die Polizei dich sucht") }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 24
                                        spacing: 8
                                        enabled: gtaLooks.fxValue("policeLights") > 0
                                        opacity: enabled && gtaWanted.on && !gtaLooks.isOff(28) ? 1 : 0.45
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            Text { text: qsTr("Position"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 12 }
                                            Text { Layout.fillWidth: true; text: qsTr("wo es am Rand blinkt"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10; elide: Text.ElideRight }
                                        }
                                        VSelect {
                                            objectName: "gta-wanted-mode"
                                            implicitWidth: 160
                                            readonly property var choices: [{ id: "0", label: qsTr("Links/Rechts") }, { id: "1", label: qsTr("Oben/Unten") },
                                                      { id: "4", label: qsTr("Ecken") }, { id: "2", label: qsTr("Abwechselnd") }, { id: "3", label: qsTr("Zufällig") }]
                                            options: choices
                                            value: {
                                                const id = String(Math.round(gtaLooks.fxValue("policeMode")))
                                                const c = choices.find(x => x.id === id)
                                                return c ? c.label : ""
                                            }
                                            onPicked: id => veyra.setColourParameter("policeMode", Number(id))
                                        }
                                        Item { implicitWidth: 22; implicitHeight: 22 }
                                    }
                                    Repeater {
                                        model: [
                                            { key: "policeLights", label: qsTr("Blaulicht am Rand"), tip: qsTr("Stärke · weiße Sterne = voll, graue = leiser, blinkende = noch leiser, rote = aus"), to: 50, inputMax: 100, bit: 28, detent: 25, test: "policeForce" },
                                            { key: "policeRegular", label: qsTr("Gleichmäßigkeit"), tip: qsTr("1 = immer gleich · 0,35 = wie echte Streifenwagen · 0 = wild durcheinander"), to: 1, detent: 0.35, follow: 28, base: "policeLights" },
                                            { key: "policeSpeed", label: qsTr("Tempo"), tip: qsTr("wie schnell es blinkt · 1,2 = wie echte Streifenwagen"), from: 0.25, to: 3, inputMax: 100, detent: 1.2, follow: 28, base: "policeLights" },
                                            { key: "policeReach", label: qsTr("Reichweite"), tip: qsTr("wie weit das Blaulicht zur Bildmitte reicht"), from: 0.15, to: 1.2, inputMax: 100, detent: 0.5, follow: 28, base: "policeLights" }
                                        ]
                                        delegate: CityFxLine {
                                            required property var modelData
                                            looks: gtaLooks
                                            spec: modelData
                                            groups: [30]
                                        }
                                    }

                                    CitySubHead { title: qsTr("Suchgebiet"); hint: qsTr("rote Sterne: Verfolgung vorbei, du bist aber noch im Suchgebiet") }
                                    Repeater {
                                        model: [
                                            { key: "wantedGlow", label: qsTr("Suchgebiet-Look"), tip: qsTr("leicht entsättigt und kühl, dunkler Rand atmet, ein Hubschrauber-Scheinwerfer wandert langsam übers Bild · bewusst ohne Rot · Feinregler mit dem Pfeil"), to: 5, inputMax: 100, bit: 29, detent: 1, test: "testSearch", sub: "search" },
                                            { key: "searchSpot", label: qsTr("Scheinwerfer"), tip: qsTr("wie hell der Lichtkegel des Hubschraubers ist · 0 = aus"), to: 3, inputMax: 100, detent: 1, follow: 29, base: "wantedGlow", under: "search" },
                                            { key: "searchGrade", label: qsTr("Farbe"), tip: qsTr("wie kühl und entsättigt das Bild wird"), to: 3, inputMax: 100, detent: 1, follow: 29, base: "wantedGlow", under: "search" },
                                            { key: "searchVignette", label: qsTr("Dunkler Rand"), tip: qsTr("wie stark der atmende Rand abdunkelt"), to: 3, inputMax: 100, detent: 1, follow: 29, base: "wantedGlow", under: "search" }
                                        ]
                                        delegate: CityFxLine {
                                            required property var modelData
                                            looks: gtaLooks
                                            spec: modelData
                                            groups: [30]
                                        }
                                    }

                                    CitySubHead { title: qsTr("Licht in der Spielwelt"); hint: qsTr("Lampen im Bild werfen Licht auf Boden, Wände und Autos") }
                                    Repeater {
                                        model: [
                                            { key: "elsGlow", label: qsTr("Einsatzlicht (ELS)"), tip: qsTr("nur echte, blinkende Blaulichter (rot und blau im Wechsel): Schein um die Lampe und Licht im Blinktakt auf die Umgebung"), to: 5, inputMax: 100, detent: 1, toggle: "elsOn", test: "testEls" },
                                            { key: "elsReach", label: qsTr("Reichweite"), tip: qsTr("wie weit das Licht in die Umgebung fällt · 1 = gut ein Fünftel der Bildhöhe, 3 = fast das ganze Bild"), from: 0.3, to: 3, inputMax: 100, detent: 1 }
                                        ]
                                        delegate: CityFxLine {
                                            required property var modelData
                                            looks: gtaLooks
                                            spec: modelData
                                            groups: [30]
                                        }
                                    }
                                    VRow {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 24
                                        label: qsTr("Nur bei Fahndung")
                                        hint: qsTr("Einsatzlicht nur mit Sternen · aus = auch Streifenwagen ohne Fahndung leuchten")
                                        opacity: gtaWanted.on && gtaLooks.fxValue("elsGlow") > 0 && gtaLooks.fxValue("elsOn") > 0.5 ? 1 : 0.45
                                        VSwitch {
                                            objectName: "gta-els-wanted-only"
                                            checked: gtaLooks.fxValue("elsWantedOnly") > 0.5
                                            onToggled: checked => veyra.setColourParameter("elsWantedOnly", checked ? 1 : 0)
                                        }
                                    }

                                    CitySubHead { title: qsTr("Test & Anzeige"); hint: qsTr("zeigt, was die Erkennung gerade sieht (auch für Kampf-FX)") }
                                    VRow {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 24
                                        label: qsTr("Testanzeige")
                                        hint: qsTr("Kasten oben in der Mitte mit allem, was erkannt wird - Erklärung darunter")
                                        opacity: gtaWanted.on ? 1 : 0.45
                                        VSwitch {
                                            objectName: "gta-wanted-test"
                                            checked: gtaLooks.fxValue("wantedTest") > 0.5
                                            onToggled: checked => veyra.setColourParameter("wantedTest", checked ? 1 : 0)
                                        }
                                    }
                                    VRow {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 24
                                        label: qsTr("Messpunkte")
                                        hint: qsTr("zeigt direkt im Bild, wo gemessen wird (grün = erkannt, magenta = nicht)")
                                        opacity: gtaWanted.on ? 1 : 0.45
                                        VSwitch {
                                            objectName: "gta-debug-points"
                                            checked: gtaLooks.fxValue("debugPoints") > 0.5
                                            onToggled: checked => veyra.setColourParameter("debugPoints", checked ? 1 : 0)
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 24
                                        visible: gtaLooks.fxValue("wantedTest") > 0.5 || gtaLooks.fxValue("debugPoints") > 0.5
                                        text: qsTr("Testanzeige wie das GTA-HUD - links: LEBEN (rosa, Strich = letzter ruhiger Stand, rechte Hälfte = Bonus), TREFFER (rot), GEFECHT (gelb). Mitte: KOMPASS rot/blau, ZUSTAND (grau = graue Sterne, weiß = Verfolgung, gelb = Sterne blinken, lila = rote Sterne), BLAULICHT, SUCHGEBIET, unten das Fadenkreuz mit HIT (weiß/gelb) und KILL (rot). Rechts: STERNE (gold umrandet = gehaltene Stufe), SCHUSS (gelb) und die MUNITION, wie sie gelesen wird - Magazin grün, Reserve blau; die drei kleinen Kästchen = Munitions-Feld (oben = ohne Sterne, Mitte = Sterne, unten = mit roten Heat-Symbolen).\nMesspunkte: auf jedem Stern 10 Punkte auf den Zacken und 15 türkise in den Kerben · Linie unter dem Kompass · die drei Munitions-Felder (Punkte grün = Magazin, blau = Reserve) · Suchlinie (türkis = Leiste gefunden) und Punkte der Lebensleiste · türkises Fenster um das Fadenkreuz.")
                                        color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }

                            CitySection { objectName: "gta-sec-combat"; title: qsTr("Kampf-FX"); hint: qsTr("Reagiert auf Schüsse und Treffer"); foldable: false }
                            // Veyra City: Kampf-FX - CityWanted erkennt Schüsse an der Munitionsanzeige oben rechts und Treffer
                            // an der Lebensleiste oben links. Schalter combatOn, Stärken 0 = aus, 1 = Standard, bis 5.
                            Rectangle {
                                id: gtaCombat
                                objectName: "gta-combat-card"
                                readonly property bool on: gtaLooks.fxValue("combatOn") > 0.5
                                readonly property bool active: gtaCombat.on && (gtaLooks.fxValue("shotPunch") > 0 || gtaLooks.fxValue("combatLook") > 0 || gtaLooks.fxValue("hitFx") > 0 || gtaLooks.fxValue("markerFx") > 0)
                                Layout.fillWidth: true
                                implicitHeight: (combatFold.folded ? gtaCombatHead.implicitHeight : gtaCombatBody.implicitHeight) + 20
                                clip: true
                                radius: Theme.rCard
                                color: Theme.card2
                                border.width: Theme.boxBorder
                                border.color: gtaCombat.active ? Theme.accent : Theme.stroke
                                ColumnLayout {
                                    id: gtaCombatBody
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: 10; anchors.leftMargin: 12; anchors.rightMargin: 12
                                    spacing: 8
                                    RowLayout {
                                        id: gtaCombatHead
                                        Layout.fillWidth: true
                                        spacing: 12
                                        Rectangle {
                                            implicitWidth: 30; implicitHeight: 30; radius: 8
                                            color: Qt.rgba(0.96, 0.6, 0.32, 0.18)
                                            VIcon { anchors.centerIn: parent; name: "sparkles"; size: 15; color: "#F39A52" }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text { text: qsTr("Kampf-FX"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 13; font.weight: Font.DemiBold }
                                            Text { Layout.fillWidth: true; text: qsTr("Erkennt Schüsse, Treffer und Hitmarker am HUD"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11; wrapMode: Text.Wrap }
                                        }
                                        VSwitch {
                                            objectName: "gta-combat-enabled"
                                            checked: gtaCombat.on
                                            onToggled: checked => veyra.setColourParameter("combatOn", checked ? 1 : 0)
                                        }
                                        CardFold { id: combatFold; prefKey: "gtaFold_combat" }
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.stroke }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        opacity: gtaCombat.on ? 1 : 0.45
                                        Repeater {
                                            model: [
                                                { key: "combatLook", label: qsTr("Gefechts-Look"), tip: qsTr("während der Schießerei kälter, kontrastreicher, dunklerer Rand · Feinregler mit dem Pfeil"), to: 5, inputMax: 100, detent: 1, toggle: "combatLookOn", sub: "combat", test: "testCombat" },
                                                { key: "combatTint", label: qsTr("Kühle"), tip: qsTr("wie stark das Bild ins Kalte/Blaue geht"), to: 3, inputMax: 100, detent: 1, followToggle: "combatLookOn", base: "combatLook", under: "combat" },
                                                { key: "combatContrast", label: qsTr("Kontrast"), tip: qsTr("härtere Schatten und Lichter im Gefecht"), to: 3, inputMax: 100, detent: 1, followToggle: "combatLookOn", base: "combatLook", under: "combat" },
                                                { key: "combatDesat", label: qsTr("Entsättigung"), tip: qsTr("wie viel Farbe aus dem Bild geht"), to: 3, inputMax: 100, detent: 1, followToggle: "combatLookOn", base: "combatLook", under: "combat" },
                                                { key: "combatVignette", label: qsTr("Dunkler Rand"), tip: qsTr("wie stark der Rand abdunkelt"), to: 3, inputMax: 100, detent: 1, followToggle: "combatLookOn", base: "combatLook", under: "combat" },
                                                { key: "combatGrain", label: qsTr("Filmkorn"), tip: qsTr("zusätzliches Korn während des Gefechts"), to: 3, inputMax: 100, detent: 1, followToggle: "combatLookOn", base: "combatLook", under: "combat" },
                                                { key: "shotPunch", label: qsTr("Schuss-Punch"), tip: qsTr("jeder eigene Schuss: kurzer Kick · Feinregler mit dem Pfeil"), to: 5, inputMax: 100, detent: 1, toggle: "shotPunchOn", sub: "punch", test: "testShot", pulse: true },
                                                { key: "punchBright", label: qsTr("Helligkeit"), tip: qsTr("kurz heller beim Schuss"), to: 3, inputMax: 100, detent: 1, followToggle: "shotPunchOn", base: "shotPunch", under: "punch" },
                                                { key: "punchContrast", label: qsTr("Kontrast"), tip: qsTr("kurz kontrastreicher beim Schuss"), to: 3, inputMax: 100, detent: 1, followToggle: "shotPunchOn", base: "shotPunch", under: "punch" },
                                                { key: "punchShake", label: qsTr("Wackeln"), tip: qsTr("das Bild zuckt ein paar Pixel und federt zurück"), to: 3, inputMax: 100, detent: 1, followToggle: "shotPunchOn", base: "shotPunch", under: "punch" },
                                                { key: "punchChroma", label: qsTr("Farbsaum"), tip: qsTr("rot/blauer Rand zum Bildrand hin"), to: 3, inputMax: 100, detent: 1, followToggle: "shotPunchOn", base: "shotPunch", under: "punch" },
                                                { key: "punchZoom", label: qsTr("FOV-Zoom"), tip: qsTr("das Bild zoomt beim Schuss kurz hinein und federt zurück"), to: 3, inputMax: 100, detent: 1, followToggle: "shotPunchOn", base: "shotPunch", under: "punch" },
                                                { key: "hitFx", label: qsTr("Treffer-Effekt"), tip: qsTr("du wirst getroffen (Lebensleiste wird kürzer): roter Puls am Rand, kurz entsättigt und unscharf · Feinregler mit dem Pfeil"), to: 5, inputMax: 100, detent: 1, toggle: "hitFxOn", sub: "hit", test: "testHit", pulse: true },
                                                { key: "hitRed", label: qsTr("Roter Rand"), tip: qsTr("wie stark der Rand rot aufpulst"), to: 3, inputMax: 100, detent: 1, followToggle: "hitFxOn", base: "hitFx", under: "hit" },
                                                { key: "hitDesat", label: qsTr("Entsättigung"), tip: qsTr("wie grau und dunkel das Bild kurz wird"), to: 3, inputMax: 100, detent: 1, followToggle: "hitFxOn", base: "hitFx", under: "hit" },
                                                { key: "hitBlur", label: qsTr("Unschärfe"), tip: qsTr("wie verschwommen das Bild kurz wird"), to: 3, inputMax: 100, detent: 1, followToggle: "hitFxOn", base: "hitFx", under: "hit" },
                                                { key: "hitChroma", label: qsTr("Farbsaum"), tip: qsTr("rot/blauer Rand zum Bildrand hin"), to: 3, inputMax: 100, detent: 1, followToggle: "hitFxOn", base: "hitFx", under: "hit" },
                                                { key: "hitBlood", label: qsTr("Blutspritzer"), tip: qsTr("bei jedem Treffer spritzt Blut an den Bildrand · je weniger Leben, desto mehr - bei wenig Leben bleibt es stehen"), to: 3, inputMax: 100, detent: 1, followToggle: "hitFxOn", base: "hitFx", under: "hit" },
                                                { key: "markerFx", label: qsTr("Hitmarker-Effekt"), tip: qsTr("du triffst (Kreuz am Fadenkreuz): kurzer Kick · tödlich (rotes Kreuz): Kill-Moment, kurz fast schwarzweiß · Feinregler mit dem Pfeil"), to: 5, inputMax: 100, detent: 1, toggle: "markerFxOn", sub: "marker", test: "testMarker", pulse: true },
                                                { key: "markerKick", label: qsTr("Treffer-Kick"), tip: qsTr("wie hell die Bildmitte bei einem Treffer kurz aufleuchtet"), to: 3, inputMax: 100, detent: 1, followToggle: "markerFxOn", base: "markerFx", under: "marker" },
                                                { key: "markerZoom", label: qsTr("Zoom"), tip: qsTr("kurzer Zoom bei Treffer und Kill"), to: 3, inputMax: 100, detent: 1, followToggle: "markerFxOn", base: "markerFx", under: "marker" },
                                                { key: "killDesat", label: qsTr("Kill: Schwarzweiß"), tip: qsTr("wie viel Farbe beim Kill-Moment aus dem Bild geht · Test zeigt nur den Kill-Moment"), to: 3, inputMax: 100, detent: 1, followToggle: "markerFxOn", base: "markerFx", under: "marker", test: "testKill", pulse: true },
                                                { key: "killVignette", label: qsTr("Kill: Dunkler Rand"), tip: qsTr("wie stark der Rand beim Kill-Moment abdunkelt"), to: 3, inputMax: 100, detent: 1, followToggle: "markerFxOn", base: "markerFx", under: "marker" },
                                                { key: "markerTint", label: qsTr("Farbiger Rand"), tip: qsTr("gelbes Kreuz: Rand leuchtet kurz gelb · rotes Kreuz (Kill): Rand rot statt nur dunkel · weißes Kreuz bleibt ohne Farbe · 0 = aus"), to: 3, inputMax: 100, detent: 1, followToggle: "markerFxOn", base: "markerFx", under: "marker" }
                                            ]
                                            delegate: CityFxLine {
                                                required property var modelData
                                                looks: gtaLooks
                                                spec: modelData
                                                groups: []
                                            }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("Erkennung: Schuss = die linke Zahl oben rechts (Magazin) ändert sich und die rechte (Reserve) bleibt gleich - Nachladen, Wackeln oder Treffer lösen nichts aus · Treffer = die Lebensleiste oben links (auch der Bonus-Teil rechts) wird kürzer · Hitmarker = Kreuz um den Punkt des Fadenkreuzes (weiß/gelb = Treffer, rot = tödlich). Sichtbar machen: Testanzeige und Messpunkte im Fahndungs-Look. Test bei Schuss-Punch, Treffer und Hitmarker = Knopf: jeder Klick löst den Effekt einmal aus, wie ein echter Schuss; beim Gefechts-Look an/aus.")
                                        color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }

                            CitySection { objectName: "gta-sec-drive"; title: qsTr("Fahr-Look"); hint: qsTr("Dynamischer Look beim Fahren"); foldable: false }
                            GtaSoon { glyph: "play"; hue: "#F39A52"; name: qsTr("Fahr-Look"); note: qsTr("Erkennt Fahrten über die Minimap und passt das Bild an") }

                            CitySection { objectName: "gta-sec-cinema"; title: qsTr("Kino & Foto"); hint: qsTr("Filmlook und Screenshots"); foldable: false }
                            GtaSoon { glyph: "video"; hue: "#A47FD8"; name: qsTr("Kino-Modus"); note: qsTr("Kino-Balken, Filmkorn, Screenshot mit Veyra-City-Signatur") }
                        }

                        // --- 声音 -------------------------------------------------
                        ProAudioPanel {
                            id: audioCol
                            Layout.fillWidth: true
                            visible: root.tab === "audio"
                        }

                        // --- 显示 -------------------------------------------------
                        ProDisplayPanel {
                            id: displayCol
                            Layout.fillWidth: true
                            visible: root.tab === "display"
                        }

                        Item { Layout.preferredHeight: 12 }
                    }
                }
            }

            // Crisp top divider separating scrollable inspector body from pinned status footer.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.stroke
            }

            // .insp-foot
            RowLayout {
                id: inspFooter
                objectName: "pro-inspector-footer"
                Layout.fillWidth: true
                Layout.margins: insp.height < 240 ? 6 : 10
                spacing: 8
                VDot { Layout.alignment: Qt.AlignTop; Layout.topMargin: 5; off: !veyra.running; warn: veyra.captureRecovering; err: veyra.failed }
                Text {
                    id: inspectorStatus
                    objectName: "pro-inspector-status"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: veyra.statusText
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsSmall
                    wrapMode: Text.Wrap
                    maximumLineCount: insp.height < 240 ? 1 : 4
                    elide: Text.ElideRight
                    HoverHandler { id: inspectorStatusHover }
                    ToolTip.visible: inspectorStatusHover.hovered && inspectorStatus.truncated
                    ToolTip.text: inspectorStatus.text
                }
                VButton {
                    objectName: "pro-reset-current-page"
                    Layout.alignment: Qt.AlignTop
                    ghost: true
                    text: qsTr("全部还原")
                    tip: qsTr("还原画质、补帧与色彩设置")
                    // Veyra City: with a standard preset (Preset speichern -> "Als Standard"),
                    // resetting brings back that preset instead of empty factory settings.
                    readonly property var standardPreset: (veyra.presets || []).find(p => p.index === veyra.defaultPresetIndex)
                    onClicked: standardPreset
                        ? destroyConfirm.ask(qsTr("Auf deinen Standard zurücksetzen?"),
                            qsTr("Lädt dein Standard-Preset \"%1\" und ersetzt damit alle aktuellen Bild-, Zwischenbild- und Farbeinstellungen.").arg(standardPreset.name),
                            qsTr("全部还原"), () => veyra.applyPresetIndex(veyra.defaultPresetIndex))
                        : destroyConfirm.ask(qsTr("还原全部画质设置？"),
                        qsTr("将关闭并清除所有 NR 层、美颜层、超分、补帧、HDR、色彩、抗锯齿、遮罩与稳定设置，无法撤销。音频与显示设置不受影响。"),
                        qsTr("全部还原"), () => veyra.resetCurrentPage())
                }
            }
        }

        // Pinned non-layout overlay callout for sustained FG overload: never resizes
        // videoViewport, never cuts a videoCover hole over the native HWND, and never
        // shifts inspector scroll position.
        Rectangle {
            id: fgDowngradeCallout
            objectName: "fg-downgrade-callout"
            z: 20
            property string dismissedLabel: ""
            readonly property string label: veyra.fgDowngradeLabel || ""
            readonly property string resetKey: String(veyra.running === true) + "|" + String(veyra.sourceTitle || "")
                + "|" + String(veyra.fgEnabled === true) + "|" + String(veyra.fgBackendName || "")
                + "|" + String(veyra.fgMultiplier || 0) + "|" + String(veyra.vfgQuality || 0)
                + "|" + String(veyra.vfgFlowResolution || 0) + "|" + String(veyra.vfgHighFlowResolution || 0)
                + "|" + String(veyra.fgSmooth === true)
                + "|" + String(veyra.srEnabled === true) + "|" + String(veyra.nrAnyEnabled === true)
                + "|" + String((veyra.chain || []).length)
            onResetKeyChanged: dismissedLabel = ""
            onLabelChanged: if (label.length === 0) dismissedLabel = ""
            visible: label.length > 0 && label !== dismissedLabel && insp.height >= 160
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.bottomMargin: inspFooter.height + (insp.height < 240 ? 12 : 20) + 8
            height: fgCalloutRow.implicitHeight + 16
            radius: Theme.rCtl
            color: Theme.light ? Qt.rgba(0.99, 0.96, 0.90, 0.97) : Qt.rgba(0.16, 0.12, 0.08, 0.96)
            border.width: 1
            border.color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, Theme.light ? 0.50 : 0.55)
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: wheel => wheel.accepted = true }
            RowLayout {
                id: fgCalloutRow
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 6
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                spacing: 8
                VIcon { name: "alert"; size: 15; color: Theme.warn; Layout.alignment: Qt.AlignVCenter }
                VButton {
                    objectName: "fg-one-click-downgrade"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    primary: true
                    text: fgDowngradeCallout.label
                    tip: fgDowngradeCallout.label
                    onClicked: {
                        if (veyra.applyFgDowngrade) veyra.applyFgDowngrade()
                    }
                }
                VButton {
                    objectName: "fg-downgrade-dismiss"
                    icon: true
                    ghost: true
                    iconName: "x"
                    implicitWidth: 26
                    implicitHeight: 26
                    tip: qsTr("收起")
                    onClicked: fgDowngradeCallout.dismissedLabel = fgDowngradeCallout.label
                }
            }
        }
    }

    // Test hook (--menu, motion probe "menu"): open a header menu from its button.
    function openTestMenu(name) {
        if (name === "source") sourceMenu.openAt(sourceBtn, "down")
        else if (name === "preset") presetMenu.openAt(presetBtn, "down")
        else if (name === "subtitle") proCcMenu.openAt(proCcButton, "up")
    }
    readonly property real testMenuScale: sourceMenu.motionScale

    // The pill's 字幕 / 音轨 menus, for the video bar's buttons.
    VMenu {
        id: proCcMenu
        objectName: "pro-subtitle-menu"
        title: qsTr("字幕")
        items: (veyra.isCapture ? [] : [{ label: qsTr("关闭", "off"), checked: veyra.subtitlePrimary < 0, track: -1 }]
            .concat(veyra.subtitleTracks.map(t => ({ label: t.label, note: t.note, track: t.index,
                                                     disabled: !t.usable, checked: t.index === veyra.subtitlePrimary })))
            .concat([{ label: qsTr("加载外部字幕…"), icon: "import", act: "load" },
                     { sep: true }]))
            .concat([{ label: qsTr("游戏字幕增强"), note: veyra.gameSubStatus || veyra.gameSubDatabaseName,
                         checked: veyra.gameSubEnabled, act: "gamesub" },
                     { label: qsTr("字幕设置…"), note: qsTr("字体、字号、描边、位置、延时"), icon: "type", act: "dlg" },
                     { label: qsTr("实时翻译设置…"), icon: "type", act: "translation" }])
        onPicked: (i, o) => {
            if (o.act === "load") veyra.loadSubtitleDialog()
            else if (o.act === "gamesub") veyra.gameSubEnabled = !veyra.gameSubEnabled
            else if (o.act === "dlg") root.requestDialog("subtitle")
            else if (o.act === "translation") root.requestDialog("translation")
            else if (o.track !== undefined) veyra.subtitlePrimary = o.track
        }
    }
    PlayerAudioMenu {
        id: proAudioMenu
        objectName: "pro-audio-menu"
        backend: veyra
        onSettingsRequested: root.requestDialog("audio")
    }
    // pages-pro.js data-srcbtn: the open source first (checked), then the ways in.
    VMenu {
        id: sourceMenu
        title: qsTr("片源")
        items: (veyra.sourceName.length > 0
                ? [{ label: (veyra.isCapture ? qsTr("采集卡 · ") : "") + veyra.sourceName, note: veyra.sourceSummary,
                     checked: true, icon: "video", act: "" }] : [])
            .concat([{ label: qsTr("打开文件…"), icon: "folder", act: "file" },
                { label: qsTr("播放地址…"), icon: "cast", act: "network" },
                     { label: qsTr("PS5 串流…"), icon: "gamepad", act: "ps5" },
                     { label: qsTr("PC 串流…"), icon: "cast", act: "moonlight" },
                     { label: qsTr("Xbox 串流…"), icon: "gamepad", act: "xbox" },
                     { label: qsTr("屏幕捕获…"), icon: "monitor", act: "screen" },
                     { sep: true },
                     { label: qsTr("采集卡设置…"), icon: "settings", act: "capture" }])
        onPicked: (i, o) => {
            if (o.act === "file") veyra.openFileDialog()
            else if (o.act === "network") veyra.openNetworkDialog()
            else if (o.act === "ps5") veyra.openPs5Dialog()
            else if (o.act === "moonlight") veyra.openMoonlightDialog()
            else if (o.act === "xbox") veyra.openXboxDialog()
            else if (o.act === "screen") veyra.openScreenCaptureDialog()
            else if (o.act === "capture") veyra.openCaptureDialog()
        }
    }
    // The design puts 另存为 / 管理 in the professional page's preset menu.
    // presets.js VY.presetMenu(app, anchor, 'list').
    VMenu {
        id: presetMenu
        title: veyra.nodeMode === 1 ? qsTr("节点预设") : qsTr("预设与场景方案")
        readonly property var scenarios: veyra.nodeMode === 0
            ? (veyra.scenarioPresets || []).map(s => ({ label: s.label, note: s.note, tag: qsTr("方案"), scenario: s.id }))
            : []
        items: (scenarios.length > 0 ? [{ head: qsTr("推荐场景方案（按显卡自动适配）") }].concat(scenarios).concat([{ head: qsTr("已保存与内置预设") }]) : [])
            .concat(veyra.presets.filter(p => p.nodeMode === (veyra.nodeMode === 1))
                .map(p => ({ label: p.name, note: p.note, checked: p.name === veyra.currentPresetName,
                             tag: p.builtin ? qsTr("内置") : "", preset: p.index })))
            .concat([{ sep: true },
                     { label: qsTr("把当前设置另存为预设…"), icon: "plus", act: "save" },
                     { label: qsTr("管理预设…"), note: qsTr("重命名 · 复制 · 删除"), icon: "settings", act: "manage" }])
        onPicked: (i, o) => {
            if (o.act) root.requestDialog(o.act)
            else if (o.scenario) veyra.applyScenarioPreset(o.scenario)
            else veyra.applyPresetIndex(o.preset)
        }
    }

    // pages-pro.js layer "更多": copy as a new layer, back to defaults, remove.
    VMenu {
        id: nrLayerMenu
        objectName: "nr-layer-menu"
        property Item layer: null
        title: layer ? layer.title : ""
        items: layer ? [
            { label: qsTr("复制为新层"), icon: "dup", act: "dup", disabled: veyra.nrLayers.length >= 4 },
            { label: qsTr("恢复默认"), icon: "reset", act: "reset" },
            { label: qsTr("删除这一层"), icon: "trash", act: "del", disabled: veyra.nrLayers.length <= 1 || layer.layerData.stackRequired }
        ] : []
        onPicked: (i, o) => {
            const card = layer
            if (!card) return
            const nodeIndex = card.layerData.index
            if (o.act === "dup") { root.markPop(card.layerNumber + 1); root.selectedEffect = veyra.duplicateNrLayer(nodeIndex) }
            else if (o.act === "reset") destroyConfirm.askReset(card.title, () => veyra.resetNrLayer(nodeIndex))
            else if (o.act === "del") {
                if (card.layerData.stackRequired) veyra.removeEffect(nodeIndex)
                else root.confirmRemoveLayer(card,
                                             () => card.bye(() => veyra.removeEffect(nodeIndex)))
            }
        }
    }

    // A beauty layer's "更多": copy, move within the group, back to defaults, remove.
    VMenu {
        id: beautyLayerMenu
        objectName: "beauty-layer-menu"
        property Item layer: null
        title: layer ? qsTr("美颜层 ") + layer.layerNumber : ""
        items: layer ? [
            { label: qsTr("复制为新层"), icon: "dup", act: "dup", disabled: veyra.beautyLayers.length >= 6 },
            { label: qsTr("上移"), icon: "left", act: "up", disabled: layer.layerNumber <= 1 },
            { label: qsTr("下移"), icon: "right", act: "down", disabled: layer.layerNumber >= veyra.beautyLayers.length },
            { label: qsTr("恢复默认"), icon: "reset", act: "reset" },
            { label: qsTr("删除这一层"), icon: "trash", act: "del" }
        ] : []
        onPicked: (i, o) => {
            const card = layer
            if (!card) return
            const nodeIndex = card.layerData.index
            if (o.act === "dup") { root.markBeautyPop(card.layerNumber + 1); root.selectedEffect = veyra.duplicateBeautyLayer(nodeIndex) }
            else if (o.act === "up") veyra.moveBeautyLayer(nodeIndex, -1)
            else if (o.act === "down") veyra.moveBeautyLayer(nodeIndex, 1)
            else if (o.act === "reset") destroyConfirm.askReset(card.title, () => veyra.resetBeautyLayer(nodeIndex))
            // Let the model remove the card only after acceptance; a fade also
            // hides a retained layer when the engine refuses deletion.
            else if (o.act === "del") root.confirmRemoveLayer(card, () => veyra.removeEffect(nodeIndex))
        }
    }

    // presets.js DIALOGS.toNode / toList: the two modes side by side, then what
    // switching means. Independent configurations; the node canvas starts empty
    // the first time and keeps its chain afterwards.
    component ModeCard: Rectangle {
        id: mc
        property string glyph: ""
        property string heading: ""
        property string detail: ""
        property string tag: ""
        property bool active: false
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: modeCol.implicitHeight + 24
        radius: 12
        color: active ? Qt.rgba(1, 138 / 255, 61 / 255, 0.08) : Theme.card2
        border.width: 1
        border.color: active ? Theme.accent : Theme.stroke
        ColumnLayout {
            id: modeCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 6
            Rectangle {
                implicitWidth: 28; implicitHeight: 28; radius: 8
                color: Theme.tint(0.06)
                VIcon { anchors.centerIn: parent; name: mc.glyph; size: 14 }
            }
            Text {
                text: mc.heading
                color: Theme.t1
                font.family: Theme.fontUi; font.pixelSize: 13
                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
            }
            Text {
                Layout.fillWidth: true
                text: mc.detail
                color: Theme.t3
                font.family: Theme.fontUi; font.pixelSize: 11
                wrapMode: Text.WordWrap
            }
            VTag { text: mc.tag; kind: mc.active ? "acc" : "" }
        }
    }
    component Bullet: RowLayout {
        id: bl
        property string text: ""
        Layout.fillWidth: true
        spacing: 8
        Rectangle { Layout.alignment: Qt.AlignTop; Layout.topMargin: 7; implicitWidth: 4; implicitHeight: 4; radius: 2; color: Theme.t3 }
        Text {
            Layout.fillWidth: true
            text: bl.text
            color: Theme.t2
            font.family: Theme.fontUi; font.pixelSize: 12
            wrapMode: Text.WordWrap
            lineHeight: 1.25
        }
    }

    // Deleting or resetting a layer, or the whole page, cannot be undone.
    VConfirm {
        id: destroyConfirm
        objectName: "pro-destroy-confirm"
        glyph: "trash"
    }
    function confirmRemoveLayer(card, action) {
        destroyConfirm.askRemove(card.title, qsTr("这一层的全部参数会一起删除，无法撤销。"), action)
    }

    VConfirm {
        id: switchDialog
        property int targetMode: 1
        objectName: "node-switch-dialog"
        cardWidth: targetMode === 1 ? 560 : 480
        glyph: targetMode === 1 ? "nodes" : "list"
        title: targetMode === 1 ? qsTr("切换到节点模式？") : qsTr("切换回列表模式？")
        acceptText: targetMode === 1 ? qsTr("切换到节点模式") : qsTr("切换到列表模式")
        acceptIcon: targetMode === 1 ? "nodes" : "list"
        RowLayout {
            objectName: "node-switch-cards"
            visible: switchDialog.targetMode === 1
            Layout.fillWidth: true
            spacing: 8
            ModeCard {
                glyph: "list"
                heading: qsTr("列表模式")
                detail: qsTr("固定顺序：超分 → NR → 保护 → HDR → 补帧")
                tag: qsTr("当前 · 设置会原样保留")
            }
            VIcon { name: "right"; color: Theme.t3 }
            ModeCard {
                glyph: "nodes"
                heading: qsTr("节点模式")
                detail: qsTr("自由排列节点，按连线顺序运行")
                tag: qsTr("首次进入为空白画布，之后保留上次的节点链")
                active: true
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Bullet { visible: switchDialog.targetMode === 1; text: qsTr("两种模式的设置、预设完全分开保存，切回列表时恢复列表原来的设置。") }
            Bullet { visible: switchDialog.targetMode === 1; text: qsTr("切换会重建处理链，画面可能停顿几百毫秒。") }
            Bullet { visible: switchDialog.targetMode === 1; text: qsTr("节点模式按连线顺序真实执行；离线导出仅支持列表模式。") }
            Bullet { visible: switchDialog.targetMode === 0; text: qsTr("回到列表模式，恢复列表之前的设置和预设。") }
            Bullet { visible: switchDialog.targetMode === 0; text: qsTr("节点链会保留，下次切回节点模式时继续使用。") }
            Bullet { visible: switchDialog.targetMode === 0; text: qsTr("切换会重建处理链，画面可能停顿几百毫秒。") }
        }
        onAccepted: {
            veyra.nodeMode = targetMode
            if (veyra.nodeMode === targetMode) root.requestPage(targetMode === 1 ? "node" : "pro")
        }
    }

    // [data-in] entrance order from pages-pro.js.
    VRise { id: headRise; target: head; d: 0 }
    readonly property alias probeRise: headRise
    VRise { target: vwrap; d: 1 }
    VRise { target: meter1; d: 2 }
    VRise { target: meter2; d: 3 }
    VRise { target: meter3; d: 4 }
    VRise { target: insp; d: 2 }
}
