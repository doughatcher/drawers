#!/bin/zsh
set -eu
publisher="$HOME/Library/Application Support/Drawers/Publisher/DrawersPublisher"
if [[ ! -x "$publisher" ]]; then
  echo 'This Mac does not have the Drawers layout publisher installed.'
  exit 1
fi
"$publisher" --publish
echo 'The active TV drawer will pick up the layout on its next refresh.'
