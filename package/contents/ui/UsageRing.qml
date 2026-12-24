import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Item {
    id: ring

    property real percent: 0
    property real displayValue: Math.round(percent)
    property string suffix: "%"
    property color ringColor: Kirigami.Theme.positiveTextColor
    property color trackColor: Qt.alpha(Kirigami.Theme.textColor, 0.14)
    property real lineWidth: 5
    property real pacingRel: -1 // 0..1 position of elapsed-time dot
    property bool showCenterText: true
    property real fontScale: 0.27
    property string subText: ""

    property real animatedPercent: percent
    Behavior on animatedPercent {
        NumberAnimation {
            duration: 380
            easing.type: Easing.OutCubic
        }
    }

    onAnimatedPercentChanged: canvas.requestPaint()
    onRingColorChanged: canvas.requestPaint()
    onTrackColorChanged: canvas.requestPaint()
    onPacingRelChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()

            var w = width
            var h = height
            if (w <= 0 || h <= 0) return

            var cx = w / 2
            var cy = h / 2
            var radius = Math.max(2, Math.min(w, h) / 2 - ring.lineWidth / 2 - 1.5)
            var startAngle = -Math.PI / 2

            // Background track
            ctx.beginPath()
            ctx.arc(cx, cy, radius, 0, Math.PI * 2, false)
            ctx.strokeStyle = ring.trackColor.toString()
            ctx.lineWidth = ring.lineWidth
            ctx.lineCap = "round"
            ctx.stroke()

            // Active progress arc
            var clamped = Math.max(0, Math.min(100, ring.animatedPercent))
            if (clamped > 0.2) {
                var endAngle = startAngle + (clamped / 100.0) * Math.PI * 2
                ctx.beginPath()
                ctx.arc(cx, cy, radius, startAngle, endAngle, false)
                ctx.strokeStyle = ring.ringColor.toString()
                ctx.lineWidth = ring.lineWidth
                ctx.lineCap = "round"
                ctx.stroke()
            }

            // Pacing marker dot (shows expected progress in window)
            if (ring.pacingRel >= 0 && ring.pacingRel <= 1) {
                var markerAngle = startAngle + ring.pacingRel * Math.PI * 2
                var mx = cx + Math.cos(markerAngle) * radius
                var my = cy + Math.sin(markerAngle) * radius
                var dotR = Math.max(1.8, ring.lineWidth * 0.42)

                ctx.beginPath()
                ctx.arc(mx, my, dotR + 1.1, 0, Math.PI * 2, false)
                ctx.fillStyle = Kirigami.Theme.backgroundColor.toString()
                ctx.fill()

                ctx.beginPath()
                ctx.arc(mx, my, dotR, 0, Math.PI * 2, false)
                ctx.fillStyle = Kirigami.Theme.textColor.toString()
                ctx.fill()
            }
        }
    }

    Column {
        anchors.centerIn: parent
        visible: ring.showCenterText
        spacing: 0

        PlasmaComponents.Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Math.round(ring.displayValue) + ring.suffix
            font.pixelSize: Math.max(9, Math.round(Math.min(ring.width, ring.height) * ring.fontScale))
            font.bold: true
            font.features: ({ "tnum": 1 })
            color: Kirigami.Theme.textColor
        }

        PlasmaComponents.Label {
            visible: ring.subText.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            text: ring.subText
            font.pixelSize: Math.max(8, Math.round(Math.min(ring.width, ring.height) * 0.14))
            color: Kirigami.Theme.disabledTextColor
        }
    }
}
