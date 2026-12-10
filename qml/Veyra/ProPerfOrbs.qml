// Professional-view reusable presentation component.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects

RowLayout {
    id: orbsRow
    property int size: 56
    property bool showLabels: true
    signal diagnosticsRequested()
    spacing: 10
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: orbsRow.diagnosticsRequested() }
    ProPerfOrb {
        size: parent.size
        showLabel: parent.showLabels
        known: veyra.chainTotalMsKnown && veyra.stageBudgetMs > 0
        fraction: known ? veyra.chainTotalMs / veyra.stageBudgetMs : 0
        value: veyra.chainTotalMsKnown ? veyra.chainTotalMs.toFixed(1) + "ms" : "—"
        label: qsTr("处理耗时")
        tip: qsTr("增强链最近一秒平均耗时，环 = 占单帧时间预算") + (veyra.stageBudgetMs > 0 ? " " + veyra.stageBudgetMs.toFixed(1) + " ms" : "") + qsTr(" 的比例 · 点击打开性能诊断")
    }
    // Veyra City: Aufteilung der GPU-Last nach Stufen (gleiche Farben wie bei den GPU-Stufen).
    readonly property var stagePalette: ["#9B7BFF", "#E2559C", "#3FD0C9", "#F39A52", "#4D8DFF", "#F5D04A", "#8A8FA3", "#5ADC82", "#FF5F5F", "#F2F2F7"]
    readonly property var gpuBreakdown: {
        const rows = veyra.stageTimings || []
        const budget = veyra.stageBudgetMs
        const out = []
        let sum = 0
        for (let i = 0; i < rows.length; ++i) {
            const r = rows[i]
            if (!r) continue
            if (r.measured && r.ms > 0 && budget > 0) {
                const s = r.ms / budget * 100
                sum += s
                out.push({ label: r.label, share: s, text: "≈ " + s.toFixed(0) + " %  ·  " + r.ms.toFixed(1) + " ms", color: stagePalette[i % stagePalette.length] })
            } else if (r.sdk === true) {
                out.push({ label: r.label + qsTr(" (im SDK)"), share: 0, text: qsTr("nicht messbar"), color: stagePalette[i % stagePalette.length] })
            }
        }
        out.sort((a, b) => b.share - a.share)
        if (veyra.gpuUtilizationKnown) {
            const rest = Math.max(0, veyra.gpuUtilization - sum)
            out.push({ label: qsTr("Rest: Treiber, Aufnahme, Windows, andere Programme"), share: rest, text: "≈ " + rest.toFixed(0) + " %", color: Theme.t3, rest: true })
        }
        return out
    }
    readonly property real veyraShare: {
        let s = 0
        for (const r of gpuBreakdown) if (r.share > 0 && r.rest !== true) s += r.share
        return s
    }
    ProPerfOrb {
        id: gpuOrb
        customTip: true
        size: parent.size
        showLabel: parent.showLabels
        known: veyra.gpuUtilizationKnown
        fraction: veyra.gpuUtilization / 100
        value: known ? Math.round(veyra.gpuUtilization) + "%" : "—"
        label: qsTr("GPU 占用")
        tip: qsTr("Windows GPU 引擎占用率（") + (veyra.gpuMonitorName || qsTr("全部显卡")) + qsTr("），每秒采样；可在「设置 → 性能」更换监控显卡 · 点击打开性能诊断")
        HoverHandler { id: gpuHover }
        ToolTip {
            visible: gpuHover.hovered
            delay: 250
            padding: 12
            background: Rectangle { color: Theme.card; radius: 10; border.width: 1; border.color: Theme.stroke2 }
            contentItem: ColumnLayout {
                spacing: 5
                Text {
                    text: qsTr("GPU-Auslastung") + (veyra.gpuUtilizationKnown ? "  " + Math.round(veyra.gpuUtilization) + " %" : "") + qsTr("  ·  woher die Last kommt")
                    color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold
                }
                Text {
                    visible: veyra.gpuUtilizationKnown
                    text: qsTr("Veyra-Schritte ≈ %1 %   ·   Rest ≈ %2 %").arg(orbsRow.veyraShare.toFixed(0)).arg(Math.max(0, veyra.gpuUtilization - orbsRow.veyraShare).toFixed(0))
                    color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.stroke }
                Text {
                    visible: orbsRow.gpuBreakdown.length === 0
                    text: qsTr("Noch keine Messung - startet, sobald ein Bild läuft.")
                    color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                }
                Repeater {
                    model: orbsRow.gpuBreakdown
                    delegate: RowLayout {
                        required property var modelData
                        spacing: 8
                        Rectangle { implicitWidth: 8; implicitHeight: 8; radius: 4; color: modelData.color }
                        Text {
                            Layout.preferredWidth: 200
                            text: modelData.label
                            color: Theme.t2; font.family: Theme.fontUi; font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            implicitWidth: 90; implicitHeight: 5; radius: 3
                            color: Theme.tint(0.09)
                            Rectangle {
                                width: Math.round(parent.width * Math.min(1, modelData.share / 100))
                                height: parent.height; radius: 3
                                color: modelData.color
                            }
                        }
                        Text {
                            Layout.preferredWidth: 96
                            horizontalAlignment: Text.AlignRight
                            text: modelData.text
                            color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 11
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.stroke }
                Text {
                    Layout.maximumWidth: 420
                    wrapMode: Text.WordWrap
                    text: qsTr("Gemessen werden Veyras eigene GPU-Schritte, als Anteil an der Zeit für ein Bild. Der Rest kommt von Treiber, Aufnahme/Decoder, Windows und anderen Programmen. Die XeSS-Bildgenerierung läuft im SDK und lässt sich nicht einzeln messen. Klick öffnet die Leistungsdiagnose.")
                    color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 10
                }
            }
        }
    }
    // How much of one source frame's time the enhancement chain uses (the plan's
    // "负载预算 = 耗时 / 预算"). It used to show output fps / target fps, which
    // reads 100% whenever the output keeps up, however light the load.
    ProPerfOrb {
        size: parent.size
        showLabel: parent.showLabels
        known: veyra.chainTotalMsKnown && veyra.stageBudgetMs > 0
        fraction: known ? veyra.chainTotalMs / veyra.stageBudgetMs : 0
        value: known ? Math.round(veyra.chainTotalMs / veyra.stageBudgetMs * 100) + "%" : "—"
        label: qsTr("负载预算")
        tip: qsTr("增强链 GPU 耗时占单帧时间预算（") + veyra.stageBudgetMs.toFixed(1)
             + qsTr(" ms）的比例；超过 100% 就跟不上源帧率。当前状态：") + veyra.runStatus + qsTr(" · 点击打开性能诊断")
    }
}
