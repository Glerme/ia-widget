#!/usr/bin/env bash
set -euo pipefail

PLUGIN_ID="org.kde.plasma.iausage"
kpackagetool6 --type Plasma/Applet --remove "$PLUGIN_ID"
echo "Widget $PLUGIN_ID removido."
