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
  # (the key may be quoted in YAML. There only a key at the top level counts: the same key further in,
  # e.g. below globalPackagesConfig, is a different setting)
  local indent='[[:space:]]*'
  if [[ "$1" == *.yaml ]]; then
    indent=''
    # A YAML whose top level is indented is valid, but our unindented line would break it
    if grep -Ev '^[[:space:]]*(#|$)' "$1" | head -n 1 | grep -Eq '^[[:space:]]+[^[:space:]{]'; then
      grep -Eq "^[[:space:]]+[\"']?$2[\"']?[[:space:]]*:" "$1" || warn_policy "$1 is indented at its top level, check that it has: $3"
      return
    fi
  fi
  if ! grep -Eq "^$indent[\"']?$2[\"']?[[:space:]]*[=:]" "$1"; then
    # YAML written as { ... } cannot take another line
    if [[ "$1" == *.yaml ]] && grep -Eq '^[[:space:]]*\{' "$1"; then
      warn_policy "$1 is written in one { ... } block, add yourself: $3"
      return
    fi
    # After a document end (...) or in a second document (---) our line would not belong to the config
    if [[ "$1" == *.yaml ]] && { grep -Eq '^\.\.\.([[:space:]]|$)' "$1" || tail -n +2 "$1" | grep -Eq '^---([[:space:]]|$)'; }; then
      warn_policy "$1 has YAML document markers, add yourself: $3"
      return
    fi
    # (a last line without a newline would swallow ours)
    if { [[ -z "$(tail -c 1 "$1")" ]] || echo >> "$1"; } 2>/dev/null && printf '%s\n' "$3" >> "$1"; then
      echo "Added $2 to $1"
    else
      warn_policy "Could not write $1, add yourself: $3"
      POLICY_FAILED=1
    fi
  fi
}

# For files with sections. Usage: require_setting <file> <setting> [section]
# With a section the setting must be in that one: the same setting in another section does something else.
require_setting() {
  # (an assignment, not a comment that mentions it)
  if [[ -n "${3:-}" ]]; then
    # ("top": before the first [section])
    awk -v section="[$3]" -v key="$2" '
      BEGIN { current = "[top]" }
      /^[[:space:]]*\[/ { gsub(/[[:space:]]/, ""); current = $0; next }
      current == section && $0 ~ "^[[:space:]]*[\"\047]?" key "[\"\047]?[[:space:]]*=" { found = 1 }
      END { exit !found }' "$1" \
      || warn_policy "$1 exists without $2 $([[ "$3" == top ]] && echo "at the top level (before the first [section])" || echo "in [$3]"). Set the required release age policy manually."
  else
    grep -Eq "^[[:space:]]*\"?$2\"?[[:space:]]*=" "$1" \
      || warn_policy "$1 exists without $2. Set the required release age policy manually."
  fi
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
# (PNPM_CONFIG_HOME: pnpm reads config.yaml straight from that folder)
if [[ -n "${PNPM_CONFIG_HOME:-}" ]]; then
  pnpm_configs+=("$PNPM_CONFIG_HOME/config.yaml")
fi
for pnpm_config in "${pnpm_configs[@]}"; do
  create_policy "$pnpm_config" "minimum-release-age: 10080
minimumReleaseAge: 10080" || {
    ensure_setting "$pnpm_config" "minimum-release-age" "minimum-release-age: 10080"
    ensure_setting "$pnpm_config" "minimumReleaseAge" "minimumReleaseAge: 10080"
  }
done

# Bun
# (with XDG_CONFIG_HOME set Bun reads the file from there instead)
bunfigs=("$HOME/.bunfig.toml")
if [[ "${XDG_CONFIG_HOME:-}" == /* ]]; then
  bunfigs+=("$XDG_CONFIG_HOME/.bunfig.toml")
fi
for bunfig in "${bunfigs[@]}"; do
  create_policy "$bunfig" "[install]
minimumReleaseAge = 604800" || require_setting "$bunfig" "minimumReleaseAge" "install"
done

# uv: the setting at the top is for uv add / sync / lock / tool, the one in [pip] only for `uv pip`
uv_config="${XDG_CONFIG_HOME:-$HOME/.config}/uv/uv.toml"
create_policy "$uv_config" "exclude-newer = \"7d\"

[pip]
exclude-newer = \"7d\"" || {
  # Top level = before the first [section]. Older versions of this script only wrote [pip].
  if ! awk '/^[[:space:]]*\[/ { exit } /^[[:space:]]*["\047]?exclude-newer["\047]?[[:space:]]*=/ { found = 1 } END { exit !found }' "$uv_config"; then
    uv_config_tmp=$(mktemp)
    { printf 'exclude-newer = "7d"\n\n'; cat "$uv_config"; } > "$uv_config_tmp"
    if cat "$uv_config_tmp" > "$uv_config"; then
      echo "Added exclude-newer (top level) to $uv_config"
      rm -f "$uv_config_tmp"
    else
      # (a write that fails halfway leaves the file cut off: the complete new content stays in the copy)
      warn_policy "Could not write $uv_config, its new content is in $uv_config_tmp"
      POLICY_FAILED=1
    fi
  fi
  require_setting "$uv_config" "exclude-newer" "top"
}
# (UV_CONFIG_FILE: uv then reads only that file. It is yours, so it is only checked.)
if [[ -n "${UV_CONFIG_FILE:-}" && -f "$UV_CONFIG_FILE" && "$UV_CONFIG_FILE" != "$uv_config" ]]; then
  require_setting "$UV_CONFIG_FILE" "exclude-newer" "top"
fi

# pip reads ~/Library/Application Support/pip if that folder exists, otherwise ~/.config/pip
pip_configs=("$HOME/.config/pip/pip.conf")
if [[ -d "$HOME/Library/Application Support/pip" ]]; then
  pip_configs+=("$HOME/Library/Application Support/pip/pip.conf")
fi
# (newer pip versions: $XDG_DATA_HOME/pip, if it is set and that folder exists)
if [[ -n "${XDG_DATA_HOME:-}" && -d "$XDG_DATA_HOME/pip" ]]; then
  pip_configs+=("$XDG_DATA_HOME/pip/pip.conf")
fi
for pip_config in "${pip_configs[@]}"; do
  create_policy "$pip_config" "[global]
uploaded-prior-to = P7D" || require_setting "$pip_config" "uploaded-prior-to" "global"
done
# (PIP_CONFIG_FILE: pip then reads that file last and it wins. It is yours, so it is only checked.)
if [[ -n "${PIP_CONFIG_FILE:-}" && -f "$PIP_CONFIG_FILE" ]]; then
  require_setting "$PIP_CONFIG_FILE" "uploaded-prior-to" "global"
fi

# Editors: automatic updates of extensions wait 7 days too (Pareto Security: "Editor extensions delay new
# releases", at least 48 hours). Only for the editors that are there. Their settings.json may have comments,
# so the setting is added as text at the start of the object and nothing else in the file changes.
# (grep and awk only: nothing here needs more than a base system has)
# Usage: ensure_editor_setting <settings.json> <key> <hours>
ensure_editor_setting() {
  local key_pattern="\"${2//./\\.}\"[[:space:]]*:" tmp
  if [[ ! -e "$1" ]]; then
    create_policy "$1" "{
    \"$2\": $3
}" || true
    return
  fi
  # Set already, or automatic updates are off altogether. Not what is in a // comment (also one behind a setting).
  if sed -E 's#(^|[[:space:]])//.*$##' "$1" | grep -Eq "$key_pattern|\"extensions\\.autoUpdate\"[[:space:]]*:[[:space:]]*false"; then
    return
  fi
  # Block comments are too much for a text edit (a "{" or the key may be inside one): left alone
  if grep -q '/\*' "$1"; then
    warn_policy "$1 has /* */ comments, add it yourself if it is missing: \"$2\": $3"
    return
  fi
  tmp=$(mktemp)
  if [[ "$(tr -d '[:space:]' < "$1")" == "" || "$(tr -d '[:space:]' < "$1")" == "{}" ]]; then
    printf '{\n    "%s": %s\n}\n' "$2" "$3" > "$tmp"
  elif ! awk -v key="$2" -v value="$3" '
      !done && /^[[:space:]]*\{/ { sub(/\{/, "{\n    \"" key "\": " value ","); done = 1 }
      { print }
      END { exit done ? 0 : 3 }' "$1" > "$tmp"; then
    rm -f "$tmp"
    warn_policy "$1 has an unexpected form, add it yourself: \"$2\": $3"
    return
  fi
  # (written into the file itself: a link to your own dotfiles stays a link. With a copy of the old
  # content, which is put back if the write stops halfway.)
  if ! cp "$1" "$tmp.orig"; then
    warn_policy "Could not write $1"
    POLICY_FAILED=1
  elif cat "$tmp" > "$1"; then
    echo "Added $2 to $1"
  else
    cat "$tmp.orig" > "$1" || true
    warn_policy "Could not write $1"
    POLICY_FAILED=1
  fi
  rm -f "$tmp" "$tmp.orig"
}
# (their settings: ~/Library/Application Support/<name> on macOS, ~/.config/<name> on Linux)
editor_config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
if [[ "$(uname)" == Darwin ]]; then
  editor_config_home="$HOME/Library/Application Support"
fi
while IFS='|' read -r editor_app editor_command editor_dir editor_key; do
  if [[ -d "/Applications/$editor_app.app" || -d "$editor_config_home/$editor_dir" ]] || command -v "$editor_command" >/dev/null 2>&1; then
    ensure_editor_setting "$editor_config_home/$editor_dir/User/settings.json" "$editor_key" 168
  fi
done <<'EDITORS'
Visual Studio Code|code|Code|extensions.autoUpdateDelay
Visual Studio Code - Insiders|code-insiders|Code - Insiders|extensions.autoUpdateDelay
VSCodium|codium|VSCodium|extensions.autoUpdateDelay
Cursor|cursor|Cursor|extensions.installCooldownHours
EDITORS

# (return: also works when the script is sourced)
return "$POLICY_FAILED" 2>/dev/null || exit "$POLICY_FAILED"
