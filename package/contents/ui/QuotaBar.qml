import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Item {
    id: bar

    property string label: "5h"
    property real fillPercent: 0 // 0..100 visual fill
    property real displayPercent: 0
    property string resetText: ""
    property color fillColor: Kirigami.Theme.positiveTextColor
    property real pacingPercent: -1 // 0..100 elapsed-time marker
    property bool showPacing: true
    property int labelWidth: Kirigami.Units.gridUnit * 3.4

    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing * 1.5

        PlasmaComponents.Label {
            Layout.preferredWidth: bar.labelWidth
            text: bar.label
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: Kirigami.Theme.disabledTextColor
            elide: Text.ElideRight
        }

        // Track with rounded fill and subtle pacing tick
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 12

            Rectangle {
                id: track
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                height: 6
                radius: 3
                color: Qt.alpha(Kirigami.Theme.textColor, 0.12)

                Rectangle {
                    id: fillRect
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: {
                        var clamped = Math.max(0, Math.min(100, bar.fillPercent))
                        return clamped > 0 ? Math.max(height, parent.width * (clamped / 100.0)) : 0
                    }
                    radius: 3
                    color: bar.fillColor

                    Behavior on width {
                        NumberAnimation {
                            duration: 340
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            // Pacing marker tick
            Rectangle {
                visible: bar.showPacing && bar.pacingPercent >= 0 && bar.pacingPercent <= 100
                width: 2
                height: 11
                radius: 1
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(parent.width - width, parent.width * (bar.pacingPercent / 100.0) - width / 2))
                color: Kirigami.Theme.textColor
                opacity: 0.72
            }
        }

        // Percentage
        PlasmaComponents.Label {
            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.5
            horizontalAlignment: Text.AlignRight
            text: Math.round(bar.displayPercent) + "%"
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            font.bold: true
            font.features: ({ "tnum": 1 })
            color: Kirigami.Theme.textColor
        }

        // Reset countdown
        PlasmaComponents.Label {
            Layout.preferredWidth: Kirigami.Units.gridUnit * 4.4
            horizontalAlignment: Text.AlignRight
            text: bar.resetText.length > 0 ? bar.resetText : "—"
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            font.features: ({ "tnum": 1 })
            color: Kirigami.Theme.disabledTextColor
            elide: Text.ElideRight
        }
    }
}
