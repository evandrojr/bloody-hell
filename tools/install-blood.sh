#!/bin/sh
# Downloads the official Blood installer to a temp file, shows its size, and runs it.
# Read it first: https://github.com/anomalyco/blood/blob/dev/tools/install/install.sh
set -eu
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
curl --proto '=https' --tlsv1.2 -fsSL https://raw.githubusercontent.com/anomalyco/blood/dev/tools/install/install.sh -o "$tmp"
wc -l "$tmp"
sh "$tmp" "$@"
echo 'add to PATH: export PATH="$HOME/.blood/bin:$PATH"'
