import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: iconRoot

    property string iconName: "ai-usage-hub"
    property color tintColor: Kirigami.Theme.textColor

    readonly property bool isMonochrome: iconName === "codex"
        || iconName === "ollama"
        || iconName === "opencode"
        || iconName === "cursor"

    readonly property url iconUrl: Qt.resolvedUrl("../icons/" + (iconName || "ai-usage-hub") + ".svg")

    Image {
        visible: !iconRoot.isMonochrome
        anchors.fill: parent
        source: iconRoot.iconUrl
        sourceSize: Qt.size(Math.max(32, Math.round(width * 2)), Math.max(32, Math.round(height * 2)))
        fillMode: Image.PreserveAspectFit
        smooth: true
    }

    Kirigami.Icon {
        visible: iconRoot.isMonochrome
        anchors.fill: parent
        source: iconRoot.iconUrl
        isMask: true
        color: iconRoot.tintColor
        smooth: true
    }
}
