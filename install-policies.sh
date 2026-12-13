#!/usr/bin/env bash
set -euo pipefail

# Minimum release age for package managers: new releases are only installed after a few days,
# so compromised versions are usually found and removed before they reach us.
# Safe to run multiple times: only warns if a config exists without the setting.

# Usage: install_policy <file> <setting that must be in it> <content of a new file>
install_policy() {
  if [[ ! -e "$1" ]]; then
    mkdir -p "$(dirname "$1")"
    printf '%s\n' "$3" > "$1"
    echo "Created $1"
  elif ! grep -q "$2" "$1"; then
    printf '🚨 WARNING => %s exists without %s. Set the required release age policy manually.\n' "$1" "$2" >&2
  fi
}

echo "Installing package manager release age policies..."

# npm-compatible package managers
install_policy "$HOME/.npmrc" "minimum-release-age" "min-release-age=7
minimum-release-age=10080
save-exact=true"

# pnpm global config
install_policy "$HOME/.config/pnpm/config.yaml" "minimum-release-age" "minimum-release-age: 10080"

# Bun
install_policy "$HOME/.bunfig.toml" "minimumReleaseAge" "[install]
minimumReleaseAge = 604800"

# uv
install_policy "$HOME/.config/uv/uv.toml" "exclude-newer" "[pip]
exclude-newer = \"7d\""

# pip
install_policy "$HOME/.config/pip/pip.conf" "uploaded-prior-to" "[global]
uploaded-prior-to = P7D"
