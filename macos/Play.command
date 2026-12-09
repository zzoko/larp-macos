#!/bin/bash
# Double-click to play: starts the game through macos/run.sh (CrossOver bottle "CNF Larp", the macOS fixes,
# the sandbox that keeps the game folder read-only). Options pass through, e.g. from Terminal:
#   macos/Play.command -SeriesX    LARP_PRESENT_INTERVAL=0 macos/Play.command
cd "$(dirname "$0")/.." || exit 1
bash macos/run.sh "$@"
status=$?
if [ $status -ne 0 ] && [ $status -ne 143 ]; then
  echo
  echo "The game ended with exit code $status; its log is logs/play.log."
  read -r -p "Press Return to close this window. " _
fi
exit $status
