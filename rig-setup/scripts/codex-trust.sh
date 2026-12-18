#!/usr/bin/env bash
# In a city whose agents run Codex, mark a rig folder as trusted in Codex's
# config, so the first agent session there doesn't stop at Codex's trust
# screen, which gc doesn't answer. A city on another provider is left alone,
# and so is a folder Codex already has an entry for: Codex refuses a config
# that declares the same table twice.
#
# Usage: codex-trust.sh PATH    (the city is $SFI_PATH/my-city)
# Exit 0 when done or not needed, 2 on a usage problem.
set -euo pipefail

if [ $# -ne 1 ] || [ -z "${SFI_PATH:-}" ]; then
  echo "usage: codex-trust.sh PATH, with SFI_PATH set" >&2
  exit 2
fi
city="$SFI_PATH/my-city"
path=$(cd "$1" && pwd -P)

provider=$(awk '
  /^\[/ { ws = ($0 == "[workspace]") }
  ws && /^[[:space:]]*provider[[:space:]]*=/ {
    sub(/^[^=]*=[[:space:]]*/, "")
    sub(/#.*/, "")
    gsub(/["\047]/, "")
    sub(/[[:space:]]+$/, "")
    print
    exit
  }
' "$city/city.toml")
if [ "$provider" != codex ]; then
  echo "not needed: the city's agents run on '${provider:-the default provider}', not Codex"
  exit 0
fi

config="${CODEX_HOME:-$HOME/.codex}/config.toml"
header="[projects.\"$path\"]"
mkdir -p "$(dirname "$config")"
touch "$config"
if grep -qxF -- "$header" "$config"; then
  echo "already in $config: $path"
  exit 0
fi
if [ -s "$config" ] && [ -n "$(tail -c 1 "$config")" ]; then echo >> "$config"; fi
printf '\n%s\ntrust_level = "trusted"\n' "$header" >> "$config"
echo "trusted in $config: $path"
