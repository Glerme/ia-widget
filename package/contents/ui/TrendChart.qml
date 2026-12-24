import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Item {
    id: chart

    property var samples: [] // [{t: epochSec, s: 5hUsed, w: 7dUsed}]
    property string seriesKey: "s" // "s" (5h) or "w" (weekly)
    property color lineColor: Kirigami.Theme.highlightColor

    implicitHeight: 68

    onSamplesChanged: canvas.requestPaint()
    onSeriesKeyChanged: canvas.requestPaint()
    onLineColorChanged: canvas.requestPaint()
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
            if (w <= 4 || h <= 4) return

            // Subtle horizontal guide lines (25%, 50%, 75%)
            ctx.strokeStyle = Qt.alpha(Kirigami.Theme.textColor, 0.08).toString()
            ctx.lineWidth = 1
            for (var g = 1; g <= 3; g++) {
                var gy = Math.round((h * g) / 4) + 0.5
                ctx.beginPath()
                ctx.moveTo(0, gy)
                ctx.lineTo(w, gy)
                ctx.stroke()
            }

            var data = chart.samples || []
            if (data.length < 2) return

            var nowSec = Date.now() / 1000
            var minT = data[0].t
            var maxT = Math.max(nowSec, data[data.length - 1].t)
            var span = Math.max(3600, maxT - minT)
            var padY = 5
            var usableH = h - padY * 2

            function xFor(t) {
                return ((t - minT) / span) * (w - 4) + 2
            }
            function yFor(val) {
                var clamped = Math.max(0, Math.min(100, Number(val || 0)))
                return padY + usableH * (1 - clamped / 100.0)
            }

            // Area fill
            var grad = ctx.createLinearGradient(0, 0, 0, h)
            grad.addColorStop(0, Qt.alpha(chart.lineColor, 0.28).toString())
            grad.addColorStop(1, Qt.alpha(chart.lineColor, 0.02).toString())

            ctx.beginPath()
            ctx.moveTo(xFor(data[0].t), h)
            for (var i = 0; i < data.length; i++) {
                ctx.lineTo(xFor(data[i].t), yFor(data[i][chart.seriesKey]))
            }
            ctx.lineTo(xFor(data[data.length - 1].t), h)
            ctx.closePath()
            ctx.fillStyle = grad
            ctx.fill()

            // Crisp line stroke
            ctx.beginPath()
            for (var j = 0; j < data.length; j++) {
                var px = xFor(data[j].t)
                var py = yFor(data[j][chart.seriesKey])
                if (j === 0) ctx.moveTo(px, py)
                else ctx.lineTo(px, py)
            }
            ctx.strokeStyle = chart.lineColor.toString()
            ctx.lineWidth = 2
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.stroke()

            // Highlight latest point
            var last = data[data.length - 1]
            ctx.beginPath()
            ctx.arc(xFor(last.t), yFor(last[chart.seriesKey]), 3, 0, Math.PI * 2)
            ctx.fillStyle = chart.lineColor.toString()
            ctx.fill()
        }
    }

    PlasmaComponents.Label {
        visible: !chart.samples || chart.samples.length < 2
        anchors.centerIn: parent
        text: "Coletando histórico de tendência..."
        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
        color: Kirigami.Theme.disabledTextColor
    }
}
