# freebsd-bspwm-aurtty: greeting shown when the terminal opens
# Picks a random universe figure for every new terminal, drawn in colored blocks:
#   blackhole -> TON 618 black hole · pilares -> Pillars of Creation (M16) · andromeda -> M31
#   caranguejo -> Crab Nebula and its pulsar · etacarinae -> Homunculus · vycma -> VY Canis Majoris
#   jupiter -> Jupiter and the Galilean moons · marte -> Mars and Phobos · saturno -> Saturn and its rings
#   diamante -> 55 Cancri e, the "diamond planet"
# All are procedural (each folder's render.py). The stars twinkle until the 1st command.
# Next to it, the system info (fastfetch), neofetch style.
# Pin one: FIGURA_FIXA=<folder>. Turn off: FIGURA=0 (everything) or FIGURA_INFO=0 (info only) in ~/.bashrc,
# before the line that sources this file.
[[ -n ${NVIM-} || ${FIGURA-1} == 0 ]] && return

_UNIVERSO=~/.local/share/universo

# --- animated figure: the stars twinkle only until the 1st command, then the figure freezes ---
_figura_start() {
    [[ -n ${_FIG_DIR-} ]] || return
    command -v python3 >/dev/null || return
    _figura_stop
    local tty; tty=$(tty) || return
    python3 "$_UNIVERSO/figura_anim.py" "$$" "$tty" "$_FIG_DIR" 2 </dev/null >/dev/null 2>&1 &
    _FIG_PID=$!
    disown "$_FIG_PID" 2>/dev/null
}
# stop the animator BEFORE the command writes to the screen and restore scrolling to the full screen
_figura_stop() {
    [[ -n ${_FIG_PID-} ]] || return 0
    kill "$_FIG_PID" 2>/dev/null
    local i
    for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$_FIG_PID" 2>/dev/null || break; sleep 0.02; done
    _FIG_PID=
    printf '\e7\e[r\e8'
}
if declare -F blehook >/dev/null; then
    blehook PREEXEC-=_figura_stop 2>/dev/null
    blehook PREEXEC+=_figura_stop
    # Ctrl+L is a shortcut (not a command): PREEXEC doesn't fire, so stop the animator here too
    function ble/widget/figura-clear-screen { _figura_stop; ble/widget/clear-screen; }
    blehook/eval-after-load keymap_emacs 'ble-bind -m emacs -f C-l figura-clear-screen'
    blehook/eval-after-load keymap_vi 'ble-bind -m vi_imap -f C-l figura-clear-screen; ble-bind -m vi_nmap -f C-l figura-clear-screen'
fi
figura() {
    case $1 in
        off) _figura_stop ;;
        on)  if [[ -n ${_FIG_DIR-} ]]; then printf '\e[H\e[2J'; printf '\e[%d;1H' "$_FIG_RES"; _figura_start
             else echo "this figure is not animated (open a new terminal)"; fi ;;
        *)   echo "usage: figura on|off  (twinkles until the next command)" ;;
    esac
}

# figure with the info on the right, vertically centered (caller's "info" array).
# Each figure line is 58 columns wide (2 of indent + 56 of image).
_fig_com_info() {
    local -a fl; mapfile -t -n 16 fl < "$1"
    local t=${#info[@]} i j linha right
    local off=$(( (16 - t) / 2 )); (( off < 0 )) && off=0
    for (( i = 0; i < 16; i++ )); do
        linha=${fl[i]-}
        [[ -z $linha ]] && printf -v linha '%58s' ''
        j=$((i - off)) right=
        (( j >= 0 && j < t )) && right="    ${info[j]}"
        printf '%s\e[0m%s\e[0m\n' "$linha" "$right"
    done
}

_universo_greeting() {
    _figura_stop; unset _FIG_DIR _FIG_RES
    # folder|title|title color (R;G;B)|animated (1/0)
    local figuras=(
        "blackhole|TON 618|255;190;60|0"
        "pilares|PILLARS OF CREATION|110;205;215|1"
        "andromeda|ANDROMEDA (M31)|170;185;255|1"
        "caranguejo|CRAB NEBULA (M1) · PULSAR|255;140;90|1"
        "etacarinae|ETA CARINAE · HOMUNCULUS|240;170;120|1"
        "vycma|VY CANIS MAJORIS|255;95;60|1"
        "jupiter|JUPITER AND THE GALILEAN MOONS|230;190;140|1"
        "marte|MARS AND PHOBOS|230;110;70|1"
        "saturno|SATURN AND ITS RINGS|235;210;150|1"
        "diamante|55 CANCRI E · DIAMOND PLANET|170;215;255|1"
    )
    local fig=${figuras[RANDOM % ${#figuras[@]}]} f
    # FIGURA_FIXA=caranguejo (folder name) always shows the same one
    for f in "${figuras[@]}"; do [[ ${f%%|*} == "${FIGURA_FIXA-}" ]] && fig=$f; done
    local nome titulo cor anim
    IFS='|' read -r nome titulo cor anim <<< "$fig"
    local dir=$_UNIVERSO/$nome/frames
    local frames=("$dir"/*.ansi)
    local cols=${COLUMNS:-$(tput cols 2>/dev/null || echo 80)}
    local lines=${LINES:-$(tput lines 2>/dev/null || echo 24)}
    local n=16   # figure height (56 columns of image + 2 of indent)

    # system info (fastfetch): beside the figure if it fits, otherwise below the title
    local -a info=() info_baixo=()
    if [[ ${FIGURA_INFO-1} != 0 ]] && command -v fastfetch >/dev/null; then
        mapfile -t info < <(fastfetch --logo none --pipe false \
            -s Title:Separator:Kernel:Uptime:Packages:Shell:WM:Terminal:CPU:Memory:Disk:Break:Colors 2>/dev/null)
        while (( ${#info[@]} )) && [[ -z ${info[-1]//[[:space:]]/} ]]; do unset 'info[-1]'; done
        local l plain larg=0 _ext; _ext=$(shopt -p extglob); shopt -s extglob
        for l in "${info[@]}"; do
            plain=${l//$'\e'\[*([0-9;?])[a-zA-Z]/}
            (( ${#plain} > larg )) && larg=${#plain}
        done
        eval "$_ext"
        if (( cols < 58 + 4 + larg )); then info_baixo=("${info[@]}"); info=(); fi
    fi

    if [[ -r ${frames[0]} ]] && (( cols >= 58 )); then
        if [[ -t 1 ]] && (( anim )) && (( cols >= 60 && lines >= n + 10 )); then
            # figure pinned at the top (lines 2..n+1), stars twinkling in the background
            printf '\e[H\e[2J\n'; _fig_com_info "${frames[0]}"
            _FIG_DIR=$dir _FIG_RES=$((n + 2))
            _figura_start
        else
            printf '\n'; _fig_com_info "${frames[-1]}"
        fi
    else
        info_baixo+=("${info[@]}")   # terminal too narrow for the figure: info only
    fi

    local dias=(Sunday Monday Tuesday Wednesday Thursday Friday Saturday)
    local meses=(January February March April May June July August September October November December)
    local dw d m hm
    read -r dw d m hm < <(date '+%w %e %m %H:%M')
    printf '\n  \e[1;38;2;%sm%s\e[0m\e[38;5;245m  ·  %s, %s %s · %s\e[0m\n\n' \
        "$cor" "$titulo" "${dias[dw]}" "${d// /}" "${meses[10#$m-1]}" "$hm"
    (( ${#info_baixo[@]} )) && printf '  %s\e[0m\n' "${info_baixo[@]}" && printf '\n'
}
_universo_greeting
unset -f _universo_greeting _fig_com_info
