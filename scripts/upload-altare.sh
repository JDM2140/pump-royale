#!/usr/bin/env bash
# Uploads the folder built by scripts/pack-altare.sh to an Altare server with the altr CLI and
# restarts it. Binary files go up as base64 `.b64` (altr only transfers text); index.js decodes them.
#   ALTARE_SERVER   server name or ID (default: pump-royale)
# Pass --keep-env to leave the server's .env (and its JWT_SECRET, so logins survive) untouched.
set -euo pipefail
cd "$(dirname "$0")/.."

SERVER="${ALTARE_SERVER:-pump-royale}"
ALTR="${ALTR:-$(command -v altr || echo "$HOME/.local/bin/altr")}"
STAGE=deploy/altare/pump-royale-server
[ -d "$STAGE" ] || { echo "Run scripts/pack-altare.sh first"; exit 1; }
KEEP_ENV=0; [ "${1:-}" = "--keep-env" ] && KEEP_ENV=1

export ALTR SERVER
cd "$STAGE"
find . -type f ! -name .DS_Store | sed 's|^\./||' | { [ $KEEP_ENV = 1 ] && grep -vx '.env' || cat; } |
  xargs -P 6 -I{} bash -c '
    f="{}"
    case "$f" in
      *.png|*.jpg|*.jpeg|*.webp|*.gif|*.ico|*.glb|*.mp3|*.mp4|*.wasm) base64 -i "$f" | "$ALTR" files put "$SERVER" - "/$f.b64" ;;
      *) "$ALTR" files put "$SERVER" "$f" "/$f" ;;
    esac >/dev/null && echo "  $f"'

"$ALTR" server restart "$SERVER"
echo "Uploaded. Watch it start with: $ALTR logs $SERVER"
