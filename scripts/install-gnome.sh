#!/usr/bin/env bash
# Part 1: GNOME rice (Dash to Dock + Liquid Glass) on Fedora Workstation.
# Usage: ./scripts/install-gnome.sh [--dry-run] [--force] [--no-liquid-glass] [--yes]
#        [--small-text] [--framework] [--no-framework]
set -euo pipefail
# shellcheck source=scripts/lib.sh
. "$(dirname "$0")/lib.sh"

# Liquid Glass is third-party code. It is pinned to the commit that was inspected.
LG_REPO="https://github.com/ryohsuke1231/liquid-glass.git"
LG_COMMIT="${LG_COMMIT:-d3eb4d12be539ba53f2b050d8732262c7fc53b96}"
LG_UUID="liquid-glass@thinkingcoding1231.gmail.com"
DTD_UUID="dash-to-dock@micxgx.gmail.com"

LIQUID=1
ASSUME_YES=0
SMALL_TEXT=0
FRAMEWORK=yes   # this repo targets the Framework 13 Pro
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        --force) FORCE=1 ;;
        --no-liquid-glass) LIQUID=0 ;;
        --yes) ASSUME_YES=1 ;;
        --small-text) SMALL_TEXT=1 ;;
        --framework) FRAMEWORK=yes ;;
        --no-framework) FRAMEWORK=no ;;
        -h|--help) sed -n '2,4p' "$0"; exit 0 ;;
        *) die "Unknown option: $arg" ;;
    esac
done

require_user
fver="$(fedora_version)"
case "${XDG_CURRENT_DESKTOP:-}" in
    *sway*) die "Run this from GNOME. The Sway session's settings would undo these." ;;
esac
require_session_bus
command -v gnome-shell >/dev/null || die "GNOME Shell not found. Install Fedora Workstation (GNOME) first."
gver="$(gnome-shell --version | grep -oE '[0-9]+' | head -n1)"
log "Fedora $fver, GNOME Shell $gver"
if [ "$gver" -lt 46 ] || [ "$gver" -gt 51 ]; then
    die "Liquid Glass and this profile cover GNOME 46-51; you have $gver. Nothing was changed."
fi

LG_MARK="$DATA_HOME/gnome-shell/extensions/$LG_UUID/.swayrice-commit"
if [ "$LIQUID" = 1 ] && [ "$ASSUME_YES" != 1 ] && [ "$DRY_RUN" != 1 ] &&
   [ "$(cat "$LG_MARK" 2>/dev/null || true)" != "$LG_COMMIT" ]; then
    cat <<'MSG'

Liquid Glass is a third-party GNOME Shell extension that is not reviewed on
extensions.gnome.org. Extensions run inside GNOME Shell with your user's access.
MSG
    reply=""
    read -r -p "Install it? [y/N] " reply || true
    [ "$reply" = y ] || [ "$reply" = Y ] || LIQUID=0
fi

# The Extensions app and gnome-extensions command are part of gnome-shell.
pkg_install gnome gnome-shell-extension-dash-to-dock git dconf python3

# If the Sway look is still applied, put GNOME's values back before recording them.
if [ "$DRY_RUN" != 1 ]; then bash "$REPO_DIR/bin/rice-theme" gnome; fi

# --- Liquid Glass -----------------------------------------------------------
install_liquid_glass() {
    local src="$DATA_HOME/swayrice/src/liquid-glass"
    local dest="$DATA_HOME/gnome-shell/extensions/$LG_UUID"
    local saved="$STATE_DIR/original/gnome-liquid-glass"
    if [ -f "$dest/.swayrice-commit" ] && [ "$(cat "$dest/.swayrice-commit")" = "$LG_COMMIT" ]; then
        log "Liquid Glass $LG_COMMIT is already installed."
        return 0
    fi
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] clone %s at %s into %s\n' "$LG_REPO" "$LG_COMMIT" "$dest"
        return 0
    fi
    if [ -d "$src/.git" ]; then
        git -C "$src" fetch --quiet origin
    else
        mkdir -p "$(dirname "$src")"
        git clone --quiet "$LG_REPO" "$src"
    fi
    git -C "$src" checkout --quiet --detach "$LG_COMMIT"
    # Check the new copy before touching the installed one.
    python3 - "$src/$LG_UUID/metadata.json" "$gver" <<'PY' ||
import json, sys
sys.exit(0 if sys.argv[2] in json.load(open(sys.argv[1]))["shell-version"] else 1)
PY
        die "Liquid Glass at $LG_COMMIT is missing or does not list GNOME $gver."
    if [ -d "$dest" ]; then
        if [ -f "$dest/.swayrice-commit" ]; then
            rm -rf -- "$dest"
        else
            if [ -e "$saved" ]; then saved="$STATE_DIR/backups/$STAMP-liquid-glass"; fi
            mkdir -p "$(dirname "$saved")"
            mv -- "$dest" "$saved"
            log "Moved your existing Liquid Glass copy to $saved"
        fi
    fi
    mkdir -p "$(dirname "$dest")"
    cp -a -- "$src/$LG_UUID" "$dest"
    printf '%s\n' "$LG_COMMIT" > "$dest/.swayrice-commit"
}

# --- enable extensions (takes effect at the next login) ---------------------
enable_extension() {
    local uuid="$1" enabled disabled
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] enable extension %s\n' "$uuid"
        return 0
    fi
    mkdir -p "$STATE_DIR"
    enabled="$(gsettings get org.gnome.shell enabled-extensions)"
    disabled="$(gsettings get org.gnome.shell disabled-extensions)"
    if [ "$FORCE" != 1 ] && grep -qxF -- "$uuid" "$STATE_DIR/gnome.extensions" 2>/dev/null &&
       { [[ "$enabled" != *"'$uuid'"* ]] || [[ "$disabled" == *"'$uuid'"* ]]; }; then
        warn "You turned off $uuid; leaving it off (use --force to enable it)."
        return 0
    fi
    case "$enabled" in
        *"'$uuid'"*) ;;
        *)
            # remember if the list was still Fedora's default, so uninstall can reset it
            if [ ! -e "$STATE_DIR/gnome.extensions" ] &&
               [ -z "$(dconf read /org/gnome/shell/enabled-extensions)" ]; then
                : > "$STATE_DIR/gnome.enabled-was-default"
            fi
            dconf write /org/gnome/shell/enabled-extensions "$(list_edit "$enabled" add "$uuid")"
            grep -qxF -- "$uuid" "$STATE_DIR/gnome.extensions" 2>/dev/null ||
                printf '%s\n' "$uuid" >> "$STATE_DIR/gnome.extensions"
            ;;
    esac
    case "$disabled" in
        *"'$uuid'"*)
            dconf write /org/gnome/shell/disabled-extensions "$(list_edit "$disabled" remove "$uuid")"
            printf '%s\n' "$uuid" >> "$STATE_DIR/gnome.undisabled"
            ;;
    esac
}

if [ "$LIQUID" = 1 ]; then install_liquid_glass; fi

install_file gnome "$REPO_DIR/midnight.jpg" "$DATA_HOME/backgrounds/swayrice/midnight.jpg"

settings=("$REPO_DIR/gnome/rice.settings")
if [ "$FRAMEWORK" = yes ]; then
    is_framework13pro ||
        warn "This machine does not identify as a Framework 13 Pro. Applying its settings anyway (--no-framework skips them)."
    log "Adding the Framework 13 Pro settings."
    settings+=("$REPO_DIR/gnome/framework13pro.settings")
fi
if [ "$SMALL_TEXT" = 1 ]; then
    settings+=("$REPO_DIR/gnome/framework13pro-small-text.settings")
fi

for file in "${settings[@]}"; do
    # "|| [ -n ... ]" keeps a last line that has no newline.
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ''|'#'*) continue ;; /*=*) ;; *) die "Bad line in $file: $line" ;; esac
        key="${line%%=*}"
        value="${line#*=}"
        value="${value//@DATA_HOME@/$DATA_HOME}"
        case "$key" in
            /org/gnome/shell/extensions/liquid-glass/*) [ "$LIQUID" = 1 ] || continue ;;
        esac
        dconf_set gnome "$key" "$value"
    done < "$file"
done

dconf_set gnome /org/gnome/shell/disable-user-extensions false
enable_extension "$DTD_UUID"
if [ "$LIQUID" = 1 ]; then enable_extension "$LG_UUID"; fi

log "Done. Log out and log back in to GNOME so the extensions load."
log "Then check:  gnome-extensions info $DTD_UUID"
if [ "$LIQUID" = 1 ]; then log "        and:  gnome-extensions info $LG_UUID"; fi
