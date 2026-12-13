#!/usr/bin/env bash
set -euo pipefail

# Minimum release age for package managers: new releases are only installed after a few days,
# so compromised versions are usually found and removed before they reach us.
#
# Safe to run multiple times. A missing file is created, a missing setting is added to an existing
# file where that is safe (flat files), otherwise there is a warning. Nothing is ever removed:
# the files keep every spelling we ever wrote, older tool versions and Pareto Security look for them.

warn_policy() {
  printf '🚨 WARNING => %s\n' "$1" >&2
}

# Usage: create_policy <file> <content>. Returns 1 if the file already exists.
# A file that cannot be written is reported and makes the script fail at its end (the callers use
# `create_policy ... || ...`, where bash ignores `set -e` inside the function).
POLICY_FAILED=0
create_policy() {
  [[ ! -e "$1" ]] || return 1
  if mkdir -p "$(dirname "$1")" && printf '%s\n' "$2" > "$1"; then
    echo "Created $1"
  else
    warn_policy "Could not write $1"
    POLICY_FAILED=1
  fi
}

# For flat key=value / key: value files. Usage: ensure_setting <file> <key> <line to append if the key is missing>
ensure_setting() {
  if ! grep -Eq "^[[:space:]]*$2[[:space:]]*[=:]" "$1"; then
    # (a last line without a newline would swallow ours)
    [[ -z "$(tail -c 1 "$1")" ]] || echo >> "$1"
    printf '%s\n' "$3" >> "$1"
    echo "Added $2 to $1"
  fi
}

# For files with sections. Usage: require_setting <file> <setting>
require_setting() {
  # (an assignment, not a comment that mentions it)
  grep -Eq "^[[:space:]]*\"?$2\"?[[:space:]]*=" "$1" \
    || warn_policy "$1 exists without $2. Set the required release age policy manually."
}

echo "Installing package manager release age policies..."

# npm (min-release-age, days) + pnpm up to 10 (minimum-release-age, minutes)
npmrc="$HOME/.npmrc"
create_policy "$npmrc" "min-release-age=7
minimum-release-age=10080
save-exact=true" || {
  ensure_setting "$npmrc" "min-release-age" "min-release-age=7"
  ensure_setting "$npmrc" "minimum-release-age" "minimum-release-age=10080"
}

# pnpm global config. pnpm 11+ no longer reads these settings from ~/.npmrc and only knows the camelCase
# key, older versions the kebab-case one: keep both. pnpm reads ~/.config/pnpm, on macOS without
# XDG_CONFIG_HOME ~/Library/Preferences/pnpm instead.
pnpm_configs=("$HOME/.config/pnpm/config.yaml")
if [[ "$(uname)" == Darwin ]]; then
  pnpm_configs+=("$HOME/Library/Preferences/pnpm/config.yaml")
fi
if [[ -n "${XDG_CONFIG_HOME:-}" && "$XDG_CONFIG_HOME" != "$HOME/.config" ]]; then
  pnpm_configs+=("$XDG_CONFIG_HOME/pnpm/config.yaml")
fi
for pnpm_config in "${pnpm_configs[@]}"; do
  create_policy "$pnpm_config" "minimum-release-age: 10080
minimumReleaseAge: 10080" || {
    ensure_setting "$pnpm_config" "minimum-release-age" "minimum-release-age: 10080"
    ensure_setting "$pnpm_config" "minimumReleaseAge" "minimumReleaseAge: 10080"
  }
done

# Bun
bunfig="$HOME/.bunfig.toml"
create_policy "$bunfig" "[install]
minimumReleaseAge = 604800" || require_setting "$bunfig" "minimumReleaseAge"

# uv: the setting at the top is for uv add / sync / lock / tool, the one in [pip] only for `uv pip`
uv_config="${XDG_CONFIG_HOME:-$HOME/.config}/uv/uv.toml"
create_policy "$uv_config" "exclude-newer = \"7d\"

[pip]
exclude-newer = \"7d\"" || {
  # Top level = before the first [section]. Older versions of this script only wrote [pip].
  if ! awk '/^[[:space:]]*\[/ { exit } /^[[:space:]]*"?exclude-newer"?[[:space:]]*=/ { found = 1 } END { exit !found }' "$uv_config"; then
    uv_config_tmp=$(mktemp)
    { printf 'exclude-newer = "7d"\n\n'; cat "$uv_config"; } > "$uv_config_tmp"
    cat "$uv_config_tmp" > "$uv_config"
    rm -f "$uv_config_tmp"
    echo "Added exclude-newer (top level) to $uv_config"
  fi
  require_setting "$uv_config" "exclude-newer"
}

# pip reads ~/Library/Application Support/pip if that folder exists, otherwise ~/.config/pip
pip_configs=("$HOME/.config/pip/pip.conf")
if [[ -d "$HOME/Library/Application Support/pip" ]]; then
  pip_configs+=("$HOME/Library/Application Support/pip/pip.conf")
fi
for pip_config in "${pip_configs[@]}"; do
  create_policy "$pip_config" "[global]
uploaded-prior-to = P7D" || require_setting "$pip_config" "uploaded-prior-to"
done

# (return: also works when the script is sourced)
return "$POLICY_FAILED" 2>/dev/null || exit "$POLICY_FAILED"
