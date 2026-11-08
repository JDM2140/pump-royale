#!/usr/bin/env bash
# Builds deploy/altare/pump-royale-server.zip: the game server ready to upload to a Node.js
# server on Altare (or any panel host), with a generated .env holding its secrets.
#   NGROK_DOMAIN     ngrok static domain the server should claim (default below)
#   ALLOWED_ORIGINS  sites allowed to host the game page (default: the Netlify site)
set -euo pipefail
cd "$(dirname "$0")/.."

NGROK_DOMAIN="${NGROK_DOMAIN:-daughter-reclusive-attendant.ngrok-free.dev}"
ALLOWED_ORIGINS="${ALLOWED_ORIGINS:-https://keen-gaufre-70ceef.netlify.app}"
NGROK_YML="$HOME/Library/Application Support/ngrok/ngrok.yml"
NGROK_AUTHTOKEN="${NGROK_AUTHTOKEN:-$(sed -n 's/^ *authtoken: *//p' "$NGROK_YML" 2>/dev/null | head -1)}"
[ -n "$NGROK_AUTHTOKEN" ] || { echo "No ngrok authtoken found (set NGROK_AUTHTOKEN)"; exit 1; }

OUT=deploy/altare
STAGE="$OUT/pump-royale-server"
rm -rf "$OUT" && mkdir -p "$STAGE/src"

# The server also serves the game itself at its own address (same origin, no VITE_SERVER_URL).
npx vite build --logLevel warn
cp -R dist server package.json package-lock.json "$STAGE/"
cp -R src/sim src/data "$STAGE/src/"
rm -rf "$STAGE/server/data" "$STAGE/server/data-backups"

# Altare's "Generic - Node.js" template always runs `npm install` then `ts-node --esm index.js`
# (MAIN_FILE can't be changed from altr), and ts-node needs typescript installed next to it.
node -e '
  const fs = require("fs"), f = process.argv[1], p = JSON.parse(fs.readFileSync(f, "utf8"));
  p.dependencies = Object.fromEntries(Object.entries({ ...p.dependencies, typescript: "^5.9.3" }).sort());
  fs.writeFileSync(f, JSON.stringify(p, null, 2) + "\n");' "$STAGE/package.json"
printf 'omit=dev\nfund=false\naudit=false\n' > "$STAGE/.npmrc"
cat > "$STAGE/tsconfig.json" <<'EOF'
{
  "compilerOptions": { "module": "NodeNext", "moduleResolution": "NodeNext", "target": "ES2022", "allowJs": false },
  "ts-node": { "transpileOnly": true, "esm": true }
}
EOF
cat > "$STAGE/index.js" <<'EOF'
// Altare's Node.js template always starts /home/container/index.js; the real entry point is
// server/start.js. `altr files put` only transfers text, so scripts/upload-altare.sh sends binary
// assets as base64 `<file>.b64`, decoded here before the server starts.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.dirname(fileURLToPath(import.meta.url));
const skip = new Set(['node_modules', '.npm', '.git']);
let decoded = 0;
(function walk(dir) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) { if (!skip.has(e.name)) walk(p); }
    else if (e.name.endsWith('.b64')) {
      fs.writeFileSync(p.slice(0, -4), Buffer.from(fs.readFileSync(p, 'utf8'), 'base64'));
      fs.unlinkSync(p);
      decoded++;
    }
  }
})(root);
if (decoded) console.log(`decoded ${decoded} uploaded binary files`);

await import('./server/start.js');
EOF

cat > "$STAGE/.env" <<EOF
NODE_ENV=production
JWT_SECRET=$(openssl rand -hex 32)
ADMIN_TOKEN=$(openssl rand -hex 24)
NGROK_AUTHTOKEN=$NGROK_AUTHTOKEN
NGROK_DOMAIN=$NGROK_DOMAIN
ALLOWED_ORIGINS=$ALLOWED_ORIGINS
PUBLIC_URL=https://$NGROK_DOMAIN
EOF

(cd "$STAGE" && zip -qr ../pump-royale-server.zip . -x '*.DS_Store')
echo "Built $OUT/pump-royale-server.zip ($(du -h "$OUT/pump-royale-server.zip" | cut -f1))"
echo "Admin token (keep it secret): $(sed -n 's/^ADMIN_TOKEN=//p' "$STAGE/.env")"
