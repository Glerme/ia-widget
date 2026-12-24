.pragma library

function clampPct(v) {
    if (v === null || v === undefined || isNaN(v)) return 0
    return Math.max(0, Math.min(100, Number(v)))
}

function displayPercent(usedPct, mode) {
    var u = clampPct(usedPct)
    if (mode === "remaining") {
        return Math.round(100 - u)
    }
    return Math.round(u)
}

function formatDurationShort(seconds) {
    if (seconds === null || seconds === undefined || isNaN(seconds)) return ""
    var s = Math.max(0, Math.floor(seconds))
    if (s < 60) return "< 1m"
    var days = Math.floor(s / 86400)
    var hours = Math.floor((s % 86400) / 3600)
    var mins = Math.floor((s % 3600) / 60)
    if (days > 0) {
        return hours > 0 ? (days + "d " + hours + "h") : (days + "d")
    }
    if (hours > 0) {
        return mins > 0 ? (hours + "h " + mins + "m") : (hours + "h")
    }
    return mins + "m"
}

function formatResetCountdown(resetEpoch, nowMs) {
    if (!resetEpoch || resetEpoch <= 0) return ""
    var diffSec = Math.floor((resetEpoch * 1000 - nowMs) / 1000)
    if (diffSec <= 0) return "reiniciando..."
    return formatDurationShort(diffSec)
}

function formatResetAbsolute(resetEpoch, nowMs) {
    if (!resetEpoch || resetEpoch <= 0) return ""
    var target = new Date(resetEpoch * 1000)
    var now = new Date(nowMs)
    var hh = ("0" + target.getHours()).slice(-2)
    var mm = ("0" + target.getMinutes()).slice(-2)
    var timeStr = hh + ":" + mm

    var todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    var targetStart = new Date(target.getFullYear(), target.getMonth(), target.getDate()).getTime()
    var dayDiff = Math.round((targetStart - todayStart) / 86400000)

    if (dayDiff === 0) return "hoje " + timeStr
    if (dayDiff === 1) return "amanhã " + timeStr
    var days = ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"]
    return days[target.getDay()] + " " + timeStr
}

function formatBytes(bytes) {
    var b = Number(bytes || 0)
    if (b <= 0) return "0 B"
    var units = ["B", "KB", "MB", "GB", "TB"]
    var i = 0
    while (b >= 1024 && i < units.length - 1) {
        b /= 1024
        i++
    }
    return (b >= 10 || i === 0 ? b.toFixed(0) : b.toFixed(1).replace(".", ",")) + " " + units[i]
}

function formatTokens(count) {
    var n = Number(count || 0)
    if (n >= 1000000) return (n / 1000000).toFixed(1).replace(".", ",") + "M"
    if (n >= 1000) return (n / 1000).toFixed(1).replace(".", ",") + "k"
    return String(Math.round(n))
}

function formatRelativeAgo(epochSec, nowMs) {
    if (!epochSec || epochSec <= 0) return "Aguardando dados..."
    var diff = Math.max(0, Math.floor((nowMs - epochSec * 1000) / 1000))
    if (diff < 10) return "Agora mesmo"
    if (diff < 60) return "Atualizado há " + diff + "s"
    if (diff < 3600) return "Atualizado há " + Math.floor(diff / 60) + "m"
    return "Atualizado há " + Math.floor(diff / 3600) + "h"
}

function pickPrimaryWindow(provider, mode) {
    if (!provider || !provider.windows || provider.windows.length === 0) return null
    var wins = provider.windows
    if (mode === "5h") {
        for (var i = 0; i < wins.length; i++) {
            if (wins[i].id.indexOf("5h") !== -1 || wins[i].label === "5h") return wins[i]
        }
        return wins[0]
    }
    if (mode === "weekly") {
        for (var j = 0; j < wins.length; j++) {
            if (wins[j].id.indexOf("week") !== -1 || wins[j].label === "Semanal") return wins[j]
        }
        return wins[wins.length - 1]
    }
    // highest pressure
    var best = wins[0]
    for (var k = 1; k < wins.length; k++) {
        if (clampPct(wins[k].usedPercent) > clampPct(best.usedPercent)) {
            best = wins[k]
        }
    }
    return best
}

function computeElapsedPercentLive(win, nowMs) {
    if (!win || !win.resetAt || !win.windowSeconds) return -1
    var remainingSec = (win.resetAt * 1000 - nowMs) / 1000
    if (remainingSec <= 0) return 100
    var elapsed = win.windowSeconds - remainingSec
    if (elapsed < 0) return 0
    return Math.min(100, Math.max(0, (elapsed / win.windowSeconds) * 100))
}

function semanticColor(usedPct, elapsedPct, timeAware, positiveColor, neutralColor, negativeColor) {
    var u = clampPct(usedPct)
    if (u >= 92) return negativeColor
    if (timeAware && elapsedPct !== null && elapsedPct !== undefined && elapsedPct >= 0) {
        var delta = u - elapsedPct
        if (u >= 80 || delta >= 28) return negativeColor
        if (u >= 65 || delta >= 12) return neutralColor
        return positiveColor
    }
    if (u >= 80) return negativeColor
    if (u >= 55) return neutralColor
    return positiveColor
}
