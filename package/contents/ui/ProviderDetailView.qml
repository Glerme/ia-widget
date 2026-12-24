import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "FormatUtils.js" as Fmt

ColumnLayout {
    id: detail

    required property var provider
    required property double nowMs
    required property string displayMode
    required property bool showPacing
    required property bool timeAwareColors

    property string trendSeries: "s" // "s" = 5h, "w" = weekly

    readonly property color cardBg: Qt.alpha(Kirigami.Theme.textColor, 0.055)
    readonly property color cardBorder: Qt.alpha(Kirigami.Theme.textColor, 0.10)

    spacing: Kirigami.Units.smallSpacing * 1.8

    // === HERO ACCOUNT HEADER CARD ===
    Rectangle {
        Layout.fillWidth: true
        radius: Kirigami.Units.cornerRadius + 4
        color: detail.cardBg
        border.width: 1
        border.color: detail.cardBorder
        implicitHeight: heroRow.implicitHeight + Kirigami.Units.largeSpacing * 1.4

        RowLayout {
            id: heroRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Kirigami.Units.largeSpacing * 0.75
            spacing: Kirigami.Units.largeSpacing * 0.75

            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 10
                color: Qt.alpha(provider.accent || Kirigami.Theme.highlightColor, 0.16)
                border.width: 1
                border.color: Qt.alpha(provider.accent || Kirigami.Theme.highlightColor, 0.30)

                ProviderIcon {
                    anchors.centerIn: parent
                    width: 22
                    height: 22
                    iconName: provider.icon || "ai-usage-hub"
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    PlasmaComponents.Label {
                        text: provider.name || ""
                        font.bold: true
                        font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 2
                        color: Kirigami.Theme.textColor
                    }

                    Rectangle {
                        visible: (provider.plan || "").length > 0
                        radius: 4
                        color: Qt.alpha(provider.accent || Kirigami.Theme.highlightColor, 0.18)
                        implicitWidth: dPlanLbl.implicitWidth + 10
                        implicitHeight: dPlanLbl.implicitHeight + 3

                        PlasmaComponents.Label {
                            id: dPlanLbl
                            anchors.centerIn: parent
                            text: provider.plan || ""
                            font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                            font.bold: true
                            color: provider.accent || Kirigami.Theme.highlightColor
                        }
                    }

                    Item { Layout.fillWidth: true }

                    PlasmaComponents.Label {
                        visible: (provider.version || "").length > 0
                        text: "v" + (provider.version || "").replace(/^v/i, "")
                        font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                        color: Kirigami.Theme.disabledTextColor
                    }
                }

                PlasmaComponents.Label {
                    visible: (provider.account || "").length > 0
                    Layout.fillWidth: true
                    text: provider.account || ""
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.disabledTextColor
                    elide: Text.ElideRight
                }
            }
        }
    }

    // === ERROR BANNER ===
    Rectangle {
        visible: (provider.error || "").length > 0
        Layout.fillWidth: true
        radius: Kirigami.Units.cornerRadius + 2
        color: Qt.alpha(Kirigami.Theme.negativeTextColor, 0.13)
        border.width: 1
        border.color: Qt.alpha(Kirigami.Theme.negativeTextColor, 0.30)
        implicitHeight: dErrLbl.implicitHeight + 14

        PlasmaComponents.Label {
            id: dErrLbl
            anchors.fill: parent
            anchors.margins: 7
            text: provider.error || ""
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
        }
    }

    // === DUAL CIRCULAR GAUGES (Primary 5h + Semanal windows) ===
    RowLayout {
        visible: provider.kind === "quota" && provider.windows && provider.windows.length > 0
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing * 1.6

        Repeater {
            model: (provider.kind === "quota" && provider.windows) ? provider.windows : []

            Rectangle {
                required property var modelData
                Layout.fillWidth: true
                radius: Kirigami.Units.cornerRadius + 4
                color: detail.cardBg
                border.width: 1
                border.color: detail.cardBorder
                implicitHeight: gaugeCol.implicitHeight + Kirigami.Units.largeSpacing * 1.4

                property real liveElapsed: Fmt.computeElapsedPercentLive(modelData, detail.nowMs)
                property real usedPct: Fmt.clampPct(modelData.usedPercent)
                property real ringPct: detail.displayMode === "remaining" ? (100 - usedPct) : usedPct
                property real dispPct: Fmt.displayPercent(usedPct, detail.displayMode)
                property color semColor: Fmt.semanticColor(
                    usedPct,
                    liveElapsed,
                    detail.timeAwareColors,
                    Kirigami.Theme.positiveTextColor,
                    Kirigami.Theme.neutralTextColor,
                    Kirigami.Theme.negativeTextColor
                )

                ColumnLayout {
                    id: gaugeCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Kirigami.Units.smallSpacing * 1.5
                    spacing: Kirigami.Units.smallSpacing

                    UsageRing {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 74
                        Layout.preferredHeight: 74
                        percent: ringPct
                        displayValue: dispPct
                        subText: detail.displayMode === "remaining" ? "livre" : "usado"
                        ringColor: semColor
                        lineWidth: 6.5
                        pacingRel: (detail.showPacing && liveElapsed >= 0)
                            ? ((detail.displayMode === "remaining" ? (100 - liveElapsed) : liveElapsed) / 100.0)
                            : -1
                    }

                    PlasmaComponents.Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: modelData.label === "5h" ? "Sessão (5h)" : (modelData.label === "Semanal" ? "Semanal (7 dias)" : modelData.label)
                        font.bold: true
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.textColor
                    }

                    PlasmaComponents.Label {
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: {
                            var rel = Fmt.formatResetCountdown(modelData.resetAt, detail.nowMs)
                            var abs = Fmt.formatResetAbsolute(modelData.resetAt, detail.nowMs)
                            if (rel.length === 0) return "Sem janela ativa"
                            return "Reinicia em " + rel + (abs.length > 0 ? ("\n" + abs) : "")
                        }
                        font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                        color: Kirigami.Theme.disabledTextColor
                        lineHeight: 1.2
                    }
                }
            }
        }
    }

    // === MULTI-GROUP BREAKDOWN (Gemini / Antigravity buckets + model chips) ===
    Repeater {
        model: (provider.groups && provider.groups.length > 0) ? provider.groups : []

        Rectangle {
            required property var modelData
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius + 4
            color: detail.cardBg
            border.width: 1
            border.color: detail.cardBorder
            implicitHeight: grpCol.implicitHeight + Kirigami.Units.largeSpacing * 1.4

            ColumnLayout {
                id: grpCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Kirigami.Units.largeSpacing * 0.75
                spacing: Kirigami.Units.smallSpacing * 1.2

                PlasmaComponents.Label {
                    text: (modelData.name || "").toUpperCase()
                    font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                    font.bold: true
                    font.letterSpacing: 0.6
                    color: Kirigami.Theme.disabledTextColor
                }

                Repeater {
                    model: modelData.windows || []

                    QuotaBar {
                        required property var modelData
                        Layout.fillWidth: true
                        label: modelData.label || ""
                        property real liveElapsed: Fmt.computeElapsedPercentLive(modelData, detail.nowMs)
                        property real usedPct: Fmt.clampPct(modelData.usedPercent)
                        fillPercent: detail.displayMode === "remaining" ? (100 - usedPct) : usedPct
                        displayPercent: Fmt.displayPercent(usedPct, detail.displayMode)
                        pacingPercent: detail.displayMode === "remaining" && liveElapsed >= 0 ? (100 - liveElapsed) : liveElapsed
                        showPacing: detail.showPacing && liveElapsed >= 0
                        fillColor: Fmt.semanticColor(
                            usedPct,
                            liveElapsed,
                            detail.timeAwareColors,
                            Kirigami.Theme.positiveTextColor,
                            Kirigami.Theme.neutralTextColor,
                            Kirigami.Theme.negativeTextColor
                        )
                        resetText: Fmt.formatResetCountdown(modelData.resetAt, detail.nowMs)
                    }
                }

                // Model chips included in this bucket
                Flow {
                    visible: modelData.models && modelData.models.length > 0
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: modelData.models || []

                        Rectangle {
                            required property string modelData
                            radius: 5
                            color: Qt.alpha(Kirigami.Theme.textColor, 0.07)
                            implicitWidth: chipLbl.implicitWidth + 10
                            implicitHeight: chipLbl.implicitHeight + 4

                            PlasmaComponents.Label {
                                id: chipLbl
                                anchors.centerIn: parent
                                text: modelData
                                font.pixelSize: Math.max(8, Kirigami.Theme.smallFont.pixelSize - 2)
                                color: Kirigami.Theme.disabledTextColor
                            }
                        }
                    }
                }
            }
        }
    }

    // === PER-MODEL WEEKLY BREAKDOWN (e.g. Claude Opus / Sonnet) ===
    Rectangle {
        visible: provider.modelBreakdown && provider.modelBreakdown.length > 0
        Layout.fillWidth: true
        radius: Kirigami.Units.cornerRadius + 4
        color: detail.cardBg
        border.width: 1
        border.color: detail.cardBorder
        implicitHeight: mbCol.implicitHeight + Kirigami.Units.largeSpacing * 1.4

        ColumnLayout {
            id: mbCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.largeSpacing * 0.75
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                text: "POR MODELO (SEMANAL)"
                font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                font.bold: true
                font.letterSpacing: 0.6
                color: Kirigami.Theme.disabledTextColor
            }

            Repeater {
                model: provider.modelBreakdown || []

                QuotaBar {
                    required property var modelData
                    Layout.fillWidth: true
                    labelWidth: Kirigami.Units.gridUnit * 5.2
                    label: modelData.name || ""
                    property real usedPct: Fmt.clampPct(modelData.usedPercent)
                    fillPercent: detail.displayMode === "remaining" ? (100 - usedPct) : usedPct
                    displayPercent: Fmt.displayPercent(usedPct, detail.displayMode)
                    showPacing: false
                    fillColor: Fmt.semanticColor(
                        usedPct,
                        -1,
                        false,
                        Kirigami.Theme.positiveTextColor,
                        Kirigami.Theme.neutralTextColor,
                        Kirigami.Theme.negativeTextColor
                    )
                    resetText: Fmt.formatResetCountdown(modelData.resetAt, detail.nowMs)
                }
            }
        }
    }

    // === EXTRA USAGE / COOLDOWNS / CREDITS ===
    Rectangle {
        visible: (provider.extraUsage && provider.extraUsage.enabled) || (provider.details && provider.details.length > 0)
        Layout.fillWidth: true
        radius: Kirigami.Units.cornerRadius + 4
        color: detail.cardBg
        border.width: 1
        border.color: detail.cardBorder
        implicitHeight: extraCol.implicitHeight + Kirigami.Units.largeSpacing * 1.4

        ColumnLayout {
            id: extraCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.largeSpacing * 0.75
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                text: "LIMITES ADICIONAIS & CRÉDITOS"
                font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                font.bold: true
                font.letterSpacing: 0.6
                color: Kirigami.Theme.disabledTextColor
            }

            RowLayout {
                visible: provider.extraUsage && provider.extraUsage.enabled
                Layout.fillWidth: true

                PlasmaComponents.Label {
                    text: "Uso extra mensal"
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.textColor
                }
                Item { Layout.fillWidth: true }
                PlasmaComponents.Label {
                    text: provider.extraUsage ? ("$" + provider.extraUsage.usedUsd.toFixed(2) + " / $" + provider.extraUsage.limitUsd.toFixed(2)) : ""
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    font.bold: true
                    color: Kirigami.Theme.textColor
                }
            }

            Repeater {
                model: provider.details || []

                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    PlasmaComponents.Label {
                        text: modelData.label || ""
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.textColor
                    }
                    Item { Layout.fillWidth: true }
                    PlasmaComponents.Label {
                        text: {
                            var base = modelData.value || ""
                            if (modelData.resetAt) {
                                var rel = Fmt.formatResetCountdown(modelData.resetAt, detail.nowMs)
                                if (rel.length > 0) return base + " · " + rel
                            }
                            return base
                        }
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: modelData.tone === "warning" ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.disabledTextColor
                    }
                }
            }
        }
    }

    // === 7-DAY TREND SPARKLINE (for Quota Providers) ===
    Rectangle {
        visible: provider.kind === "quota"
        Layout.fillWidth: true
        radius: Kirigami.Units.cornerRadius + 4
        color: detail.cardBg
        border.width: 1
        border.color: detail.cardBorder
        implicitHeight: trendCol.implicitHeight + Kirigami.Units.largeSpacing * 1.4

        ColumnLayout {
            id: trendCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.largeSpacing * 0.75
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                Layout.fillWidth: true

                PlasmaComponents.Label {
                    text: "TENDÊNCIA 7 DIAS"
                    font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                    font.bold: true
                    font.letterSpacing: 0.6
                    color: Kirigami.Theme.disabledTextColor
                }

                Item { Layout.fillWidth: true }

                RowLayout {
                    spacing: 4

                    Repeater {
                        model: [
                            { key: "s", label: "5h" },
                            { key: "w", label: "Semanal" }
                        ]

                        Rectangle {
                            required property var modelData
                            readonly property bool active: detail.trendSeries === modelData.key
                            radius: 5
                            color: active ? Qt.alpha(Kirigami.Theme.highlightColor, 0.22) : "transparent"
                            implicitWidth: tLbl.implicitWidth + 10
                            implicitHeight: tLbl.implicitHeight + 4

                            PlasmaComponents.Label {
                                id: tLbl
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: Math.max(8, Kirigami.Theme.smallFont.pixelSize - 1)
                                font.bold: active
                                color: active ? Kirigami.Theme.highlightColor : Kirigami.Theme.disabledTextColor
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: detail.trendSeries = modelData.key
                            }
                        }
                    }
                }
            }

            TrendChart {
                Layout.fillWidth: true
                Layout.preferredHeight: 68
                samples: provider.history || []
                seriesKey: detail.trendSeries
                lineColor: provider.accent || Kirigami.Theme.highlightColor
            }
        }
    }

    // === OPENCODE DETAIL VIEW ===
    ColumnLayout {
        visible: provider.kind === "activity" && provider.activity
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing * 1.6

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing * 1.5

            // 5h Tile
            Rectangle {
                Layout.fillWidth: true
                radius: Kirigami.Units.cornerRadius + 4
                color: detail.cardBg
                border.width: 1
                border.color: detail.cardBorder
                implicitHeight: oc5Col.implicitHeight + Kirigami.Units.largeSpacing * 1.4

                ColumnLayout {
                    id: oc5Col
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Kirigami.Units.largeSpacing * 0.75
                    spacing: 3

                    PlasmaComponents.Label {
                        text: "JANELA 5H"
                        font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                        font.bold: true
                        color: Kirigami.Theme.disabledTextColor
                    }
                    PlasmaComponents.Label {
                        text: provider.activity ? Fmt.formatTokens(provider.activity.tokens5h) : "0"
                        font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 6
                        font.bold: true
                        color: Kirigami.Theme.textColor
                    }
                    PlasmaComponents.Label {
                        text: provider.activity ? (provider.activity.sessions5h + " sessões · tokens") : ""
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.disabledTextColor
                    }
                }
            }

            // 7d Tile
            Rectangle {
                Layout.fillWidth: true
                radius: Kirigami.Units.cornerRadius + 4
                color: detail.cardBg
                border.width: 1
                border.color: detail.cardBorder
                implicitHeight: oc7Col.implicitHeight + Kirigami.Units.largeSpacing * 1.4

                ColumnLayout {
                    id: oc7Col
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Kirigami.Units.largeSpacing * 0.75
                    spacing: 3

                    PlasmaComponents.Label {
                        text: "SEMANAL (7 DIAS)"
                        font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                        font.bold: true
                        color: Kirigami.Theme.disabledTextColor
                    }
                    PlasmaComponents.Label {
                        text: provider.activity ? Fmt.formatTokens(provider.activity.tokens7d) : "0"
                        font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 6
                        font.bold: true
                        color: Kirigami.Theme.textColor
                    }
                    PlasmaComponents.Label {
                        text: provider.activity
                            ? (provider.activity.sessions7d + " sess. · " + provider.activity.prompts7d + " prompts")
                            : ""
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.disabledTextColor
                    }
                }
            }
        }

        // OpenCode models used in last 7 days
        Rectangle {
            visible: provider.activity && provider.activity.models && provider.activity.models.length > 0
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius + 4
            color: detail.cardBg
            border.width: 1
            border.color: detail.cardBorder
            implicitHeight: ocmCol.implicitHeight + Kirigami.Units.largeSpacing * 1.4

            ColumnLayout {
                id: ocmCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Kirigami.Units.largeSpacing * 0.75
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    text: "MODELOS USADOS (7 DIAS)"
                    font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                    font.bold: true
                    font.letterSpacing: 0.6
                    color: Kirigami.Theme.disabledTextColor
                }

                Repeater {
                    model: (provider.activity && provider.activity.models) ? provider.activity.models : []

                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: modelData.name + (modelData.provider ? (" (" + modelData.provider + ")") : "")
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.textColor
                            elide: Text.ElideRight
                        }

                        PlasmaComponents.Label {
                            text: Fmt.formatTokens(modelData.tokens) + " tok"
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            font.bold: true
                            color: Kirigami.Theme.disabledTextColor
                        }
                    }
                }
            }
        }

        // Configured providers chips
        Rectangle {
            visible: provider.activity && provider.activity.configuredProviders && provider.activity.configuredProviders.length > 0
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius + 4
            color: detail.cardBg
            border.width: 1
            border.color: detail.cardBorder
            implicitHeight: ocpCol.implicitHeight + Kirigami.Units.largeSpacing * 1.4

            ColumnLayout {
                id: ocpCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Kirigami.Units.largeSpacing * 0.75
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    text: "PROVEDORES CONFIGURADOS"
                    font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                    font.bold: true
                    font.letterSpacing: 0.6
                    color: Kirigami.Theme.disabledTextColor
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 5
                    Repeater {
                        model: (provider.activity && provider.activity.configuredProviders) ? provider.activity.configuredProviders : []
                        Rectangle {
                            required property string modelData
                            radius: 5
                            color: Qt.alpha(Kirigami.Theme.highlightColor, 0.14)
                            implicitWidth: opLbl.implicitWidth + 12
                            implicitHeight: opLbl.implicitHeight + 4
                            PlasmaComponents.Label {
                                id: opLbl
                                anchors.centerIn: parent
                                text: modelData
                                font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                                color: Kirigami.Theme.textColor
                            }
                        }
                    }
                }
            }
        }
    }

    // === OLLAMA DETAIL VIEW ===
    ColumnLayout {
        visible: provider.kind === "local" && provider.ollama
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing * 1.6

        // Running in VRAM/RAM
        Rectangle {
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius + 4
            color: detail.cardBg
            border.width: 1
            border.color: detail.cardBorder
            implicitHeight: olRunCol.implicitHeight + Kirigami.Units.largeSpacing * 1.4

            ColumnLayout {
                id: olRunCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Kirigami.Units.largeSpacing * 0.75
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents.Label {
                        text: "CARREGADOS EM MEMÓRIA (VRAM)"
                        font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                        font.bold: true
                        font.letterSpacing: 0.6
                        color: Kirigami.Theme.disabledTextColor
                    }
                    Item { Layout.fillWidth: true }
                    PlasmaComponents.Label {
                        visible: provider.ollama && provider.ollama.runningCount > 0
                        text: Fmt.formatBytes(provider.ollama ? provider.ollama.totalVramBytes : 0)
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        font.bold: true
                        color: Kirigami.Theme.positiveTextColor
                    }
                }

                PlasmaComponents.Label {
                    visible: !provider.ollama || !provider.ollama.runningModels || provider.ollama.runningModels.length === 0
                    text: (provider.ollama && provider.ollama.online)
                        ? "Nenhum modelo carregado na GPU/RAM agora."
                        : "Inicie o serviço Ollama para monitorar modelos ativos."
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.disabledTextColor
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                Repeater {
                    model: (provider.ollama && provider.ollama.runningModels) ? provider.ollama.runningModels : []

                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        Rectangle {
                            width: 7
                            height: 7
                            radius: 3.5
                            color: Kirigami.Theme.positiveTextColor
                        }
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: modelData.name || ""
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            font.bold: true
                            color: Kirigami.Theme.textColor
                            elide: Text.ElideRight
                        }
                        PlasmaComponents.Label {
                            text: Fmt.formatBytes(modelData.vramBytes || modelData.sizeBytes)
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.positiveTextColor
                        }
                    }
                }
            }
        }

        // Installed models
        Rectangle {
            visible: provider.ollama && provider.ollama.installedModels && provider.ollama.installedModels.length > 0
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius + 4
            color: detail.cardBg
            border.width: 1
            border.color: detail.cardBorder
            implicitHeight: olInstCol.implicitHeight + Kirigami.Units.largeSpacing * 1.4

            ColumnLayout {
                id: olInstCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Kirigami.Units.largeSpacing * 0.75
                spacing: Kirigami.Units.smallSpacing * 1.2

                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents.Label {
                        text: "MODELOS INSTALADOS (" + (provider.ollama ? provider.ollama.modelCount : 0) + ")"
                        font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                        font.bold: true
                        font.letterSpacing: 0.6
                        color: Kirigami.Theme.disabledTextColor
                    }
                    Item { Layout.fillWidth: true }
                    PlasmaComponents.Label {
                        text: Fmt.formatBytes(provider.ollama ? provider.ollama.totalDiskBytes : 0)
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.disabledTextColor
                    }
                }

                Repeater {
                    model: (provider.ollama && provider.ollama.installedModels) ? provider.ollama.installedModels : []

                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                text: modelData.name || ""
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                color: Kirigami.Theme.textColor
                                elide: Text.ElideMiddle
                            }
                            PlasmaComponents.Label {
                                visible: (modelData.paramSize || "").length > 0 || (modelData.quantization || "").length > 0
                                text: [modelData.paramSize, modelData.quantization].filter(function(x) { return x && x.length > 0 }).join(" · ")
                                font.pixelSize: Math.max(8, Kirigami.Theme.smallFont.pixelSize - 2)
                                color: Kirigami.Theme.disabledTextColor
                            }
                        }

                        PlasmaComponents.Label {
                            text: Fmt.formatBytes(modelData.sizeBytes)
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            font.bold: true
                            color: Kirigami.Theme.disabledTextColor
                        }
                    }
                }
            }
        }
    }
}
