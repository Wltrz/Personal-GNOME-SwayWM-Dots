#!/usr/bin/env bash
# Part 2: add Sway next to GNOME and apply the rice. GNOME and GDM are kept.
# Usage: ./scripts/install-sway.sh [--dry-run] [--force] [--layout CODE]
#                                  [--scale N] [--fastfetch-shell]
#                                  [--framework] [--no-framework]
set -euo pipefail
# shellcheck source=scripts/lib.sh
. "$(dirname "$0")/lib.sh"

# Pinned downloads. SHA-256 of the files fetched while preparing this repo.
NF_VERSION="v3.5.1"
NF_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/$NF_VERSION/JetBrainsMono.tar.xz"
NF_SHA="04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf"
BIBATA_VERSION="v2.0.7"
BIBATA_URL="https://github.com/ful1e5/Bibata_Cursor/releases/download/$BIBATA_VERSION/Bibata-Modern-Classic.tar.xz"
BIBATA_SHA="7d3495864e5bbef02f5e77de760b2905903b63c71495a78ef6306d19a3b556d8"

PACKAGES=(
    sway sway-config-fedora sway-systemd swaybg swayidle waybar wofi alacritty dunst gtklock
    quickshell qt6-qtimageformats grim slurp brightnessctl wireplumber nm-connection-editor blueman
    fastfetch btop cava cmatrix xdg-desktop-portal-wlr lxqt-policykit
    xdg-user-dirs libnotify dconf curl tar xz fontconfig playerctl python3
)

LAYOUT=""
SCALE=""
FASTFETCH_SHELL=0
FRAMEWORK=yes   # this repo targets the Framework 13 Pro
while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --force) FORCE=1 ;;
        --layout) LAYOUT="${2:?--layout needs a value}"; shift ;;
        --scale) SCALE="${2:?--scale needs a value}"; shift ;;
        --fastfetch-shell) FASTFETCH_SHELL=1 ;;
        --framework) FRAMEWORK=yes ;;
        --no-framework) FRAMEWORK=no ;;
        -h|--help) sed -n '2,5p' "$0"; exit 0 ;;
        *) die "Unknown option: $1" ;;
    esac
    shift
done
[[ -z "$LAYOUT" || "$LAYOUT" =~ ^[A-Za-z_,]+$ ]] || die "--layout takes XKB codes such as us or de,us"
if [ -n "$SCALE" ]; then
    { [[ "$SCALE" =~ ^[0-9]+(\.[0-9]+)?$ ]] &&
      awk -v s="$SCALE" 'BEGIN { exit !(s >= 0.5 && s <= 4) }'; } ||
        die "--scale takes a number from 0.5 to 4, such as 1.6"
fi

require_user
fver="$(fedora_version)"
[ "$fver" -ge 44 ] || die "Package availability was only checked for Fedora 44 and 45 (you have $fver)."
log "Fedora $fver"
[ "$CONFIG_HOME" = "$HOME/.config" ] ||
    die "XDG_CONFIG_HOME is $CONFIG_HOME, but these configs use ~/.config. Unset it and rerun."

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# --- packages ----------------------------------------------------------------
if rpm -q sway-config-upstream >/dev/null 2>&1; then
    log "[admin] replacing sway-config-upstream with sway-config-fedora"
    run sudo dnf swap sway-config-upstream sway-config-fedora
    if [ "$DRY_RUN" != 1 ]; then
        mkdir -p "$STATE_DIR"
        : > "$STATE_DIR/sway.swapped-config"
    fi
fi
pkg_install sway "${PACKAGES[@]}"

# --- font and cursor (your home directory only, checksum verified) ----------
fetch() {
    local url="$1" sum="$2" out="$3"
    curl --fail --location --retry 3 --output "$out" "$url"
    printf '%s  %s\n' "$sum" "$out" | sha256sum --check --quiet ||
        die "Checksum mismatch for $url"
}

install_dir() {   # record a directory we created so uninstall can remove it
    [ "$DRY_RUN" = 1 ] && return 0
    mkdir -p "$STATE_DIR"
    grep -qxF -- "$1" "$STATE_DIR/sway.dirs" 2>/dev/null || printf '%s\n' "$1" >> "$STATE_DIR/sway.dirs"
}

font_dir="$DATA_HOME/fonts/swayrice-JetBrainsMonoNerd"
if [ -n "$(fc-list 'JetBrainsMono Nerd Font' 2>/dev/null || true)" ]; then
    log "JetBrainsMono Nerd Font is already installed."
elif [ "$DRY_RUN" = 1 ]; then
    echo "[dry-run] download $NF_URL into $font_dir"
else
    fetch "$NF_URL" "$NF_SHA" "$tmp/font.tar.xz"
    mkdir -p "$tmp/font"
    tar -xJf "$tmp/font.tar.xz" -C "$tmp/font" --wildcards 'JetBrainsMonoNerdFont-*.ttf'
    install_dir "$font_dir"
    mkdir -p "$font_dir"
    mv -f -- "$tmp/font/"*.ttf "$font_dir/"
    fc-cache -f "$font_dir"
fi

cursor_dir="$HOME/.icons/Bibata-Modern-Classic"
if [ -d "$cursor_dir" ] || [ -d /usr/share/icons/Bibata-Modern-Classic ] ||
   [ -d "$DATA_HOME/icons/Bibata-Modern-Classic" ]; then
    log "Bibata-Modern-Classic cursor is already installed."
elif [ "$DRY_RUN" = 1 ]; then
    echo "[dry-run] download $BIBATA_URL into $cursor_dir"
else
    fetch "$BIBATA_URL" "$BIBATA_SHA" "$tmp/cursor.tar.xz"
    mkdir -p "$tmp/cursor" "$HOME/.icons"
    tar -xJf "$tmp/cursor.tar.xz" -C "$tmp/cursor"
    install_dir "$cursor_dir"
    mv -- "$tmp/cursor/Bibata-Modern-Classic" "$cursor_dir"
fi

# --- configuration files -----------------------------------------------------
put() { install_file sway "$REPO_DIR/$1" "$2" "${3:-644}"; }

for f in alacritty/alacritty.toml btop/btop.conf btop/themes/monochrome.theme \
         cava/config dunst/dunstrc fastfetch/config.jsonc \
         waybar/config waybar/style.css wofi/config wofi/style.css \
         sway/config sway/autostart-monitors-snippet.conf \
         sway/sway-idle-lock-snippet.conf sway/gtk-theme-snippet.conf \
         gtklock/style.css; do
    put "$f" "$CONFIG_HOME/$f"
done

# GTK files are staged here; rice-theme swaps them in only while you use Sway.
for f in gtk-3.0/settings.ini gtk-3.0/gtk.css gtk-4.0/settings.ini gtk-4.0/gtk.css; do
    put "$f" "$CONFIG_HOME/sway/rice-gtk/$f"
done

while IFS= read -r -d '' f; do
    rel="${f#"$REPO_DIR"/}"
    put "$rel" "$CONFIG_HOME/$rel"
done < <(find "$REPO_DIR/quickshell/menus" -type f -print0 | sort -z)

put gtklock/config.ini "$CONFIG_HOME/gtklock/config.ini"

put midnight.jpg "$HOME/Pictures/Background/midnight.jpg"
put bin/rice-theme "$HOME/.local/bin/rice-theme" 755
put bin/rice-session "$HOME/.local/bin/rice-session" 755

sed "s|@HOME@|$HOME|g" "$REPO_DIR/autostart/swayrice-restore-gnome.desktop.in" > "$tmp/restore.desktop"
install_file sway "$tmp/restore.desktop" "$CONFIG_HOME/autostart/swayrice-restore-gnome.desktop"

# Blueman ships an autostart entry; keep its applet out of the GNOME session.
sys_blueman=/etc/xdg/autostart/blueman.desktop
if [ -f "$sys_blueman" ] && ! grep -qE '^(OnlyShowIn|NotShowIn)=' "$sys_blueman"; then
    user_blueman="$CONFIG_HOME/autostart/blueman.desktop"
    if [ -e "$user_blueman" ] && [ -z "$(manifest_row "$STATE_DIR/sway.manifest" "$user_blueman")" ]; then
        log "Keeping your own $user_blueman"
    else
        sed '/^\[Desktop Entry\]/a NotShowIn=GNOME;' "$sys_blueman" > "$tmp/blueman.desktop"
        install_file sway "$tmp/blueman.desktop" "$user_blueman"
    fi
fi

# --- Framework 13 Pro ----------------------------------------------------------
if [ "$FRAMEWORK" = yes ]; then
    is_framework13pro ||
        warn "This machine does not identify as a Framework 13 Pro. Applying its settings anyway (--no-framework skips them)."
    log "Installing the Framework 13 Pro additions."
    put sway/framework13pro.conf "$CONFIG_HOME/sway/hardware.conf"
    put bin/rice-lid "$HOME/.local/bin/rice-lid" 755
else
    for f in "$CONFIG_HOME/sway/hardware.conf" "$HOME/.local/bin/rice-lid"; do
        if [ -f "$f" ] && [ "$(manifest_row "$STATE_DIR/sway.manifest" "$f" | cut -f2)" = new ]; then
            if [ "$DRY_RUN" != 1 ]; then backup_copy "$f"; fi
            run rm -f -- "$f"
        fi
    done
fi

# --- machine-specific settings ------------------------------------------------
local_conf="$CONFIG_HOME/sway/local.conf"

# Write a new file: layout from --layout or localectl, scale from --scale.
new_local_conf() {
    local layout="$LAYOUT" variant="" scale="$SCALE" status options=""
    if [ -z "$layout" ]; then
        status="$(localectl status 2>/dev/null || true)"
        layout="$(printf '%s\n' "$status" | sed -n 's/^ *X11 Layout: *//p')"
        variant="$(printf '%s\n' "$status" | sed -n 's/^ *X11 Variant: *//p')"
        options="$(printf '%s\n' "$status" | sed -n 's/^ *X11 Options: *//p')"
    fi
    case "$layout" in
        ''|'(unset)'|'n/a') warn "No keyboard layout detected; using us. Change with --layout."; layout=us ;;
    esac
    case "$options" in '(unset)'|'n/a') options="" ;; esac
    if [[ "$layout" == *,* && "$options" != *grp:* ]]; then
        options="${options:+$options,}grp:alt_shift_toggle"
    fi
    if [ -z "$scale" ] && [ "$FRAMEWORK" = yes ]; then scale=1.6; fi
    echo "# Settings for this machine. install-sway.sh creates this file if missing;"
    echo "# --layout and --scale change only those lines."
    echo "input type:keyboard {"
    echo "    xkb_layout \"$layout\""
    if [ -n "$variant" ] && [ "$variant" != "(unset)" ]; then
        echo "    xkb_variant \"$variant\""
    fi
    if [ -n "$options" ]; then echo "    xkb_options \"$options\""; fi
    echo "}"
    echo
    echo "# Without a scale, Sway draws at 1x. Output name: swaymsg -t get_outputs"
    if [ -n "$scale" ]; then echo "output eDP-1 scale $scale"; else echo "# output eDP-1 scale 2"; fi
}

# Change only what was passed on the command line; keep every other line.
edited_local_conf() {
    local out="$1"
    cp -- "$local_conf" "$out"
    if [ -n "$SCALE" ]; then
        if grep -q '^output eDP-1 scale ' "$out"; then
            sed -i "s/^output eDP-1 scale .*/output eDP-1 scale $SCALE/" "$out"
        else
            printf '\noutput eDP-1 scale %s\n' "$SCALE" >> "$out"
        fi
    fi
    if [ -n "$LAYOUT" ]; then
        if grep -q '^ *xkb_layout ' "$out"; then
            sed -i -e '/^ *xkb_variant /d' \
                   -e "s/^\( *\)xkb_layout .*/\1xkb_layout \"$LAYOUT\"/" "$out"
        else
            printf '\ninput type:keyboard {\n    xkb_layout "%s"\n}\n' "$LAYOUT" >> "$out"
        fi
    fi
    if [[ "$LAYOUT" == *,* ]] && ! grep -q '^ *xkb_options .*grp:' "$out"; then
        if grep -q '^ *xkb_options ' "$out"; then
            sed -i 's/^\( *xkb_options \)"\(.*\)"/\1"\2,grp:alt_shift_toggle"/' "$out"
        else
            sed -i '/^ *xkb_layout /a\    xkb_options "grp:alt_shift_toggle"' "$out"
        fi
    fi
}

if [ ! -e "$local_conf" ]; then
    new_local_conf > "$tmp/local.conf"
    install_file sway "$tmp/local.conf" "$local_conf"
elif [ -n "$LAYOUT$SCALE" ]; then
    edited_local_conf "$tmp/local.conf"
    if [ "$DRY_RUN" != 1 ]; then backup_copy "$local_conf"; fi
    force_was="$FORCE"; FORCE=1
    install_file sway "$tmp/local.conf" "$local_conf"
    FORCE="$force_was"
fi

# First login: tell the wallpaper script which image to show.
wall_state="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell-menus/wallpaper"
if [ ! -e "$wall_state" ] && [ "$DRY_RUN" != 1 ]; then
    mkdir -p "$(dirname "$wall_state")"
    printf '%s\n' "$HOME/Pictures/Background/midnight.jpg" > "$wall_state"
fi

if [ "$FASTFETCH_SHELL" = 1 ]; then
    begin='# >>> swayrice fastfetch >>>'
    if grep -qxF "$begin" "$HOME/.bashrc" 2>/dev/null; then
        log "fastfetch block already in ~/.bashrc"
    elif [ "$DRY_RUN" = 1 ]; then
        echo "[dry-run] append fastfetch block to ~/.bashrc"
    else
        if [ -f "$HOME/.bashrc" ]; then
            # -L copies the contents even when .bashrc is a symlink
            mkdir -p "$STATE_DIR/backups/$STAMP$HOME"
            cp -L --preserve=mode -- "$HOME/.bashrc" "$STATE_DIR/backups/$STAMP$HOME/.bashrc"
        fi
        # start on a new line without adding a blank one that uninstall would leave
        last_byte="$(tail -c1 "$HOME/.bashrc" 2>/dev/null || true)"
        {
            if [ -n "$last_byte" ]; then echo; fi
            printf '%s\n' "$begin"
            cat "$REPO_DIR/shell/bashrc-fastfetch-snippet.sh"
            printf '%s\n' '# <<< swayrice fastfetch <<<'
        } >> "$HOME/.bashrc"
    fi
fi

# --- validate ------------------------------------------------------------------
if [ "$DRY_RUN" != 1 ]; then
    command -v qs >/dev/null || warn "Command 'qs' not found; the power menu and wallpaper picker need it."
    [ -e /usr/share/wayland-sessions/sway.desktop ] ||
        warn "sway.desktop is missing, so GDM will not list Sway."
    [ -e /etc/sway/config.d/10-systemd-session.conf ] ||
        warn "10-systemd-session.conf is missing; screen sharing and portals may not work in Sway."
    # sway -C can exit 0 despite errors, so read its output instead.
    report="$(WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 \
              sway -C -c "$CONFIG_HOME/sway/config" 2>&1 || true)"
    if printf '%s\n' "$report" | grep -E 'Error on line|Error\(s\) loading'; then
        warn "Sway reported config errors (above). Fix them before logging in to Sway."
    else
        log "Sway config check printed no config errors."
    fi
fi

log "Done. Reboot, then choose Sway from the gear menu on the login screen."
