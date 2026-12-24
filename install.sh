#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$SCRIPT_DIR/package"
PLUGIN_ID="org.kde.plasma.iausage"

chmod +x "$PKG_DIR/contents/scripts/collect_usage.py"
chmod +x "$PKG_DIR/contents/scripts/claude_silent_refresh.sh"

if kpackagetool6 --type Plasma/Applet --show "$PLUGIN_ID" >/dev/null 2>&1; then
    echo "Atualizando $PLUGIN_ID..."
    kpackagetool6 --type Plasma/Applet --upgrade "$PKG_DIR"
else
    echo "Instalando $PLUGIN_ID..."
    kpackagetool6 --type Plasma/Applet --install "$PKG_DIR"
fi

echo "Pronto! Adicione 'AI Usage Hub' clicando com o botão direito no painel do KDE -> Adicionar widgets."
