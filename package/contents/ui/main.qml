import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import "FormatUtils.js" as Fmt

PlasmoidItem {
    id: root

    property var allProviders: []
    property int fetchedAt: 0
    property bool isLoading: false
    property double nowMs: Date.now()
    property double nextRefreshMs: 0
    property var notifiedMap: ({})

    readonly property string scriptPath: {
        var url = Qt.resolvedUrl("../scripts/collect_usage.py").toString()
        if (url.indexOf("file://") === 0) return url.substring(7)
        return url
    }

    function shellQuote(str) {
        return "'" + String(str || "").replace(/'/g, "'\\''") + "'"
    }

    function isProviderEnabled(pid) {
        switch (pid) {
            case "claude": return Plasmoid.configuration.enableClaude !== false
            case "codex": return Plasmoid.configuration.enableCodex !== false
            case "gemini": return Plasmoid.configuration.enableGemini !== false
            case "opencode": return Plasmoid.configuration.enableOpencode !== false
            case "ollama": return Plasmoid.configuration.enableOllama !== false
            case "cursor": return Plasmoid.configuration.enableCursor === true
            default: return true
        }
    }

    function isPinnedInPanel(pid) {
        var raw = String(Plasmoid.configuration.panelProviders || "claude,codex,gemini")
        var parts = raw.split(",")
        for (var i = 0; i < parts.length; i++) {
            if (parts[i].trim() === pid) return true
        }
        return false
    }

    function findProvider(pid) {
        for (var i = 0; i < allProviders.length; i++) {
            if (allProviders[i].id === pid) return allProviders[i]
        }
        return null
    }

    readonly property var visibleProviders: {
        var showDisc = Plasmoid.configuration.showDisconnected === true
        var out = []
        for (var i = 0; i < allProviders.length; i++) {
            var p = allProviders[i]
            if (!isProviderEnabled(p.id)) continue
            if (p.status === "not_installed") continue
            if (!showDisc && p.status === "disconnected") continue
            out.push(p)
        }
        return out
    }

    readonly property var panelQuotaProviders: {
        var out = []
        for (var i = 0; i < visibleProviders.length; i++) {
            var p = visibleProviders[i]
            if (p.kind === "quota" && isPinnedInPanel(p.id)) {
                out.push(p)
            }
        }
        return out
    }

    readonly property var highestPressureWindow: {
        var best = null
        for (var i = 0; i < panelQuotaProviders.length; i++) {
            var wins = panelQuotaProviders[i].windows || []
            for (var j = 0; j < wins.length; j++) {
                if (!best || Fmt.clampPct(wins[j].usedPercent) > Fmt.clampPct(best.usedPercent)) {
                    best = wins[j]
                }
            }
        }
        return best
    }

    // Native Plasma hover tooltip summary
    toolTipMainText: "AI Usage Hub"
    toolTipSubText: {
        if (visibleProviders.length === 0) return "Clique para ver o uso dos modelos de IA"
        var mode = Plasmoid.configuration.displayMode || "used"
        var suffix = mode === "remaining" ? " livre" : " usado"
        var lines = []
        for (var i = 0; i < visibleProviders.length; i++) {
            var p = visibleProviders[i]
            if (p.kind === "quota" && p.windows && p.windows.length > 0) {
                var parts = []
                for (var j = 0; j < p.windows.length; j++) {
                    var w = p.windows[j]
                    var pct = Fmt.displayPercent(w.usedPercent, mode)
                    var rst = Fmt.formatResetCountdown(w.resetAt, nowMs)
                    parts.push(w.label + ": " + pct + "%" + (rst ? (" (" + rst + ")") : ""))
                }
                lines.push(p.name + " · " + parts.join(" | "))
            } else if (p.kind === "local" && p.ollama) {
                lines.push("Ollama · " + (p.ollama.online ? (p.ollama.runningCount + " ativo / " + p.ollama.modelCount + " locais") : "offline"))
            } else if (p.kind === "activity" && p.activity) {
                lines.push("OpenCode · " + Fmt.formatTokens(p.activity.tokens7d) + " tok (7d)")
            }
        }
        return lines.join("\n") + (lines.length > 0 ? ("\n(" + (mode === "remaining" ? "mostrando % livre" : "mostrando % usado") + ")") : "")
    }

    preferredRepresentation: compactRepresentation
    compactRepresentation: CompactView {}
    fullRepresentation: FullView {}

    // Live UI ticker for reset countdowns and relative timestamps
    Timer {
        interval: root.expanded ? 15000 : 60000
        running: true
        repeat: true
        onTriggered: root.nowMs = Date.now()
    }

    // Periodic collector polling
    Timer {
        id: pollTimer
        interval: Math.max(1, Plasmoid.configuration.refreshInterval || 5) * 60000
        running: true
        repeat: true
        onTriggered: root.fetchNow()
    }

    Connections {
        target: Plasmoid.configuration
        function onRefreshIntervalChanged() {
            pollTimer.restart()
            root.nextRefreshMs = Date.now() + pollTimer.interval
        }
        function onOllamaUrlChanged() {
            root.fetchNow()
        }
    }

    // Async collector process via Plasma5Support executable engine
    Plasma5Support.DataSource {
        id: collectorSource
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            var stdout = (data["stdout"] || "").trim()
            if (stdout.length > 0) {
                try {
                    var parsed = JSON.parse(stdout)
                    if (parsed && Array.isArray(parsed.providers)) {
                        root.allProviders = parsed.providers
                        if (parsed.fetchedAt) root.fetchedAt = parsed.fetchedAt
                        root.nowMs = Date.now()
                        if (sourceName.indexOf("--cached") === -1) {
                            root.checkNotifications(parsed.providers)
                        }
                    }
                } catch (e) {
                    console.warn("AI Usage Hub: falha ao decodificar JSON:", e)
                }
            }
            if (sourceName.indexOf("--cached") === -1) {
                root.isLoading = false
            }
        }
    }

    Plasma5Support.DataSource {
        id: notifySource
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
        }
    }

    function sendNotification(title, body) {
        var cmd = "notify-send -a 'AI Usage Hub' -i dialog-warning " + shellQuote(title) + " " + shellQuote(body)
        notifySource.connectSource(cmd)
    }

    function checkNotifications(providers) {
        if (Plasmoid.configuration.enableNotifications === false) return
        var threshold = Plasmoid.configuration.notifyThreshold || 90
        var map = notifiedMap || {}
        for (var i = 0; i < providers.length; i++) {
            var p = providers[i]
            if (p.kind !== "quota" || p.status !== "ok" || !isProviderEnabled(p.id)) continue
            var wins = p.windows || []
            for (var j = 0; j < wins.length; j++) {
                var w = wins[j]
                var used = Fmt.clampPct(w.usedPercent)
                var key = p.id + ":" + w.id + ":" + (w.resetAt || 0)
                if (used >= threshold && !map[key]) {
                    map[key] = true
                    var rst = Fmt.formatResetCountdown(w.resetAt, Date.now())
                    sendNotification(
                        p.name + " (" + w.label + ") em " + Math.round(used) + "%",
                        rst ? ("Reinicia em " + rst) : "Limite próximo do máximo"
                    )
                }
            }
        }
        notifiedMap = map
    }

    function loadCached() {
        var cmd = "python3 " + shellQuote(scriptPath) + " --cached"
        collectorSource.connectSource(cmd)
    }

    function fetchNow() {
        if (root.isLoading) return
        root.isLoading = true
        root.nextRefreshMs = Date.now() + pollTimer.interval
        var ollamaUrl = Plasmoid.configuration.ollamaUrl || "http://127.0.0.1:11434"
        var cmd = "python3 " + shellQuote(scriptPath) + " --ollama-url " + shellQuote(ollamaUrl)
        collectorSource.connectSource(cmd)
    }

    Component.onCompleted: {
        loadCached()
        fetchNow()
    }
}
