# shellcheck shell=bash
# Shared helpers for the rice scripts. Sourced by them; do not run directly.
# shellcheck disable=SC2034  # variables are used by the scripts that source this file
#
# Everything a script changes is recorded under $STATE_DIR so uninstall.sh can
# put it back:
#   <profile>.manifest   files written (path, existed/new, checksum)
#   original/<profile>/  copies of files that existed before the first install
#   <profile>.dconf      settings changed (key, old value, new value)
#   <profile>.packages   packages that were not installed before
#   backups/<time>/      copies of files you edited, saved before replacing them

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/swayrice"
STAMP="$(date +%Y%m%d-%H%M%S)"
DRY_RUN="${DRY_RUN:-0}"
FORCE="${FORCE:-0}"
DMI_DIR=/sys/class/dmi/id

log()  { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# run CMD...: execute, or only print it with --dry-run
run() {
    if [ "$DRY_RUN" = 1 ]; then printf '[dry-run] %s\n' "$*"; else "$@"; fi
}

require_user() {
    [ "$(id -u)" -ne 0 ] ||
        die "Run this as your normal user, not with sudo. It calls sudo itself when needed."
}

# Prints the Fedora release number; stops on anything else.
fedora_version() {
    local id
    id="$(. /etc/os-release && printf '%s' "$ID")"
    [ "$id" = fedora ] || die "These scripts are written for Fedora (found: $id)."
    [ ! -e /run/ostree-booted ] ||
        die "Atomic/image-based Fedora is not supported (these scripts use dnf)."
    (. /etc/os-release && printf '%s' "$VERSION_ID")
}

is_framework() {
    [ "$(cat "$DMI_DIR/sys_vendor" 2>/dev/null)" = Framework ]
}

# Product names seen in Framework's own tools: "Laptop 13 Pro (...)", "Laptop Pro".
is_framework13pro() {
    is_framework || return 1
    case "$(cat "$DMI_DIR/product_name" 2>/dev/null)" in
        *"13 Pro"*|*"Laptop Pro"*) return 0 ;;
    esac
    return 1
}

# Writing GNOME settings needs your login's D-Bus session.
require_session_bus() {
    [ "$DRY_RUN" = 1 ] || [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] ||
        [ -S "${XDG_RUNTIME_DIR:-/nonexistent}/bus" ] ||
        die "No desktop session bus found. Run this from a terminal inside GNOME."
}

# Never fails: an unreadable file or dangling link gives an empty checksum.
sha() { sha256sum -- "$1" 2>/dev/null | awk '{print $1}' || true; }

# manifest_put FILE KEY COL2 COL3: insert or replace one tab-separated row
manifest_put() {
    mkdir -p "$(dirname "$1")"
    touch "$1"
    awk -F'\t' -v k="$2" '$1 != k' "$1" > "$1.tmp"
    printf '%s\t%s\t%s\n' "$2" "$3" "$4" >> "$1.tmp"
    mv "$1.tmp" "$1"
}

manifest_row() {
    [ -f "$1" ] || return 0
    awk -F'\t' -v k="$2" '$1 == k' "$1"
}

backup_copy() {
    local to="$STATE_DIR/backups/$STAMP$1"
    mkdir -p "$(dirname "$to")"
    cp -P --preserve=mode -- "$1" "$to"
}

# pkg_install PROFILE PKG...: install only what is missing and remember it
pkg_install() {
    local profile="$1" p
    shift
    local missing=()
    for p in "$@"; do
        rpm -q "$p" >/dev/null 2>&1 || missing+=("$p")
    done
    if [ "${#missing[@]}" -eq 0 ]; then
        log "All required packages are already installed."
        return 0
    fi
    log "[admin] sudo dnf install ${missing[*]}"
    run sudo dnf install "${missing[@]}"
    [ "$DRY_RUN" = 1 ] && return 0
    mkdir -p "$STATE_DIR"
    printf '%s\n' "${missing[@]}" >> "$STATE_DIR/$profile.packages"
    sort -u -o "$STATE_DIR/$profile.packages" "$STATE_DIR/$profile.packages"
}

# install_file PROFILE SRC DEST [MODE]
# - backs up a file that already exists (first time only)
# - keeps a file you edited after installing, unless --force
# - replaces symlinks instead of writing through them
install_file() {
    local profile="$1" src="$2" dest="$3" mode="${4:-644}"
    local mf="$STATE_DIR/$profile.manifest" orig="$STATE_DIR/original/$profile$dest"
    local row flag="" prev="" new cur=""
    [ -f "$src" ] || die "Missing source file: $src"
    # A destination linked to the source itself (dotfile symlinks) is left alone:
    # removing it would delete the file in your repo.
    if [ "$src" -ef "$dest" ]; then
        log "Already linked to this repo: $dest"
        return 0
    fi
    if [ -d "$dest" ] && [ ! -L "$dest" ]; then
        die "$dest is a folder, but a file belongs there. Move it away and rerun."
    fi
    new="$(sha "$src")"
    row="$(manifest_row "$mf" "$dest")"
    if [ -n "$row" ]; then
        flag="$(printf '%s' "$row" | cut -f2)"
        prev="$(printf '%s' "$row" | cut -f3)"
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        cur="$(sha "$dest")"
        if [ -n "$row" ] && [ "$cur" != "$prev" ] && [ "$cur" != "$new" ] && [ "$FORCE" != 1 ]; then
            warn "Kept your edited $dest (use --force to replace it)."
            return 0
        fi
    fi
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] write %s\n' "$dest"
        return 0
    fi
    if [ -z "$row" ]; then
        if [ -e "$dest" ] || [ -L "$dest" ]; then
            flag=existed
            mkdir -p "$(dirname "$orig")"
            cp -P --preserve=mode -- "$dest" "$orig"
            log "Backed up $dest"
        else
            flag=new
        fi
    elif [ -n "$cur" ] && [ "$cur" != "$prev" ] && [ "$cur" != "$new" ]; then
        backup_copy "$dest"
    fi
    mkdir -p "$(dirname "$dest")"
    rm -f -- "$dest"
    install -m "$mode" -- "$src" "$dest"
    manifest_put "$mf" "$dest" "$flag" "$new"
}

restore_files() {
    local profile="$1" dest flag sum orig repo_real
    repo_real="$(readlink -f -- "$REPO_DIR")"
    local mf="$STATE_DIR/$profile.manifest"
    [ -f "$mf" ] || return 0
    while IFS=$'\t' read -r dest flag sum; do
        orig="$STATE_DIR/original/$profile$dest"
        case "$(readlink -f -- "$dest" 2>/dev/null || true)" in
            "$repo_real"/*)
                warn "Left $dest alone: it now points into this repo."
                continue ;;
        esac
        if [ "$DRY_RUN" = 1 ]; then
            printf '[dry-run] restore %s (%s)\n' "$dest" "$flag"
            continue
        fi
        if [ "$flag" = existed ] && [ ! -e "$orig" ] && [ ! -L "$orig" ]; then
            warn "No saved original for $dest; left it as it is."
            continue
        fi
        if { [ -e "$dest" ] || [ -L "$dest" ]; } && [ "$(sha "$dest")" != "$sum" ]; then
            backup_copy "$dest"
            warn "Saved your edited $dest under $STATE_DIR/backups/$STAMP"
        fi
        rm -f -- "$dest"
        if [ "$flag" = existed ]; then
            mkdir -p "$(dirname "$dest")"
            cp -P --preserve=mode -- "$orig" "$dest"
        fi
    done < "$mf"
    [ "$DRY_RUN" = 1 ] && return 0
    mkdir -p "$STATE_DIR/backups"
    mv "$mf" "$STATE_DIR/backups/$STAMP-$profile.manifest"
    if [ -d "$STATE_DIR/original/$profile" ]; then
        mv "$STATE_DIR/original/$profile" "$STATE_DIR/backups/$STAMP-$profile-original"
    fi
}

# dconf_set PROFILE KEY VALUE (VALUE in GVariant text form)
dconf_set() {
    local profile="$1" key="$2" value="$3"
    local f="$STATE_DIR/$profile.dconf" row old cur
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] dconf write %s %s\n' "$key" "$value"
        return 0
    fi
    cur="$(dconf read "$key")"
    row="$(manifest_row "$f" "$key")"
    if [ -n "$row" ]; then
        old="$(printf '%s' "$row" | cut -f2)"
        if [ "$cur" != "$(printf '%s' "$row" | cut -f3)" ] && [ "$FORCE" != 1 ]; then
            warn "Kept your changed setting $key = ${cur:-default} (use --force to reapply)."
            return 0
        fi
    else
        old="$cur"
    fi
    dconf write "$key" "$value"
    manifest_put "$f" "$key" "$old" "$(dconf read "$key")"
}

restore_dconf() {
    local f="$STATE_DIR/$1.dconf" line key old
    [ -f "$f" ] || return 0
    while IFS= read -r line; do
        key="$(printf '%s' "$line" | cut -f1)"
        old="$(printf '%s' "$line" | cut -f2)"
        if [ -n "$old" ]; then
            run dconf write "$key" "$old"
        else
            run dconf reset "$key"
        fi
    done < "$f"
    [ "$DRY_RUN" = 1 ] && return 0
    mkdir -p "$STATE_DIR/backups"
    mv "$f" "$STATE_DIR/backups/$STAMP-$1.dconf"
}

# list_edit "<GVariant string array>" add|remove ITEM
list_edit() {
    python3 - "$1" "$2" "$3" <<'PY'
import ast, sys
cur, op, item = sys.argv[1].strip(), sys.argv[2], sys.argv[3]
items = [] if cur in ("", "@as []") else ast.literal_eval(cur.removeprefix("@as "))
if op == "add" and item not in items:
    items.append(item)
if op == "remove":
    items = [i for i in items if i != item]
print(items if items else "@as []")
PY
}
