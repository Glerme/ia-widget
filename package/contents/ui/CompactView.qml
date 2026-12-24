import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "FormatUtils.js" as Fmt

Item {
    id: compact

    readonly property bool isVertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property string style: Plasmoid.configuration.panelStyle || "rings"
    readonly property string displayMode: Plasmoid.configuration.displayMode || "used"
    readonly property string panelWindow: Plasmoid.configuration.panelWindow || "highest"
    readonly property bool showPacing: Plasmoid.configuration.showPacingMarkers !== false
    readonly property bool timeAware: Plasmoid.configuration.timeAwareColors !== false

    readonly property var pinnedQuotaProviders: {
        var list = root.panelQuotaProviders || []
        return list
    }

    readonly property var ollamaProvider: root.findProvider("ollama")
    readonly property bool showOllamaDot: root.isPinnedInPanel("ollama") && ollamaProvider && ollamaProvider.ollama && ollamaProvider.ollama.runningCount > 0

    Layout.minimumWidth: mainFlow.implicitWidth + Kirigami.Units.smallSpacing * 2
    Layout.preferredWidth: mainFlow.implicitWidth + Kirigami.Units.smallSpacing * 2
    Layout.minimumHeight: isVertical ? (mainFlow.implicitHeight + Kirigami.Units.smallSpacing * 2) : Kirigami.Units.iconSizes.smallMedium
    Layout.preferredHeight: isVertical ? (mainFlow.implicitHeight + Kirigami.Units.smallSpacing * 2) : -1

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.expanded = !root.expanded
    }

    GridLayout {
        id: mainFlow
        anchors.centerIn: parent
        columns: compact.isVertical ? 1 : -1
        rows: compact.isVertical ? -1 : 1
        flow: compact.isVertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
        columnSpacing: Kirigami.Units.smallSpacing * 1.4
        rowSpacing: Kirigami.Units.smallSpacing

        // Fallback icon when loading or no pinned quota providers
        Image {
            visible: compact.pinnedQuotaProviders.length === 0 || compact.style === "summary"
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20
            source: Qt.resolvedUrl("../icons/ai-usage-hub.svg")
            sourceSize: Qt.size(40, 40)
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        // === SUMMARY STYLE: single highest-pressure ring ===
        Rectangle {
            visible: compact.style === "summary" && compact.pinnedQuotaProviders.length > 0
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            radius: 14
            color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.78)
            border.width: 1
            border.color: Qt.alpha(Kirigami.Theme.textColor, 0.14)

            UsageRing {
                anchors.fill: parent
                anchors.margins: 1
                property var highest: root.highestPressureWindow
                property real usedPct: highest ? Fmt.clampPct(highest.usedPercent) : 0
                property real liveElapsed: highest ? Fmt.computeElapsedPercentLive(highest, root.nowMs) : -1
                percent: compact.displayMode === "remaining" ? (100 - usedPct) : usedPct
                displayValue: Fmt.displayPercent(usedPct, compact.displayMode)
                suffix: ""
                lineWidth: 3.2
                fontScale: 0.34
                trackColor: Qt.alpha(Kirigami.Theme.textColor, 0.22)
                pacingRel: (compact.showPacing && liveElapsed >= 0)
                    ? ((compact.displayMode === "remaining" ? (100 - liveElapsed) : liveElapsed) / 100.0)
                    : -1
                ringColor: Fmt.semanticColor(
                    usedPct,
                    liveElapsed,
                    compact.timeAware,
                    Kirigami.Theme.positiveTextColor,
                    Kirigami.Theme.neutralTextColor,
                    Kirigami.Theme.negativeTextColor
                )
            }
        }

        // === RINGS STYLE: brand icon nested inside high-contrast progress ring ===
        Repeater {
            model: compact.style === "rings" ? compact.pinnedQuotaProviders : []

            Rectangle {
                required property var modelData
                Layout.preferredWidth: 29
                Layout.preferredHeight: 29
                radius: 14.5
                color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.78)

                property var win: Fmt.pickPrimaryWindow(modelData, compact.panelWindow)
                property real usedPct: win ? Fmt.clampPct(win.usedPercent) : 0
                property real liveElapsed: win ? Fmt.computeElapsedPercentLive(win, root.nowMs) : -1
                property color semColor: Fmt.semanticColor(
                    usedPct,
                    liveElapsed,
                    compact.timeAware,
                    Kirigami.Theme.positiveTextColor,
                    Kirigami.Theme.neutralTextColor,
                    Kirigami.Theme.negativeTextColor
                )

                UsageRing {
                    anchors.fill: parent
                    anchors.margins: 1
                    percent: compact.displayMode === "remaining" ? (100 - parent.usedPct) : parent.usedPct
                    showCenterText: false
                    lineWidth: 3.1
                    trackColor: Qt.alpha(Kirigami.Theme.textColor, 0.22)
                    ringColor: modelData.status === "error" && !modelData.stale
                        ? Kirigami.Theme.negativeTextColor
                        : parent.semColor
                    pacingRel: (compact.showPacing && parent.liveElapsed >= 0)
                        ? ((compact.displayMode === "remaining" ? (100 - parent.liveElapsed) : parent.liveElapsed) / 100.0)
                        : -1
                }

                ProviderIcon {
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    iconName: modelData.icon || "ai-usage-hub"
                    opacity: modelData.stale ? 0.65 : 1.0
                }
            }
        }

        // === PILLS STYLE: high-contrast pill with icon, crisp white/theme text & bottom progress bar ===
        Repeater {
            model: compact.style === "pills" ? compact.pinnedQuotaProviders : []

            Rectangle {
                required property var modelData
                property var win: Fmt.pickPrimaryWindow(modelData, compact.panelWindow)
                property real usedPct: win ? Fmt.clampPct(win.usedPercent) : 0
                property real fillPct: compact.displayMode === "remaining" ? (100 - usedPct) : usedPct
                property real liveElapsed: win ? Fmt.computeElapsedPercentLive(win, root.nowMs) : -1
                property color semColor: Fmt.semanticColor(
                    usedPct,
                    liveElapsed,
                    compact.timeAware,
                    Kirigami.Theme.positiveTextColor,
                    Kirigami.Theme.neutralTextColor,
                    Kirigami.Theme.negativeTextColor
                )

                radius: 8
                color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.82)
                border.width: 1
                border.color: usedPct >= 90
                    ? Qt.alpha(semColor, 0.72)
                    : Qt.alpha(Kirigami.Theme.textColor, 0.16)
                clip: true
                Layout.preferredWidth: pillRow.implicitWidth + 14
                Layout.preferredHeight: 26

                RowLayout {
                    id: pillRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -1
                    spacing: 5

                    ProviderIcon {
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        iconName: modelData.icon || "ai-usage-hub"
                    }

                    PlasmaComponents.Label {
                        text: win ? (Fmt.displayPercent(usedPct, compact.displayMode) + "%") : "—"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        font.bold: true
                        font.features: ({ "tnum": 1 })
                        color: Kirigami.Theme.textColor
                    }

                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: semColor
                    }
                }

                // Crisp status progress bar along bottom edge of pill
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 2.5
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.12)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * (Math.max(0, Math.min(100, fillPct)) / 100.0)
                        color: semColor
                    }
                }
            }
        }

        // Subtle live indicator when Ollama has a model loaded in VRAM
        Rectangle {
            visible: compact.showOllamaDot
            Layout.preferredWidth: 8
            Layout.preferredHeight: 8
            radius: 4
            color: Kirigami.Theme.positiveTextColor
        }
    }
}
