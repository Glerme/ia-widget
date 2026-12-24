import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "FormatUtils.js" as Fmt

Rectangle {
    id: card

    required property var provider
    required property double nowMs
    required property string displayMode
    required property bool showPacing
    required property bool timeAwareColors

    signal clicked()

    readonly property bool isHovered: hoverArea.containsMouse
    readonly property color surfaceColor: Qt.alpha(Kirigami.Theme.textColor, isHovered ? 0.095 : 0.055)
    readonly property color borderColor: isHovered
        ? Qt.alpha(Kirigami.Theme.highlightColor, 0.45)
        : Qt.alpha(Kirigami.Theme.textColor, 0.10)

    radius: Kirigami.Units.cornerRadius + 4
    color: surfaceColor
    border.width: 1
    border.color: borderColor
    implicitHeight: contentCol.implicitHeight + Kirigami.Units.largeSpacing * 1.5

    Behavior on color { ColorAnimation { duration: 130 } }
    Behavior on border.color { ColorAnimation { duration: 130 } }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clicked()
    }

    ColumnLayout {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Kirigami.Units.largeSpacing * 0.75
        spacing: Kirigami.Units.smallSpacing * 1.4

        // Card header: Icon + Name + Plan badge + Status + Chevron
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing * 1.5

            // Brand icon in subtle tinted pill
            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 8
                color: Qt.alpha(provider.accent || Kirigami.Theme.highlightColor, 0.14)
                border.width: 1
                border.color: Qt.alpha(provider.accent || Kirigami.Theme.highlightColor, 0.25)

                ProviderIcon {
                    anchors.centerIn: parent
                    width: 17
                    height: 17
                    iconName: provider.icon || "ai-usage-hub"
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    PlasmaComponents.Label {
                        text: provider.name || ""
                        font.bold: true
                        font.pixelSize: Kirigami.Theme.defaultFont.pixelSize
                        color: Kirigami.Theme.textColor
                    }

                    // Plan pill
                    Rectangle {
                        visible: (provider.plan || "").length > 0
                        radius: 4
                        color: Qt.alpha(provider.accent || Kirigami.Theme.highlightColor, 0.16)
                        implicitWidth: planLbl.implicitWidth + 10
                        implicitHeight: planLbl.implicitHeight + 3

                        PlasmaComponents.Label {
                            id: planLbl
                            anchors.centerIn: parent
                            text: provider.plan || ""
                            font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                            font.bold: true
                            color: provider.accent || Kirigami.Theme.highlightColor
                        }
                    }

                    // Stale badge
                    Rectangle {
                        visible: provider.stale === true
                        radius: 4
                        color: Qt.alpha(Kirigami.Theme.neutralTextColor, 0.18)
                        implicitWidth: staleLbl.implicitWidth + 8
                        implicitHeight: staleLbl.implicitHeight + 2

                        PlasmaComponents.Label {
                            id: staleLbl
                            anchors.centerIn: parent
                            text: "cache"
                            font.pixelSize: Math.max(8, Kirigami.Theme.smallFont.pixelSize - 2)
                            color: Kirigami.Theme.neutralTextColor
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                PlasmaComponents.Label {
                    visible: (provider.account || "").length > 0
                    Layout.fillWidth: true
                    text: provider.account || ""
                    font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                    color: Kirigami.Theme.disabledTextColor
                    elide: Text.ElideRight
                }
            }

            Kirigami.Icon {
                source: "go-next-symbolic"
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                opacity: card.isHovered ? 0.9 : 0.45
            }
        }

        // Error banner (when not stale-fallback)
        Rectangle {
            visible: (provider.error || "").length > 0 && !(provider.windows && provider.windows.length > 0)
            Layout.fillWidth: true
            radius: 6
            color: Qt.alpha(Kirigami.Theme.negativeTextColor, 0.12)
            implicitHeight: errLbl.implicitHeight + 10

            PlasmaComponents.Label {
                id: errLbl
                anchors.fill: parent
                anchors.margins: 5
                text: provider.error || ""
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                color: Kirigami.Theme.negativeTextColor
                wrapMode: Text.WordWrap
            }
        }

        // === QUOTA PROVIDER (Multi-group like Gemini/Antigravity) ===
        ColumnLayout {
            visible: provider.kind === "quota" && provider.groups && provider.groups.length > 1
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing * 1.4

            Repeater {
                model: (provider.groups && provider.groups.length > 1) ? provider.groups : []

                ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 4

                    PlasmaComponents.Label {
                        text: modelData.name || ""
                        font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                        font.bold: true
                        color: Kirigami.Theme.disabledTextColor
                    }

                    Repeater {
                        model: modelData.windows || []

                        QuotaBar {
                            required property var modelData
                            Layout.fillWidth: true
                            label: modelData.label || ""
                            property real liveElapsed: Fmt.computeElapsedPercentLive(modelData, card.nowMs)
                            property real usedPct: Fmt.clampPct(modelData.usedPercent)
                            fillPercent: card.displayMode === "remaining" ? (100 - usedPct) : usedPct
                            displayPercent: Fmt.displayPercent(usedPct, card.displayMode)
                            pacingPercent: card.displayMode === "remaining" && liveElapsed >= 0 ? (100 - liveElapsed) : liveElapsed
                            showPacing: card.showPacing && liveElapsed >= 0
                            fillColor: Fmt.semanticColor(
                                usedPct,
                                liveElapsed,
                                card.timeAwareColors,
                                Kirigami.Theme.positiveTextColor,
                                Kirigami.Theme.neutralTextColor,
                                Kirigami.Theme.negativeTextColor
                            )
                            resetText: Fmt.formatResetCountdown(modelData.resetAt, card.nowMs)
                        }
                    }
                }
            }
        }

        // === QUOTA PROVIDER (Standard 5h + Semanal like Claude & Codex) ===
        ColumnLayout {
            visible: provider.kind === "quota" && (!provider.groups || provider.groups.length <= 1) && provider.windows && provider.windows.length > 0
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: (provider.kind === "quota" && (!provider.groups || provider.groups.length <= 1)) ? (provider.windows || []) : []

                QuotaBar {
                    required property var modelData
                    Layout.fillWidth: true
                    label: modelData.label || ""
                    property real liveElapsed: Fmt.computeElapsedPercentLive(modelData, card.nowMs)
                    property real usedPct: Fmt.clampPct(modelData.usedPercent)
                    fillPercent: card.displayMode === "remaining" ? (100 - usedPct) : usedPct
                    displayPercent: Fmt.displayPercent(usedPct, card.displayMode)
                    pacingPercent: card.displayMode === "remaining" && liveElapsed >= 0 ? (100 - liveElapsed) : liveElapsed
                    showPacing: card.showPacing && liveElapsed >= 0
                    fillColor: Fmt.semanticColor(
                        usedPct,
                        liveElapsed,
                        card.timeAwareColors,
                        Kirigami.Theme.positiveTextColor,
                        Kirigami.Theme.neutralTextColor,
                        Kirigami.Theme.negativeTextColor
                    )
                    resetText: Fmt.formatResetCountdown(modelData.resetAt, card.nowMs)
                }
            }
        }

        // === LOCAL PROVIDER (Ollama) ===
        ColumnLayout {
            visible: provider.kind === "local" && provider.ollama
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    color: (provider.ollama && provider.ollama.online)
                        ? (provider.ollama.runningCount > 0 ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.highlightColor)
                        : Kirigami.Theme.disabledTextColor
                }

                PlasmaComponents.Label {
                    text: {
                        if (!provider.ollama || !provider.ollama.online) return "Serviço offline"
                        if (provider.ollama.runningCount > 0) {
                            return provider.ollama.runningCount + " em VRAM (" + Fmt.formatBytes(provider.ollama.totalVramBytes) + ")"
                        }
                        return "Online · em espera"
                    }
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.textColor
                }

                Item { Layout.fillWidth: true }

                PlasmaComponents.Label {
                    visible: provider.ollama && provider.ollama.online
                    text: (provider.ollama ? provider.ollama.modelCount : 0) + " modelos · " + Fmt.formatBytes(provider.ollama ? provider.ollama.totalDiskBytes : 0)
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.disabledTextColor
                }
            }

            // Running model pill if any
            PlasmaComponents.Label {
                visible: provider.ollama && provider.ollama.runningModels && provider.ollama.runningModels.length > 0
                Layout.fillWidth: true
                text: {
                    if (!provider.ollama || !provider.ollama.runningModels || provider.ollama.runningModels.length === 0) return ""
                    var names = provider.ollama.runningModels.map(function(m) { return m.name })
                    return "Ativo: " + names.join(", ")
                }
                font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                color: Kirigami.Theme.positiveTextColor
                elide: Text.ElideRight
            }
        }

        // === ACTIVITY PROVIDER (OpenCode) ===
        RowLayout {
            visible: provider.kind === "activity" && provider.activity
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            ColumnLayout {
                spacing: 1
                PlasmaComponents.Label {
                    text: "Últimas 5h"
                    font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                    color: Kirigami.Theme.disabledTextColor
                }
                PlasmaComponents.Label {
                    text: provider.activity
                        ? (Fmt.formatTokens(provider.activity.tokens5h) + " tok · " + provider.activity.sessions5h + " sess.")
                        : "—"
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    font.bold: true
                    color: Kirigami.Theme.textColor
                }
            }

            Rectangle {
                width: 1
                Layout.preferredHeight: 24
                color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                PlasmaComponents.Label {
                    text: "Últimos 7 dias"
                    font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                    color: Kirigami.Theme.disabledTextColor
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: provider.activity
                        ? (Fmt.formatTokens(provider.activity.tokens7d) + " tok · " + provider.activity.sessions7d + " sess."
                           + (provider.activity.cost7d > 0 ? (" · $" + provider.activity.cost7d.toFixed(2)) : ""))
                        : "—"
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    font.bold: true
                    color: Kirigami.Theme.textColor
                }
            }
        }

        // === STATUS-ONLY / DISCONNECTED ===
        PlasmaComponents.Label {
            visible: provider.status === "disconnected" || (provider.kind === "status" && !provider.connected)
            text: "Não conectado nesta máquina"
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: Kirigami.Theme.disabledTextColor
        }
    }
}
