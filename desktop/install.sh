#!/usr/bin/env bash
# Installe l'extension GNOME Muscu (lien symbolique). Si la config manque, crée un jeton
# WIDGET_TOKEN (lecture seule de /api/v1/recent), l'enregistre comme secret du Worker et
# l'écrit dans la config. Nécessite `npx wrangler login`.
set -euo pipefail
HEALTH_MCP_DIR="${HEALTH_MCP_DIR:-$(cd "$(dirname "$0")/../.." && pwd)/health-mcp}" # dépôt health-mcp cloné à côté
uuid=muscu-widget@itzsparta
here="$(cd "$(dirname "$0")" && pwd)"
dest="$HOME/.local/share/gnome-shell/extensions/$uuid"
mkdir -p "$(dirname "$dest")"
ln -sfn "$here/$uuid" "$dest"
cfg="$HOME/.config/muscu-widget/config.json"
if [[ ! -f $cfg ]]; then
  : "${HEALTH_MCP_URL:?URL du Worker, ex. https://health-mcp.<sous-domaine>.workers.dev}"
  token=$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))')
  (cd "$HEALTH_MCP_DIR" && printf '%s' "$token" | npx wrangler secret put WIDGET_TOKEN)
  mkdir -p "$(dirname "$cfg")"
  (umask 077; printf '{"url": "%s", "token": "%s"}\n' "$HEALTH_MCP_URL" "$token" > "$cfg")
fi
echo "Installé. Sous Wayland : déconnexion/reconnexion, puis : gnome-extensions enable $uuid"
