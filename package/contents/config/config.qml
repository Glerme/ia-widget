import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: "Geral"
        icon: "preferences-system"
        source: "configGeneral.qml"
    }
    ConfigCategory {
        name: "Provedores"
        icon: "network-server"
        source: "configProviders.qml"
    }
}
