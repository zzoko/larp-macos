#!/bin/bash
# Double-click to set larp-macos up on this Mac (a guided walk through ./setup.sh).
cd "$(dirname "$0")" || exit 1
bash ./setup.sh "$@"
status=$?
echo
read -r -p "Press Return to close this window. " _
exit $status
