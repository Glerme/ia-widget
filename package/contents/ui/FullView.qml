import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "FormatUtils.js" as Fmt

Item {
    id: full

    property string selectedTab: "overview" // "overview" or provider id

    readonly property string displayMode: Plasmoid.configuration.displayMode || "used"
    readonly property bool showPacing: Plasmoid.configuration.showPacingMarkers !== false
    readonly property bool timeAware: Plasmoid.configuration.timeAwareColors !== false

    readonly property var selectedProvider: {
        if (selectedTab === "overview") return null
        return root.findProvider(selectedTab)
    }

    onSelectedProviderChanged: {
        if (selectedTab !== "overview" && !selectedProvider) {
            selectedTab = "overview"
        }
    }

    Layout.minimumWidth: Kirigami.Units.gridUnit * 22
    Layout.preferredWidth: Kirigami.Units.gridUnit * 24
    Layout.minimumHeight: Kirigami.Units.gridUnit * 20
    Layout.preferredHeight: Math.min(
        Kirigami.Units.gridUnit * 34,
        Math.max(
            Kirigami.Units.gridUnit * 20,
            headerRow.implicitHeight + tabFlick.implicitHeight + bodyCol.implicitHeight + footerRow.implicitHeight + Kirigami.Units.largeSpacing * 4.5
        )
    )

    ColumnLayout {
        id: mainLayout
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing * 0.75
        spacing: Kirigami.Units.smallSpacing * 1.6

        // === TOP HEADER ===
        RowLayout {
            id: headerRow
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Image {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                source: Qt.resolvedUrl("../icons/ai-usage-hub.svg")
                sourceSize: Qt.size(44, 44)
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            ColumnLayout {
                spacing: 0
                PlasmaComponents.Label {
                    text: "AI Usage Hub"
                    font.bold: true
                    font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 1
                    color: Kirigami.Theme.textColor
                }
                PlasmaComponents.Label {
                    text: root.visibleProviders.length + " provedores monitorados"
                    font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                    color: Kirigami.Theme.disabledTextColor
                }
            }

            Item { Layout.fillWidth: true }

            // Quick Usado / Restante pill switch
            Rectangle {
                radius: 7
                color: Qt.alpha(Kirigami.Theme.textColor, 0.07)
                border.width: 1
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.10)
                implicitWidth: modeRow.implicitWidth + 4
                implicitHeight: modeRow.implicitHeight + 4

                RowLayout {
                    id: modeRow
                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        model: [
                            { id: "used", label: "Usado" },
                            { id: "remaining", label: "Livre" }
                        ]

                        Rectangle {
                            required property var modelData
                            readonly property bool active: full.displayMode === modelData.id
                            radius: 5
                            color: active ? Kirigami.Theme.highlightColor : "transparent"
                            implicitWidth: mLbl.implicitWidth + 10
                            implicitHeight: mLbl.implicitHeight + 4

                            PlasmaComponents.Label {
                                id: mLbl
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                                font.bold: active
                                color: active ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.disabledTextColor
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Plasmoid.configuration.displayMode = modelData.id
                            }
                        }
                    }
                }
            }

            // Refresh icon button
            PlasmaComponents.ToolButton {
                icon.name: "view-refresh"
                enabled: !root.isLoading
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: "Atualizar agora"
                onClicked: root.fetchNow()

                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                    running: root.isLoading
                    onRunningChanged: {
                        if (!running) parent.rotation = 0
                    }
                }
            }

            // Configure button
            PlasmaComponents.ToolButton {
                icon.name: "configure"
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: "Configurações"
                onClicked: {
                    var action = Plasmoid.internalAction("configure")
                    if (action) action.trigger()
                }
            }
        }

        // === NAVIGATION PILL STRIP ===
        Flickable {
            id: tabFlick
            Layout.fillWidth: true
            Layout.preferredHeight: tabRow.implicitHeight + 4
            contentWidth: tabRow.implicitWidth
            contentHeight: tabRow.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            RowLayout {
                id: tabRow
                spacing: 5

                // Overview pill
                Rectangle {
                    readonly property bool active: full.selectedTab === "overview"
                    radius: 8
                    color: active ? Qt.alpha(Kirigami.Theme.highlightColor, 0.22) : Qt.alpha(Kirigami.Theme.textColor, 0.06)
                    border.width: 1
                    border.color: active ? Qt.alpha(Kirigami.Theme.highlightColor, 0.55) : Qt.alpha(Kirigami.Theme.textColor, 0.08)
                    implicitWidth: ovLbl.implicitWidth + 16
                    implicitHeight: 26

                    PlasmaComponents.Label {
                        id: ovLbl
                        anchors.centerIn: parent
                        text: "Geral"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        font.bold: parent.active
                        color: parent.active ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: full.selectedTab = "overview"
                    }
                }

                // Individual provider tabs
                Repeater {
                    model: root.visibleProviders

                    Rectangle {
                        required property var modelData
                        readonly property bool active: full.selectedTab === modelData.id
                        radius: 8
                        color: active ? Qt.alpha(Kirigami.Theme.highlightColor, 0.22) : Qt.alpha(Kirigami.Theme.textColor, 0.06)
                        border.width: 1
                        border.color: active ? Qt.alpha(Kirigami.Theme.highlightColor, 0.55) : Qt.alpha(Kirigami.Theme.textColor, 0.08)
                        implicitWidth: pTabRow.implicitWidth + 14
                        implicitHeight: 26

                        RowLayout {
                            id: pTabRow
                            anchors.centerIn: parent
                            spacing: 5

                            ProviderIcon {
                                Layout.preferredWidth: 13
                                Layout.preferredHeight: 13
                                iconName: modelData.icon || "ai-usage-hub"
                                tintColor: active ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                            }

                            PlasmaComponents.Label {
                                text: modelData.name || ""
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                font.bold: active
                                color: active ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: full.selectedTab = modelData.id
                        }
                    }
                }
            }
        }

        // === SCROLLABLE BODY ===
        QQC2.ScrollView {
            id: scrollView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

            ColumnLayout {
                id: bodyCol
                width: scrollView.availableWidth
                spacing: Kirigami.Units.smallSpacing * 1.5

                // Empty/initial loading state
                Item {
                    visible: root.visibleProviders.length === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 140

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: Kirigami.Units.smallSpacing

                        QQC2.BusyIndicator {
                            Layout.alignment: Qt.AlignHCenter
                            running: root.isLoading
                            visible: root.isLoading
                        }
                        PlasmaComponents.Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.isLoading ? "Consultando provedores de IA..." : "Nenhum provedor ativo encontrado."
                            color: Kirigami.Theme.disabledTextColor
                        }
                    }
                }

                // OVERVIEW TAB: All providers stacked cleanly
                Repeater {
                    model: full.selectedTab === "overview" ? root.visibleProviders : []

                    ProviderCard {
                        required property var modelData
                        Layout.fillWidth: true
                        provider: modelData
                        nowMs: root.nowMs
                        displayMode: full.displayMode
                        showPacing: full.showPacing
                        timeAwareColors: full.timeAware
                        onClicked: full.selectedTab = modelData.id
                    }
                }

                // DETAIL TAB: Selected provider deep-dive
                Loader {
                    visible: full.selectedTab !== "overview" && full.selectedProvider !== null
                    active: visible
                    Layout.fillWidth: true
                    sourceComponent: Component {
                        ProviderDetailView {
                            provider: full.selectedProvider
                            nowMs: root.nowMs
                            displayMode: full.displayMode
                            showPacing: full.showPacing
                            timeAwareColors: full.timeAware
                        }
                    }
                }
            }
        }

        // === FOOTER ===
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.alpha(Kirigami.Theme.textColor, 0.10)
        }

        RowLayout {
            id: footerRow
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: {
                    if (root.isLoading && root.fetchedAt <= 0) return "Carregando..."
                    var base = Fmt.formatRelativeAgo(root.fetchedAt, root.nowMs)
                    if (root.isLoading) return base + " · atualizando..."
                    if (root.nextRefreshMs > root.nowMs) {
                        var remMin = Math.max(1, Math.ceil((root.nextRefreshMs - root.nowMs) / 60000))
                        return base + " · próx. em " + remMin + "m"
                    }
                    return base
                }
                font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                color: Kirigami.Theme.disabledTextColor
                elide: Text.ElideRight
            }

            PlasmaComponents.Label {
                visible: full.selectedTab !== "overview"
                text: "← Voltar"
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                font.bold: true
                color: Kirigami.Theme.highlightColor

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: full.selectedTab = "overview"
                }
            }
        }
    }
}
