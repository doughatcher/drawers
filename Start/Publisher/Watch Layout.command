#!/bin/zsh
# Optional foreground publisher for an interactive session on the Mac.
set -eu
publisher="$HOME/Library/Application Support/Drawers/Publisher/DrawersPublisher"
menu="$HOME/Library/Mobile Documents/com~apple~CloudDocs/Drawers/Living Room.json"
if [[ ! -x "$publisher" ]]; then
  echo 'This Mac does not have the Drawers layout publisher installed.'
  exit 1
fi
echo "Watching iCloud Drive → Drawers → Living Room.json"
echo "Keep this window open. Press Control-C to stop."
last=''
while true; do
  stamp=$(/usr/bin/stat -f '%i-%m-%c-%z' "$menu" 2>/dev/null || echo missing)
  if [[ "$last" != "$stamp" ]]; then
    if "$publisher" --sync; then
      last="$stamp"
    else
      echo 'Keeping the previous layout. Trying again in 30 seconds.'
      sleep 30
    fi
  fi
  sleep 2
done
