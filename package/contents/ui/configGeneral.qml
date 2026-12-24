import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: generalPage

    property int cfg_refreshInterval
    property string cfg_displayMode
    property string cfg_panelStyle
    property string cfg_panelWindow
    property bool cfg_showPacingMarkers
    property bool cfg_timeAwareColors
    property bool cfg_showDisconnected
    property bool cfg_enableNotifications
    property int cfg_notifyThreshold

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: refreshSpin
            Kirigami.FormData.label: "Atualizar a cada (minutos):"
            from: 1
            to: 60
            value: generalPage.cfg_refreshInterval
            onValueModified: generalPage.cfg_refreshInterval = value
        }

        QQC2.ComboBox {
            id: displayModeCombo
            Kirigami.FormData.label: "Modo de exibição:"
            model: [
                { text: "Percentual usado (0% → 100%)", value: "used" },
                { text: "Percentual restante (100% → 0%)", value: "remaining" }
            ]
            textRole: "text"
            currentIndex: generalPage.cfg_displayMode === "remaining" ? 1 : 0
            onActivated: generalPage.cfg_displayMode = model[currentIndex].value
        }

        QQC2.ComboBox {
            id: panelStyleCombo
            Kirigami.FormData.label: "Estilo no painel:"
            model: [
                { text: "Anéis por provedor (compacto)", value: "rings" },
                { text: "Pílulas com ícone e %", value: "pills" },
                { text: "Ícone único + maior pressão", value: "summary" }
            ]
            textRole: "text"
            currentIndex: {
                if (generalPage.cfg_panelStyle === "pills") return 1
                if (generalPage.cfg_panelStyle === "summary") return 2
                return 0
            }
            onActivated: generalPage.cfg_panelStyle = model[currentIndex].value
        }

        QQC2.ComboBox {
            id: panelWindowCombo
            Kirigami.FormData.label: "Janela exibida no painel:"
            model: [
                { text: "Maior uso entre 5h e semanal", value: "highest" },
                { text: "Sessão (5h)", value: "5h" },
                { text: "Semanal (7 dias)", value: "weekly" }
            ]
            textRole: "text"
            currentIndex: {
                if (generalPage.cfg_panelWindow === "5h") return 1
                if (generalPage.cfg_panelWindow === "weekly") return 2
                return 0
            }
            onActivated: generalPage.cfg_panelWindow = model[currentIndex].value
        }

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Aparência e ritmo"
        }

        QQC2.CheckBox {
            text: "Mostrar marcador de ritmo (tempo decorrido na janela)"
            checked: generalPage.cfg_showPacingMarkers
            onToggled: generalPage.cfg_showPacingMarkers = checked
        }

        QQC2.CheckBox {
            text: "Cores inteligentes baseadas no ritmo de consumo"
            checked: generalPage.cfg_timeAwareColors
            onToggled: generalPage.cfg_timeAwareColors = checked
        }

        QQC2.CheckBox {
            text: "Exibir provedores desconectados na lista"
            checked: generalPage.cfg_showDisconnected
            onToggled: generalPage.cfg_showDisconnected = checked
        }

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Notificações"
        }

        QQC2.CheckBox {
            text: "Notificar quando um provedor atingir limite alto"
            checked: generalPage.cfg_enableNotifications
            onToggled: generalPage.cfg_enableNotifications = checked
        }

        QQC2.SpinBox {
            Kirigami.FormData.label: "Limiar de alerta (% usado):"
            enabled: generalPage.cfg_enableNotifications
            from: 50
            to: 100
            stepSize: 5
            value: generalPage.cfg_notifyThreshold
            onValueModified: generalPage.cfg_notifyThreshold = value
        }
    }
}
