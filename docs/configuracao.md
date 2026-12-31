# Configuração do desktop

[English](config.md) · **Português (Brasil)**

`configs/` espelha caminhos dentro da sua pasta pessoal: `configs/.config/` é instalado em `~/.config/`, e `configs/.local/bin/` em `~/.local/bin/`. O instalador copia o conteúdo; ele não gera nem adapta as configurações ao seu hardware.

## O que está incluído

| Pasta | Conteúdo |
|---|---|
| `hypr/` | Configuração modular do Hyprland em Lua, bloqueio de tela, idle, portal |
| `quickshell/` | Barra, menus de configurações, rede, Bluetooth, áudio, brilho, notificações e módulos de sistema |
| `fish/` | Configuração do Fish, inicialização do Hyprland no TTY1, Starship, Atuin e completions |
| `ghostty/` | Configuração do terminal e shaders de cursor |
| `gtk-3.0/`, `gtk-4.0/`, `nwg-look/` | Aparência e preferências de aplicativos GTK |
| `nvim/`, `micro/`, `btop/` | Inicialização do Neovim com LazyVim, editor Micro e monitor de recursos |
| `wal/`, `wpg/` | Configuração para temas derivados de wallpapers |

`wallpapers/` contém mídia distribuída separadamente das configurações. `scripts/import-configs.sh` pode copiar pastas selecionadas do seu `~/.config` para o payload do repositório; essa operação é opcional.

## Revise antes de instalar

A configuração contém escolhas locais que podem não combinar com a sua máquina:

- `hypr/modules/monitors.lua`: saída preferida, posição automática e escala `1`.
- `hypr/modules/environment.lua`: `LANG` e `LC_TIME` são `pt_BR.UTF-8`. Esse locale precisa existir no sistema; o instalador avisa, mas não o gera.
- `hypr/modules/input.lua`: preferências de teclado e entrada (também em Configurações > Entrada).
- `fish/config.fish`: inicia o Hyprland no TTY1. Isso depende do seu shell de login e de como você inicia a sessão.
- `hypr/modules/keybindings.lua`: atalhos e os programas que eles abrem.

O compositor começa em `hypr/hyprland.lua`, e o shell em `quickshell/shell.qml`.

## Wallpapers

`SUPER+D` abre o seletor de wallpapers do shell. As pastas ficam em Configurações > Wallpapers: digite um caminho ou aperte **Escolher**.

| Tipo | Pasta padrão | Programa |
|---|---|---|
| Estático | `~/Pictures/Wallpapers` | `awww` |
| Vídeo `.mp4` | `~/Videos/wallpaper-live` | `mpvpaper` |

O instalador cria essas pastas e copia os wallpapers do projeto. O primeiro login aplica o padrão do tema; um wallpaper escolhido por você fica. `wallpaper-menu --clear-cache` apaga as prévias. Quando o shell não está rodando, o mesmo atalho abre um menu do Rofi.

### Temas de cores

Configurações > Temas tem o tema Monolith original, temas prontos e uma paleta dinâmica tirada do wallpaper (o padrão). O Fish usa as mesmas cores. `monolith-theme check` lista o que a paleta dinâmica precisa, e `monolith-theme clear-cache` remove as paletas geradas.

## Aplicativos padrão

No Arch, o instalador pergunta se os arquivos devem abrir com os aplicativos que ele instalou: imagens no Loupe, vídeo e áudio no mpv, PDFs no Papers, documentos no LibreOffice, texto no micro e pastas no Nautilus. Só mudam os tipos de arquivo sem um aplicativo escolhido por você, e só quando esse aplicativo está instalado. O `~/.config/mimeapps.list` antigo vai antes para o backup. `--yes` pula esta etapa. No NixOS é a opção `programs.monolith.defaultApps`.

## Arquivos excluídos na importação

O importador evita copiar alguns dados de máquina e artefatos, incluindo:

| Caminho ou padrão | Por que é excluído |
|---|---|
| `micro/backups/` | Pode conter versões de qualquer arquivo editado. |
| `fish/fish_variables` | Pode guardar variáveis e caminhos particulares da máquina. |
| `fish/conf.d/*.env.fish` | Arquivos gerados por instaladores de terceiros e com caminhos locais. |
| `*.bak`, `*~`, `*.swp`, `*.tmp`, `*.log`, `__pycache__`, `.git`, `.DS_Store` | Backups temporários e artefatos locais. |

Essas exclusões são aplicadas pelo importador; elas não substituem a revisão manual dos arquivos antes de publicar. O projeto não deve receber tokens, chaves, credenciais, e-mails ou caminhos privados.

## Estrutura simplificada

```text
configs/
├── .config/
│   ├── hypr/         compositor e atalhos
│   ├── quickshell/   barra, menus e componentes do desktop
│   ├── fish/         shell e inicialização
│   ├── ghostty/      terminal e shaders
│   └── ...           ferramentas e preferências visuais
└── .local/bin/       utilitários chamados pelos atalhos
```

Para instalar ou desfazer a instalação, consulte o [guia de instalação](instalacao.md).

## Aplicativo de configurações

Menu `Super` → **Configurações**, ou `qs ipc call shell settings <página>`. As mudanças valem na hora e ficam salvas em
`~/.local/state/quickshell-monolith/settings.json`.

- **Tela e Hyprland** gravam `~/.config/hypr/generated/monitors.lua` e `settings.lua`, carregados depois dos seus
  arquivos. Apague um deles para voltar aos seus `modules/*.lua`. Uma mudança de monitor é revertida após 15 segundos se
  você não clicar em **Manter**.
- **Entrada** tem o layout do teclado (`us`) e a variante dele (`intl`), usados no lugar de `kb_layout` e `kb_variant` em
  `hypr/modules/input.lua`. Aperte Enter para aplicar. Para vários layouts, separe por vírgula nos dois campos
  (`us,br` e `intl,`). `localectl list-x11-keymap-variants us` lista as variantes de `us`. Uma variante que o layout não
  tem é recusada: o campo avisa e o layout fica sem variante.
- **Microfone** tem [supressão de ruído](noise-suppression.pt-br.md) e um equalizador de 5 faixas. Os aplicativos recebem
  o resultado na entrada **Monolith Mic**. **Ouvir o microfone** toca o som de volta; use fones.
- **Áudio** tem um equalizador de 10 faixas com predefinições. **Mais efeitos** tem reforço de grave e de volume
  (valores altos podem distorcer), o virtualizador e o 8D, ambos para fones. O resultado é a saída **Monolith Audio**. Os
  efeitos iniciam com o PipeWire no login, mesmo sem o shell.
- **Barra** escolhe a borda, o estilo (*Plana*, *Cápsula* ou *Moldura*, uma borda em volta da tela toda), os módulos e os
  menus que abrem ao parar o mouse numa borda: o menu central (relógio, clima, medidores, player) no meio da barra, e o
  menu de energia no meio da borda direita.
- **Widgets** ficam na área de trabalho, por baixo das janelas. **Organizar widgets** (`SUPER + B`) adiciona, move,
  redimensiona e remove. Scripts podem usar `qs ipc call widgets list`, `size`, `set` e `option`; novos tipos estão
  descritos no topo de `quickshell/services/Widgets.qml`.
- **Rede e Bluetooth** substituem o nm-applet e o blueman: redes ao alcance e salvas, senhas, conexão automática e
  prioridade; parear, conectar, confiar e remover dispositivos. Os menus da barra ficam com o essencial.
- **Armazenamento** mostra a saúde dos discos e limpa caches. Ele lista o que cada item remove e pede um segundo clique.
- **Atualização** compara o seu clone com o remoto dele e lista os commits novos (ver
  [Requisições de rede](#requisições-de-rede-feitas-pelo-shell)).
- **YouTube Music** (app da th-ch) só oferece aleatório e repetir pelo plugin *API Server*: ative-o e escolha *Sem
  autorização* ou cole um token em Configurações → Barra.

Logs: `qs log` para o shell, `journalctl --user -u monolith-micfx` e `-u monolith-audiofx` para os efeitos de áudio.

## Tela de bloqueio

`SUPER + Z`, 10 minutos sem uso, `loginctl lock-session` e os botões Bloquear do shell rodam
`~/.config/hypr/scripts/lock.sh`. A tela de bloqueio é um processo separado, então uma queda ou recarga do shell nunca
desbloqueia a tela. Ela confere a senha com o PAM e não pede nada à rede, a não ser uma verificação da conexão quando você
clica em *Verificar* no cartão de rede.

- **Suspender e hibernar** bloqueiam primeiro (`hypr/scripts/sleep.sh`). Se o bloqueio não aparece, o computador continua
  ligado e uma notificação avisa; só a ação de bateria crítica suspende mesmo assim.
- **Fundo**: o tema padrão desfoca uma captura feita logo antes de bloquear, apagada ao desbloquear. O tema Nothing mostra o
  wallpaper atual com um desfoque leve e não captura nada.
- **O que ela mostra**: no tema padrão, um painel de vidro no monitor principal com clima, CPU, RAM, temperatura, disco e
  rede, a senha, as notificações e a música tocando; os outros monitores mostram a hora e a data. Configurações > Perfil
  esconde a foto e o nome, a música ou as notificações; Configurações > Sistema escolhe entre a tela de bloqueio do MONOLITH e o
  `hyprlock`, que também assume se a primeira falhar.
- **Privacidade**: no tema padrão, o texto das notificações pode ser lido e limpo sem a senha. Desative
  *Mostrar as notificações na tela de bloqueio* (Configurações > Perfil) para mostrar só a quantidade.
- **Para não bloquear por inatividade**: `pkill hypridle`. É ele que também bloqueia ao fechar a tampa.
- **Testar com segurança**: deixe outro TTY logado (`Ctrl + Alt + F3`). Se a tela ficar bloqueada sem um campo que
  funcione, rode lá o `hyprlock` com `WAYLAND_DISPLAY` e `HYPRLAND_INSTANCE_SIGNATURE` da sessão, ou
  `hyprctl --instance 0 dispatch 'hl.dsp.exit()'` para encerrar a sessão.

## Autenticação (polkit)

O shell responde aos pedidos de senha de administrador (`pkexec`, discos, impressoras...) com uma janela própria
(`quickshell/polkit/`). Ela mostra quem pede e como qual usuário. A senha vai direto para o helper do polkit: o shell
nunca a guarda, registra ou valida.

Se outro agente polkit já estiver na sessão, o shell avisa e tenta de novo depois. `MONOLITH_POLKIT=0` no ambiente do
shell desliga o agente dele.

## Captura e gravação de tela

| Teclas | O que abre |
|---|---|
| `SUPER + SHIFT + Delete` | capturar uma área |
| `SUPER + Delete` | capturar o monitor |
| `SUPER + R` | gravar uma região ou o monitor; de novo para parar |

No overlay, `Tab` troca o modo (região, janela, tela, gravar), `Enter` captura, `E` captura e abre o editor, `C` copia a
cor sob o ponteiro, `T` define um timer e `Esc` cancela. A imagem é salva em `~/Pictures/Screenshots` e copiada. Um card
no canto a abre, edita ou apaga.

O editor tem caneta, seta, retângulo, pixelizar e texto (`P A R B T`). `Ctrl + Z` desfaz, `Enter` salva por cima do
arquivo, `Esc` descarta as marcas. Pastas, nome do arquivo, som, áudio e qualidade ficam em Configurações > Captura. Sem
o shell, as mesmas teclas usam `grim`, `slurp` e `hypr/scripts/toggle-gsr.sh`.

### Capturas organizadas por jogo / aplicativo

O `~/.local/bin/monolith-shots` guarda cada captura numa pasta por jogo (`rocket-league/`, `terraria/`), e em `desktop/`
quando é outra coisa ou é incerto. Configurações > Captura desliga isso, dá uma pasta a cada aplicativo, organiza
capturas antigas e desfaz a última organização.

- **Suas regras** ficam em `~/.config/monolith/screenshot-rules.json`, como expressões regulares sobre `class`, `title`
  ou `exe`: `{"rules": [{"folder": "minecraft", "class": "^Minecraft"}], "desktop": ["^obsidian$"]}`.
- **Capturas antigas** soltas na pasta ou em `~/Pictures` são organizadas uma vez por sessão. Só entram nomes que
  ferramentas de captura escrevem, e nunca um arquivo que já está numa subpasta.
- **Nada é apagado**: cópias idênticas vão para `_duplicates/`, e `monolith-shots undo` desfaz a última execução.
- **Mais comandos**: `monolith-shots status`, `explain <arquivo>`, `move <arquivo> <pasta>`, `sort --dry-run`.

## Histórico da área de transferência

`SUPER + V` abre o histórico da área de transferência: busca, filtros (`Tab`) e uma prévia do item selecionado. Sem o
shell, a mesma tecla lista o histórico no rofi.

- **Teclas**: `Enter` cola, `Shift + Enter` só copia, `Ctrl + P` fixa, `Del` apaga, `Ctrl + Del` limpa o que não está
  fixado, `Esc` fecha. O botão direito abre as ações.
- **O que não é guardado**: cópias marcadas como sensíveis por gerenciadores de senhas, cópias dos aplicativos ignorados
  (KeePassXC, Bitwarden e 1Password por padrão) e o que for copiado com a sessão bloqueada ou o histórico pausado.
- **Itens fixados** não contam no limite e continuam depois de limpar o histórico. Ficam em
  `~/.local/share/monolith/clip-pins/`.
- **Configurações > Área de transferência** tem o limite de itens, os aplicativos ignorados, pausar e limpar.

## Reconexão automática do Bluetooth

O `monolith-bt-reconnect` é um serviço de usuário que conecta os seus dispositivos de novo depois de ligar o
computador, voltar da suspensão ou perder o sinal, sem o shell. Ele vale para os que já foram conectados e estão
pareados e **confiáveis**; o menu Bluetooth marca um dispositivo como confiável ao conectá-lo.

- Um dispositivo que você desconecta neste computador fica desconectado até você conectá-lo de novo. Um que está
  desligado é tentado em intervalos cada vez maiores.
- `~/.local/bin/monolith-bt-reconnect --status` lista os dispositivos; `journalctl --user -u monolith-bt-reconnect`
  mostra cada tentativa.
- Para desligar: Configurações > Bluetooth, ou `systemctl --user disable --now monolith-bt-reconnect`
  (NixOS: `monolith.bluetooth.autoReconnect = false`).

## Requisições de rede feitas pelo shell

O shell contata os serviços abaixo, e só quando o recurso que precisa deles está em uso. Cada um pode ser
desligado; nada além disso sai da máquina.

| Recurso | Serviço | O que é enviado | Quando | Como desligar |
|---|---|---|---|---|
| Clima (menu central, widget de clima) | `api.open-meteo.com`, `air-quality-api.open-meteo.com` | latitude e longitude | quando a aba ou o widget aparece, no máximo a cada 20 minutos (a última resposta fica em `~/.cache/monolith/weather.txt`: um reinício e a tela de bloqueio a reaproveitam) | Configurações > Barra > Menu central (sem widget de clima, menu central desligado) |
| Clima: busca da cidade | `geocoding-api.open-meteo.com` | a cidade digitada nas Configurações | uma vez por cidade | deixe a cidade vazia |
| Clima: localização sem cidade | `ipinfo.io` | o seu endereço IP (é a própria requisição) | quando não há cidade definida | Configurações > Barra > Menu central > *Clima: localizar pelo IP* (desligado: sem clima até definir uma cidade) |
| Letras | `lrclib.net`, `music.163.com` (NetEase), `api.lyrics.ovh` | artista, título, álbum e duração da faixa em reprodução | quando as letras são exibidas; os resultados ficam em cache | uma chave por fonte em Configurações > Barra > Player; todas desligadas = nenhuma requisição |
| Capas de álbum | a URL que o player publica (MPRIS `artUrl`) | um download simples | quando uma faixa entra no histórico | — (o endereço vem do seu player) |
| Verificação de atualização (Arch, CachyOS) | o remoto `origin` do seu clone, `api.github.com` | um `git fetch` e uma requisição anônima à API | quando Configurações > Atualização é aberta | não abra a página |
| Controles do YouTube Music | `127.0.0.1` (plugin API Server do player) | só local | quando o YouTube Music é o player | — |

Antes de uma atualização rodar, Configurações > Atualização lista os commits que ela traz (e avisa quando o próprio
instalador muda) e pede um segundo clique; o clone é então avançado exatamente para a revisão listada, se
ela estiver assinada com uma chave em que o shell instalado confia ([Assinatura](instalacao.md#assinatura)). A linha de
comando do menu central guarda o histórico no `settings.json`; *Guardar o histórico de comandos* (Configurações >
Barra > Menu central) desliga isso e apaga o que foi salvo.
