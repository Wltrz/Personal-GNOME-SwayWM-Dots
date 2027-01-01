# SwayWM Monochrome Daily Driver: GNOME + Sway on a Framework 13 Pro

Two sessions for one user on a Framework 13 Pro: a GNOME profile (Dash to Dock + Liquid Glass) and the
monochrome Sway rice. You pick the session on the normal GDM login screen. GNOME and GDM stay installed
and in charge of login.

https://www.reddit.com/r/LinuxPorn/comments/1xpnepa/new_fedora_workstation_rice_looking_great/

**Status (checked 2026-12-25):** scripts linted and run against a throwaway home folder with mocked Fedora
commands on Ubuntu; the Sway config was launched in a headless Sway 1.9 session. **Nothing here has been run on
Fedora, in a real GNOME session, on Sway 1.12, or on Framework hardware.** Preview with `--dry-run` first.

- [Versions](#versions-the-video-vs-your-system)
- [Get the files](#get-the-files)
- [What goes where](#what-goes-where)
- [Framework 13 Pro](#framework-13-pro)
- [Part 1: Fedora GNOME installation and GNOME rice setup](#part-1-fedora-gnome-installation-and-gnome-rice-setup)
- [Part 2: Sway installation and Sway rice setup](#part-2-sway-installation-and-sway-rice-setup)
- [Switching between GNOME and Sway](#switching-between-gnome-and-sway)
- [Troubleshooting](#troubleshooting)
- [Updates](#updates)
- [Known limitations](#known-limitations)
- [Safe rollback and removal](#safe-rollback-and-removal)
- [Changes from the original repo](#changes-from-the-original-repo)
- [Sources](#sources)

Commands marked **[admin]** need administrator rights. Run the scripts as your normal user, **never** with
`sudo`; they call `sudo dnf` themselves and dnf asks before it installs or removes anything.

## Get the files

Clone your repository, or unzip the project ZIP, so that the folder is at `~/SwayWM-Monochrome-Daily-Driver`
(any path works; adjust the `cd` commands). Keep it: you need it to uninstall.

```bash
cd ~/SwayWM-Monochrome-Daily-Driver
```

The commands below start scripts with `bash`, so they work even if an upload dropped the executable bit.
To restore the bit in Git: `git update-index --chmod=+x scripts/*.sh bin/*` after adding the files.

## Versions: the video vs your system

| Item | In the reference | Found when checked | Check yours |
|---|---|---|---|
| Fedora | 45 | Fedora 45 is released; the Sway packages have 45 builds | `cat /etc/fedora-release` |
| GNOME | 51 | Fedora 45 ships GNOME 51 | `gnome-shell --version` |
| Dash to Dock | shown | Fedora package 110; upstream lists GNOME 45 to 51 | installed with dnf |
| Liquid Glass | shown | lists GNOME 46 to 51; developed on 50, other versions tested in containers; not yet on extensions.gnome.org | pinned to commit `d3eb4d1` |

The video/post itself was not supplied. The GNOME look here is **a new design** using the two named
extensions, your `midnight.jpg` wallpaper and a dark slate accent. It does not reproduce the video.

## What goes where

| In this repo | Installed to | Installed by |
|---|---|---|
| `gnome/rice.settings` | applied to GNOME settings (dconf), not copied | `install-gnome.sh` |
| `midnight.jpg` | `~/.local/share/backgrounds/swayrice/` | `install-gnome.sh` |
| `midnight.jpg` | `~/Pictures/Background/` | `install-sway.sh` |
| `sway/config`, `sway/*-snippet.conf` | `~/.config/sway/` | `install-sway.sh` |
| (generated) keyboard layout and scale | `~/.config/sway/local.conf` | `install-sway.sh` |
| `waybar/`, `wofi/` | `~/.config/waybar/`, `~/.config/wofi/` | `install-sway.sh` |
| `quickshell/menus/` | `~/.config/quickshell/menus/` | `install-sway.sh` |
| `alacritty/`, `btop/`, `cava/`, `dunst/`, `fastfetch/` | same names under `~/.config/` | `install-sway.sh` |
| `gtk-3.0/`, `gtk-4.0/` | `~/.config/sway/rice-gtk/` (used only during Sway) | `install-sway.sh` |
| `gtklock/` | `~/.config/gtklock/` | `install-sway.sh` |
| `bin/rice-theme`, `bin/rice-session` | `~/.local/bin/` | `install-sway.sh` |
| `autostart/swayrice-restore-gnome.desktop.in` (filled in as `.desktop`) | `~/.config/autostart/` | `install-sway.sh` |
| `shell/bashrc-fastfetch-snippet.sh` | appended to `~/.bashrc` only with `--fastfetch-shell` | `install-sway.sh` |
| `scripts/` | run from the repo folder; keep the folder for uninstalling | you |

`shell/zshrc-fastfetch-snippet.sh` is kept in the repo but not installed. If a folder under `~/.config` is a symlink into this repo, files that are already linked are
left alone.

## Framework 13 Pro

This repo targets the 13 Pro, so both install scripts apply these **by default**. They warn if the firmware
does not report a 13 Pro; pass `--no-framework` on any other machine. Framework's Fedora guides cover both CPU versions of the 13 Pro with the same steps, and
nothing here depends on which one you have.

| Area | GNOME | Sway |
|---|---|---|
| Scaling | set 200% in Settings → Displays; `--small-text` sets text to 0.80 | `output eDP-1 scale 1.6` (200% × 0.80) |
| Touchpad | tap to click | your existing tap, natural scroll, typing lockout |
| Touchscreen | GNOME default | mapped to the built-in panel |
| Lid with external monitor | GNOME default | panel off on close, on again on open (`rice-lid`) |
| Media and PrtSc keys | GNOME default | play, next, previous, full screenshot |
| Refresh rate | GNOME default | variable refresh is in `hardware.conf`, commented out |

New files: `sway/framework13pro.conf` (installed as `~/.config/sway/hardware.conf`), `bin/rice-lid`
(to `~/.local/bin/`), `gnome/framework13pro.settings` and `gnome/framework13pro-small-text.settings`.

- **Fn+F9 sends Super+P** on the Framework Laptop 13 (community reports; not confirmed on the Pro), so it opens
  your wallpaper picker in Sway.
- **Scale:** 1.6 is this repo's starting point. Change it with `bash scripts/install-sway.sh --scale 2`
  (or `1.5`). If you installed an earlier version of this repo, pass `--scale 1.6` once.
- **Firmware:** Framework's guide recommends `fwupdmgr`. To apply updates, plug in the charger and run
  `fwupdmgr update`.
- **Fingerprint:** enroll in GNOME under Settings → Users.

## Part 1: Fedora GNOME installation and GNOME rice setup

### 1.1 Install Fedora Workstation (GNOME)

1. Back up anything on the machine. Installing an operating system can erase the disk.
2. Download Fedora Workstation from <https://fedoraproject.org/> and write it to a USB stick with Fedora Media
   Writer.
3. Boot from the stick: tap F12 as the power light comes on to get the boot menu. Secure Boot can stay on.
   (Both from Framework's Fedora 45 guide for the Laptop 13; I did not find a 45 guide specific to the 13 Pro.)
4. Run the installer, reboot and create your user.

Skip this if Fedora Workstation is already installed. These scripts do not support Atomic variants such as
Silverblue, and were not designed around a Sway Spin install.

### 1.2 Update

```bash
sudo dnf upgrade --refresh      # [admin]
systemctl reboot
```

Optional firmware check (Framework's guide recommends `fwupdmgr` over graphical updaters):

```bash
fwupdmgr refresh
fwupdmgr get-updates
```

### 1.3 Get the files

See [Get the files](#get-the-files), then:

```bash
cd ~/SwayWM-Monochrome-Daily-Driver
```

### 1.4 Preview, then install

```bash
# run these in a GNOME terminal
bash scripts/install-gnome.sh --dry-run --small-text
bash scripts/install-gnome.sh --small-text     # [admin] for the dnf step
```

First set Settings → Displays → Scale to 200%. Leave out `--small-text` if you prefer normal-size text.

The script:

- **[admin]** installs `gnome-shell-extension-dash-to-dock`, `git`, `dconf`, `python3` (only those missing).
- Asks before installing **Liquid Glass**. It is third-party, unreviewed code that runs inside GNOME Shell. It is
  cloned at the pinned commit into `~/.local/share/gnome-shell/extensions/`. Use `--no-liquid-glass` to skip it.
- Copies the wallpaper.
- Changes only the settings listed in `gnome/rice.settings`, recording each old value.
- Adds the extensions to GNOME's enabled list.

### 1.5 Log out, log back in, check

```bash
gnome-extensions info dash-to-dock@micxgx.gmail.com
gnome-extensions info liquid-glass@thinkingcoding1231.gmail.com
```

Both should report as enabled/active. To adjust the look, open the **Extensions** app (part of GNOME), or edit
`gnome/rice.settings` and run `bash scripts/install-gnome.sh --force`.

## Part 2: Sway installation and Sway rice setup

Do this from your GNOME session.

### 2.1 Preview, then install

```bash
cd ~/SwayWM-Monochrome-Daily-Driver
bash scripts/install-sway.sh --dry-run
bash scripts/install-sway.sh             # [admin] for the dnf step
```

Framework lists a 2880×1920 panel for the 13 Pro, which is very small at 1×. The script
sets a Sway scale of 1.6 (see [Framework 13 Pro](#framework-13-pro)).

| Option | Effect |
|---|---|
| `--scale N` | writes `output eDP-1 scale N` to `local.conf` |
| `--layout CODE` | keyboard layout (`us`, `de`, …); default comes from `localectl` |
| `--no-framework` | skip the 13 Pro additions (they are on by default) |
| `--fastfetch-shell` | also run fastfetch in new Bash terminals (affects GNOME terminals too) |
| `--force` | replace installed files you have edited (your copy is backed up) |

### 2.2 What gets installed

**[admin]** One dnf transaction, only for packages that are missing:

| Packages | Why |
|---|---|
| `sway`, `sway-config-fedora` | compositor; login entry `sway.desktop`, `start-sway`, Fedora snippets |
| `sway-systemd` | passes the session environment to systemd (needed by portals) |
| `waybar`, `wofi`, `quickshell` | bar, launcher, power menu and wallpaper picker |
| `swaybg`, `swayidle`, `gtklock` | wallpaper, idle handling, lock screen |
| `alacritty`, `dunst` | terminal, notifications |
| `grim`, `slurp`, `brightnessctl`, `wireplumber` | screenshots, brightness, volume |
| `nm-connection-editor`, `blueman` | network and Bluetooth windows opened from Waybar |
| `fastfetch`, `btop`, `cava`, `cmatrix` | the four startup terminal windows |
| `xdg-desktop-portal-wlr`, `lxqt-policykit`, `xdg-user-dirs`, `libnotify` | screen sharing, password prompts, `~/Pictures` |
| `playerctl` | media keys |
| `dconf`, `curl`, `tar`, `xz`, `fontconfig`, `python3` | used by the scripts |

`sway-config-fedora` itself pulls in more packages (for example `swaylock`, `grimshot`, `playerctl`). If
`sway-config-upstream` is already installed, the script swaps it for the Fedora one.

No root needed, checksum-verified downloads:

- JetBrainsMono Nerd Font v3.5.1 into `~/.local/share/fonts/`
- Bibata-Modern-Classic cursor v2.0.7 into `~/.icons/`

### 2.3 Reboot and log in to Sway

```bash
systemctl reboot
```

At the login screen choose **Sway** (see [Switching](#switching-between-gnome-and-sway)). You should see your
wallpaper, Waybar, and four terminal windows (fastfetch, btop, cava, cmatrix). Then check:

```bash
swaymsg -t get_outputs                                  # output name should be eDP-1
systemctl --user show-environment | grep WAYLAND_DISPLAY
```

**Test the lock screen once before relying on it.** First confirm that Ctrl+Alt+F3 gets you a text login (add
Fn if the F keys act as media keys) and that Ctrl+Alt+F-number brings you back. Then press Super+Shift+X and
unlock with your password.

The idle rules from your repo lock after 5 minutes, turn the screen off after 10, and lock before sleep.

### 2.4 Keys

| Keys | Action |
|---|---|
| Super+Return / Super+D | terminal / app launcher |
| Super+Q | close window |
| Super+H J K L (+Shift) | focus (move) left, down, up, right |
| Super+1…0 (+Shift) | switch to (move window to) workspace |
| Super+B / V | split horizontal / vertical |
| Super+S / W / E | stacking / tabbed / split layout |
| Super+F, Super+Shift+Space | fullscreen, floating |
| Super+Space, Super+A | toggle tiling/floating focus, focus parent |
| Super+Shift+Minus / Super+Minus | send to / show scratchpad |
| Super+R | resize mode (H J K L, Esc to leave) |
| Super+Shift+S | region screenshot to `~/Pictures` |
| Super+X / Super+P | power menu / wallpaper picker |
| Super+Shift+X | lock |
| Super+Shift+C / E | reload config / exit Sway |
| Volume, mute, mic, brightness keys | handled |

A USB keyboard dial that sends the standard volume keys uses the same bindings (not tested).

## Switching between GNOME and Sway

Sessions are switched by **logging out**. A lock screen only unlocks the session that is already running.

1. Save your work; logging out closes your apps.
2. Log out.
   - GNOME: top-right system menu → power button → Log Out.
   - Sway: Super+X → Log out, or Super+Shift+E.
3. On the login screen click your name, then the **gear icon** in the bottom-right corner (before typing the
   password).
4. Choose **Sway** or **GNOME**, then enter your password.

GDM normally preselects your last choice. No autologin, password or PAM settings are changed.

Optional helper: `~/.local/bin/rice-session status` lists the installed sessions, and `rice-session logout`
logs out after asking. It only calls `swaymsg exit` or `gnome-session-quit`; it does not switch sessions.

**Why `rice-theme` exists:** GNOME and Sway share the same theme/font/cursor settings and the same GTK CSS
files, so your original Sway snippet would also have restyled GNOME. Now Sway saves the GNOME values at
login and applies its own; a GNOME autostart entry puts them back. Manual controls:

```bash
~/.local/bin/rice-theme status
~/.local/bin/rice-theme gnome     # force the GNOME values back
```

## Troubleshooting

| Problem | What to do |
|---|---|
| No gear, or Sway not listed | Reboot. Check `ls /usr/share/wayland-sessions/` and `rpm -q sway-config-fedora`. |
| Sway returns to the login screen | Log in to GNOME, then `WLR_BACKENDS=headless sway -C -c ~/.config/sway/config` and `journalctl --user -b \| grep -i sway`. |
| Text too small or large in Sway | `bash scripts/install-sway.sh --scale 2` (or `1.5`) |
| Panel stays off after opening the lid | `swaymsg output eDP-1 enable` |
| Some X11 apps look blurry in Sway | Fractional scaling causes this; try `--scale 2`. |
| Wrong keyboard layout | `bash scripts/install-sway.sh --layout de` |
| Missing icons (boxes) in Waybar | `fc-list \| grep "JetBrainsMono Nerd"`; rerun the Sway script if empty. |
| Power menu or wallpaper picker does nothing | Run `qs -c menus` in a terminal and read the error. |
| GNOME shows the monospace font or Sway cursor | `~/.local/bin/rice-theme gnome` |
| Extensions not visible | Log out and in again, then `gnome-extensions info <id>`. |
| GNOME is broken after enabling Liquid Glass | From Sway or Ctrl+Alt+F3: `mv ~/.local/share/gnome-shell/extensions/liquid-glass@thinkingcoding1231.gmail.com ~/liquid-glass.disabled`, then log in to GNOME again. |
| Screen sharing fails in Sway | `rpm -q sway-systemd xdg-desktop-portal-wlr`; log out and in. |
| Lock screen will not unlock or shows a solid color | Ctrl+Alt+F3, log in, `loginctl list-sessions`, then `loginctl terminate-session <ID>` for the Sway session (unsaved work in it is lost). |

**Fingerprint (optional):** enroll in GNOME under Settings → Users. Whether gtklock accepts it was not tested.
Check `authselect current` before changing anything; keep password login working.

## Updates

```bash
sudo dnf upgrade --refresh      # [admin] system, Sway and Dash to Dock
```

- After updating this repo, rerun the install scripts. Files and settings you changed are kept.
- Liquid Glass does not update on its own. After reading the new code:
  `LG_COMMIT=<full commit id> bash scripts/install-gnome.sh`
- Before a GNOME major upgrade, check that both extensions list the new version.
- The font and cursor versions are pinned in `scripts/install-sway.sh`.

## Known limitations

- Untested on real Fedora and hardware (see Status).
- One graphical session at a time; no live switching.
- `alacritty`, `btop`, `cava` and `fastfetch` configs also apply when you run those apps in GNOME.
- While in Sway, changes you make to theme, font, icon or cursor settings are reverted to the GNOME values at
  the next GNOME login. Edited GTK CSS copies are saved in `~/.local/state/swayrice/theme/previous/`.
- Apps that start in the first moments of a GNOME login may still read the Sway look; restart them.
- Live (video) wallpapers need `mpvpaper`, which is not installed here, and the picker lists images only. With `mpvpaper` installed, run `sh ~/.config/quickshell/menus/scripts/set-live-wallpaper.sh /path/to/video.mp4` (`--stop` to stop). Still wallpapers work without it.- As in your original config, tray applets from XDG autostart are not started in Sway.
- Your settings ask for the `Adwaita-dark` GTK theme; whether that name resolves on Fedora 45 was not checked.
- The Blueman applet is prevented from autostarting in GNOME (only if its system entry has no session filter).
- Not every package name was checked against Fedora 45 one by one. dnf stops on an unknown name before
  installing anything.
- Waybar's network button opens the connection editor, which does not scan for Wi-Fi. Use
  `nmcli device wifi connect <name> --ask`.
- The volume keys can go above 100%, and the brightness-down key can reach a black screen (press brightness up).

## Moving from an earlier copy of this repo

Install records live in `~/.local/state/swayrice/`, not in the repo folder, so you can run the scripts from a
new folder. Run `bash scripts/install-sway.sh --scale 1.6` once if your `local.conf` has no scale yet.

## Safe rollback and removal

Run from GNOME. Preview first.

```bash
cd ~/SwayWM-Monochrome-Daily-Driver
bash scripts/uninstall.sh sway --dry-run
bash scripts/uninstall.sh sway                     # restore files; keep packages
bash scripts/uninstall.sh sway --remove-packages   # [admin] also remove packages the script added
bash scripts/uninstall.sh gnome                    # undo the GNOME profile
bash scripts/uninstall.sh all --remove-packages    # [admin] both
```

- Files that existed before are restored; files the scripts created are removed.
- Files you edited since are first copied to `~/.local/state/swayrice/backups/`.
- GNOME settings the script changed go back to their values from before the first install, even if you changed
  them since.
- Only packages that were missing before are offered for removal, and base tools (`python3`, `dconf`, `curl`,
  `tar` and similar) are never removed. Read dnf's list before answering yes.
- Removing only `sway-config-fedora` or `sway` removes the Sway login entry; GNOME is unaffected.
- `~/Pictures/screenshot_*` and your own wallpapers are never touched.

To just stop using Sway, choose GNOME at login. Nothing needs to be removed.

## Changes from the original repo

- `gtklock/config.ini`: removed a hardcoded `/home/...` style path; gtklock finds `style.css` by itself.
- `quickshell/menus/modules/WallpaperPicker.qml`: the picker now re-reads the current wallpaper correctly.
- `quickshell/menus.bak/` (an old copy of the menus) is not included.

- `sway/config`: the `<layout>` placeholder moved to the generated `local.conf`; added Fedora's polkit agent and
  user-directory snippets (not its bar, idle or key snippets, which would duplicate yours).
- `sway/gtk-theme-snippet.conf`: now calls `rice-theme` with the same values as before.
- Other Sway, Waybar, Quickshell and app configs are unchanged.
- The old notes that removed Firefox, Foot, rofi and swaylock are **not** performed. Firefox belongs to your
  GNOME install, and `swaylock` is a dependency of `sway-config-fedora`.
- The old optional PAM rewrite for fingerprint-on-gtklock was dropped because it loosens the login rules.

## Before publishing this repo

The original had no license file. Add one if you want others to reuse the code, and check you may
redistribute `midnight.jpg`.

## Sources

- Liquid Glass: <https://github.com/ryohsuke1231/liquid-glass>
- Framework product names used for detection: <https://github.com/FrameworkComputer/framework-system>
- Extensions app is part of `gnome-shell`: <https://packages.fedoraproject.org/pkgs/gnome-shell/gnome-shell/fedora-45.html>
- Dash to Dock: <https://extensions.gnome.org/extension/307/dash-to-dock/>, <https://github.com/micheleg/dash-to-dock>,
  <https://packages.fedoraproject.org/pkgs/gnome-shell-extension-dash-to-dock/gnome-shell-extension-dash-to-dock>
- Fedora 45: <https://www.redhat.com/en/blog/announcing-fedora-45>
- Sway packages: <https://packages.fedoraproject.org/pkgs/sway/sway/fedora-rawhide.html>,
  <https://packages.fedoraproject.org/pkgs/sway-config-fedora/sway-config-fedora/fedora-rawhide.html>,
  <https://src.fedoraproject.org/rpms/sway-systemd/blob/19e2808eb36a32a58015914e5ede7f9c0e467047/f/sway-systemd.spec>
- Quickshell: <https://packages.fedoraproject.org/pkgs/quickshell/quickshell/fedora-45.html>
- Sway on Workstation and the GDM session menu (third-party guide):
  <https://computingforgeeks.com/setup-sway-tiling-window-manager-on-fedora-with-waybar/>
- Framework 13 Pro display: <https://frame.work/blog/introducing-framework-laptop-13-pro>
- Framework's 13 Pro Fedora guides (folder `framework13`):
  <https://github.com/FrameworkComputer/linux-docs>
- Fn+F9 sends Super+P: <https://community.frame.work/t/how-to-configure-the-f9-fn-display-switch-key/59030>
- Framework Fedora 45 guide (Laptop 13, not the Pro):
  <https://guides.frame.work/Guide/Fedora+45+Workstation+Installation+on+the+Framework+Laptop+13/867?lang=en>
- Fonts and cursor: <https://github.com/ryanoasis/nerd-fonts>, <https://github.com/ful1e5/Bibata_Cursor>
