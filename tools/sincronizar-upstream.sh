#!/usr/bin/env bash
# Builds the dotfiles/ folder from gh0stzk's dotfiles (GPL-3.0),
# with only the Emilia theme, already adapted to FreeBSD.
# Usage (on the maintainer's machine): tools/sincronizar-upstream.sh [commit]
#   UPSTREAM_LOCAL=~/dotfiles tools/sincronizar-upstream.sh   (fetch from a local clone)
set -euo pipefail

UPSTREAM=https://github.com/gh0stzk/dotfiles
COMMIT=${1:-793f584892f1041c7703be6a48faa018502dc27a}

RAIZ=$(cd "$(dirname "$0")/.." && pwd)
DEST="$RAIZ/dotfiles"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo ">> downloading $UPSTREAM @ $COMMIT"
git -C "$TMP" init -q
# UPSTREAM_LOCAL=<local clone of gh0stzk/dotfiles> avoids downloading everything again
git -C "$TMP" remote add origin "${UPSTREAM_LOCAL:-$UPSTREAM}"
git -C "$TMP" fetch -q --depth 1 origin "$COMMIT"
git -C "$TMP" checkout -q FETCH_HEAD
U="$TMP"

rm -rf "$DEST"
mkdir -p "$DEST/config" "$DEST/home" "$DEST/fonts"

# --- bspwm: only Emilia, only bar07, no eww (it is in ports as eww-x11,
# but the widgets have not been adapted yet) and no animated wallpapers ---
cp -a "$U/config/bspwm" "$DEST/config/bspwm"
B="$DEST/config/bspwm"
rm -rf "$B/eww"
find "$B/rices" -mindepth 1 -maxdepth 1 ! -name emilia -exec rm -rf {} +
find "$B/bars" -mindepth 1 -maxdepth 1 ! -name bar07 -exec rm -rf {} +
rm -f "$B"/config/assets/*.mp4
rm -f "$B"/rices/emilia/preview.webp "$B"/bars/bar07/preview-bar.webp

# Theme.sh modules for programs we do not install
for m in 05-kitty 05-ghostty 05-st 06-eww 06-firefox 07-geany 07-nvim 08-mpv 09-zathura; do
  rm -f "$B/config/modules/$m.sh"
done
rm -f "$B"/config/modules/*.disabled

echo emilia > "$B/.rice"
echo alacritty > "$B/config/.term"

# AurTTY desktop customizations (the same environment as the maintainer's Arch):
# PowerMenu with icons and timer, tabbed launcher, Updates, music (MPD),
# Plank, CloseFX/MoveResize, etc. The files in extras/bspwm/ replace the
# upstream ones and are already adapted to FreeBSD; the tweaks below still apply.
cp -R "$RAIZ/extras/bspwm/." "$B/"

# bspwmrc: GNU/Linux shims in PATH, no eww (unused for now)/lxpolkit, with pulseaudio
awk '
  /^export PATH=/ { print "export PATH=\"$HOME/.config/bspwm/freebsd-bin:$HOME/.config/bspwm/bin:$PATH\""; next }
  /eww/ || /lxpolkit/ { next }
  # pulseaudio before the bar: otherwise the polybar volume module starts empty
  /^# Load current theme/ { print "# Start pulseaudio (before polybar, for the volume module)"; print "pulseaudio --check 2>/dev/null || pulseaudio --start --exit-idle-time=-1"; print ""; print; next }
  { print }
' "$B/bspwmrc" > "$B/bspwmrc.new" && mv "$B/bspwmrc.new" "$B/bspwmrc"
chmod +x "$B/bspwmrc"

# bar07: same layout as the AurTTY desktop on Arch (MPD player and controls
# on the left, updates on the right). Battery and bluetooth are dropped: they read /sys, which FreeBSD lacks.
sed -i 's/^modules-left = .*/modules-left = launcher dots bi cpu_bar bd sep bi memory_bar bd sep bi filesystem bd sep mplayer sep bi mpd_control bd sep layout sep colorpicker/' \
  "$B/bars/bar07/config.ini"
sed -i 's/^modules-right = .*/modules-right = bi network bd sep bi pulseaudio bd sep bi updates bd sep bi date bd sep tray sep power/' \
  "$B/bars/bar07/config.ini"
grep -q 'mplayer sep bi mpd_control' "$B/bars/bar07/config.ini" && grep -q 'bi updates bd' "$B/bars/bar07/config.ini" ||
  { echo "bar07: module layout not applied" >&2; exit 1; }
# fixed widths: changing numbers do not make the bar "jump"
awk '
  /^\[module\// { sec = $0 }
  sec == "[module/cpu_bar]" && /^label = / { print "label = \"%percentage:3%%\""; next }
  sec == "[module/memory_bar]" && /^label = / { print "label = \"%used:9%\""; next }
  { print }
' "$B/bars/bar07/modules.ini" > "$B/bars/bar07/modules.ini.new" && mv "$B/bars/bar07/modules.ini.new" "$B/bars/bar07/modules.ini"

# bar07: internal/fs and internal/network do not work on FreeBSD -> custom/script
# (keeps the original icons and colors, only swaps the data source)
awk '
  /^\[module\// { sec = $0 }
  sec == "[module/filesystem]" {
    if ($0 ~ /^type =/)              { print "type = custom/script"; print "exec = FsUsage /"; next }
    if ($0 ~ /^(mount-0|fixed-values|format-unmounted|label-unmounted)/) next
    sub(/^format-mounted/, "format"); sub(/<label-mounted>/, "<label>"); sub(/^label-mounted =.*/, "label = %output:9%"); sub(/^label-mounted/, "label")
  }
  sec == "[module/network]" {
    if ($0 ~ /^type =/)              { print "type = custom/script"; print "exec = NetStatus"; next }
    if ($0 ~ /^(interface|accumulate-stats|unknown-as-up|speed-unit|format-disconnected|label-disconnected)/) next
    if ($0 ~ /^interval/)            { print "interval = 3"; next }
    sub(/^format-connected/, "format"); sub(/<label-connected>/, "<label>"); sub(/%netspeed%/, "%output:7%"); sub(/^label-connected/, "label")
  }
  { print }
' "$B/bars/bar07/modules.ini" > "$B/bars/bar07/modules.ini.new" && mv "$B/bars/bar07/modules.ini.new" "$B/bars/bar07/modules.ini"

# bar clicks (aurtty-painel, installed by install.sh):
# RAM opens gnome-system-monitor (A1) and btop (A3); disk opens baobab (A1) and ncdu (A3)
awk '
  function clicavel(cmd) { sub(/= "/, "= \"%{A1:" cmd ":}"); sub(/"$/, "%{A}\"") }
  /^\[module\// { sec = $0 }
  sec == "[module/memory_bar]" && /^format-prefix = "/ { sub(/= "/, "= \"%{A1:aurtty-painel ram:}%{A3:aurtty-painel processos:}"); sub(/"$/, "%{A}%{A}\"") }
  sec == "[module/memory_bar]" && /^format = <label>/ { print "format = %{A1:aurtty-painel ram:}%{A3:aurtty-painel processos:}<label>%{A}%{A}"; next }
  sec == "[module/filesystem]" && /^format-prefix = "/ { sub(/= "/, "= \"%{A1:aurtty-painel disco:}%{A3:aurtty-painel pastas:}"); sub(/"$/, "%{A}%{A}\"") }
  sec == "[module/filesystem]" && /^format = <label>/ { print "format = %{A1:aurtty-painel disco:}%{A3:aurtty-painel pastas:}<label>%{A}%{A}"; next }
  { print }
' "$B/bars/bar07/modules.ini" > "$B/bars/bar07/modules.ini.new" && mv "$B/bars/bar07/modules.ini.new" "$B/bars/bar07/modules.ini"
for m in "aurtty-painel ram" "aurtty-painel disco"; do
  grep -q "A1:$m:" "$B/bars/bar07/modules.ini" || { echo "bar07: click '$m' not applied" >&2; exit 1; }
done
for m in "aurtty-painel pastas" "aurtty-painel processos"; do
  grep -q "A3:$m:" "$B/bars/bar07/modules.ini" || { echo "bar07: right click '$m' not applied" >&2; exit 1; }
done

# clock: click opens/closes the calendar (OpenApps --calendar -> gsimplecal,
# instead of the eww widget); no alternate date, as on the AurTTY desktop
awk '
  /^\[module\// { sec = $0 }
  sec == "[module/date]" && /^date-alt = / { next }
  sec == "[module/date]" && /^format = / { print "format = %{A1:OpenApps --calendar:}<label>%{A}"; next }
  { print }
' "$B/bars/bar07/modules.ini" > "$B/bars/bar07/modules.ini.new" && mv "$B/bars/bar07/modules.ini.new" "$B/bars/bar07/modules.ini"

# clock calendar and bar panels (AurTTY-Panel) floating; otherwise bspwm
# tiles them next to the windows
awk '
  /^    pavucontrol\)/ { print "    Gsimplecal)"; print "        result \"state=floating sticky=on\""; print "        ;;" }
  /^    pavucontrol\)/ { print "    AurTTY-Panel)"; print "        result \"state=floating $(centered 1280 760)\""; print "        ;;" }
  { print }
' "$B/bin/ExternalRules" > "$B/bin/ExternalRules.new" && mv "$B/bin/ExternalRules.new" "$B/bin/ExternalRules"
chmod +x "$B/bin/ExternalRules"
grep -q Gsimplecal "$B/bin/ExternalRules" && grep -q AurTTY-Panel "$B/bin/ExternalRules" ||
  { echo "ExternalRules: calendar/panel rules not applied" >&2; exit 1; }

# Bar launcher: black hole (our own AurTTY Icons font, U+E000) in red
# active workspace: FreeBSD logo (glyph nf-linux-freebsd U+F30C from JetBrainsMono Nerd Font) instead of pacman
sed -i 's/^font-4 = .*/&\nfont-5 = "AurTTY Icons:size=18;5"\nfont-6 = "JetBrainsMono Nerd Font Propo:size=11;3"/' "$B/bars/bar07/config.ini"
awk '
  /^\[module\// { sec = $0 }
  sec == "[module/launcher]" && /^label = / { print "label = \xee\x80\x80"; next }
  sec == "[module/launcher]" && /^label-font = / { print "label-font = 6"; next }
  sec == "[module/bspwm]" && /^label-focused = / { print "label-focused = \xef\x8c\x8c"; print "label-focused-font = 7"; next }
  sec == "[module/bspwm]" && /^label-focused-foreground = / { print "label-focused-foreground = ${color.blue-arch}"; next }
  { print }
' "$B/bars/bar07/modules.ini" > "$B/bars/bar07/modules.ini.new" && mv "$B/bars/bar07/modules.ini.new" "$B/bars/bar07/modules.ini"
sed -i 's/^arch_icon=.*/arch_icon="#e8303a"   # AurTTY icon (black hole)/' "$B/rices/emilia/theme-config.bash"
# slightly transparent terminal (Theme.sh applies it to alacritty.toml)
sed -i 's/^P_TERM_OPACITY=.*/P_TERM_OPACITY="0.8"\t# Terminal transparency. Range: 0.1 - 1.0 (1.0 = disabled)/' "$B/rices/emilia/theme-config.bash"

# Our own wallpapers (tools/gerar-wallpapers.py) in Emilia; FreeBSD dark becomes the default
cp "$RAIZ"/extras/walls/*.webp "$B/rices/emilia/walls/"
sed -i 's|^DEFAULT_WALL=.*|DEFAULT_WALL="$HOME/.config/bspwm/rices/emilia/walls/aurtty-freebsd-dark.webp"|' "$B/rices/emilia/theme-config.bash"

# Optional fire palette for the bar (off: the bar uses the Emilia colors).
# To enable: in bars/bar07/config.ini replace "include-file = ../colors.ini" with "include-file = fogo.ini"
cp "$RAIZ/extras/polybar/fogo.ini" "$B/bars/bar07/fogo.ini"

# Theme.sh: waits at most 3s for polybar to exit, then forces it (on FreeBSD
# polybar-msg sometimes cannot find the IPC channel and the reload hung forever)
awk '
  /^wait_for_termination\(\) \{/ { inwait = 1 }
  inwait && /while pgrep -f "\$process_name"/ {
    print "    local n=0"
    print "    while pgrep -f \"$process_name\" >/dev/null; do"
    print "        n=$((n + 1))"
    print "        [ \"$n\" -ge 10 ] && { pkill -9 -f \"$process_name\"; break; }"
    getline; print; next
  }
  inwait && /^}/ { inwait = 0 }
  { print }
' "$B/bin/Theme.sh" > "$B/bin/Theme.sh.new" && mv "$B/bin/Theme.sh.new" "$B/bin/Theme.sh"
chmod +x "$B/bin/Theme.sh"

# PowerMenu: a single click runs the option (rofi defaults to double click, and
# a single click only selected it: "click and nothing happens")
sed -i 's|^\trofi -dmenu \\$|\trofi -dmenu -me-select-entry "" -me-accept-entry MousePrimary \\|' "$B/bin/PowerMenu"
grep -q 'me-accept-entry MousePrimary' "$B/bin/PowerMenu" || { echo "PowerMenu: click rule not applied" >&2; exit 1; }

# --- other programs ---
for d in alacritty dunst jgmenu clipcat gtk-3.0; do
  cp -a "$U/config/$d" "$DEST/config/$d"
done
sed -i 's/^opacity = .*/opacity = 0.8/' "$DEST/config/alacritty/alacritty.toml"
# jgmenu: only the Emilia theme exists, so the "Themes" submenu goes (the entry and
# the theme list); the "User Card" is an eww widget (not used yet)
awk -F, '
  $2 == "^checkout(rices)" { pula_sep = 1; next }
  pula_sep && /^\^sep\(\)/ { pula_sep = 0; next }
  { pula_sep = 0 }
  /^\^tag\(rices\)/ { r = 1; next }
  r && /^\^sep\(\)/ { r = 0; next }
  r { next }
  $2 == "OpenApps --usercard" { next }
  { print }
' "$DEST/config/jgmenu/prepend.csv" > "$DEST/config/jgmenu/prepend.csv.new" &&
  mv "$DEST/config/jgmenu/prepend.csv.new" "$DEST/config/jgmenu/prepend.csv"
cp -a "$U/home/.gtkrc-2.0" "$U/home/.icons" "$DEST/home/"

# --- fonts used by the bar ---
for f in FontAwesome6-Free-Solid.otf MaterialDesignIconsDesktop.ttf MesloLGS_NF_Regular.ttf; do
  cp "$U/misc/fonts/$f" "$DEST/fonts/"
done

# --- FreeBSD shims (ours, not from upstream) ---
cp -a "$RAIZ/freebsd-bin" "$B/freebsd-bin"
cp "$RAIZ"/extras/fonts/* "$DEST/fonts/"

cp "$U/LICENSE" "$RAIZ/LICENSE"
printf '%s\n%s\n' "$UPSTREAM" "$COMMIT" > "$RAIZ/UPSTREAM"
echo ">> done: $(du -sh "$DEST" | cut -f1) in dotfiles/"
