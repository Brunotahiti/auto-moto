#!/bin/bash
# Publie le site de Garago (docs/*.html, docs/en/*.html et style.css) sur le VPS, à l'adresse https://manaprocess.com/garago/
# Seules les pages du site partent : le reste de docs/ (fiches App Store, captures) reste dans le dépôt.
# Usage : deploy/publier-site.sh
set -euo pipefail
cd "$(dirname "$0")/.."
HOTE="${HOTE:-manaprocess.cloud}"
ssh "$HOTE" 'mkdir -p /opt/garago-site/site'
rsync -az --delete --include='/index.html' --include='/privacy.html' --include='/support.html' --include='/style.css' \
  --include='/en/' --include='/en/index.html' --include='/en/privacy.html' --include='/en/support.html' --exclude='*' \
  docs/ "$HOTE:/opt/garago-site/site/"
scp -q deploy/compose.garago-site.yml "$HOTE:/opt/garago-site/compose.yml"
ssh "$HOTE" 'chmod -R a+rX /opt/garago-site/site && docker compose -p garago-site -f /opt/garago-site/compose.yml up -d && docker ps --filter name=garago-site --format "{{.Names}}  {{.Status}}"'
