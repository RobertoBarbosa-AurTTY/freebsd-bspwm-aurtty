<div align="center">

# freebsd-bspwm-aurtty

**English** · [Português](README.pt-BR.md)

**From a fresh FreeBSD install to a Tokyo Night bspwm desktop ready for development, networking and security, with a single script.**

![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)
![FreeBSD 15](https://img.shields.io/badge/FreeBSD-15-AB2B28?logo=freebsd&logoColor=white)
![Shell: POSIX sh](https://img.shields.io/badge/shell-POSIX%20sh-4EAA25.svg)
![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)

![Desktop](docs/screenshots/desktop-v5.png)

[Install](#-installation) ·
[What you get](#-whats-included) ·
[Daily use](#-daily-use) ·
[How it works](#-how-it-works) ·
[Troubleshooting](#-troubleshooting) ·
[Contributing](#-contributing)

</div>

---

## ✨ Highlights

- **One command, full desktop.** Xorg, bspwm, polybar, picom, rofi, LightDM, Firefox, Thunar and AstroNvim, with [gh0stzk](https://github.com/gh0stzk/dotfiles)'s **Emilia** theme ported to FreeBSD.
- **TUI installer.** Menus built with `bsddialog` (from the base system), with VM and BIOS/UEFI detection to suggest the right video driver.
- **Databases without Docker.** `devdb` runs PostgreSQL, MariaDB, Valkey and MongoDB, each in its own jail.
- **Upgrades you can undo.** `atualizar` creates a ZFS boot environment before every upgrade. If something breaks, `atualizar --rollback` rolls it back.
- **Reproducible.** Everything that doesn't come from `pkg` has a pinned version and SHA-256. The script logs the whole install and backs up your old configs.
- **A polished terminal.** bash + oh-my-bash + ble.sh + fzf-tab, with an animated cosmic figure in every new terminal.
- **A complete bar.** Music controls (MPD), a pending-updates counter, a power menu with a shutdown timer, graphical RAM and disk monitors, a Plank dock and particle effects when windows open and close.

### Who it's for

| Profile | Use |
|---|---|
| 🎓 **Students** of networking and information security | A local lab to learn OS internals, shell, protocols, databases and jail isolation |
| 🛠️ **Network and systems professionals** | A ready FreeBSD workstation with database and HTTP clients, tmux, git and network tools |
| 😈 **FreeBSD enthusiasts** | A modern desktop without building everything by hand on every install |

> [!NOTE]
> This is a **study and development workstation**, not a hardened appliance. The script **does not configure a firewall** (use `pf` for that, as described in the *Firewalls* chapter of the Handbook). `devdb` databases use development credentials and must stay on the local machine.

> [!TIP]
> The installer speaks **English or Portuguese**: the first screen asks, with the language of your system already selected (`AURTTY_LANG=en` skips the question). Commands accept English names too (`devdb create`, `atualizar --rollback`, `install.sh --update`).

---

## 📸 Screenshots

| Installer (`bsddialog`) | Login screen (LightDM `AurTTY-Login`) |
|---|---|
| ![Installer](docs/screenshots/installer-v4.png) | ![Login screen](docs/screenshots/login-v2.png) |
| **App launcher** (`super + space`) | **Terminal** (cosmic greeting + fastfetch) |
| ![rofi menu](docs/screenshots/menu-v5.png) | ![Terminal](docs/screenshots/terminal-v5.png) |
| **Power menu** (with shutdown timer) | **RAM click** (gnome-system-monitor) |
| ![Power menu](docs/screenshots/powermenu-v1.png) | ![System monitor](docs/screenshots/monitor-v1.png) |

<sub>Screenshots taken in a QEMU VM, 1920x1080, without video acceleration.</sub>

---

## 🚀 Installation

### Requirements

- **FreeBSD 14.x or 15.x (amd64)**, freshly installed, with internet access and **root**. Tested on **15.1**. 14.x is untested: it may work, but reports are welcome.
- A few GB free for Xorg, Firefox and the toolchain.
- **ZFS recommended**: rollback only works on ZFS. Everything else works on UFS, just without rollback.

### In 4 commands

As `root`:

```sh
pkg install -y git
git clone https://github.com/RobertoBarbosa-AurTTY/freebsd-bspwm-aurtty.git
cd freebsd-bspwm-aurtty
sh install.sh
```

Answer the questions, wait for it to finish and run `reboot`. With LightDM, the login screen comes up on its own.

<details>
<summary><b>Questions the installer asks</b></summary>

| Question | Default | Notes |
|---|---|---|
| Language | from `$LANG` | English or Portuguese, for the installer and the helper commands. Saved for `--update` |
| User (existing or new) | — | A new user is added to the `wheel` and `video` groups |
| User password | — | Only for a new user, with confirmation |
| Keyboard layout | `us` (English) / `br` (Portuguese) | Written to `xorg.conf.d/10-teclado.conf`; `other` takes any XKB layout (`gb`, `de`, `fr`...) |
| Video driver | detected | `vesa` (VM with BIOS), `scfb` (UEFI without a driver), `drm-kmod` (Intel/AMD) or `nvidia-driver` |
| How to log in | LightDM | Graphical login, autostart on `ttyv0`, or manual (`startx`) |
| AurTTY-style terminal | yes | bash + oh-my-bash (powerline) + ble.sh + fzf-tab |
| Backend dev tools | yes | Dev and networking packages + `devdb` |
| Boot environments | pause | Only asked on a ZFS root with `pkg-be-plugin` installed. Pauses the plugin while the installer runs. Not saved: it applies to this run only. See [Boot environments during the install](#boot-environments-during-the-install-zfs) |

Without an interactive terminal, or with `AURTTY_TEXTO=1 sh install.sh`, the same questions are asked in plain text.

</details>

<details>
<summary><b>After installing</b></summary>

- The full log is at **`/var/log/freebsd-bspwm-aurtty.log`**.
- The script reports each package as `ok` or `falhou` (*failed*) and lists the failures at the end, without aborting. Install any missing package with `pkg install <package>`.
- Your old `~/.config` goes to `~/.config-backup-<date>`. An existing `.bashrc` is backed up too.
- On Intel/AMD and NVIDIA, the driver only loads after the next boot.

</details>

#### Boot environments during the install (ZFS)

The installer runs `pkg install` **once per package**: roughly 60 to 80 times, depending on your answers. Every run that actually changes packages is a separate pkg transaction. Anything that takes a ZFS boot environment (BE) or snapshot on each package transaction will therefore do it **dozens of times in a few minutes**. The best-known example is [`ports-mgmt/pkg-be-plugin`](https://www.freshports.org/ports-mgmt/pkg-be-plugin/), but the same applies to any hook, wrapper or script that does the same job.

What you can expect when that happens:

- **A long list of boot environments.** `bectl list` and the boot menu fill up with one entry per transaction. Runs that find the package already installed (pulled in earlier as a dependency) don't create one, so you get fewer than 60 to 80, but still dozens.
- **Pruning can delete the one you wanted.** A BE is taken *before* each transaction, so the oldest one is your system as it was before the installer touched it, which is the one you'd roll back to. If the tool keeps only the newest N environments and doesn't hold back young ones, that BE is the **first to be destroyed**, and what's left are mid-install states. With `pkg-be-plugin` this depends on `BE_PLUGIN_KEEP` and `BE_PLUGIN_MIN_AGE` in `/usr/local/etc/pkg/be.conf`. If the minimum age is long, nothing is pruned and the list just keeps growing until the BEs get old enough.
- **A slower install.** Creating an environment takes time, and it's repeated for every transaction.
- **More disk used.** Each BE keeps the blocks that later change, such as the `pkg` database, until it is destroyed.
- **Rollback is less clear-cut.** After the install, pick the BE by its timestamp; don't assume the newest or oldest one is the right one.

**What the installer does about it.** On a ZFS root with `pkg-be-plugin` installed, the installer asks whether to pause the plugin (the default). Pausing writes `BE_PLUGIN_ENABLED = false;` to `/usr/local/etc/pkg/be.conf`, after saving the original as `be.conf.aurtty-orig` (or leaving a `be.conf.aurtty-absent` marker if there was no file). It is switched back on when the installer finishes, fails, or is interrupted with Ctrl+C. `--update` doesn't ask and doesn't touch the plugin.

**Recommended on a machine you care about.** Take **one** BE yourself before you start. It has a name your tools won't prune:

```sh
bectl create before-aurtty
```

Afterwards, `bectl activate before-aurtty` and `reboot` take you back to the pre-install system. (Anything written after that BE was taken, in your home directory for example, is not in it.)

**If the machine resets or loses power during the install** (so nothing could restore the file), `pkg-be-plugin` stays paused. Running `sh install.sh` again puts the original back first and tells you. To do it by hand:

```sh
mv /usr/local/etc/pkg/be.conf.aurtty-orig /usr/local/etc/pkg/be.conf
# if there was no be.conf before:  rm /usr/local/etc/pkg/be.conf /usr/local/etc/pkg/be.conf.aurtty-absent
```

**If you keep the plugin on, or use some other tool,** check `bectl list` afterwards. Remove the ones you don't need with `bectl destroy -o <name>` (never the active one, marked `N` or `R`). For `pkg-be-plugin`, you can also set `BE_PLUGIN_SKIP_TRANSACTIONS`, `BE_PLUGIN_REPOSITORIES` or `BE_PLUGIN_KEEP` yourself; see `pkg-be-plugin(8)`. For another tool, pause it the way it documents before running the installer.

### Updating an existing install

When the repository changes, there's no need to reinstall. As root:

```sh
aurtty-update        # git pull + show what's new + sh install.sh --update
```

Then log out and back in, or reload with `super + alt + r`. No reboot needed.

<details>
<summary><b>What <code>--update</code> does</b></summary>

- **Asks nothing:** it reuses the answers saved in `/usr/local/etc/freebsd-bspwm-aurtty.conf` and shows a summary with **Update** or **Change options**.
- **Installs only the new packages** on the list.
- **Reapplies configs, themes, fonts and scripts.** Your current configs go to `~/.config-backup-<date>` first. If you changed something by hand, copy it back from there.
- **Doesn't touch** users or passwords.
- **Removes the firewall from older versions:** if `/etc/pf.conf` was created by this project, it's deleted and pf is turned off. A `pf.conf` of your own is left alone.
- Old installs without the answers file ask the questions the first time (this needs a terminal: the console or `ssh -t`).

Manual steps: `cd <clone dir> && git pull && sh install.sh --update` (`--atualizar` also works). Help: `sh install.sh --help`.

</details>

---

## 📦 What's included

| Layer | Components |
|---|---|
| Session | Xorg, bspwm, sxhkd |
| Bar and compositor | polybar (`bar07`), picom |
| Launcher and menu | rofi, jgmenu |
| Notifications and clipboard | dunst, clipcat |
| Login | LightDM with the custom `AurTTY-Login` theme |
| Terminal | alacritty + bash, oh-my-bash, ble.sh, fzf-tab, eza, zoxide, fzf |
| Editor | Neovim + AstroNvim |
| Apps | Firefox (dark theme, no sponsored content), Thunar, gsimplecal, Plank dock |
| Music | MPD (`musicpd`), `mpc`, ncmpcpp |
| Monitors | gnome-system-monitor, baobab, btop, htop, ncdu |
| Audio | pulseaudio, pavucontrol, pamixer, playerctl |
| Utilities | feh, maim, xclip, xdotool, jq, ImageMagick7, i3lock-color |
| Look and feel | TokyoNight-zk GTK theme, TokyoNight-SE icons, Qogirr-Dark cursor, JetBrainsMono Nerd Font, Material Symbols |
| Effects | CloseFX (windows assemble from particles and dissolve when closed), MoveResize |

**Development and networking tools** (optional, on by default):

| Category | Tools |
|---|---|
| Version control and terminal | lazygit, tmux, gh, mise, uv |
| HTTP and data | xh, httpie, jq, yq |
| Languages | python3, node22 + npm, deno |
| Database clients | sqlite3, `psql`, `pgcli`, MariaDB/MySQL, `valkey-cli` |
| Code quality | shellcheck, pre-commit |
| Local databases | Bastille + `devdb` |

---

## 🧭 Daily use

### Main shortcuts

| Shortcut | Action | | Shortcut | Action |
|---|---|---|---|---|
| `super + Return` | terminal | | `super + 1..9` | go to workspace |
| `super + space` | launcher (rofi, Apps / Games tabs) | | `super + ctrl + 1..9` | send window to workspace |
| `super + shift + space` | launcher with everything | | | |
| `super + b` | Firefox | | `super + shift + t / a / f` | tiled / floating / fullscreen |
| `super + f` | Thunar | | `super + alt + arrows` | move focus |
| `super + e` | editor | | `alt + Tab` | switch window |
| `super + x` | close window | | `super + alt + w` | change wallpaper |
| `super + alt + r` | reload bspwm | | `super + Escape` | reload shortcuts |

The full list is on **`alt + F1`**.

### Bar panels

Bar modules open tools in a floating window:

| Click on | Opens | For |
|---|---|---|
| RAM | gnome-system-monitor | CPU, memory and network graphs (*Resources* tab) |
| RAM (right click) | `btop` | processes by memory (`k` kills) |
| Disk | baobab | graphical map of what fills the disk |
| Disk (right click) | `ncdu` | largest folders under `/` (`d` deletes) |
| 🎵 | ncmpcpp | music player (MPD) |
| ⏮ ⏯ ⏭ | — | previous / play-pause / next song |
| Updates | terminal | lists pending `pkg` upgrades and offers to run `atualizar` |
| Clock | `gsimplecal` | calendar (click again to close) |
| ⏻ | power menu | lock, suspend, log out, reboot, power off and **timer** |

The network module shows the speed of the default interface, refreshed every 3 s.

<details>
<summary><b>Notes on the bar</b></summary>

- **Music:** put songs in `~/Music`. MPD runs per user (`~/.config/mpd/mpd.conf`) and `MusicSync` queues every song, including new ones (it asks MPD to rescan every minute: MPD only enables `auto_update` on Linux, even though FreeBSD 15 has inotify). Audio goes to OSS (`/dev/dsp`): FreeBSD's `musicpd` package is built without PulseAudio.
- **Updates:** root refreshes the `pkg` catalogue at boot and every 6 hours (`/usr/local/etc/cron.d/freebsd-bspwm-aurtty`); the bar counts what `pkg version -R` reports as newer, every hour. On pkgbase installs that includes the base system.
- **Timer:** schedules the shutdown with `shutdown -p +<minutes>` (15 min to 3 h, or a custom time like `45` or `23:30`) and can cancel it. The installer adds the user to the `operator` group, which is allowed to run `shutdown`.
- The project uses `ncdu` rather than `gdu`: the `gdu` package conflicts with `coreutils` (both install `/usr/local/bin/gdu`). `pkg` removes `coreutils` to install it, which breaks the shims.

</details>

### Terminal

Every new terminal picks a procedural figure drawn in colored blocks, generated without photos (`extras/bash/universo/`): Andromeda, Pillars of Creation, TON 618, Crab Nebula, Eta Carinae, VY Canis Majoris, Jupiter, Mars, Saturn and 55 Cancri e. It animates until your first command, with system info alongside.

| I want to… | Do |
|---|---|
| stop the animation | `figura off` |
| pin one figure | `FIGURA_FIXA=<folder>` |
| turn the greeting off | `FIGURA=0` |
| hide only the system info | `FIGURA_INFO=0` |

Also: `TAB` opens fzf with a preview (`eza` for folders, `bat` for files), `Ctrl+R` searches history and `Ctrl+T` searches files. `root` keeps `/bin/sh`; an interactive `su -` drops into bash with the same theme.

### `devdb`: databases in jails

FreeBSD has no native Docker. `devdb` creates a **thin** Bastille jail for each database, reachable at `127.0.0.1`:

```sh
devdb create postgres    # also mysql, valkey, mongo
devdb list               # databases and their state
devdb shell <db>
devdb stop | start | remove <db>
# the Portuguese names also work: criar, lista, parar, iniciar, apagar
```

| Database | Port | Connection |
|---|---|---|
| PostgreSQL 17 | 5432 | `psql -h 127.0.0.1 -U postgres` (no password) |
| MariaDB 11.4 | 3306 | `mysql://dev:dev@127.0.0.1:3306` |
| Valkey (Redis) | 6379 | `redis://127.0.0.1:6379` |
| MongoDB 7 | 27017 | `mongodb://127.0.0.1:27017` |

<details>
<summary><b>devdb details</b></summary>

- Each database becomes the jail `devdb-<db>` under `/usr/local/bastille/jails/`, with its own filesystem and processes.
- The jail shares the host network. MariaDB is bound to `127.0.0.1`; the others use their default local listener. **Don't expose these ports to the network.**
- Before creating a jail, the script checks the port with `sockstat -4l -p` and refuses if it's in use.
- PostgreSQL gets its own `sysvshm`, `sysvsem` and `sysvmsg` inside the jail.
- Jails start at boot (`bastille_enable=YES`).
- The first `create` downloads the base system for the host's version, once per version.
- Needs root, requested via `su`. Log at `/var/log/devdb.log`.

> [!WARNING]
> Default credentials, no TLS: built for a lab. Jails isolate processes and files, but they don't replace a firewall, network segmentation or hardening.

</details>

### `atualizar`: system and package upgrades with rollback

```sh
atualizar              # upgrade FreeBSD and packages
atualizar --list       # list snapshots (boot environments)
atualizar --rollback   # roll back to the latest snapshot and ask for a reboot
# Portuguese aliases: --lista, --voltar
```

- On **ZFS**, it first creates the boot environment `antes-<date>` (*before-*) and keeps the 5 most recent. You can also roll back from the boot menu (option 8).
- On **UFS**, it warns that there's no snapshot and asks for confirmation.
- Detects **pkgbase** and uses `pkg upgrade`; otherwise it uses `freebsd-update` + `pkg upgrade`.

### Customization

- **Fire palette on the bar:** in `~/.config/bspwm/bars/bar07/config.ini`, replace `include-file = ../colors.ini` with `include-file = fogo.ini`.
- **Wallpapers:** **FreeBSD dark** (default) and a tribute to ArchBSD/PacBSD, plus the Emilia ones, on `super + alt + w`.

---

## 🧩 How it works

```
FreeBSD 14/15 (ZFS or UFS)
│
├── Xorg + video driver (vesa | scfb | drm-kmod | nvidia)
│   └── LightDM (AurTTY-Login)  or  autostart on ttyv0  or  startx
│       └── bspwm (Emilia theme / Tokyo Night)
│           ├── sxhkd            shortcuts
│           ├── polybar bar07    top bar
│           ├── picom            compositor
│           ├── rofi / jgmenu    launcher and menu
│           ├── dunst / clipcat  notifications and clipboard
│           ├── alacritty        bash + oh-my-bash + ble.sh + fzf-tab
│           └── apps             Firefox, Thunar, AstroNvim
│
└── Bastille (thin jails)
    └── devdb-<db>               PostgreSQL | MariaDB | Valkey | MongoDB
```

The Emilia theme scripts expect Linux (GNU coreutils, `iproute2`, `/sys`, `systemctl`). Instead of changing the system, the project puts **shims** in `freebsd-bin/`, at the front of the session's `PATH`.

<details>
<summary><b><code>install.sh</code> stages</b></summary>

The script runs with `set -eu`, in this order:

| # | Stage | What happens |
|---|---|---|
| 1 | Pre-check | Confirms FreeBSD, root and the `dotfiles/` folder |
| 2 | Questions | User, password, keyboard, video, login, terminal and dev tools |
| 3 | Packages | `pkg bootstrap` + `pkg update`; installs base, video and dev; records failures per package |
| 4 | System | dbus, video module in `kld_list`, keyboard and driver `xorg.conf.d` |
| 5 | User | Creates it with `pw` or adds it to `wheel` and `video` |
| 6 | Look and feel | GTK themes, icons and cursor (with SHA-256), fonts |
| 7 | Dotfiles | Copies to `~/.config`, backing up old configs |
| 8 | AstroNvim | Official template at a pinned commit |
| 9 | Login | LightDM with theme, `bspwm (AurTTY)` session and polkit rules |
| 10 | Terminal | oh-my-bash, ble.sh, fzf-tab, eza, zoxide, greeting, `.bashrc` |
| 11 | Operations | `atualizar`, `aurtty-update`, `aurtty-painel`, `devdb`; Bastille at boot |
| 12 | Tweaks | Picom on `xrender` for vesa/scfb; removes old pf config; summarizes warnings |

</details>

<details>
<summary><b><code>freebsd-bin/</code> shims</b></summary>

Several of them depend on the **`coreutils`** package (`gdate`, `gnustat`, `gshuf`). If it's removed, the bar and the wallpaper picker stop working.

| Shim | Replaces | How |
|---|---|---|
| `sed`, `date` | GNU sed/date | `gsed`, `gdate` |
| `stat`, `shuf` | coreutils | GNU versions (`stat` → `gnustat`) |
| `tac` | coreutils | `tail -r` from the base system |
| `flock` | util-linux | accepts only `flock <fd>` and ignores the lock |
| `systemctl` | systemd | `poweroff`, `reboot`, `suspend` via ConsoleKit2 |
| `uptime -p` | procps | computed from `kern.boottime` |
| `pidof` | procps | built on `pgrep -x` |
| `ip route show default` | iproute2 | `route -n get default` |
| `NetStatus` | polybar's `internal/network` | `netstat -I` on the default interface |
| `polybar-msg` | polybar IPC socket | falls back to polybar's FIFO queue when the socket is missing |
| `FsUsage` | polybar's `internal/fs` | `df -h` |

</details>

<details>
<summary><b>Pinned versions and checksums</b></summary>

Everything that comes from outside FreeBSD has a version and SHA-256 at the top of `install.sh`. The `baixar_verificado` (*verified download*) function aborts if a checksum doesn't match.

| Resource | Pin |
|---|---|
| gh0stzk dotfiles | commit `793f584` (`UPSTREAM` file) |
| JetBrainsMono Nerd Font | `v3.4.0` + SHA-256 |
| oh-my-bash | commit `abf8461` + SHA-256 |
| ble.sh | `v0.4.0-devel3` + SHA-256 |
| fzf-tab-completion | commit `7014e0a` + SHA-256 |
| AstroNvim template | commit `49a7161` + SHA-256 |
| Material Symbols Rounded | commit `10ecc14` + SHA-256 |
| GTK theme, icons and cursor | gh0stzk packages + SHA-256 |

`pkg` packages come from the official repository and are not pinned by the project.

</details>

<details>
<summary><b>Repository layout</b></summary>

```
freebsd-bspwm-aurtty/
├── install.sh            POSIX sh installer
├── UPSTREAM              URL + commit of the gh0stzk dotfiles
├── dotfiles/             GENERATED by tools/sincronizar-upstream.sh (do not edit)
│   ├── config/           bspwm, polybar, rofi, dunst, picom, alacritty...
│   ├── home/             .gtkrc-2.0, .icons
│   └── fonts/
├── extras/               the project's own pieces
│   ├── bspwm/            AurTTY desktop customizations, copied over the upstream files
│   ├── music/            mpd.conf and ncmpcpp config
│   ├── bash/             bashrc, fzf-tab-preview, universo/
│   ├── bin/              atualizar, devdb, aurtty-update, aurtty-painel
│   ├── installer/        bsddialog theme
│   ├── lightdm/          login screen theme and avatar
│   ├── walls/ fonts/ arte/ polybar/ firefox/ gsimplecal/ dock/
├── freebsd-bin/          GNU/Linux → FreeBSD shims
├── tools/                sincronizar-upstream.sh, gerar-wallpapers.py, gerar-icone-aurtty.py
└── docs/screenshots/
```

</details>

---

## 🩺 Troubleshooting

First step: `grep -iE 'error|erro' /var/log/freebsd-bspwm-aurtty.log`.

| Symptom | What to do |
|---|---|
| Packages failed at the end | Check the log and install them with `pkg install` |
| Video driver didn't load | Reboot; check `kldstat` and `sysrc -n kld_list` |
| No music / `No Music` on the bar | `pgrep -x musicpd`; log at `~/.config/mpd/log`. Songs go in `~/Music` |
| Timer says it couldn't schedule | The user must be in `operator`: `id`; fix with `pw groupmod operator -m <user>` and log in again |
| Bar shows `gdate: not found`, or the wallpaper picker has no thumbnails | `coreutils` is gone (usually because of `gdu`): `pkg install -y coreutils` |
| Rectangles behind icons, no terminal transparency | picom isn't running: check `pgrep picom` and `~/.xsession-errors`. If `picom.conf` got corrupted, copy it again from `dotfiles/config/bspwm/config/picom/` |
| Odd colors or transparency in a VM | Expected without a GPU: make sure picom is on `xrender` |
| LightDM doesn't show up | `sysrc -n lightdm_enable`, `service lightdm status`, `/var/log/lightdm/` |
| Wrong theme or avatar on the login screen | `/usr/local/etc/lightdm/lightdm-gtk-greeter.conf` |
| Terminal has no theme | The shell must be bash: `echo $SHELL` |
| `devdb` fails | `/var/log/devdb.log`, `bastille list`, `sockstat -4l` |
| Jail doesn't come back after boot | `sysrc -n bastille_enable` should print `YES` |
| An upgrade broke something | `atualizar --rollback` + `reboot` (ZFS), or option 8 in the boot menu |
| Dozens of boot environments after installing, or the one from before the install is gone | A tool takes a BE per package transaction, and the installer runs one per package. See [Boot environments during the install](#boot-environments-during-the-install-zfs) |
| `pkg-be-plugin` stopped making boot environments after an interrupted install | The install ended before the plugin was switched back on. Run `sh install.sh` again, or restore `/usr/local/etc/pkg/be.conf` as described in the same section |
| I want my old configs back | `~/.config-backup-<date>` |

---

## 🤝 Contributing

Issues and PRs are welcome, in English or Portuguese. Before sending one:

1. Test on a clean FreeBSD 14/15 VM (QEMU is enough).
2. Keep `install.sh` in POSIX `sh`, no bashisms.
3. **Don't edit `dotfiles/` by hand.** Change `extras/bspwm/` or `tools/sincronizar-upstream.sh` and regenerate.
4. Don't include secrets, passwords or keys.
5. Say in the PR what you tested and what the log showed.

```sh
tools/sincronizar-upstream.sh            # regenerate dotfiles/ at the UPSTREAM commit
tools/sincronizar-upstream.sh <commit>   # move to another gh0stzk commit
tools/gerar-wallpapers.py                # regenerate the wallpapers
tools/gerar-icone-aurtty.py              # regenerate the icon font
```

The project has no automated tests. Verification relies on the installer log, the checksums and a manual VM test.

New installer text goes through `L "English" "Português"` in `install.sh`, so both languages stay in step.

### 🤖 AI assistance

This project is developed with help from **Claude** (Anthropic): parts of the scripts, the FreeBSD ports of the desktop scripts, the translations, the docs and the demo video (editing, captions and an original synthesized soundtrack) were made with AI assistance, then tested on FreeBSD VMs and reviewed by the maintainer. Commits made this way carry a `Co-Authored-By: Claude` trailer.

<details>
<summary><b>Differences from the original (Arch)</b></summary>

- Only the **Emilia** theme and the **bar07** bar.
- No **eww** widgets yet (eww is in ports as `eww-x11`, but this setup doesn't use it): the music widget opens ncmpcpp instead, and the user card and welcome screen are left out. The clock calendar (gsimplecal) is an addition of this project.
- No battery or bluetooth modules (they read `/sys`). The updates module counts `pkg` upgrades instead of pacman/AUR.
- Mission Center is Linux-only: the RAM click opens gnome-system-monitor.
- **FreeBSD** logo on the active workspace instead of pacman. Black hole on the launcher icon (`extras/fonts/AurTTYIcons.otf`).
- Custom wallpapers and an optional fire palette.
- Shims in `freebsd-bin/` for the GNU/Linux tools.
- Databases in jails (`devdb`) instead of Docker, and rollback with boot environments (`atualizar`).
- Session in English (`LANG=en_US.UTF-8`). rofi menu without GTK demos, xterm and utilities.

</details>

---

## 📜 Credits and license

- Visuals (Emilia's bspwm, polybar, rofi, dunst, picom, scripts, GTK themes, icons, cursor and wallpapers): **[gh0stzk's dotfiles](https://github.com/gh0stzk/dotfiles)**, GPL-3.0. The files live in `dotfiles/` with their original headers.
- Black hole icon: original artwork, GPL-3.0. The avatar art (`extras/arte/`) was provided by the maintainer.
- ArchBSD/PacBSD tribute glyph: a reworking of the `arch` glyph from Material Design Icons (Apache-2.0).
- Fonts: JetBrainsMono Nerd Font, FontAwesome, Material Design Icons and Material Symbols (Google, Apache-2.0).
- oh-my-bash, ble.sh, fzf-tab-completion and AstroNvim belong to their respective authors.

A derivative work under the same **GPL-3.0** license (see [`LICENSE`](LICENSE)), maintained by AurTTY. Provided **without warranty**.
