#!/bin/sh
# freebsd-bspwm-aurtty: FreeBSD post-install for development, with bspwm.
# Look based on the Emilia theme (credits and license in the README; GPL-3.0).
#
# Usage, as root on a fresh FreeBSD:
#   pkg install -y git && git clone https://github.com/RobertoBarbosa-AurTTY/freebsd-bspwm-aurtty
#   cd freebsd-bspwm-aurtty && sh install.sh
#
# Update an existing install (reuses the saved answers):
#   aurtty-update                 # git pull + sh install.sh --update
#   sh install.sh --update        # only reapplies the version in this folder
#
# Language: English or Portuguese, asked on the first screen.
# AURTTY_LANG=en|pt skips the question.
set -eu

RAIZ=$(cd "$(dirname "$0")" && pwd)
DOT="$RAIZ/dotfiles"
LOG=/var/log/freebsd-bspwm-aurtty.log
CONF_SALVO=/usr/local/etc/freebsd-bspwm-aurtty.conf   # answers from the last install

# pkg-be-plugin (ports-mgmt/pkg-be-plugin) creates a boot environment before
# every pkg transaction; this script runs dozens of them. Pausing = writing
# BE_PLUGIN_ENABLED = false to be.conf only while the installer runs.
BE_CONF=/usr/local/etc/pkg/be.conf
BE_SALVO=$BE_CONF.aurtty-orig        # original be.conf, while the plugin is paused
BE_AUSENTE=$BE_CONF.aurtty-absent    # marker: there was no be.conf
BE_PLUGIN=0                          # 1: root on ZFS and pkg-be-plugin installed
PAUSAR_BE=0                          # 1: pause the plugin during the install
BE_ESCOLHA=pause                     # default answer to the question (pause|keep)

# ---------- language (en|pt) ----------
# AURTTY_LANG wins; otherwise the language saved by the last install (installs
# from before this option were in Portuguese); otherwise the environment's ($LANG).
PERGUNTAR_IDIOMA=1
IDIOMA=${AURTTY_LANG:-}
if [ -n "$IDIOMA" ]; then
  PERGUNTAR_IDIOMA=0
elif [ -r "$CONF_SALVO" ]; then
  IDIOMA=$(sed -n "s/^IDIOMA='\{0,1\}\([a-z]*\)'\{0,1\}$/\1/p" "$CONF_SALVO" | head -n 1)
  [ -n "$IDIOMA" ] || IDIOMA=pt
fi
if [ -z "$IDIOMA" ]; then
  case ${LC_ALL:-${LC_MESSAGES:-${LANG:-}}} in pt*) IDIOMA=pt ;; *) IDIOMA=en ;; esac
fi
case $IDIOMA in en|pt) ;; *) IDIOMA=en ;; esac

L() { # L "english" "português" -> the text in the chosen language
  if [ "$IDIOMA" = pt ]; then printf '%s' "$2"; else printf '%s' "$1"; fi
}

MODO=instalar
case ${1:-} in
  --update|--atualizar|-u) MODO=atualizar ;;
  -h|--help)
    if [ "$IDIOMA" = pt ]; then
      cat <<'AJUDA'
uso: sh install.sh [--atualizar]

  (sem opção)     instala, fazendo as perguntas
  --atualizar     reaplica configs, temas, scripts e pacotes novos usando as
                  respostas salvas em /usr/local/etc/freebsd-bspwm-aurtty.conf
                  (sem perguntas; as configs atuais vão para um backup)

O comando aurtty-update faz git pull do repositório e roda o --atualizar.
Idioma: AURTTY_LANG=en ou AURTTY_LANG=pt pula a pergunta.
AJUDA
    else
      cat <<'HELP'
usage: sh install.sh [--update]

  (no option)     install, asking the questions
  --update        reapply configs, themes, scripts and new packages using the
                  answers saved in /usr/local/etc/freebsd-bspwm-aurtty.conf
                  (no questions; the current configs are backed up first)

The aurtty-update command runs git pull on the repository and then --update.
Language: AURTTY_LANG=en or AURTTY_LANG=pt skips the question.
HELP
    fi
    exit 0 ;;
  "") ;;
  *) echo "$(L "unknown option: $1 (see sh install.sh --help)" "opção desconhecida: $1 (veja sh install.sh --help)")" >&2; exit 2 ;;
esac

# Pinned external resources (version + sha256)
GH0STZK_PKGS=https://gh0stzk.github.io/pkgs/x86_64
TEMA_GTK="gh0stzk-gtk-themes-1.0-1-any.pkg.tar.zst 98c8192717126744a5b7c025ae01d0afc3a493460a938adb7123650db38f7574"
TEMA_ICONES="gh0stzk-icons-tokyo-night-1.0-0-any.pkg.tar.zst 3a2b49bee84bce10bd0207d67107d536e8e5d2528d3a768e94bceda104671c5f"
TEMA_CURSOR="gh0stzk-cursor-qogirr-1.0-1-any.pkg.tar.zst e75ccb3ca87a2d4d1e3acff824b58f945b01fb78e506df9af17fd57dc753d062"
NERDFONT_URL=https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/JetBrainsMono.tar.xz
NERDFONT_SHA=ef552a3e638f25125c6ad4c51176a6adcdce295ab1d2ffacf0db060caf8c1582
OMB_URL=https://codeload.github.com/ohmybash/oh-my-bash/tar.gz/abf846186ab0a8a41ec5888e827ece6277dfe446
OMB_SHA=aedeaafe48c9da52a2c8e338842cd7f2f784f81442aca53bb59dad3b2af34c97
# Material Symbols Rounded (Google, Apache-2.0): PowerMenu icons
MSYMBOLS_URL='https://raw.githubusercontent.com/google/material-design-icons/10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7/variablefont/MaterialSymbolsRounded%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf'
MSYMBOLS_SHA=7e74e36533ccee12c2b81e75bfcf3ccf123d3bb7e7e46d65d94445f23db0c97c
BLE_URL=https://github.com/akinomyoga/ble.sh/releases/download/v0.4.0-devel3/ble-0.4.0-devel3.tar.xz
BLE_SHA=c8612ee612bc6b10dbfd6e85c6cbdfd7caf152a12d1f9de22ea0a9d735b3080c
FZFTAB_URL=https://codeload.github.com/lincheney/fzf-tab-completion/tar.gz/7014e0a7cd68fe3530e2f58c45740d17e98f05b8
FZFTAB_SHA=eec482c89e536884c5101d20944905e93d864b2c22404d01381d4e80f9cbf718
# AstroNvim: official template at a pinned commit (sha256 of the tarball)
ASTRONVIM_URL=https://codeload.github.com/AstroNvim/template/tar.gz/49a7161b776f8bc6c23508819ea1ad4e7b359bee
ASTRONVIM_SHA=8941afa733b63a07ba8626dd9daa91728365c411e73ed6a389d35dfc50c2202b

PACOTES="xorg bspwm sxhkd polybar picom rofi dunst alacritty feh xsettingsd jgmenu clipcat
xdo xdotool jq ImageMagick7 maim xclip pamixer playerctl pavucontrol pulseaudio
i3lock-color webp webp-pixbuf-loader bash gsed coreutils git curl dbus jetbrains-mono noto-basic
papirus-icon-theme eza zoxide fzf bat gawk gnugrep fastfetch python3
firefox thunar thunar-archive-plugin gsimplecal xdg-user-dirs neovim ripgrep fd-find
btop htop ncdu gnome-system-monitor baobab musicpd musicpc ncmpcpp plank libnotify"

# backend development tools (optional). The py3xx-* ones are added later,
# with the repository's default python version. No Docker on FreeBSD.
DEV_PKGS="lazygit tmux gh mise uv go-yq xh python3 node22 npm-node22 deno
sqlite3 postgresql17-client mariadb114-client valkey hs-ShellCheck bastille"
DEV_PY="httpie pgcli pre-commit"

# ---------- interface ----------
# With a terminal and bsddialog (FreeBSD 14+ base), the questions and the progress
# are screens with the theme from extras/installer. Without a terminal, without
# bsddialog or with AURTTY_TEXTO=1, the same questions appear as plain text.
UI=texto
if [ -z "${AURTTY_TEXTO:-}" ] && [ -t 0 ] && [ -t 1 ] && command -v bsddialog >/dev/null 2>&1; then
  UI=dialog
fi
TEMA_UI="$RAIZ/extras/installer/bsddialog.theme"
FUNDO="freebsd-bspwm-aurtty  |  FreeBSD $(uname -r)  |  $(uname -m)"
LARG=66            # window width (fits the 80x25 console)
INSTALANDO=0       # 1 after confirmation: output goes to the log
ERRO_MOSTRADO=0
TMP=""

# VGA console in text mode (BIOS boot): the card's font (CP437) has no ã/õ
CP437=0
case $(tty 2>/dev/null) in
  /dev/ttyv*) if grep -qs '^VT(vga): text' /var/run/dmesg.boot; then CP437=1; fi ;;
esac

cor() { if [ -t 1 ]; then printf '\033[%sm%s\033[0m\n' "$1" "$2"; else printf '%s\n' "$2"; fi; }
titulo() { echo; cor '1;35' "==> $*"; }
info() { cor '0;36' "    $*"; }

_t() { # text adapted to the console font
  if [ "$CP437" -eq 1 ]; then
    printf '%s' "$1" | sed 's/ã/a/g; s/õ/o/g; s/Ã/A/g; s/Õ/O/g; s/Á/A/g; s/À/A/g; s/Â/A/g; s/Ê/E/g; s/Í/I/g; s/Ó/O/g; s/Ô/O/g; s/Ú/U/g'
  else
    printf '%s' "$1"
  fi
}

_linhas() { # prints a text with "\n" as indented lines (text mode)
  printf '%s\n' "$1" | awk '{ n = split($0, l, /\\n/); for (i = 1; i <= n; i++) print "    " l[i] }'
}

dlg() { # dlg "title" --<dialog> ...  -> output in $RESPOSTA, returns bsddialog's exit code
  _dt=$(_t "$1"); shift
  _dn=$#
  while [ "$_dn" -gt 0 ]; do set -- "$@" "$(_t "$1")"; shift; _dn=$((_dn - 1)); done
  _drc=0
  RESPOSTA=$(bsddialog --load-theme "$TEMA_UI" --backtitle "$(_t "$FUNDO")" \
    --title " $_dt " "$@" 2>&1 </dev/tty >/dev/tty) || _drc=$?
  return "$_drc"
}

erro() {
  if [ "$UI" = dialog ] && [ "$INSTALANDO" -eq 1 ]; then
    printf '%s: %s\n' "$(L ERROR ERRO)" "$*"
    ERRO_MOSTRADO=1
    dlg "$(L Error Erro)" --msgbox "$*\n\n$(L "Details in the log" "Detalhes no log"): $LOG" 0 "$LARG" || true
    clear </dev/tty >/dev/tty 2>&1 || true
    printf '%s: %s (log: %s)\n' "$(L ERROR ERRO)" "$*" "$LOG" >&4
  else
    cor '1;31' "$(L ERROR ERRO): $*" >&2
  fi
  exit 1
}

perguntar() { # perguntar "text" default -> $RESPOSTA (text mode)
  RESPOSTA=""
  printf '\033[1;34m?\033[0m %s [%s]: ' "$1" "$2"
  read -r RESPOSTA </dev/tty || true
  [ -n "$RESPOSTA" ] || RESPOSTA=$2
}

sim() { # sim "text" s|n (text mode; in English shows y/n)
  _sd=$2; [ "$IDIOMA" = en ] && { [ "$_sd" = s ] && _sd=y; }
  perguntar "$1 ($(L y/n s/n))" "$_sd"
  case $RESPOSTA in [sSyY]*) return 0 ;; *) return 1 ;; esac
}

sair_se_quiser() { # after "Quit" or Esc on a screen
  if dlg "$(L Quit Sair)" --yes-label "$(L Quit Sair)" --no-label "$(L Back Voltar)" --default-no \
    --yesno "$(L "Quit the installer?\n\nNothing has been changed on the system so far." "Sair do instalador?\n\nNada foi alterado no sistema até aqui.")" 9 "$LARG"; then
    clear </dev/tty >/dev/tty 2>&1 || true
    _t "$(L "Installation cancelled. Nothing was changed." "Instalação cancelada. Nada foi alterado.")"; echo
    exit 0
  fi
}

ui_aviso() { # ui_aviso "text"
  if [ "$UI" = dialog ]; then
    dlg "$(L Warning Atenção)" --msgbox "$1" 0 "$LARG" || true
  else
    cor '1;33' "$(_linhas "$1")"
  fi
}

ui_input() { # ui_input title text default -> $RESPOSTA
  if [ "$UI" = dialog ]; then
    until dlg "$1" --ok-label "$(L Next Próximo)" --cancel-label "$(L Quit Sair)" --inputbox "$2" 0 "$LARG" "$3"; do sair_se_quiser; done
  else
    echo; _linhas "$2"; perguntar "$1" "$3"
  fi
}

ui_senha() { # ui_senha title text -> $RESPOSTA (no echo)
  if [ "$UI" = dialog ]; then
    until dlg "$1" --insecure --ok-label "$(L Next Próximo)" --cancel-label "$(L Quit Sair)" --passwordbox "$2" 0 "$LARG"; do sair_se_quiser; done
  else
    printf '\033[1;34m?\033[0m %s: ' "$1"
    RESPOSTA=""; stty -echo </dev/tty; read -r RESPOSTA </dev/tty || true; stty echo </dev/tty; echo
  fi
}

ui_menu() { # ui_menu title text default tag desc [tag desc]... -> $RESPOSTA
  _mt=$1; _mx=$2; _mp=$3; shift 3
  if [ "$UI" = dialog ]; then
    until dlg "$_mt" --default-item "$_mp" --ok-label "$(L Choose Escolher)" --cancel-label "$(L Quit Sair)" \
      --menu "$_mx" 0 "$LARG" 0 "$@"; do sair_se_quiser; done
    return 0
  fi
  echo; _linhas "$_mx"
  _tags=" "
  while [ $# -ge 2 ]; do info "  $1) $2"; _tags="$_tags$1 "; shift 2; done
  while :; do
    perguntar "$_mt" "$_mp"
    case $_tags in *" $RESPOSTA "*) return 0 ;; esac
    cor '1;31' "    $(L "invalid option" "opção inválida"): $RESPOSTA"
  done
}

ui_check() { # ui_check title text tag desc on|off [...] -> $RESPOSTA with the checked tags
  _ct=$1; _cx=$2; shift 2
  if [ "$UI" = dialog ]; then
    until dlg "$_ct" --ok-label "$(L Next Próximo)" --cancel-label "$(L Quit Sair)" \
      --checklist "$_cx" 0 "$LARG" 0 "$@"; do sair_se_quiser; done
    RESPOSTA=$(printf '%s' "$RESPOSTA" | tr -d "\"'")
    return 0
  fi
  _sel=""
  while [ $# -ge 3 ]; do
    _pd=n; [ "$3" = on ] && _pd=s
    if sim "$2?" "$_pd"; then _sel="$_sel $1"; fi
    shift 3
  done
  RESPOSTA=$_sel
}

marcado() { # marcado tag "list" -> 0 if the tag is in the list
  case " $2 " in *" $1 "*) return 0 ;; *) return 1 ;; esac
}

# ---------- progress ----------
# ETAPAS: "weight:name", one per line, in the order they run. The weight splits
# the overall bar (the packages take most of the time).
ETAPAS=""
ETAPA=0
PCT=0
etapa() { # etapa "name": starts the next step
  ETAPA=$((ETAPA + 1))
  titulo "$1"
  progresso 0 ""
}

progresso() { # progresso step_pct "detail"
  PCT=$1
  [ "$UI" = dialog ] || return 0
  _pp=$1; _pdet=$2
  _ptot=0; _pfeito=0; _pi=0
  set --
  _pifs=$IFS; IFS='
'
  for _pe in $ETAPAS; do
    _pi=$((_pi + 1)); _peso=${_pe%%:*}; _nome=${_pe#*:}
    _ptot=$((_ptot + _peso))
    if [ "$_pi" -lt "$ETAPA" ]; then
      _pfeito=$((_pfeito + _peso * 100)); set -- "$@" "  $_nome" 100
    elif [ "$_pi" -eq "$ETAPA" ]; then
      _pfeito=$((_pfeito + _peso * _pp)); set -- "$@" "> $_nome" "$_pp"
    else
      set -- "$@" "  $_nome" 0
    fi
  done
  IFS=$_pifs
  dlg "$(L Installing Instalando)" --mixedgauge "\n${_pdet:- }\n\nLog: $LOG" 0 "$LARG" "$((_pfeito / _ptot))" "$@" || true
}

# ---------- pkg-be-plugin: pause and restore ----------
detectar_be() { # BE_PLUGIN=1 if root is on ZFS and pkg-be-plugin is installed
  BE_PLUGIN=0
  [ "$(mount -p | awk '$2 == "/" {print $3}')" = zfs ] || return 0
  [ -x /usr/local/sbin/pkg ] || return 0   # pkg not installed yet: nothing to pause (and no bootstrap prompt)
  pkg info -e pkg-be-plugin </dev/null >/dev/null 2>&1 || return 0
  BE_PLUGIN=1
}

pausar_be() { # saves be.conf and puts in one that disables the plugin's hooks
  mkdir -p "$(dirname "$BE_CONF")"
  if [ -e "$BE_CONF" ]; then
    # copy to a temporary name: an incomplete copy never becomes the "original"
    cp -p "$BE_CONF" "$BE_SALVO.novo" || { rm -f "$BE_SALVO.novo"; return 1; }
    mv -f "$BE_SALVO.novo" "$BE_SALVO"
  else
    : > "$BE_AUSENTE"
  fi
  {
    echo "# freebsd-bspwm-aurtty: temporary, restored when the installer ends."
    echo "# If it was interrupted: mv $BE_SALVO $BE_CONF (or rm $BE_CONF $BE_AUSENTE)."
    echo "BE_PLUGIN_ENABLED = false;"
  } > "$BE_CONF.novo"
  chmod 644 "$BE_CONF.novo"
  mv -f "$BE_CONF.novo" "$BE_CONF"
}

restaurar_be() { # puts back the previous be.conf; does nothing if the plugin was not paused
  if [ -e "$BE_SALVO" ]; then
    mv -f "$BE_SALVO" "$BE_CONF"
  elif [ -e "$BE_AUSENTE" ]; then
    rm -f "$BE_CONF" "$BE_AUSENTE"
  fi
}

ao_sair() {
  _rc=$?
  restaurar_be || true   # error, Ctrl+C or kill: the plugin goes back to how it was
  [ -n "$TMP" ] && rm -rf "$TMP"
  if [ "$_rc" -ne 0 ] && [ "$INSTALANDO" -eq 1 ] && [ "$UI" = dialog ] && [ "$ERRO_MOSTRADO" -eq 0 ]; then
    tail -n 40 "$LOG" > "$LOG.fim" 2>/dev/null || true
    dlg "$(L "The installation stopped (code $_rc)" "A instalação parou (código $_rc)")" --exit-label "$(L Close Fechar)" --textbox "$LOG.fim" 20 76 || true
    rm -f "$LOG.fim"
    clear </dev/tty >/dev/tty 2>&1 || true
    printf '%s\n' "$(L "The installation stopped (code $_rc). Full log: $LOG" "A instalação parou (código $_rc). Log completo: $LOG")" >&4
  fi
}
trap ao_sair EXIT
trap 'exit 130' INT TERM

baixar_verificado() { # url sha256 destination [name shown on screen]
  progresso "$PCT" "$(L "Downloading and verifying (sha256)" "Baixando e conferindo (sha256)"): ${4:-${1##*/}}"
  fetch -q -o "$3" "$1" || erro "$(L "download failed" "falha ao baixar"): $1"
  [ "$(sha256 -q "$3")" = "$2" ] || erro "$(L "checksum mismatch" "checksum não confere"): $1"
}

# ---------- checks ----------
[ "$(uname -s)" = FreeBSD ] || erro "$(L "this script is for FreeBSD" "este script é para FreeBSD")"
[ "$(id -u)" -eq 0 ] || erro "$(L "run it as root (su -)" "rode como root (su -)")"
[ -d "$DOT/config/bspwm" ] || erro "$(L "dotfiles/ folder not found next to the script" "pasta dotfiles/ não encontrada ao lado do script")"

# an earlier interrupted run (power loss, reset) may have left pkg-be-plugin paused
if [ -e "$BE_SALVO" ] || [ -e "$BE_AUSENTE" ]; then
  restaurar_be
  ui_aviso "$(L "An earlier run was interrupted while pkg-be-plugin was paused.\nThe original $BE_CONF was put back." \
               "Uma execução anterior foi interrompida com o pkg-be-plugin pausado.\nO $BE_CONF original foi devolvido.")"
fi
detectar_be

# ---------- saved answers (--atualizar mode) ----------
carregar_respostas() { # reads the file line by line (without executing anything from it)
  [ -r "$CONF_SALVO" ] || return 1
  while IFS='=' read -r _k _v; do
    _v=${_v#\'}; _v=${_v%\'}
    case $_k in
      USUARIO) USUARIO=$_v ;;
      TECLADO) TECLADO=$_v ;;
      VIDEO) VIDEO=$_v ;;
      LOGIN) LOGIN=$_v ;;
      TERMINAL) TERMINAL=$_v ;;
      DEV) DEV=$_v ;;
      IDIOMA) case $_v in en|pt) [ -n "${AURTTY_LANG:-}" ] || IDIOMA=$_v ;; esac ;;
    esac
  done < "$CONF_SALVO"
  case ${VIDEO:-} in 1|2|3|4) ;; *) return 1 ;; esac
  case ${LOGIN:-} in 1|2|3) ;; *) return 1 ;; esac
  case ${TERMINAL:-}${DEV:-} in [01][01]) ;; *) return 1 ;; esac
  case ${TECLADO:-} in ''|*[!a-z0-9_,-]*) return 1 ;; esac
  [ -n "${USUARIO:-}" ] && id "$USUARIO" >/dev/null 2>&1 || return 1
  return 0
}

salvar_respostas() { # writes to a temporary file and renames it: a power loss never leaves the file empty
  mkdir -p "$(dirname "$CONF_SALVO")"
  cat > "$CONF_SALVO.novo" <<SALVO
# generated by freebsd-bspwm-aurtty ($(date '+%Y-%m-%d %H:%M')); used by install.sh --atualizar
RAIZ='$RAIZ'
USUARIO='$USUARIO'
TECLADO='$TECLADO'
VIDEO='$VIDEO'
LOGIN='$LOGIN'
TERMINAL='$TERMINAL'
DEV='$DEV'
IDIOMA='$IDIOMA'
SALVO
  chmod 644 "$CONF_SALVO.novo"
  fsync "$CONF_SALVO.novo" 2>/dev/null || sync
  mv -f "$CONF_SALVO.novo" "$CONF_SALVO"
}

_sn() { if [ "$1" -eq 1 ]; then L yes sim; else L no não; fi; }

montar_resumo() {
  case $VIDEO in
    1) VIDEO_DESC=$(L "VM with BIOS (vesa)" "VM com BIOS (vesa)") ;;
    2) VIDEO_DESC=$(L "UEFI without a driver (scfb)" "UEFI sem driver (scfb)") ;;
    3) VIDEO_DESC=$(L "Intel or AMD (drm-kmod)" "Intel ou AMD (drm-kmod)") ;;
    4) VIDEO_DESC="NVIDIA" ;;
  esac
  case $LOGIN in
    1) LOGIN_DESC=$(L "login screen (LightDM)" "tela de login (LightDM)") ;;
    2) LOGIN_DESC=$(L "ttyv0, bspwm starts on its own" "ttyv0, abre o bspwm sozinho") ;;
    3) LOGIN_DESC="manual (startx)" ;;
  esac
  _novo=""; [ "$CRIAR_USUARIO" -eq 1 ] && _novo=" $(L "(new)" "(novo)")"
  if [ "$IDIOMA" = pt ]; then
    RESUMO="Idioma:    português\nUsuário:   $USUARIO$_novo\nTeclado:   $TECLADO\nVídeo:     $VIDEO_DESC\nEntrada:   $LOGIN_DESC\nTerminal:  $(_sn "$TERMINAL")\nBackend:   $(_sn "$DEV")"
  else
    RESUMO="Language:  English\nUser:      $USUARIO$_novo\nKeyboard:  $TECLADO\nVideo:     $VIDEO_DESC\nLogin:     $LOGIN_DESC\nTerminal:  $(_sn "$TERMINAL")\nBackend:   $(_sn "$DEV")"
  fi
  if [ "$BE_PLUGIN" -eq 1 ] && [ "$PERGUNTAR" -eq 1 ]; then
    _be=$(L "left on" "mantidos"); [ "$PAUSAR_BE" -eq 1 ] && _be=$(L "paused during the install" "pausados na instalação")
    RESUMO="$RESUMO\nBoot envs: $_be"
  fi
}

PERGUNTAR=1
CRIAR_USUARIO=0
if [ "$MODO" = atualizar ]; then
  if carregar_respostas; then
    PERGUNTAR=0
    montar_resumo
    _txt=$(L "Updates this install with the version of the script in:\n$RAIZ\n\n$RESUMO\n\nThe current configs (bspwm, bar, terminal...) are backed up to ~/.config-backup-<date> before being replaced." \
             "Atualiza esta instalação com a versão do script em:\n$RAIZ\n\n$RESUMO\n\nAs configs atuais (bspwm, barra, terminal...) vão para um backup em ~/.config-backup-<data> antes de serem substituídas.")
    if [ "$UI" = dialog ]; then
      _rc=0
      dlg "$(L Update Atualizar)" --yes-label "$(L Update Atualizar)" --no-label "$(L "Change options" "Mudar opções")" --yesno "$_txt" 0 "$LARG" || _rc=$?
      case $_rc in
        0) ;;
        1) PERGUNTAR=1 ;;
        *) sair_se_quiser; PERGUNTAR=1 ;;
      esac
    else
      titulo "$(L Update Atualizar)"; _linhas "$_txt"; echo
      sim "$(L "Update with these options? (n asks the questions again)" "Atualizar com essas opções? (n refaz as perguntas)")" s || PERGUNTAR=1
    fi
  else
    ui_aviso "$(L "No valid saved answers found in $CONF_SALVO\n(installed before this version?).\n\nI will ask the questions now and save them for the next updates." \
                 "Não achei respostas salvas válidas em $CONF_SALVO\n(instalação feita antes desta versão?).\n\nVou fazer as perguntas agora e salvar para as próximas atualizações.")"
  fi
fi

# ---------- questions ----------
# the questions read from the terminal; without one (e.g. ssh without -t, cron) there is no way to answer
if [ "$PERGUNTAR" -eq 1 ] && ! (: </dev/tty) 2>/dev/null; then
  erro "$(L "no terminal for the questions: run it from the console or with ssh -t (--update needs saved answers in $CONF_SALVO)" \
             "sem terminal para as perguntas: rode pelo console ou com ssh -t (no modo --atualizar, precisa de respostas salvas em $CONF_SALVO)")"
fi

# first screen: the language (bilingual, with the detected one preselected)
if [ "$PERGUNTAR" -eq 1 ] && [ "$PERGUNTAR_IDIOMA" -eq 1 ]; then
  if [ "$UI" = dialog ]; then
    _rc=0
    dlg "Language / Idioma" --default-item "$IDIOMA" --ok-label "OK" --cancel-label "Quit / Sair" \
      --menu "Choose the installer language.\nEscolha o idioma do instalador." 0 "$LARG" 0 \
      en "English" pt "Português (Brasil)" || _rc=$?
    case $_rc in
      0) IDIOMA=$RESPOSTA ;;
      *) clear </dev/tty >/dev/tty 2>&1 || true; echo "Cancelled / Cancelado."; exit 0 ;;
    esac
  else
    echo
    echo "    en) English"
    echo "    pt) Português (Brasil)"
    perguntar "Language / Idioma" "$IDIOMA"
    case $RESPOSTA in pt*|PT*) IDIOMA=pt ;; *) IDIOMA=en ;; esac
  fi
fi

if [ "$PERGUNTAR" -eq 0 ]; then
  :
elif [ "$UI" = dialog ] && [ "$MODO" = instalar ]; then
  dlg "$(L Welcome Bem-vindo)" --yes-label "$(L Start Começar)" --no-label "$(L Quit Sair)" --yesno \
"$(L "This installer turns FreeBSD into a development desktop with bspwm and the Emilia theme.\n\n\
It installs Xorg, bspwm, polybar, picom, rofi, alacritty, Firefox, Thunar and Neovim (AstroNvim), with themes, icons and fonts.\n\n\
Nothing changes on the system until you confirm the summary.\n\
Arrows and Tab move, Space toggles, Enter confirms." \
"Este instalador transforma o FreeBSD num ambiente de desenvolvimento com o bspwm e o tema Emilia.\n\n\
Instala o Xorg, bspwm, polybar, picom, rofi, alacritty, Firefox, Thunar e Neovim (AstroNvim), com temas, ícones e fontes.\n\n\
Nada muda no sistema até você confirmar o resumo.\n\
Setas e Tab navegam, Espaço marca, Enter confirma.")" 0 "$LARG" || sair_se_quiser
else
  echo
  echo "  ┌──────────────────────────────────────────────┐"
  echo "  │  freebsd-bspwm-aurtty                        │"
  L    "  │  bspwm development desktop                   │" \
       "  │  ambiente de desenvolvimento com bspwm       │"; echo
  echo "  └──────────────────────────────────────────────┘"
  titulo "$(L Setup Configuração)"
fi

# video driver suggestion
if [ "$(sysctl -n kern.vm_guest)" != none ]; then
  if [ "$(sysctl -n machdep.bootmethod 2>/dev/null)" = UEFI ]; then SUG=2; else SUG=1; fi
else
  SUG=3
fi

USUARIO=${USUARIO:-${SUDO_USER:-}}; TECLADO=${TECLADO:-$(L us br)}; VIDEO=${VIDEO:-$SUG}; LOGIN=${LOGIN:-1}
OPCIONAIS=""
[ "${TERMINAL:-1}" -eq 1 ] && OPCIONAIS="terminal"
[ "${DEV:-1}" -eq 1 ] && OPCIONAIS="$OPCIONAIS dev"
while [ "$PERGUNTAR" -eq 1 ]; do
  while :; do
    ui_input "$(L User Usuário)" "$(L "User who will use bspwm.\nIf it does not exist, it will be created now." "Usuário que vai usar o bspwm.\nSe ele não existir, será criado agora.")" "$USUARIO"
    USUARIO=$RESPOSTA
    if [ -z "$USUARIO" ]; then ui_aviso "$(L "Enter a user name." "Informe um usuário.")"; continue; fi
    CRIAR_USUARIO=0
    id "$USUARIO" >/dev/null 2>&1 || CRIAR_USUARIO=1
    if [ $CRIAR_USUARIO -eq 1 ]; then
      case $USUARIO in
        [a-z_]*[!a-z0-9_-]*|[!a-z_]*)
          ui_aviso "$(L "Invalid name: '$USUARIO'.\nUse lowercase letters, digits, _ or -, starting with a letter." "Nome inválido: '$USUARIO'.\nUse letras minúsculas, números, _ ou -, começando por letra.")"
          continue ;;
      esac
    fi
    break
  done
  if [ $CRIAR_USUARIO -eq 1 ]; then
    while :; do
      ui_senha "$(L Password Senha)" "$(L "User '$USUARIO' does not exist and will be created.\nPassword for $USUARIO:" "O usuário '$USUARIO' não existe e será criado.\nSenha para $USUARIO:")"
      SENHA=$RESPOSTA
      ui_senha "$(L Password Senha)" "$(L "Repeat the password for $USUARIO:" "Repita a senha de $USUARIO:")"
      SENHA2=$RESPOSTA
      [ -n "$SENHA" ] && [ "$SENHA" = "$SENHA2" ] && break
      ui_aviso "$(L "The passwords do not match (or are empty). Try again." "As senhas não conferem (ou estão vazias). Tente de novo.")"
    done
  fi

  _outro=$(L other outro)
  _tp=$TECLADO; case $_tp in br|us) ;; *) _tp=$_outro ;; esac
  ui_menu "$(L Keyboard Teclado)" "$(L "Keyboard layout in the graphical desktop." "Layout do teclado no ambiente gráfico.")" "$_tp" \
    us "$(L "English (US)" "Inglês (EUA)")" \
    br "$(L "Brazilian Portuguese (ABNT2)" "Português do Brasil (ABNT2)")" \
    "$_outro" "$(L "Another XKB layout (type its name)" "Outro layout do XKB (digitar o nome)")"
  if [ "$RESPOSTA" = "$_outro" ]; then
    _tp=""; case $TECLADO in br|us) ;; *) _tp=$TECLADO ;; esac
    ui_input "$(L Keyboard Teclado)" "$(L "XKB layout name (e.g. gb, pt, es, de, fr):" "Nome do layout no XKB (ex.: pt, es, de, fr):")" "$_tp"
    RESPOSTA=$(printf '%s' "$RESPOSTA" | tr -cd 'a-z0-9_,-')
    TECLADO=${RESPOSTA:-$(L us br)}
  else
    TECLADO=$RESPOSTA
  fi

  ui_menu "$(L Video Vídeo)" "$(L "Which graphics does this computer use?\nThe suggestion for this machine is already selected ($SUG)." "Qual vídeo este computador usa?\nA sugestão para esta máquina já vem marcada ($SUG).")" "$VIDEO" \
    1 "$(L "VM with BIOS (vesa)" "VM com BIOS (vesa)")" \
    2 "$(L "VM or PC with UEFI, no driver (scfb)" "VM ou PC com UEFI, sem driver (scfb)")" \
    3 "$(L "Intel or AMD (drm-kmod)" "Intel ou AMD (drm-kmod)")" \
    4 "NVIDIA"
  VIDEO=$RESPOSTA

  ui_menu "Login" "$(L "How do you want to start bspwm?" "Como você quer entrar no bspwm?")" "$LOGIN" \
    1 "$(L "Graphical login screen (LightDM, Emilia theme)" "Tela de login gráfica (LightDM, tema Emilia)")" \
    2 "$(L "Terminal: log in on ttyv0 and bspwm starts" "Terminal: entrar no ttyv0 e o bspwm abre sozinho")" \
    3 "$(L "Manual: run startx" "Manual: rodar startx")"
  LOGIN=$RESPOSTA

  _on_t=off; marcado terminal "$OPCIONAIS" && _on_t=on
  _on_d=off; marcado dev "$OPCIONAIS" && _on_d=on
  ui_check "$(L Extras Opcionais)" "$(L "Space selects or clears." "Espaço marca ou desmarca.")" \
    terminal "$(L "AurTTY terminal: oh-my-bash, ble.sh, fzf-tab" "Terminal AurTTY: oh-my-bash, ble.sh, fzf-tab")" "$_on_t" \
    dev "$(L "Backend tools: node, deno, python..." "Ferramentas backend: node, deno, python...")" "$_on_d"
  OPCIONAIS=$RESPOSTA
  TERMINAL=0; marcado terminal "$OPCIONAIS" && TERMINAL=1
  DEV=0; marcado dev "$OPCIONAIS" && DEV=1

  # only shown with root on ZFS and pkg-be-plugin installed; applies to this run only (not saved)
  PAUSAR_BE=0
  if [ "$BE_PLUGIN" -eq 1 ]; then
    ui_menu "Boot environments" "$(L "pkg-be-plugin is installed: it creates a ZFS boot environment before every package transaction. This installer runs dozens of them, so the list can fill up and the oldest boot environments, including your system from before the install, may be pruned.\n\nPause it while the installer runs? It is switched back on when the installer ends." \
                                    "O pkg-be-plugin está instalado: ele cria um boot environment do ZFS antes de cada transação de pacotes. Este instalador faz dezenas delas, então a lista pode encher e os boot environments mais antigos, inclusive o seu sistema de antes da instalação, podem ser apagados.\n\nPausar enquanto o instalador roda? Ele é religado quando o instalador termina.")" "$BE_ESCOLHA" \
      pause "$(L "Pause during the install (recommended)" "Pausar durante a instalação (recomendado)")" \
      keep "$(L "Keep it on (many boot environments)" "Manter ligado (muitos boot environments)")"
    BE_ESCOLHA=$RESPOSTA
    [ "$BE_ESCOLHA" = pause ] && PAUSAR_BE=1
  fi

  montar_resumo

  if [ "$UI" = dialog ]; then
    _rc=0
    dlg "$(L Summary Resumo)" --yes-label "$(L Install Instalar)" --no-label "$(L "Start over" Refazer)" --yesno \
      "$RESUMO\n\n$(L "The installation takes a few minutes and downloads packages from the internet." "A instalação leva alguns minutos e baixa os pacotes da internet.")" 0 "$LARG" || _rc=$?
    case $_rc in
      0) break ;;
      1) continue ;;
      *) sair_se_quiser ;;
    esac
  else
    echo; titulo "$(L Summary Resumo)"; _linhas "$RESUMO"; echo
    sim "$(L Continue? Continuar?)" s || exit 0
    break
  fi
done
AUTOX=0; [ "$LOGIN" = 2 ] && AUTOX=1
salvar_respostas

E_PKG=$(L Packages Pacotes)
E_SIS=$(L "System and user" "Sistema e usuário")
E_TEMA=$(L "Themes, icons and cursor" "Temas, ícones e cursor")
E_FONT=$(L Fonts Fontes)
E_DOT=$(L "Dotfiles and AstroNvim" "Dotfiles e AstroNvim")
E_LOGIN=$(L "Login screen" "Tela de login")
E_TERM=$(L "AurTTY terminal" "Terminal AurTTY")
E_FIM=$(L "Final touches" "Ajustes finais")
ETAPAS="55:$E_PKG
3:$E_SIS
8:$E_TEMA
8:$E_FONT
4:$E_DOT"
[ "$LOGIN" = 1 ] && ETAPAS="$ETAPAS
6:$E_LOGIN"
[ $TERMINAL -eq 1 ] && ETAPAS="$ETAPAS
8:$E_TERM"
ETAPAS="$ETAPAS
2:$E_FIM"

# from here on the detailed output goes to the log and the screen shows the progress
INSTALANDO=1
if [ "$UI" = dialog ]; then
  exec 3>&1 4>&2 >>"$LOG" 2>&1
  printf '\n===== freebsd-bspwm-aurtty: %s =====\n' "$(date)"
else
  exec 3>&1 4>&2
fi

# ---------- packages ----------
etapa "$E_PKG"
info "$(L "log file:" "log em") $LOG"
progresso 0 "$(L "Updating the package catalogue (pkg update)..." "Atualizando o catálogo de pacotes (pkg update)...")"
export ASSUME_ALWAYS_YES=yes
pkg bootstrap -q </dev/null >>"$LOG" 2>&1 || true
pkg update -q </dev/null >>"$LOG" 2>&1

if [ "$PAUSAR_BE" -eq 1 ]; then
  pausar_be || erro "$(L "could not pause pkg-be-plugin ($BE_CONF)" "não consegui pausar o pkg-be-plugin ($BE_CONF)")"
  info "$(L "pkg-be-plugin paused while the installer runs (it is restored at the end)" "pkg-be-plugin pausado enquanto o instalador roda (volta no final)")"
fi

VIDEO_PKGS=""
case $VIDEO in
  1) VIDEO_PKGS="xf86-video-vesa" ;;
  2) VIDEO_PKGS="xf86-video-scfb" ;;
  3) VIDEO_PKGS="drm-kmod libva-intel-media-driver" ;;
  4) VIDEO_PKGS="nvidia-driver nvidia-xconfig" ;;
esac

# py3xx of the default python (python3 -> python312 -> py312-httpie...)
EXTRA_PKGS=""
if [ $DEV -eq 1 ]; then
  PY=$(pkg rquery '%dn' python3 2>/dev/null | grep '^python3' | head -1 | sed 's/^python/py/')
  EXTRA_PKGS=$DEV_PKGS
  for p in $DEV_PY; do EXTRA_PKGS="$EXTRA_PKGS ${PY:-py312}-$p"; done
fi

FALHARAM=""
TODOS=$(echo $PACOTES $VIDEO_PKGS $EXTRA_PKGS)
N_PKGS=$(echo "$TODOS" | wc -w | tr -d ' ')
N=0
for p in $TODOS; do
  N=$((N + 1))
  progresso $(((N - 1) * 100 / N_PKGS)) "$(L "Package $N of $N_PKGS:  $p" "Pacote $N de $N_PKGS:  $p")"
  printf '    %-28s' "$p"
  if pkg install -q "$p" </dev/null >>"$LOG" 2>&1; then cor '0;32' ok; else cor '0;31' "$(L failed falhou)"; FALHARAM="$FALHARAM $p"; fi
done

# ---------- system ----------
etapa "$E_SIS"
sysrc -q dbus_enable=YES >/dev/null
service dbus status >/dev/null 2>&1 || service dbus start >>"$LOG" 2>&1 || true

case $VIDEO in
  3)
    if pciconf -lv | grep -A1 '^vgapci' | grep -qi intel; then
      sysrc -q kld_list+=i915kms >/dev/null
    else
      sysrc -q kld_list+=amdgpu >/dev/null
    fi ;;
  4) sysrc -q kld_list+=nvidia-modeset >/dev/null ;;
esac

mkdir -p /usr/local/etc/X11/xorg.conf.d
cat > /usr/local/etc/X11/xorg.conf.d/10-teclado.conf <<EOF
Section "InputClass"
    Identifier "teclado"
    MatchIsKeyboard "on"
    Option "XkbLayout" "$TECLADO"
EndSection
EOF
case $VIDEO in
  1|2)
    DRV=vesa; [ "$VIDEO" = 2 ] && DRV=scfb
    cat > /usr/local/etc/X11/xorg.conf.d/20-video.conf <<EOF
Section "Device"
    Identifier "video"
    Driver "$DRV"
EndSection
EOF
    ;;
  4)
    cat > /usr/local/etc/X11/xorg.conf.d/20-video.conf <<'EOF'
Section "Device"
    Identifier "video"
    Driver "nvidia"
EndSection
EOF
    ;;
esac
info "xorg.conf.d: $(L keyboard teclado)=$TECLADO"

# ---------- user ----------
titulo "$(L User Usuário) $USUARIO"
if [ $CRIAR_USUARIO -eq 1 ]; then
  printf '%s\n' "$SENHA" | pw useradd "$USUARIO" -m -G wheel,video,operator -s /bin/sh -c "$USUARIO" -h 0
  unset SENHA SENHA2
  info "$(L "user created" "usuário criado")"
else
  pw groupmod video -m "$USUARIO"
  pw groupmod wheel -m "$USUARIO"
fi
# operator: the PowerMenu timer schedules the shutdown with shutdown(8), which is
# setuid root and can only be run by the operator group
pw groupmod operator -m "$USUARIO"
CASA=$(pw usershow "$USUARIO" | cut -d: -f9)
GRUPO=$(id -gn "$USUARIO")

# ---------- GTK themes, icons and cursor ----------
etapa "$E_TEMA"
TMP=$(mktemp -d)
for item in "$TEMA_GTK" "$TEMA_ICONES" "$TEMA_CURSOR"; do
  arq=${item% *}; sha=${item#* }
  info "$arq"
  baixar_verificado "$GH0STZK_PKGS/$arq" "$sha" "$TMP/$arq"
done
mkdir -p /usr/local/share/themes /usr/local/share/icons
tar -xf "$TMP/${TEMA_GTK% *}" -C /usr/local/share/themes --strip-components 3 usr/share/themes/TokyoNight-zk
tar -xf "$TMP/${TEMA_ICONES% *}" -C /usr/local/share/icons --strip-components 3 usr/share/icons
tar -xf "$TMP/${TEMA_CURSOR% *}" -C /usr/local/share/icons --strip-components 3 usr/share/icons
gtk-update-icon-cache -q -f /usr/local/share/icons/TokyoNight-SE 2>/dev/null || true

# ---------- fonts ----------
etapa "$E_FONT"
FONTES=/usr/local/share/fonts/aurtty
mkdir -p "$FONTES"
cp "$DOT"/fonts/* "$FONTES/"
baixar_verificado "$NERDFONT_URL" "$NERDFONT_SHA" "$TMP/JetBrainsMono.tar.xz"
tar -xf "$TMP/JetBrainsMono.tar.xz" -C "$FONTES" '*.ttf'
baixar_verificado "$MSYMBOLS_URL" "$MSYMBOLS_SHA" "$FONTES/MaterialSymbolsRounded.ttf" "Material Symbols Rounded"
fc-cache -f >/dev/null 2>&1
info "JetBrainsMono Nerd Font, FontAwesome, Material Design Icons, Material Symbols, MesloLGS NF"

# ---------- dotfiles ----------
etapa "$E_DOT"
BACKUP="$CASA/.config-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$CASA/.config"
for d in bspwm alacritty dunst jgmenu clipcat gtk-3.0; do
  if [ -e "$CASA/.config/$d" ]; then
    mkdir -p "$BACKUP"
    mv "$CASA/.config/$d" "$BACKUP/"
  fi
  cp -R "$DOT/config/$d" "$CASA/.config/$d"
done
# clipcat: upstream uses /run/user/1000 (Linux, UID 1000). On FreeBSD the session
# directory is /var/run/xdg/<user> (pam_xdg); without this clipcatd does not start.
sed -i '' "s|/run/user/1000|/var/run/xdg/$USUARIO|g" "$CASA"/.config/clipcat/*.toml
for f in .gtkrc-2.0 .icons; do
  if [ -e "$CASA/$f" ]; then mkdir -p "$BACKUP"; mv "$CASA/$f" "$BACKUP/"; fi
  cp -R "$DOT/home/$f" "$CASA/$f"
done
[ -d "$BACKUP" ] && info "$(L "previous configs saved in" "configs anteriores salvas em") $BACKUP"

# ---------- AstroNvim (Neovim configuration) ----------
titulo "AstroNvim"
baixar_verificado "$ASTRONVIM_URL" "$ASTRONVIM_SHA" "$TMP/astronvim.tar.gz" AstroNvim
if [ -e "$CASA/.config/nvim" ]; then
  mkdir -p "$BACKUP"
  mv "$CASA/.config/nvim" "$BACKUP/"
fi
mkdir -p "$CASA/.config/nvim"
tar -xf "$TMP/astronvim.tar.gz" -C "$CASA/.config/nvim" --strip-components 1
info "$(L "config in ~/.config/nvim; 'nvim' installs the plugins on first run" "config em ~/.config/nvim; o 'nvim' instala os plugins na primeira execução")"

# btop (opened by clicking RAM): Tokyo Night theme, processes sorted by memory
if [ ! -e "$CASA/.config/btop/btop.conf" ]; then
  mkdir -p "$CASA/.config/btop"
  cat > "$CASA/.config/btop/btop.conf" <<'EOF2'
# generated by freebsd-bspwm-aurtty (btop fills in the rest when it saves)
color_theme = "tokyo-night"
theme_background = False
proc_sorting = "memory"
proc_tree = False
EOF2
fi

# window open/close effects (CloseFX) and moving/resizing windows with their
# own decorations (MoveResize): C + Xlib, compiled with the base system's cc
for prog in CloseFX MoveResize; do
  libs="-lX11"; [ "$prog" = CloseFX ] && libs="-lX11 -lXext -lXfixes -lm"
  if cc -O2 -I/usr/local/include -L/usr/local/lib -o "$CASA/.config/bspwm/bin/$prog" \
      "$CASA/.config/bspwm/src/$prog.c" $libs >>"$LOG" 2>&1; then
    info "$prog $(L compiled compilado)"
  else
    info "$(L "WARNING: $prog did not compile (see the log); the desktop works without it" "AVISO: $prog não compilou (veja o log); o desktop funciona sem ele")"
  fi
done

# music: per-user MPD (music in ~/Music), ncmpcpp and the automatic queue (MusicSync)
mkdir -p "$CASA/.config/mpd/playlists" "$CASA/.config/ncmpcpp" "$CASA/Music"
[ -e "$CASA/.config/mpd/mpd.conf" ] || install -m 644 "$RAIZ/extras/music/mpd.conf" "$CASA/.config/mpd/mpd.conf"
install -m 644 "$RAIZ/extras/music/ncmpcpp.conf" "$CASA/.config/ncmpcpp/config"
chown -R "$USUARIO:$GRUPO" "$CASA/.config/mpd" "$CASA/.config/ncmpcpp" "$CASA/Music"

# calendar for the bar clock (gsimplecal)
mkdir -p "$CASA/.config/gsimplecal"
install -m 644 "$RAIZ/extras/gsimplecal/config" "$CASA/.config/gsimplecal/config"

# default folders in home (Desktop, Documents, Downloads, Pictures...), in English
su -m "$USUARIO" -c "HOME='$CASA' LANG=en_US.UTF-8 xdg-user-dirs-update" 2>/dev/null || true

# Thunar as the default file manager (folders open in it)
if ! grep -qs '^inode/directory=' "$CASA/.config/mimeapps.list"; then
  grep -qs '^\[Default Applications\]' "$CASA/.config/mimeapps.list" ||
    printf '[Default Applications]\n' >> "$CASA/.config/mimeapps.list"
  printf 'inode/directory=thunar.desktop\n' >> "$CASA/.config/mimeapps.list"
fi

# app menu (rofi) with only what gets used: hides GTK demos, xterm and utilities
mkdir -p "$CASA/.local/share/applications"
for app in gtk3-demo gtk3-icon-browser gtk3-widget-factory org.gtk.Demo4 org.gtk.PrintEditor4 \
  org.gtk.WidgetFactory4 org.gtk.gtk4.NodeEditor org.gtk.IconBrowser4 xterm uxterm jgmenu picom feh \
  rofi rofi-theme-selector thunar-bulk-rename thunar-settings; do
  cat > "$CASA/.local/share/applications/$app.desktop" <<EOF2
[Desktop Entry]
# generated by freebsd-bspwm-aurtty: hides it from the app menu
Type=Application
Name=$app
NoDisplay=true
EOF2
done
chown -R "$USUARIO:$GRUPO" "$CASA/.local"

# Firefox with the dark theme (the user can change it; it is just the default)
mkdir -p /usr/local/lib/firefox/distribution
install -m 644 "$RAIZ/extras/firefox/policies.json" /usr/local/lib/firefox/distribution/policies.json

cat > "$CASA/.xinitrc" <<'EOF'
#!/bin/sh
# generated by freebsd-bspwm-aurtty
export LANG=en_US.UTF-8
export XDG_CURRENT_DESKTOP=bspwm
export BROWSER=firefox
export FILEMANAGER=thunar
exec dbus-launch --exit-with-session bspwm
EOF

# remove the startx block from earlier installs (written again if LOGIN=2)
for perfil in .profile .bash_profile; do
  arq="$CASA/$perfil"
  [ -f "$arq" ] || continue
  awk '/^# freebsd-bspwm-aurtty: abre o bspwm ao entrar no ttyv0$/ {pula=1; next}
       pula && /^fi$/ {pula=0; next}
       !pula' "$arq" > "$arq.tmp" && mv "$arq.tmp" "$arq"
done

if [ $AUTOX -eq 1 ]; then
  for perfil in .profile .bash_profile; do
    [ "$perfil" = .bash_profile ] && [ ! -e "$CASA/$perfil" ] && continue
    arq="$CASA/$perfil"
    touch "$arq"
    if ! grep -q 'abre o bspwm ao entrar no ttyv0' "$arq"; then
      cat >> "$arq" <<'EOF'
# freebsd-bspwm-aurtty: abre o bspwm ao entrar no ttyv0
if [ -z "${DISPLAY:-}" ] && [ "$(tty)" = /dev/ttyv0 ]; then
  exec startx
fi
EOF
    fi
  done
fi

# ---------- login screen (LightDM) ----------
if [ "$LOGIN" = 1 ]; then
  etapa "$E_LOGIN"
  for p in lightdm lightdm-gtk-greeter; do
    progresso 30 "$(L Package Pacote): $p"
    pkg install -q "$p" </dev/null >>"$LOG" 2>&1 || FALHARAM="$FALHARAM $p"
  done

  # own session: the same as .xinitrc (dbus + bspwm)
  cat > /usr/local/bin/aurtty-session <<'EOF'
#!/bin/sh
# freebsd-bspwm-aurtty: bspwm session started by the login screen
export LANG=en_US.UTF-8
export XDG_CURRENT_DESKTOP=bspwm
export BROWSER=firefox
export FILEMANAGER=thunar
exec dbus-launch --exit-with-session bspwm
EOF
  chmod 755 /usr/local/bin/aurtty-session
  mkdir -p /usr/local/share/xsessions
  cat > /usr/local/share/xsessions/bspwm-aurtty.desktop <<'EOF'
[Desktop Entry]
Name=bspwm (AurTTY)
Comment=bspwm with the Emilia theme
Exec=/usr/local/bin/aurtty-session
Type=Application
EOF

  # login screen background: the default wallpaper as png (read by the lightdm user)
  mkdir -p /usr/local/share/backgrounds/aurtty
  magick "$DOT/config/bspwm/rices/emilia/walls/aurtty-freebsd-dark.webp" \
    /usr/local/share/backgrounds/aurtty/login.png
  chmod 644 /usr/local/share/backgrounds/aurtty/login.png
  install -m 644 "$RAIZ/extras/lightdm/avatar.png" /usr/local/share/backgrounds/aurtty/avatar.png

  # theme for the login screen only: TokyoNight-zk + CSS for the card, fields and buttons
  mkdir -p /usr/local/share/themes/AurTTY-Login/gtk-3.0
  install -m 644 "$RAIZ/extras/lightdm/gtk.css" /usr/local/share/themes/AurTTY-Login/gtk-3.0/gtk.css

  cat > /usr/local/etc/lightdm/lightdm-gtk-greeter.conf <<'EOF'
# generated by freebsd-bspwm-aurtty (Emilia / Tokyo Night theme)
[greeter]
background = /usr/local/share/backgrounds/aurtty/login.png
user-background = false
theme-name = AurTTY-Login
icon-theme-name = TokyoNight-SE
cursor-theme-name = Qogirr-Dark
cursor-theme-size = 24
font-name = JetBrainsMono Nerd Font 11
xft-antialias = true
xft-hintstyle = hintslight
xft-rgba = rgb
indicators = ~host;~spacer;~clock;~spacer;~session;~power
clock-format = %a %d/%m  %H:%M
position = 80%,center 50%,center
hide-user-image = false
default-user-image = /usr/local/share/backgrounds/aurtty/avatar.png
EOF

  mkdir -p /usr/local/etc/lightdm/lightdm.conf.d
  cat > /usr/local/etc/lightdm/lightdm.conf.d/50-aurtty.conf <<'EOF'
# generated by freebsd-bspwm-aurtty
[Seat:*]
greeter-session = lightdm-gtk-greeter
user-session = bspwm-aurtty
EOF
  # shutdown/restart/suspend buttons: the greeter runs as "lightdm", outside
  # an active session, and polkit denies it. Allow it for that user and for wheel/operator.
  mkdir -p /usr/local/etc/polkit-1/rules.d
  cat > /usr/local/etc/polkit-1/rules.d/50-aurtty-energia.rules <<'EOF'
// generated by freebsd-bspwm-aurtty
// the login screen (lightdm user) and the wheel/operator groups can shut down, restart and suspend
polkit.addRule(function (action, subject) {
    if (action.id.indexOf("org.freedesktop.consolekit.system.") == 0 &&
        (subject.user == "lightdm" || subject.isInGroup("wheel") || subject.isInGroup("operator"))) {
        return polkit.Result.YES;
    }
});
EOF
  sysrc -q lightdm_enable=YES >/dev/null
  info "$(L "LightDM enabled (starts on its own at boot)" "LightDM ativado (abre sozinho no boot)")"
else
  sysrc -q lightdm_enable=NO >/dev/null 2>&1 || true
fi

# ---------- terminal ----------
if [ $TERMINAL -eq 1 ]; then
  etapa "$E_TERM"
  baixar_verificado "$OMB_URL" "$OMB_SHA" "$TMP/omb.tar.gz" oh-my-bash
  baixar_verificado "$BLE_URL" "$BLE_SHA" "$TMP/ble.tar.xz"
  baixar_verificado "$FZFTAB_URL" "$FZFTAB_SHA" "$TMP/fzftab.tar.gz" fzf-tab-completion
  # same terminal for the user and for root (su -)
  for alvo in "$CASA:$USUARIO:$GRUPO" "/root:root:wheel"; do
    casa=${alvo%%:*}; dono=${alvo#*:}; dono=${dono%%:*}; grupo=${alvo##*:}
    rm -rf "$casa/.oh-my-bash" "$casa/.local/share/blesh" "$casa/.local/share/fzf-tab-completion"
    mkdir -p "$casa/.oh-my-bash" "$casa/.local/share/blesh" "$casa/.local/share/fzf-tab-completion" "$casa/.local/bin"
    tar -xf "$TMP/omb.tar.gz" -C "$casa/.oh-my-bash" --strip-components 1
    tar -xf "$TMP/ble.tar.xz" -C "$casa/.local/share/blesh" --strip-components 1
    tar -xf "$TMP/fzftab.tar.gz" -C "$casa/.local/share/fzf-tab-completion" --strip-components 1
    install -m 755 "$RAIZ/extras/bash/fzf-tab-preview" "$casa/.local/bin/fzf-tab-preview"
    # greeting with pictures of the universe (Andromeda, Pillars of Creation, TON 618)
    rm -rf "$casa/.local/share/universo"
    cp -R "$RAIZ/extras/bash/universo" "$casa/.local/share/universo"
    if [ -e "$casa/.bashrc" ] && ! grep -q 'freebsd-bspwm-aurtty' "$casa/.bashrc"; then
      mkdir -p "$BACKUP"; mv "$casa/.bashrc" "$BACKUP/bashrc-$dono"
    fi
    cp "$RAIZ/extras/bash/bashrc" "$casa/.bashrc"
    # login bash reads .bash_profile: hand off to .profile (startx) and .bashrc
    cat > "$casa/.bash_profile" <<'EOF2'
# generated by freebsd-bspwm-aurtty
[ -f ~/.bashrc ] && . ~/.bashrc
[ -f ~/.profile ] && . ~/.profile
EOF2
    chown -R "$dono:$grupo" "$casa/.oh-my-bash" "$casa/.local" "$casa/.bashrc" "$casa/.bash_profile"
  done
  pw usermod "$USUARIO" -s /usr/local/bin/bash
  # root's shell stays /bin/sh (FreeBSD recommends it: you can still log in if
  # the pkg bash breaks). On interactive login (su -, console) it becomes bash.
  if ! grep -q 'freebsd-bspwm-aurtty: sh interativo' /root/.profile; then
    cat >> /root/.profile <<'EOF2'
# freebsd-bspwm-aurtty: sh interativo vira bash com o tema (o shell continua /bin/sh)
case $- in
  *i*) [ -z "${BASH_VERSION:-}" ] && [ -x /usr/local/bin/bash ] && exec /usr/local/bin/bash -l ;;
esac
EOF2
  fi
  info "$(L "root (su -): same terminal, with /bin/sh kept as the safe shell" "root (su -): mesmo terminal, com /bin/sh como shell de segurança")"
  info "$(L "default shell of $USUARIO" "shell padrão de $USUARIO"): /usr/local/bin/bash"
fi

# ---------- atualizar: upgrade with "undo" (ZFS boot environment) ----------
etapa "$E_FIM"
install -m 755 "$RAIZ/extras/bin/atualizar" /usr/local/bin/atualizar
# aurtty-update: git pull of the repository + install.sh --atualizar
install -m 755 "$RAIZ/extras/bin/aurtty-update" /usr/local/bin/aurtty-update
info "aurtty-update: $(L "pulls the new version of the repository and reapplies the configs" "traz a versão nova do repositório e reaplica as configs")"
# bar panels: RAM (gnome-system-monitor; right click: btop) and
# disk (baobab; right click: ncdu, since gdu conflicts with coreutils)
install -m 755 "$RAIZ/extras/bin/aurtty-painel" /usr/local/bin/aurtty-painel

# bar updates module: root refreshes the pkg catalogue at boot and every
# 6 hours; the Updates script (user) only reads the catalogue and counts
mkdir -p /usr/local/etc/cron.d
cat > /usr/local/etc/cron.d/freebsd-bspwm-aurtty <<'EOF2'
# freebsd-bspwm-aurtty: keeps the pkg catalogue current for the bar updates module
@reboot		root	sleep 90; pkg update -q >/dev/null 2>&1
0	*/6	*	*	*	root	pkg update -q >/dev/null 2>&1
EOF2

# earlier versions opened Netdata when clicking the disk: stop and remove the service
if [ "$(sysrc -n netdata_enable 2>/dev/null)" = YES ]; then
  service netdata onestop >>"$LOG" 2>&1 || true
  sysrc -q -x netdata_enable >/dev/null 2>&1 || true
  pkg delete -y netdata >>"$LOG" 2>&1 || true
  info "$(L "Netdata from earlier versions stopped and removed (Disk now opens baobab)" "Netdata das versões anteriores desligado e removido (o disco agora abre o baobab)")"
fi

# earlier versions installed a firewall (pf) and a network menu: stop and remove what belongs to this project
rm -f /usr/local/bin/aurtty-rede
if [ -e /etc/pf.conf ] && grep -q 'freebsd-bspwm-aurtty' /etc/pf.conf; then
  service pf onestop >>"$LOG" 2>&1 || true
  service pflog onestop >>"$LOG" 2>&1 || true
  sysrc -q -x pf_enable pflog_enable >/dev/null 2>&1 || true
  rm -f /etc/pf.conf
  info "$(L "pf firewall from earlier versions stopped and removed" "firewall pf das versões anteriores desligado e removido")"
fi
if [ "$(mount -p | awk '$2 == "/" {print $3}')" = zfs ]; then
  info "atualizar: $(L "snapshots the system before upgrading (atualizar --rollback undoes it)" "tira uma cópia do sistema antes de atualizar (atualizar --voltar desfaz)")"
else
  info "atualizar: $(L "UFS system, upgrades without a snapshot (rollback needs ZFS)" "sistema em UFS, atualiza sem cópia (o desfazer precisa de ZFS)")"
fi

# ---------- devdb: development databases in jails ----------
if [ $DEV -eq 1 ]; then
  install -m 755 "$RAIZ/extras/bin/devdb" /usr/local/bin/devdb
  sysrc -q bastille_enable=YES >/dev/null     # the database jails come back on their own at boot
  info "devdb: $(L "'devdb create postgres' (or mysql, valkey, mongo) starts the database in a jail" "'devdb criar postgres' (ou mysql, valkey, mongo) sobe o banco numa jail")"
fi

# Without a GPU (vesa/scfb) OpenGL is software-rendered and picom with glx swaps
# red/blue in transparent windows (rofi). xrender avoids that.
if [ "$VIDEO" = 1 ] || [ "$VIDEO" = 2 ]; then
  sed -i '' 's/^backend = "glx";/backend = "xrender";/' "$CASA/.config/bspwm/config/picom/picom.conf"
  info "picom: $(L "xrender backend (no video acceleration)" "backend xrender (sem aceleração de vídeo)")"
fi

chown -R "$USUARIO:$GRUPO" "$CASA/.config" "$CASA/.xinitrc" "$CASA/.gtkrc-2.0" "$CASA/.icons"
[ -e "$CASA/.profile" ] && chown "$USUARIO:$GRUPO" "$CASA/.profile"
[ -d "$BACKUP" ] && chown -R "$USUARIO:$GRUPO" "$BACKUP"

# ---------- end ----------
restaurar_be || erro "$(L "could not restore $BE_CONF (the original is $BE_SALVO)" "não consegui restaurar o $BE_CONF (o original está em $BE_SALVO)")"
progresso 100 "$(L Done Concluído)"
REINICIAR=0
FIM=$(L "The installation finished." "A instalação terminou.")
[ "$MODO" = atualizar ] && FIM=$(L "The update finished." "A atualização terminou.")
[ "$PAUSAR_BE" -eq 1 ] && FIM="$FIM\n$(L "pkg-be-plugin was paused during the install and is on again." "O pkg-be-plugin ficou pausado na instalação e já voltou a funcionar.")"
[ -n "$FALHARAM" ] && FIM="$FIM $(L "Some packages failed (see the log):" "Alguns pacotes falharam (veja o log):")\n$FALHARAM"
if [ "$MODO" = atualizar ]; then
  # on update, logging in again is enough (LightDM and the driver were already configured)
  FIM="$FIM\n\n$(L "Log out and back in (or reload bspwm with super+alt+r) to apply it." "Saia da sessão e entre de novo (ou super+alt+r recarrega o bspwm) para aplicar.")"
  [ -d "$BACKUP" ] && FIM="$FIM\n$(L "Previous configs" "Configs anteriores"): $BACKUP"
elif [ "$VIDEO" = 3 ] || [ "$VIDEO" = 4 ]; then
  REINICIAR=1
  FIM="$FIM\n\n$(L "The video driver loads at boot: restart with 'reboot'." "O driver de vídeo é carregado no boot: reinicie com 'reboot'.")"
fi
if [ "$MODO" = atualizar ]; then
  :
elif [ "$LOGIN" = 1 ]; then
  REINICIAR=1
  FIM="$FIM\n\n$(L "Restart with 'reboot' and the login screen comes up on its own." "Reinicie com 'reboot' e a tela de login abre sozinha.")"
elif [ $AUTOX -eq 1 ]; then
  FIM="$FIM\n\n$(L "Log in as '$USUARIO' on ttyv0 and bspwm starts on its own." "Entre como '$USUARIO' no ttyv0 e o bspwm abre sozinho.")"
else
  FIM="$FIM\n\n$(L "Log in as '$USUARIO' and run: startx" "Entre como '$USUARIO' e rode: startx")"
fi
FIM="$FIM\n\n$(L "Shortcuts: super+Enter terminal, super+Space menu, alt+F1 help" "Atalhos: super+Enter terminal, super+Espaço menu, alt+F1 ajuda")\nApps: super+b Firefox, super+f Thunar, nvim (AstroNvim)\nLog: $LOG"

INSTALANDO=0
exec 1>&3 2>&4
if [ "$UI" = dialog ]; then
  if [ $REINICIAR -eq 1 ]; then
    if dlg "$(L Done Pronto)" --yes-label "$(L "Restart now" "Reiniciar agora")" --no-label "$(L Later Depois)" --default-no --yesno "$FIM" 0 "$LARG"; then
      clear; shutdown -r now; exit 0
    fi
  else
    dlg "$(L Done Pronto)" --ok-label "$(L Close Fechar)" --msgbox "$FIM" 0 "$LARG" || true
  fi
  clear
fi
titulo "$(L Done Pronto)"
_linhas "$(_t "$FIM")"
