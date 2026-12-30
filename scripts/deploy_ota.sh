#!/bin/bash
# Publie la dernière compilation signée sur https://poker-tracker-natif-cm.surge.sh (installation directe depuis Safari sur l'iPhone).
# Usage : scripts/deploy_ota.sh [run_id]
set -e
REPO=zostokc-sudo/focuszone-app
DOM=poker-tracker-natif-cm.surge.sh
RUN="${1:-$(gh run list -R $REPO --status=success --limit 1 --json databaseId,workflowName -q '[.[]|select(.workflowName|startswith("Poker Tracker signé"))][0].databaseId')}"
N=$(gh api repos/$REPO/actions/runs/$RUN -q .run_number)
W=$(mktemp -d)
gh run download "$RUN" -R $REPO -n PokerTracker-dev-ipa -D "$W/dl"
mkdir "$W/ota"
manifest() { # $1 = variante, $2 = identifiant de l'app
  cp "$W/dl/PokerTracker-$1.ipa" "$W/ota/PokerTracker-$1-$N.ipa"
  cat > "$W/ota/manifest-$1-$N.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>items</key><array><dict>
<key>assets</key><array><dict><key>kind</key><string>software-package</string><key>url</key><string>https://$DOM/PokerTracker-$1-$N.ipa</string></dict></array>
<key>metadata</key><dict><key>bundle-identifier</key><string>$2</string><key>bundle-version</key><string>$N</string><key>kind</key><string>software</string><key>title</key><string>Focus</string></dict>
</dict></array></dict></plist>
PL
}
manifest pokertracker com.jetaime.pokertracker
cat > "$W/ota/index.html" <<HT
<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>Focus</title>
<style>body{margin:0;background:#060405;color:#f3e9ea;font-family:-apple-system,system-ui,sans-serif;padding:28px 20px;line-height:1.5}main{max-width:440px;margin:0 auto}h1{font-size:28px;color:#e0283a;letter-spacing:.06em}.btn{display:block;background:linear-gradient(180deg,#d4202f,#8d0e19);color:#fff;font-weight:700;font-size:19px;text-align:center;padding:18px;border-radius:16px;text-decoration:none;margin:22px 0}ol{padding-left:20px;display:flex;flex-direction:column;gap:12px}li b{color:#e0283a}small{opacity:.6}</style></head>
<body><main><h1>Focus</h1><p>Pour ton iPhone uniquement.</p>
<a class="btn" href="itms-services://?action=download-manifest&url=https://$DOM/manifest-pokertracker-$N.plist">Installer Focus (build $N)</a>
<ol><li><b>Avant :</b> Réglages, Confidentialité et sécurité, <b>Mode développeur</b>, activer, redémarrer l'iPhone (une seule fois).</li>
<li><b>Installer :</b> touche le bouton rouge, puis « Installer ».</li>
<li><b>Faire confiance :</b> Réglages, Général, VPN et gestion de l'appareil, touche ton nom, « Faire confiance ».</li>
<li><b>Ouvrir Focus</b> et accepte les notifications.</li></ol></main></body></html>
HT
(cd "$W/ota" && surge . $DOM 2>&1 | grep -E "Success|Error")
echo "Build $N publié : https://$DOM"
