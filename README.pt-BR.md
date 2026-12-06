<div align="center">

# freebsd-bspwm-aurtty

[English](README.md) · **Português**

**De um FreeBSD limpo a um desktop bspwm Tokyo Night pronto para desenvolvimento, redes e segurança, com um único script.**

![Licença: GPL-3.0](https://img.shields.io/badge/licen%C3%A7a-GPL--3.0-blue.svg)
![FreeBSD 15](https://img.shields.io/badge/FreeBSD-15-AB2B28?logo=freebsd&logoColor=white)
![Shell: POSIX sh](https://img.shields.io/badge/shell-POSIX%20sh-4EAA25.svg)
![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)

![Área de trabalho](docs/screenshots/desktop-v5.png)

[Instalação](#-instalação) ·
[O que vem](#-o-que-vem-instalado) ·
[Uso diário](#-uso-diário) ·
[Como funciona](#-como-funciona) ·
[Problemas](#-solução-de-problemas) ·
[Contribuir](#-contribuindo)

</div>

---

## ✨ Destaques

- **Um comando, desktop completo.** Xorg, bspwm, polybar, picom, rofi, LightDM, Firefox, Thunar e AstroNvim, com o tema **Emilia** do [gh0stzk](https://github.com/gh0stzk/dotfiles) adaptado ao FreeBSD.
- **Instalador com TUI.** Menus em `bsddialog` (do sistema base), com detecção de VM e de BIOS/UEFI para sugerir o driver de vídeo.
- **Bancos sem Docker.** O `devdb` sobe PostgreSQL, MariaDB, Valkey e MongoDB, cada um na sua jail.
- **Atualização com volta.** O `atualizar` cria um boot environment ZFS antes de cada upgrade. Se algo quebrar, `atualizar --voltar` desfaz.
- **Reprodutível.** Tudo que vem de fora do `pkg` tem versão e SHA-256 fixados. O script mantém log da instalação e backup das configs antigas.
- **Terminal caprichado.** bash + oh-my-bash + ble.sh + fzf-tab, com uma figura do universo animada a cada terminal novo.
- **Barra completa.** Controles de música (MPD), contador de atualizações, menu de energia com timer de desligamento, monitores gráficos de RAM e disco, dock Plank e efeitos de partículas ao abrir e fechar janelas.

### Para quem é

| Perfil | Uso |
|---|---|
| 🎓 **Estudantes** de Redes e Segurança da Informação | Laboratório local para estudar SO, shell, protocolos, bancos e isolamento por jails |
| 🛠️ **Profissionais** de redes e sistemas | Estação FreeBSD pronta, com clientes de banco e HTTP, tmux, git e ferramentas de rede |
| 😈 **Entusiastas** do FreeBSD | Desktop moderno sem montar tudo à mão a cada instalação |

> [!NOTE]
> É uma **estação de estudo e desenvolvimento**, não um appliance endurecido. O script **não configura firewall** (para isso, use o `pf`, descrito no capítulo *Firewalls* do Handbook). Os bancos do `devdb` usam credenciais de desenvolvimento e devem ficar só na máquina local.

---

## 📸 Capturas

| Instalador (`bsddialog`) | Tela de login (LightDM `AurTTY-Login`) |
|---|---|
| ![Instalador](docs/screenshots/installer-v4.png) | ![Tela de login](docs/screenshots/login-v2.png) |
| **Menu de aplicativos** (`super + espaço`) | **Terminal** (saudação do universo + fastfetch) |
| ![Menu do rofi](docs/screenshots/menu-v5.png) | ![Terminal](docs/screenshots/terminal-v5.png) |
| **Menu de energia** (com timer de desligamento) | **Clique na RAM** (gnome-system-monitor) |
| ![Menu de energia](docs/screenshots/powermenu-v1.png) | ![Monitor do sistema](docs/screenshots/monitor-v1.png) |

<sub>Capturas em VM QEMU, 1920x1080, sem aceleração de vídeo.</sub>

---

## 🚀 Instalação

### Requisitos

- **FreeBSD 14.x ou 15.x (amd64)** recém-instalado, com internet e acesso **root**. Testado no **15.1**. O 14.x ainda não foi testado: pode funcionar, e relatos são bem-vindos.
- Alguns GB livres para Xorg, Firefox e o toolchain.
- **ZFS recomendado**: só com ele dá para desfazer uma atualização. Em UFS tudo funciona, mas sem rollback.

### Em 4 comandos

Como `root`:

```sh
pkg install -y git
git clone https://github.com/RobertoBarbosa-AurTTY/freebsd-bspwm-aurtty.git
cd freebsd-bspwm-aurtty
sh install.sh
```

Responda às perguntas, espere terminar e rode `reboot`. Com o LightDM, a tela de login aparece sozinha.

<details>
<summary><b>Perguntas que o instalador faz</b></summary>

| Pergunta | Padrão | Observações |
|---|---|---|
| Idioma | pelo `$LANG` | Inglês ou português, para o instalador e os comandos auxiliares. Fica salvo para o `--atualizar`; `AURTTY_LANG=pt` pula a pergunta |
| Usuário (existente ou novo) | — | Usuário novo entra nos grupos `wheel` e `video` |
| Senha do usuário | — | Só para usuário novo, com confirmação |
| Layout do teclado | `br` (português) / `us` (inglês) | Gravado em `xorg.conf.d/10-teclado.conf`; `outro` aceita qualquer layout do XKB |
| Driver de vídeo | detectado | `vesa` (VM com BIOS), `scfb` (UEFI sem driver), `drm-kmod` (Intel/AMD) ou `nvidia-driver` |
| Como entrar | LightDM | Tela gráfica, login no `ttyv0` com autostart ou manual (`startx`) |
| Terminal estilo AurTTY | sim | bash + oh-my-bash (powerline) + ble.sh + fzf-tab |
| Ferramentas de dev backend | sim | Pacotes de dev e redes + `devdb` |
| Boot environments | pausar | Só aparece com raiz em ZFS e `pkg-be-plugin` instalado. Pausa o plugin enquanto o instalador roda. Não fica salvo: vale só para esta execução. Veja [Boot environments durante a instalação](#boot-environments-durante-a-instalação-zfs) |

Sem terminal interativo, ou com `AURTTY_TEXTO=1 sh install.sh`, as mesmas perguntas aparecem em texto simples.

</details>

<details>
<summary><b>Depois de instalar</b></summary>

- O log completo fica em **`/var/log/freebsd-bspwm-aurtty.log`**.
- O script mostra cada pacote como `ok` ou `falhou` e lista as falhas no fim, sem abortar a instalação. Instale os pacotes que faltarem com `pkg install <pacote>`.
- As configs antigas de `~/.config` vão para `~/.config-backup-<data>`. Um `.bashrc` antigo também é guardado.
- Em Intel/AMD e NVIDIA, o driver só carrega no próximo boot.

</details>

#### Boot environments durante a instalação (ZFS)

O instalador roda `pkg install` **uma vez por pacote**: de 60 a 80 vezes, conforme as suas respostas. Cada execução que realmente muda pacotes é uma transação do pkg. Qualquer coisa que crie um boot environment (BE) ou snapshot do ZFS a cada transação vai fazer isso **dezenas de vezes em poucos minutos**. O exemplo mais conhecido é o [`ports-mgmt/pkg-be-plugin`](https://www.freshports.org/ports-mgmt/pkg-be-plugin/), mas vale para qualquer hook, wrapper ou script que faça o mesmo.

O que esperar quando isso acontece:

- **Uma lista longa de boot environments.** O `bectl list` e o menu de boot enchem, com uma entrada por transação. Se o pacote já estava instalado (entrou antes como dependência), nenhum BE é criado, então são menos que 60 a 80, mas ainda dezenas.
- **A limpeza automática pode apagar justamente o que você queria.** O BE é criado *antes* de cada transação, então o mais antigo é o seu sistema como estava antes de o instalador mexer, aquele para o qual você voltaria. Se a ferramenta guarda só os N mais novos e não poupa os recentes, esse BE é o **primeiro a ser destruído**, e sobram estados do meio da instalação. No `pkg-be-plugin` isso depende de `BE_PLUGIN_KEEP` e `BE_PLUGIN_MIN_AGE` em `/usr/local/etc/pkg/be.conf`. Com idade mínima longa, nada é apagado e a lista só cresce até os BEs ficarem velhos o bastante.
- **Instalação mais lenta.** Criar um ambiente leva tempo, e isso se repete a cada transação.
- **Mais disco usado.** Cada BE guarda os blocos que mudam depois, como o banco do `pkg`, até ser destruído.
- **Voltar fica menos óbvio.** Depois da instalação, escolha o BE pela data e hora; não presuma que o mais novo ou o mais antigo é o certo.

**O que o instalador faz.** Com raiz em ZFS e `pkg-be-plugin` instalado, o instalador pergunta se deve pausar o plugin (o padrão). Pausar grava `BE_PLUGIN_ENABLED = false;` em `/usr/local/etc/pkg/be.conf`, depois de guardar o original como `be.conf.aurtty-orig` (ou deixar a marca `be.conf.aurtty-absent` se não havia arquivo). O plugin volta ao normal quando o instalador termina, falha ou é interrompido com Ctrl+C. O `--atualizar` não pergunta e não mexe no plugin.

**Recomendado numa máquina que você valoriza.** Crie **um** BE você mesmo antes de começar, com um nome que as suas ferramentas não vão apagar:

```sh
bectl create before-aurtty
```

Depois, `bectl activate before-aurtty` e `reboot` levam de volta ao sistema de antes da instalação. (O que foi gravado depois desse BE, na sua home por exemplo, não está nele.)

**Se a máquina reiniciar ou perder energia durante a instalação** (e nada pôde restaurar o arquivo), o `pkg-be-plugin` fica pausado. Rodar `sh install.sh` de novo devolve o original primeiro e avisa. Para fazer à mão:

```sh
mv /usr/local/etc/pkg/be.conf.aurtty-orig /usr/local/etc/pkg/be.conf
# se antes não havia be.conf:  rm /usr/local/etc/pkg/be.conf /usr/local/etc/pkg/be.conf.aurtty-absent
```

**Se você mantiver o plugin ligado, ou usar outra ferramenta,** confira o `bectl list` depois. Apague os que não precisa com `bectl destroy -o <nome>` (nunca o ativo, marcado com `N` ou `R`). No `pkg-be-plugin`, dá também para ajustar `BE_PLUGIN_SKIP_TRANSACTIONS`, `BE_PLUGIN_REPOSITORIES` ou `BE_PLUGIN_KEEP`; veja `pkg-be-plugin(8)`. Para outra ferramenta, pause-a como a documentação dela indica antes de rodar o instalador.

### Atualizar uma máquina já instalada

Quando o repositório muda, não precisa reinstalar. Como root:

```sh
aurtty-update        # git pull + mostra as novidades + sh install.sh --atualizar
```

Depois, saia e entre de novo na sessão, ou recarregue com `super + alt + r`. Não precisa reiniciar.

<details>
<summary><b>O que o <code>--atualizar</code> faz</b></summary>

- **Não faz perguntas:** usa as respostas salvas em `/usr/local/etc/freebsd-bspwm-aurtty.conf`. Mostra um resumo com **Atualizar** ou **Mudar opções**.
- **Instala só os pacotes novos** da lista.
- **Reaplica configs, temas, fontes e scripts.** Antes, as configs atuais vão para `~/.config-backup-<data>`. Se você mudou algo à mão, copie de lá.
- **Não mexe** em usuário nem em senha.
- **Remove o firewall de versões antigas:** se o `/etc/pf.conf` foi criado por este projeto, ele é apagado e o pf desligado. Um `pf.conf` seu fica como está.
- Instalações antigas, sem o arquivo de respostas, fazem as perguntas na primeira vez (precisa de terminal: console ou `ssh -t`).

Passo a passo manual: `cd <pasta do clone> && git pull && sh install.sh --atualizar`. Ajuda: `sh install.sh --help`.

</details>

---

## 📦 O que vem instalado

| Camada | Componentes |
|---|---|
| Sessão | Xorg, bspwm, sxhkd |
| Barra e composição | polybar (`bar07`), picom |
| Launcher e menu | rofi, jgmenu |
| Notificações e clipboard | dunst, clipcat |
| Login | LightDM com tema próprio `AurTTY-Login` |
| Terminal | alacritty + bash, oh-my-bash, ble.sh, fzf-tab, eza, zoxide, fzf |
| Editor | Neovim + AstroNvim |
| Apps | Firefox (tema escuro, sem patrocinados), Thunar, gsimplecal, dock Plank |
| Música | MPD (`musicpd`), `mpc`, ncmpcpp |
| Monitores | gnome-system-monitor, baobab, btop, htop, ncdu |
| Áudio | pulseaudio, pavucontrol, pamixer, playerctl |
| Utilitários | feh, maim, xclip, xdotool, jq, ImageMagick7, i3lock-color |
| Aparência | GTK TokyoNight-zk, ícones TokyoNight-SE, cursor Qogirr-Dark, JetBrainsMono Nerd Font, Material Symbols |
| Efeitos | CloseFX (janelas se montam com partículas e se desfazem ao fechar), MoveResize |

**Ferramentas de desenvolvimento e redes** (opcionais, ligadas por padrão):

| Categoria | Ferramentas |
|---|---|
| Versionamento e terminal | lazygit, tmux, gh, mise, uv |
| HTTP e dados | xh, httpie, jq, yq |
| Linguagens | python3, node22 + npm, deno |
| Clientes de banco | sqlite3, `psql`, `pgcli`, MariaDB/MySQL, `valkey-cli` |
| Qualidade | shellcheck, pre-commit |
| Bancos locais | Bastille + `devdb` |

---

## 🧭 Uso diário

### Atalhos principais

| Atalho | Ação | | Atalho | Ação |
|---|---|---|---|---|
| `super + Return` | terminal | | `super + 1..9` | ir para a área de trabalho |
| `super + space` | lançador (rofi, abas Apps / Games) | | `super + ctrl + 1..9` | mandar janela para a área |
| `super + shift + space` | lançador com tudo | | | |
| `super + b` | Firefox | | `super + shift + t / a / f` | lado a lado / flutuante / tela cheia |
| `super + f` | Thunar | | `super + alt + setas` | mudar o foco |
| `super + e` | editor | | `alt + Tab` | trocar de janela |
| `super + x` | fechar janela | | `super + alt + w` | trocar o wallpaper |
| `super + alt + r` | recarregar o bspwm | | `super + Escape` | recarregar os atalhos |

A lista completa fica em **`alt + F1`**.

### Painéis da barra

Os módulos da barra abrem ferramentas numa janela flutuante:

| Clique em | Abre | Para quê |
|---|---|---|
| RAM | gnome-system-monitor | gráficos de CPU, memória e rede (aba *Recursos*) |
| RAM (botão direito) | `btop` | processos por memória (`k` encerra) |
| Disco | baobab | mapa gráfico do que ocupa o disco |
| Disco (botão direito) | `ncdu` | pastas que mais ocupam em `/` (`d` apaga) |
| 🎵 | ncmpcpp | player de música (MPD) |
| ⏮ ⏯ ⏭ | — | música anterior / tocar-pausar / próxima |
| Atualizações | terminal | lista as atualizações do `pkg` e oferece rodar o `atualizar` |
| Relógio | `gsimplecal` | calendário (outro clique fecha) |
| ⏻ | menu de energia | bloquear, suspender, sair, reiniciar, desligar e **timer** |

O módulo de rede mostra a velocidade da interface padrão, atualizada a cada 3 s.

<details>
<summary><b>Notas sobre a barra</b></summary>

- **Música:** coloque as músicas em `~/Music`. O MPD roda por usuário (`~/.config/mpd/mpd.conf`) e o `MusicSync` põe todas na fila, inclusive as novas (pede ao MPD para reler a pasta a cada minuto: o MPD só liga o `auto_update` no Linux, embora o FreeBSD 15 tenha inotify). O áudio sai pelo OSS (`/dev/dsp`): o pacote `musicpd` do FreeBSD vem sem PulseAudio.
- **Atualizações:** o root atualiza o catálogo do `pkg` no boot e a cada 6 horas (`/usr/local/etc/cron.d/freebsd-bspwm-aurtty`); a barra conta, a cada hora, o que o `pkg version -R` aponta como mais novo. Em instalações pkgbase isso inclui o sistema base.
- **Timer:** agenda o desligamento com `shutdown -p +<minutos>` (15 min a 3 h, ou um tempo próprio como `45` ou `23:30`) e permite cancelar. O instalador põe o usuário no grupo `operator`, que pode rodar o `shutdown`.
- O projeto usa `ncdu` e não `gdu`: o pacote `gdu` conflita com o `coreutils` (os dois instalam `/usr/local/bin/gdu`). O `pkg` remove o `coreutils` para instalá-lo, e isso quebra os shims.

</details>

### Terminal

Cada terminal novo sorteia uma figura procedural em blocos coloridos, gerada sem fotos (`extras/bash/universo/`): Andrômeda, Pilares da Criação, TON 618, Nebulosa do Caranguejo, Eta Carinae, VY Canis Majoris, Júpiter, Marte, Saturno e 55 Cancri e. Ela anima até o primeiro comando, com informações do sistema ao lado.

| Quero… | Faça |
|---|---|
| parar a animação | `figura off` |
| fixar uma figura | `FIGURA_FIXA=<pasta>` |
| desligar a saudação | `FIGURA=0` |
| esconder só as informações | `FIGURA_INFO=0` |

Também: `TAB` abre o fzf com prévia (`eza` para pastas, `bat` para arquivos), `Ctrl+R` busca no histórico e `Ctrl+T` em arquivos. O `root` continua com `/bin/sh`; no `su -` interativo, entra no bash com o mesmo tema.

### `devdb`: bancos em jails

O FreeBSD não tem Docker nativo. O `devdb` cria uma jail **thin** do Bastille para cada banco, acessível em `127.0.0.1`:

```sh
devdb criar postgres     # ou mysql, valkey, mongo
devdb lista              # bancos e estado
devdb shell <banco>
devdb parar | iniciar | apagar <banco>
```

| Banco | Porta | Conexão |
|---|---|---|
| PostgreSQL 17 | 5432 | `psql -h 127.0.0.1 -U postgres` (sem senha) |
| MariaDB 11.4 | 3306 | `mysql://dev:dev@127.0.0.1:3306` |
| Valkey (Redis) | 6379 | `redis://127.0.0.1:6379` |
| MongoDB 7 | 27017 | `mongodb://127.0.0.1:27017` |

<details>
<summary><b>Detalhes do devdb</b></summary>

- Cada banco vira a jail `devdb-<banco>` em `/usr/local/bastille/jails/`, com filesystem e processos isolados.
- A jail usa a rede do host. O MariaDB fica preso a `127.0.0.1`; os outros usam a escuta local padrão. **Não exponha essas portas na rede.**
- Antes de criar, o script checa a porta com `sockstat -4l -p` e recusa se ela estiver em uso.
- O PostgreSQL recebe `sysvshm`, `sysvsem` e `sysvmsg` próprios da jail.
- As jails sobem no boot (`bastille_enable=YES`).
- O primeiro `criar` baixa o sistema base da versão do host, uma vez por versão.
- Precisa de root, pedido via `su`. Log em `/var/log/devdb.log`.

> [!WARNING]
> Credenciais padrão, sem TLS: feito para laboratório. Jails isolam processos e arquivos, mas não substituem firewall, segmentação de rede ou hardening.

</details>

### `atualizar`: sistema e pacotes com rollback

```sh
atualizar            # atualiza o FreeBSD e os pacotes
atualizar --lista    # lista as cópias (boot environments)
atualizar --voltar   # volta para a cópia mais recente e pede reboot
```

- Em **ZFS**, cria antes o boot environment `antes-<data>` e mantém os 5 mais recentes. Também dá para voltar pelo menu do boot (opção 8).
- Em **UFS**, avisa que não há cópia e pede confirmação.
- Detecta **pkgbase** e usa `pkg upgrade`; senão, usa `freebsd-update` + `pkg upgrade`.

### Personalização

- **Paleta de fogo na barra:** em `~/.config/bspwm/bars/bar07/config.ini`, troque `include-file = ../colors.ini` por `include-file = fogo.ini`.
- **Wallpapers:** **FreeBSD dark** (padrão) e uma homenagem ao ArchBSD/PacBSD, além dos do Emilia, em `super + alt + w`.

---

## 🧩 Como funciona

```
FreeBSD 14/15 (ZFS ou UFS)
│
├── Xorg + driver de vídeo (vesa | scfb | drm-kmod | nvidia)
│   └── LightDM (AurTTY-Login)  ou  autostart no ttyv0  ou  startx
│       └── bspwm (tema Emilia / Tokyo Night)
│           ├── sxhkd            atalhos
│           ├── polybar bar07    barra superior
│           ├── picom            composição
│           ├── rofi / jgmenu    launcher e menu
│           ├── dunst / clipcat  notificações e clipboard
│           ├── alacritty        bash + oh-my-bash + ble.sh + fzf-tab
│           └── apps             Firefox, Thunar, AstroNvim
│
└── Bastille (jails thin)
    └── devdb-<banco>            PostgreSQL | MariaDB | Valkey | MongoDB
```

Os scripts do tema Emilia esperam um Linux (coreutils GNU, `iproute2`, `/sys`, `systemctl`). Em vez de mudar o sistema, o projeto põe **shims** em `freebsd-bin/`, no início do `PATH` da sessão.

<details>
<summary><b>Etapas do <code>install.sh</code></b></summary>

O script roda com `set -eu`, nesta ordem:

| # | Etapa | O que acontece |
|---|---|---|
| 1 | Pré-checagem | Confirma FreeBSD, root e a pasta `dotfiles/` |
| 2 | Perguntas | Usuário, senha, teclado, vídeo, login, terminal e ferramentas de dev |
| 3 | Pacotes | `pkg bootstrap` + `pkg update`; instala base, vídeo e dev; registra falhas por pacote |
| 4 | Sistema | dbus, módulo de vídeo em `kld_list`, `xorg.conf.d` de teclado e driver |
| 5 | Usuário | Cria com `pw` ou adiciona a `wheel` e `video` |
| 6 | Aparência | Temas GTK, ícones e cursor (com SHA-256), fontes |
| 7 | Dotfiles | Copia para `~/.config`, com backup das configs antigas |
| 8 | AstroNvim | Template oficial em commit fixado |
| 9 | Login | LightDM com tema, sessão `bspwm (AurTTY)` e regras de polkit |
| 10 | Terminal | oh-my-bash, ble.sh, fzf-tab, eza, zoxide, saudação, `.bashrc` |
| 11 | Operação | `atualizar`, `aurtty-update`, `aurtty-painel`, `devdb`; Bastille no boot |
| 12 | Ajustes | Picom em `xrender` para vesa/scfb; remove pf antigo; resume avisos |

</details>

<details>
<summary><b>Shims de <code>freebsd-bin/</code></b></summary>

Vários dependem do pacote **`coreutils`** (`gdate`, `gnustat`, `gshuf`). Se ele for removido, a barra e o seletor de wallpaper param.

| Shim | Substitui | Como |
|---|---|---|
| `sed`, `date` | GNU sed/date | `gsed`, `gdate` |
| `stat`, `shuf` | coreutils | versões GNU (`stat` → `gnustat`) |
| `tac` | coreutils | `tail -r` do sistema base |
| `flock` | util-linux | aceita só `flock <fd>` e ignora a trava |
| `systemctl` | systemd | `poweroff`, `reboot`, `suspend` via ConsoleKit2 |
| `uptime -p` | procps | calcula a partir de `kern.boottime` |
| `pidof` | procps | sobre `pgrep -x` |
| `ip route show default` | iproute2 | `route -n get default` |
| `NetStatus` | `internal/network` da polybar | `netstat -I` na interface padrão |
| `polybar-msg` | socket de IPC da polybar | usa a fila FIFO da polybar quando o socket não existe |
| `FsUsage` | `internal/fs` da polybar | `df -h` |

</details>

<details>
<summary><b>Versões e checksums fixados</b></summary>

Tudo que vem de fora do FreeBSD tem versão e SHA-256 no topo do `install.sh`. A função `baixar_verificado` aborta se o checksum não conferir.

| Recurso | Fixação |
|---|---|
| Dotfiles do gh0stzk | commit `793f584` (arquivo `UPSTREAM`) |
| JetBrainsMono Nerd Font | `v3.4.0` + SHA-256 |
| oh-my-bash | commit `abf8461` + SHA-256 |
| ble.sh | `v0.4.0-devel3` + SHA-256 |
| fzf-tab-completion | commit `7014e0a` + SHA-256 |
| Template AstroNvim | commit `49a7161` + SHA-256 |
| Material Symbols Rounded | commit `10ecc14` + SHA-256 |
| Tema GTK, ícones e cursor | pacotes do gh0stzk + SHA-256 |

Os pacotes do `pkg` vêm do repositório oficial e não são fixados pelo projeto.

</details>

<details>
<summary><b>Estrutura do repositório</b></summary>

```
freebsd-bspwm-aurtty/
├── install.sh            instalador POSIX sh
├── UPSTREAM              URL + commit dos dotfiles do gh0stzk
├── dotfiles/             GERADO por tools/sincronizar-upstream.sh (não editar)
│   ├── config/           bspwm, polybar, rofi, dunst, picom, alacritty...
│   ├── home/             .gtkrc-2.0, .icons
│   └── fonts/
├── extras/               peças próprias do projeto
│   ├── bspwm/            personalizações do desktop AurTTY, copiadas por cima do upstream
│   ├── music/            mpd.conf e config do ncmpcpp
│   ├── bash/             bashrc, fzf-tab-preview, universo/
│   ├── bin/              atualizar, devdb, aurtty-update, aurtty-painel
│   ├── installer/        tema do bsddialog
│   ├── lightdm/          tema e avatar da tela de login
│   ├── walls/ fonts/ arte/ polybar/ firefox/ gsimplecal/ dock/
├── freebsd-bin/          shims GNU/Linux → FreeBSD
├── tools/                sincronizar-upstream.sh, gerar-wallpapers.py, gerar-icone-aurtty.py
└── docs/screenshots/
```

</details>

---

## 🩺 Solução de problemas

Primeiro passo: `grep -iE 'erro|error' /var/log/freebsd-bspwm-aurtty.log`.

| Sintoma | O que fazer |
|---|---|
| Pacotes falharam no fim | Veja o log e instale com `pkg install` |
| Driver de vídeo não carregou | Reinicie; confira `kldstat` e `sysrc -n kld_list` |
| Sem música / `No Music` na barra | `pgrep -x musicpd`; log em `~/.config/mpd/log`. As músicas ficam em `~/Music` |
| O timer diz que não conseguiu agendar | O usuário precisa estar no `operator`: `id`; corrija com `pw groupmod operator -m <usuário>` e entre de novo |
| Barra mostra `gdate: not found` ou o seletor de wallpaper fica sem miniaturas | O `coreutils` sumiu (em geral, por causa do `gdu`): `pkg install -y coreutils` |
| Retângulos atrás dos ícones, terminal sem transparência | O picom não está rodando: `pgrep picom` e `~/.xsession-errors`. Se o `picom.conf` corrompeu, copie de novo de `dotfiles/config/bspwm/config/picom/` |
| Cores ou transparência estranhas em VM | Esperado sem GPU: confira se o picom está em `xrender` |
| LightDM não aparece | `sysrc -n lightdm_enable`, `service lightdm status`, `/var/log/lightdm/` |
| Tema ou avatar errado no login | `/usr/local/etc/lightdm/lightdm-gtk-greeter.conf` |
| Terminal sem tema | O shell precisa ser bash: `echo $SHELL` |
| `devdb` falha | `/var/log/devdb.log`, `bastille list`, `sockstat -4l` |
| Jail não volta no boot | `sysrc -n bastille_enable` deve dar `YES` |
| Atualização quebrou algo | `atualizar --voltar` + `reboot` (ZFS), ou opção 8 no boot |
| Dezenas de boot environments depois de instalar, ou o de antes da instalação sumiu | Uma ferramenta cria um BE por transação do pkg, e o instalador faz uma por pacote. Veja [Boot environments durante a instalação](#boot-environments-durante-a-instalação-zfs) |
| O `pkg-be-plugin` parou de criar boot environments depois de uma instalação interrompida | A instalação terminou antes de o plugin ser religado. Rode `sh install.sh` de novo, ou restaure o `/usr/local/etc/pkg/be.conf` como descrito na mesma seção |
| Quero minhas configs antigas | `~/.config-backup-<data>` |

---

## 🤝 Contribuindo

Issues e PRs são bem-vindos. Antes de enviar:

1. Teste numa VM FreeBSD 14/15 limpa (QEMU basta).
2. Mantenha o `install.sh` em POSIX `sh`, sem bashismos.
3. **Não edite `dotfiles/` à mão.** Mude `extras/bspwm/` ou `tools/sincronizar-upstream.sh` e regenere.
4. Não inclua segredos, senhas ou chaves.
5. Diga no PR o que foi testado e o que o log mostrou.

```sh
tools/sincronizar-upstream.sh            # regenera dotfiles/ no commit do UPSTREAM
tools/sincronizar-upstream.sh <commit>   # atualiza para outro commit do gh0stzk
tools/gerar-wallpapers.py                # regenera os wallpapers
tools/gerar-icone-aurtty.py              # regenera a fonte de ícones
```

O projeto não tem testes automatizados. A verificação usa o log do instalador, os checksums e um teste manual em VM.

Texto novo no instalador passa pelo `L "English" "Português"` do `install.sh`, para os dois idiomas andarem juntos.

### 🤖 Ajuda de IA

Este projeto é desenvolvido com ajuda do **Claude** (Anthropic): partes dos scripts, os ports para FreeBSD dos scripts do desktop, as traduções, a documentação e o vídeo de demonstração (edição, legendas e uma trilha original sintetizada) foram feitos com assistência de IA, depois testados em VMs FreeBSD e revisados pelo mantenedor. Os commits feitos assim levam o trailer `Co-Authored-By: Claude`.

<details>
<summary><b>Diferenças em relação ao original (Arch)</b></summary>

- Só o tema **Emilia** e a barra **bar07**.
- Sem os widgets do **eww** por enquanto (o eww existe nos ports como `eww-x11`, mas este setup ainda não usa): o widget de música abre o ncmpcpp, e o card de usuário e a tela de boas-vindas ficaram de fora. O calendário do relógio (gsimplecal) é um acréscimo deste projeto.
- Sem os módulos de bateria e bluetooth (leem `/sys`). O módulo de atualizações conta o `pkg` no lugar do pacman/AUR.
- O Mission Center só existe no Linux: o clique na RAM abre o gnome-system-monitor.
- Logo do **FreeBSD** na área de trabalho ativa, no lugar do pacman. Buraco negro no ícone do launcher (`extras/fonts/AurTTYIcons.otf`).
- Wallpapers próprios e paleta de fogo opcional.
- Shims em `freebsd-bin/` para as ferramentas GNU/Linux.
- Bancos em jails (`devdb`) no lugar do Docker e rollback com boot environments (`atualizar`).
- Sessão em inglês (`LANG=en_US.UTF-8`). Menu do rofi sem demos do GTK, xterm e utilitários.

</details>

---

## 📜 Créditos e licença

- Visual (bspwm, polybar, rofi, dunst, picom, scripts, temas GTK, ícones, cursor e wallpapers do Emilia): **[dotfiles do gh0stzk](https://github.com/gh0stzk/dotfiles)**, GPL-3.0. Os arquivos ficam em `dotfiles/` com os cabeçalhos originais.
- Ícone do buraco negro: desenho próprio, GPL-3.0. A arte do avatar (`extras/arte/`) foi fornecida pelo mantenedor.
- Glifo de homenagem ao ArchBSD/PacBSD: releitura do glifo `arch` do Material Design Icons (Apache-2.0).
- Fontes: JetBrainsMono Nerd Font, FontAwesome, Material Design Icons e Material Symbols (Google, Apache-2.0).
- oh-my-bash, ble.sh, fzf-tab-completion e AstroNvim pertencem aos seus autores.

Projeto derivado, sob a mesma licença **GPL-3.0** (veja [`LICENSE`](LICENSE)), mantido pela AurTTY. Fornecido **sem garantia**.
