import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: providersPage

    property bool cfg_enableClaude
    property bool cfg_enableCodex
    property bool cfg_enableGemini
    property bool cfg_enableOpencode
    property bool cfg_enableOllama
    property bool cfg_enableCursor
    property string cfg_panelProviders
    property string cfg_ollamaUrl

    function isInPanel(pid) {
        var parts = (providersPage.cfg_panelProviders || "").split(",")
        for (var i = 0; i < parts.length; i++) {
            if (parts[i].trim() === pid) return true
        }
        return false
    }

    function toggleInPanel(pid, checked) {
        var parts = (providersPage.cfg_panelProviders || "").split(",").map(function(x) { return x.trim() }).filter(function(x) { return x.length > 0 })
        var idx = parts.indexOf(pid)
        if (checked && idx === -1) {
            parts.push(pid)
        } else if (!checked && idx !== -1) {
            parts.splice(idx, 1)
        }
        providersPage.cfg_panelProviders = parts.join(",")
    }

    Kirigami.FormLayout {
        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Provedores exibidos no popup"
        }

        QQC2.CheckBox {
            text: "Claude (Claude Code OAuth)"
            checked: providersPage.cfg_enableClaude
            onToggled: providersPage.cfg_enableClaude = checked
        }

        QQC2.CheckBox {
            text: "Codex (OpenAI / ChatGPT)"
            checked: providersPage.cfg_enableCodex
            onToggled: providersPage.cfg_enableCodex = checked
        }

        QQC2.CheckBox {
            text: "Gemini / Antigravity (agy CLI)"
            checked: providersPage.cfg_enableGemini
            onToggled: providersPage.cfg_enableGemini = checked
        }

        QQC2.CheckBox {
            text: "OpenCode (estatísticas locais 5h e 7d)"
            checked: providersPage.cfg_enableOpencode
            onToggled: providersPage.cfg_enableOpencode = checked
        }

        QQC2.CheckBox {
            text: "Ollama (modelos locais e VRAM ativa)"
            checked: providersPage.cfg_enableOllama
            onToggled: providersPage.cfg_enableOllama = checked
        }

        QQC2.CheckBox {
            text: "Cursor (status da conta)"
            checked: providersPage.cfg_enableCursor
            onToggled: providersPage.cfg_enableCursor = checked
        }

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Provedores fixados no painel"
        }

        QQC2.CheckBox {
            text: "Claude no painel"
            checked: providersPage.isInPanel("claude")
            onToggled: providersPage.toggleInPanel("claude", checked)
        }

        QQC2.CheckBox {
            text: "Codex no painel"
            checked: providersPage.isInPanel("codex")
            onToggled: providersPage.toggleInPanel("codex", checked)
        }

        QQC2.CheckBox {
            text: "Gemini no painel"
            checked: providersPage.isInPanel("gemini")
            onToggled: providersPage.toggleInPanel("gemini", checked)
        }

        QQC2.CheckBox {
            text: "Indicador de modelo ativo do Ollama no painel"
            checked: providersPage.isInPanel("ollama")
            onToggled: providersPage.toggleInPanel("ollama", checked)
        }

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Conexões locais"
        }

        QQC2.TextField {
            Kirigami.FormData.label: "URL do Ollama:"
            text: providersPage.cfg_ollamaUrl
            placeholderText: "http://127.0.0.1:11434"
            onTextEdited: providersPage.cfg_ollamaUrl = text.trim()
        }
    }
}
