#!/usr/bin/env bash
# Undo what the install scripts did. Run it from GNOME.
# Usage: ./scripts/uninstall.sh sway|gnome|all [--remove-packages] [--dry-run]
set -euo pipefail
# shellcheck source=scripts/lib.sh
. "$(dirname "$0")/lib.sh"

TARGET=""
REMOVE_PACKAGES=0
for arg in "$@"; do
    case "$arg" in
        sway|gnome|all) TARGET="$arg" ;;
        --remove-packages) REMOVE_PACKAGES=1 ;;
        --dry-run) DRY_RUN=1 ;;
        -h|--help) sed -n '2,3p' "$0"; exit 0 ;;
        *) die "Unknown option: $arg" ;;
    esac
done
[ -n "$TARGET" ] || die "Say what to remove: sway, gnome or all."
require_user
case "${XDG_CURRENT_DESKTOP:-}" in
    *sway*) die "Log out of Sway and run this from GNOME." ;;
esac
require_session_bus

remove_packages() {
    local f="$STATE_DIR/$1.packages"
    [ -s "$f" ] || { log "No packages were recorded for $1."; return 0; }
    if [ "$REMOVE_PACKAGES" != 1 ]; then
        log "Packages added for $1 are still installed (--remove-packages removes them):"
        tr '\n' ' ' < "$f"; echo
        return 0
    fi
    local pkgs=() p
    while IFS= read -r p; do
        case "$p" in
            # base tools other software relies on: never removed here
            curl|dconf|fontconfig|git|libnotify|python3|tar|wireplumber|xz) continue ;;
        esac
        pkgs+=("$p")
    done < "$f"
    if [ "${#pkgs[@]}" -eq 0 ]; then return 0; fi
    log "[admin] sudo dnf remove ${pkgs[*]}"
    warn "Read dnf's list before answering y."
    if ! run sudo dnf remove "${pkgs[@]}"; then
        warn "Packages were left installed."
        return 0
    fi
    if [ "$DRY_RUN" != 1 ]; then rm -f "$f"; fi
}

undo_sway() {
    local theme="$REPO_DIR/bin/rice-theme" d
    run bash "$theme" gnome
    restore_files sway
    local wall="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell-menus/wallpaper"
    if [ "$(cat "$wall" 2>/dev/null || true)" = "$HOME/Pictures/Background/midnight.jpg" ]; then
        run rm -f -- "$wall"
    fi
    if [ -f "$STATE_DIR/sway.dirs" ]; then
        while IFS= read -r d; do
            case "$d" in
                "$HOME"/?*) run rm -rf -- "$d" ;;
                *) warn "Not removing unexpected path: $d" ;;
            esac
        done < "$STATE_DIR/sway.dirs"
        [ "$DRY_RUN" = 1 ] || rm -f "$STATE_DIR/sway.dirs"
    fi
    if grep -qxF '# >>> swayrice fastfetch >>>' "$HOME/.bashrc" 2>/dev/null; then
        # Delete only when the closing marker follows; otherwise sed would run to the end.
        if awk '$0 == "# >>> swayrice fastfetch >>>" { open = 1 }
                open && $0 == "# <<< swayrice fastfetch <<<" { found = 1 }
                END { exit !found }' "$HOME/.bashrc"; then
            if [ "$DRY_RUN" != 1 ]; then
                mkdir -p "$STATE_DIR/backups/$STAMP$HOME"
                cp -L --preserve=mode -- "$HOME/.bashrc" "$STATE_DIR/backups/$STAMP$HOME/.bashrc"
            fi
            run sed -i --follow-symlinks \
                '/^# >>> swayrice fastfetch >>>$/,/^# <<< swayrice fastfetch <<<$/d' "$HOME/.bashrc"
        else
            warn "Closing fastfetch marker not found in ~/.bashrc; edit that block by hand."
        fi
    fi
    if [ -f "$STATE_DIR/sway.swapped-config" ]; then
        if [ "$REMOVE_PACKAGES" != 1 ]; then
            log "To restore the upstream Sway config: sudo dnf swap sway-config-fedora sway-config-upstream"
        elif run sudo dnf swap sway-config-fedora sway-config-upstream; then
            [ "$DRY_RUN" = 1 ] || rm -f "$STATE_DIR/sway.swapped-config"
        else
            warn "The Sway config package was not swapped back."
        fi
    fi
    remove_packages sway
}

undo_gnome() {
    local key uuid cur ext saved
    run bash "$REPO_DIR/bin/rice-theme" gnome
    restore_dconf gnome
    if [ -f "$STATE_DIR/gnome.extensions" ]; then
        while IFS= read -r uuid; do
            cur="$(gsettings get org.gnome.shell enabled-extensions)"
            run dconf write /org/gnome/shell/enabled-extensions "$(list_edit "$cur" remove "$uuid")"
        done < "$STATE_DIR/gnome.extensions"
        [ "$DRY_RUN" = 1 ] || rm -f "$STATE_DIR/gnome.extensions"
    fi
    if [ -f "$STATE_DIR/gnome.enabled-was-default" ] && [ "$DRY_RUN" != 1 ]; then
        key=/org/gnome/shell/enabled-extensions
        cur="$(gsettings get org.gnome.shell enabled-extensions)"
        dconf reset "$key"
        # keep your own additions: only stay reset if nothing else differs
        if [ "$(gsettings get org.gnome.shell enabled-extensions)" != "$cur" ]; then
            dconf write "$key" "$cur"
        fi
        rm -f "$STATE_DIR/gnome.enabled-was-default"
    fi
    if [ -f "$STATE_DIR/gnome.undisabled" ]; then
        key=/org/gnome/shell/disabled-extensions
        while IFS= read -r uuid; do
            cur="$(gsettings get org.gnome.shell disabled-extensions)"
            run dconf write "$key" "$(list_edit "$cur" add "$uuid")"
        done < "$STATE_DIR/gnome.undisabled"
        [ "$DRY_RUN" = 1 ] || rm -f "$STATE_DIR/gnome.undisabled"
    fi
    ext="$DATA_HOME/gnome-shell/extensions/liquid-glass@thinkingcoding1231.gmail.com"
    saved="$STATE_DIR/original/gnome-liquid-glass"
    if [ -f "$ext/.swayrice-commit" ]; then
        run rm -rf -- "$ext"
        run rm -rf -- "$DATA_HOME/swayrice/src/liquid-glass"
        if [ -d "$saved" ]; then run mv -- "$saved" "$ext"; fi
    fi
    restore_files gnome
    remove_packages gnome
}

case "$TARGET" in
    sway) undo_sway ;;
    gnome) undo_gnome ;;
    all) undo_sway; undo_gnome ;;
esac
log "Done. Log out and back in. Saved copies are under $STATE_DIR/backups."
