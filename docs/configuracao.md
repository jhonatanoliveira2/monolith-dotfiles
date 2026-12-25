# Configuração do desktop

[English](config.md) · **Português (Brasil)**

`configs/` espelha caminhos dentro da sua pasta pessoal: `configs/.config/` é instalado em `~/.config/`, e `configs/.local/bin/` em `~/.local/bin/`. O instalador copia o conteúdo; ele não gera nem adapta as configurações ao seu hardware.

## O que está incluído

| Pasta | Conteúdo |
|---|---|
| `hypr/` | Configuração modular do Hyprland em Lua, bloqueio de tela, idle, portal e temas do Rofi |
| `quickshell/` | Barra, menus de configurações, rede, Bluetooth, áudio, brilho, notificações e módulos de sistema |
| `fish/` | Configuração do Fish, inicialização do Hyprland no TTY1, Starship, Atuin e completions |
| `ghostty/` | Configuração do terminal e shaders de cursor |
| `gtk-3.0/`, `gtk-4.0/`, `nwg-look/` | Aparência e preferências de aplicativos GTK |
| `nvim/`, `micro/`, `btop/` | Inicialização do Neovim com LazyVim, editor Micro e monitor de recursos |
| `wal/`, `wpg/` | Configuração para temas derivados de wallpapers |

`wallpapers/` contém mídia distribuída separadamente das configurações. `scripts/import-configs.sh` pode copiar pastas selecionadas do seu `~/.config` para o payload do repositório; essa operação é opcional.

## Revise antes de instalar

As configurações têm algumas escolhas locais que podem não corresponder ao seu equipamento:

- `hypr/modules/monitors.lua` seleciona automaticamente a saída preferida, posição automática e escala `1`. Ajuste o arquivo se seu arranjo de monitores exigir outra coisa.
- `hypr/modules/environment.lua` define `LANG` e `LC_TIME` como `pt_BR.UTF-8`. Esse locale precisa existir no sistema; o instalador avisa, mas não o gera.
- `hypr/modules/input.lua` contém as preferências de teclado e entrada. Revise o layout e os valores antes de usar.
- `fish/config.fish` inicia Hyprland no TTY1 sob as condições definidas no arquivo. Isso depende do shell de login e do modo como você inicia sua sessão.
- `hypr/modules/keybindings.lua` contém atalhos e comandos locais. Confirme que os programas associados estão instalados.

O ponto de entrada do compositor é `hypr/hyprland.lua`. O Quickshell começa em `quickshell/shell.qml`; sua barra e seus componentes ficam nas pastas `components/`, `modules/`, `menus/`, `services/` e `core/`.

## Wallpapers

O atalho `SUPER+D` abre o menu Rofi configurado em `hypr/rofi/wallpaper-menu.rasi` e executa `~/.local/bin/wallpaper-menu`.

| Tipo | Destino na sua pasta pessoal | Motor |
|---|---|---|
| Estático | `~/Pictures/Wallpapers` | `awww` |
| Vídeo `.mp4` | `~/Videos/wallpaper-live` | `mpvpaper` |

O instalador cria esses destinos e copia os wallpapers que acompanham o projeto (`wallpapers/static`). No primeiro login o shell aplica o wallpaper padrão do tema em uso: `blue_sky.png` no tema padrão, `orange_horizon_snowy_ridge.jpg` no tema Nothing. Ligar ou desligar o tema Nothing depois troca um pelo outro enquanto ele ainda estiver na tela; um wallpaper que você escolheu fica. O menu usa `ffmpeg` para gerar prévias em cache; `wallpaper-menu --clear-cache` limpa esse cache.

### Temas de cores

Configurações > Temas alterna entre o tema original do Monolith, temas predefinidos e uma paleta dinâmica (o padrão; o tema Nothing começa com o tema original do Monolith). A paleta dinâmica vem do wallpaper alterado mais recentemente, em qualquer monitor: `~/.local/bin/monolith-theme` executa o `wpgtk` em uma pasta própria (`~/.cache/monolith-theme`), então ele nunca define wallpapers nem altera `~/.config/wpg`. Para vídeos, lê um frame representativo quando o vídeo é escolhido. A escolha e a paleta ficam em `~/.local/state/quickshell-monolith/settings.json`; `fish/conf.d/monolith-theme.fish` aplica as mesmas cores ao Fish, em sessões novas e abertas. `monolith-theme check` lista as dependências e `monolith-theme clear-cache` apaga as paletas geradas.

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
│   ├── hypr/         compositor, atalhos e Rofi
│   ├── quickshell/   barra, menus e componentes do desktop
│   ├── fish/         shell e inicialização
│   ├── ghostty/      terminal e shaders
│   └── ...           ferramentas e preferências visuais
└── .local/bin/       utilitários chamados pelos atalhos
```

Para instalar ou desfazer a instalação, consulte o [guia de instalação](instalacao.md).

## Aplicativo de configurações

Menu `Super` → **Configurações** (ou `qs ipc call shell settings <página>`). Abas: Sistema, Tela, Hyprland, Barra,
Áudio, Microfone, Widgets, Notificações, Rede, Bluetooth, Energia (só em notebooks), Armazenamento, Entrada e Atualização.

- **Tela** e **Hyprland** aplicam as mudanças na hora pela API Lua do Hyprland (`hyprctl eval`) e as salvam em
  `~/.config/hypr/generated/monitors.lua` e `~/.config/hypr/generated/settings.lua`. O `hyprland.lua` carrega
  esses dois arquivos por último. Apague um arquivo para voltar aos seus `modules/*.lua`. Uma mudança de
  monitor é revertida após 15 segundos se você não clicar em **Manter**.
- **Microfone** tem supressão de ruído com um motor por vez: RNNoise, DeepFilterNet 3 / Plus, DPDFNet
  (HushMic), WebRTC, SpeexDSP ou Noise Repellent, cada um com seus ajustes, CPU e latência
  medidas e botões de instalar / remover (ver [Supressão de ruído do microfone](noise-suppression.pt-br.md)), e
  um equalizador de 5 faixas (100 Hz – 8 kHz, ±12 dB, com corte abaixo de 80 Hz) com predefinições, incluindo
  *Voz grave*. Arraste uma faixa, role sobre ela (±1 dB) ou dê clique duplo (0 dB); **Desfazer alterações**
  volta aos valores de quando a página foi aberta; **Zerar** volta ao plano. Os efeitos criam a entrada
  **Monolith Mic**, que vira a padrão enquanto estão ligados; escolher outra entrada muda o microfone filtrado. **Ouvir o microfone** toca a entrada padrão de
  volta via `pw-loopback` (atraso opcional de 0,3 / 1 s, para após 2 min); use fones. Logs: `[micfx]` /
  `[mictest]` no log do Quickshell, `journalctl --user -u monolith-micfx`.
- **Áudio** tem o mesmo equalizador para a saída (10 faixas, 31 Hz – 16 kHz) com predefinições (Bass boost,
  Extreme bass, Funk, Trap, Rock, Vocal boost, Deep house, ASMR, Pop, Eletrônica, Jazz, Clássica, Lo-fi, Podcast,
  Volume baixo, Agudos). A gaveta **Mais efeitos** guarda o reforço de grave, o reforço de volume (pré-ganho;
  valores altos podem distorcer) o virtualizador
  (afasta a música: menos som direto, agudos mais suaves e reverberação) e o **8D** (a música gira pela cabeça, com
  o tempo de cada volta ajustável), ambos para fones. A saída **Monolith Audio** vira a
  padrão enquanto os efeitos estão ligados, e escolher outra saída muda o dispositivo para onde o som vai.
- **Entrada** tem o layout do teclado (`us`) e a variante dele (`intl`): o mesmo que `kb_layout` e `kb_variant` em
  `hypr/modules/input.lua`, e valem por cima do arquivo. Aperte Enter para aplicar. Para vários layouts, separe por vírgula nos dois
  campos (`us,br` e `intl,`). Trocar um layout apaga a variante dele, porque cada variante pertence a um layout.
  `localectl list-x11-keymap-variants us` lista as variantes de `us`. Uma variante que o layout não tem
  é recusada: o campo avisa e o layout fica sem variante.
- **Persistência dos efeitos**: cada cadeia é um filter-chain do PipeWire rodado por uma unit de usuário do
  systemd (`~/.config/systemd/user/monolith-micfx.service` / `monolith-audiofx.service`,
  `WantedBy=pipewire.service`) que lê `~/.local/state/quickshell-monolith/micfx.conf` / `audiofx.conf`. Toda
  mudança é salva na hora e os efeitos sobem com o PipeWire no login, mesmo com o shell parado ou reiniciando.
  Desligar os efeitos desativa e remove a unit. Logs: `[micfx]` / `[audiofx]` / `[mictest]`,
  `journalctl --user -u monolith-audiofx`.
- **Estilo da barra** (Configurações → Barra): *Plana* (faixa de ponta a ponta), *Cápsula* (pílula arredondada
  com margem das bordas da tela; numa barra lateral vira uma pílula vertical) ou *Moldura* (a barra continua como
  uma borda fina em volta da tela toda, com cantos internos arredondados, no estilo Caelestia). Só o fundo muda,
  não os módulos. Cápsula e Moldura podem ter sombra (*Sombra da barra*, *Intensidade da sombra*). A moldura é
  opaca; o *Tom da moldura* vai do preto (0%) à cor do tema (100%), e os módulos passam a usar tons claros ou
  escuros das próprias cores do tema para continuarem legíveis.
- **Menu central** (Configurações → Barra → *Menu central*): parar o mouse no meio da barra abre um painel com
  relógio e data, clima (Open-Meteo; defina uma cidade ou deixe vazio para automático), medidores e histórico de
  CPU / RAM / GPU, o player e o tempo ligado. Fecha quando o mouse sai. Só existe enquanto está aberto, então
  não pesa quando fechado. `qs ipc call shell toggle center` abre fixo.
- **Menu de energia** (Configurações → Barra → *Menu de energia*): parar o mouse no meio da borda direita da
  tela abre bloquear, suspender, reiniciar e desligar, só em ícones, com o logo da distro (Arch, NixOS...)
  girando no meio (parado quando as animações estão desligadas). Reiniciar e desligar pedem um segundo clique
  (o ícone vira "?"). Fecha quando o mouse sai; `qs ipc call shell toggle session` abre fixo.
- **Estilo moldura e gavetas**: com a barra no estilo *Moldura*, os menus presos a uma borda saem da moldura
  como gavetas da mesma cor, unidas a ela por cantos côncavos (à barra, quando a barra está naquela borda): o
  menu central no topo (barra lateral), o menu de energia no meio da direita, e o lançador e o seletor de
  wallpaper embaixo, no centro. Nos outros estilos o lançador e o seletor são cartões centralizados.
- **Widgets da área de trabalho** (Configurações → Widgets): relógio, sistema, clima e mídia na área de
  trabalho, por baixo das janelas. **Organizar widgets** (ou `qs ipc call widgets edit`) abre o editor: arraste
  para mover (encaixa numa grade de 8 px), arraste o canto inferior direito para redimensionar (Shift mantém a
  proporção do tipo), P / M / G para os tamanhos prontos, × remove, a barra de cima adiciona; Esc ou
  **Concluir** sai. As posições ficam salvas por monitor no `settings.json`.
  - Cada widget tem tamanho livre, entre o mínimo e o máximo do tipo. O conteúdo acompanha: abaixo do tamanho
    pequeno fica **compacto** (o relógio tira a data, o widget de mídia os controles, sistema e clima os
    detalhes), acima de 1,4 × fica **expandido**.
  - Por widget: **forma** (retângulo arredondado com raio ajustável, quadrado, círculo ou pílula, entre as que o
    tipo aceita), **estilo** (`glass`: a opacidade do tema, o padrão; `card`: sólido; `outline`: só a borda;
    `none`: sem fundo), **opacidade** própria do fundo (senão a do tema) e as **opções** do tipo (ex.: os
    segundos do relógio).
  - Widgets salvos antes deste modelo (`size` pequeno / médio / grande) são migrados uma vez, ao iniciar, para a
    mesma largura e altura: nada muda de lugar nem de visual.
  - Por script: `qs ipc call widgets list` (JSON com os `uid`), `widgets size <uid> <l> <a>`,
    `widgets set <uid> <shape|style|radius|opacity|locked> <valor>`, `widgets option <uid> <id> <valor>`.
  - Um novo tipo de widget é um arquivo QML em `quickshell/widgets/` mais uma entrada em
    `services/Widgets.qml` (os campos estão descritos no topo desse arquivo: id, nomes, glifo, tamanhos, formas,
    opções, arquivo).
- **Armazenamento** lê a saúde dos discos pelo UDisks2, sem root. A limpeza sempre analisa antes e mostra o que
  cada item remove. Apagar exige um segundo clique de confirmação. A limpeza do pacman e do journal pede a
  senha via `pkexec`.
- **Atualização** compara o clone local com o próprio remoto e branch dele: o upstream, se houver, senão
  `origin/<branch>`. Também mostra o status e o limite de requisições da API do GitHub.
- **YouTube Music** (app da th-ch) não expõe aleatório nem repetir via MPRIS. Para usar esses botões, ative o
  plugin *API Server* e escolha a autorização *Sem autorização* ou cole um token em Configurações → Barra. A
  porta padrão é 26538.
- As capas das últimas 50 músicas tocadas ficam em cache em `~/.cache/quickshell-monolith/covers`.
- **Título do player** acompanha o nome da faixa, entre um mínimo e um máximo de caracteres
  (Configurações → Barra → *Título do player: mínimo / máximo*). No menu de mídia, a fonte do título diminui
  em nomes longos e aumenta em nomes curtos.
- **Tocadas recentemente**: clicar em uma faixa envia ela ao player atual via MPRIS (`OpenUri`) e aperta Play
  até ela começar, então players que só carregam a página (YouTube Music) também começam a tocar. Players sem
  `OpenUri` abrem no navegador.
- **Rede** (também o botão *Configurações* do menu de rede) gerencia o NetworkManager por conta própria, sem o
  nm-applet: a conexão atual com os detalhes (IP, gateway, DNS, MAC, sinal, segurança, banda e canal, taxa, BSSID,
  velocidade do link, backend) e **Cancelar** / **Reconectar** / **Desconectar**; as redes ao alcance, com campo de
  senha para uma rede protegida nova; as redes salvas, cada uma abrindo em conectar automaticamente, prioridade
  (−/+), **Mostrar senha** (lida só quando pedida e esquecida ao ocultar), **Trocar senha**, **Conectar** e
  **Esquecer** (pede confirmação). **Trocar senha** mantém o perfil (conectar automaticamente e prioridade), testa a
  senha nova e devolve a antiga quando a rede a recusa. As senhas chegam ao NetworkManager pelo D-Bus ou pela
  entrada padrão do nmcli, nunca pela linha de comando. O menu de rede da barra fica com o essencial: Wi-Fi liga /
  desliga, a lista e entrar numa rede.
- **Bluetooth** (também o botão *Configurações* do menu Bluetooth) substitui o blueman: o adaptador (nome,
  **Procurar**, *Visível para outros dispositivos*, *Reconectar automaticamente*, que liga ou desliga o serviço
  `monolith-bt-reconnect`), depois os dispositivos pareados e os encontrados na busca. Cada dispositivo abre com
  endereço, tipo, estado, bateria, pareado / vinculado e a chave *Confiável*, com **Parear** (e **Cancelar** durante
  o pareamento), **Conectar**, **Desconectar** e **Remover** (pede confirmação). Os pedidos de pareamento (confirmar
  um código, digitar um PIN) vêm do próprio agente BlueZ do shell. O menu Bluetooth da barra fica com o essencial:
  liga / desliga, os dispositivos, conectar / desconectar.
- **Busca de Bluetooth** mantém o pedido ativo por 60 s: se o BlueZ derrubar a descoberta logo após iniciar, o
  shell pede de novo sozinho (a cada 0,5 s, até 6 vezes), então um clique em **Procurar** basta; se o BlueZ ainda
  recusar, a página avisa. Quando o BlueZ recusa *Visível para outros dispositivos*, a página também avisa.

## Tela de bloqueio

`SUPER + Z`, o tempo de inatividade (`hypridle`, 10 min), `loginctl lock-session` e os botões Bloquear do shell
rodam `~/.config/hypr/scripts/lock.sh`, que abre a tela de bloqueio do MONOLITH: `~/.config/quickshell/lock.qml`, um
processo do Quickshell separado (uma queda ou recarga do shell nunca desbloqueia a tela).

Suspender e hibernar pelo shell, pela tela de bloqueio ou por inatividade passam pelo `~/.config/hypr/scripts/sleep.sh`:
ele bloqueia primeiro, pergunta ao Hyprland se a sessão está bloqueada e só então suspende. Se o bloqueio não aparece,
o computador continua ligado e uma notificação avisa; só a ação de bateria crítica suspende mesmo assim. O `idle.sh`,
ao lado dele, inicia o `hypridle` de novo se ele morrer (é ele que bloqueia ao fechar a tampa); para pará-lo de vez,
`pkill hypridle`.

- **Dois layouts**, um por tema, sobre a mesma lógica (`lock/LockContent.qml`: fundo, relógio, senha;
  `lock/LockDefault.qml`, `lock/LockNothing.qml`: o visual).
  - **Tema padrão**: uma pilha centralizada no monitor principal (Configurações > Tela, senão o que está em foco):
    um relógio grande e leve, a data, a foto e a saudação do perfil (Configurações > Perfil > *Mostrar na tela de
    bloqueio*) e o campo de senha; embaixo, pequenos chips translúcidos com notificações, clima, bateria e a música
    tocando (com tocar / pausar); suspender, reiniciar e desligar no canto inferior direito (reiniciar e desligar
    pedem um segundo clique). O fundo é uma captura feita logo antes de bloquear (guardada em
    `$XDG_RUNTIME_DIR/monolith-lock`, apagada ao desbloquear) que desfoca e escurece enquanto a tela aparece, com
    grade de pontos uniforme; o fundo continua translúcido, nunca uma cor sólida.
  - **Tema Nothing**: o painel: relógio em Doto, a data com a semana ISO, a saudação, notificações e clima, o campo
    de senha em LEDs; à direita clima, o dia de hoje, um medidor (a GPU enquanto está acordada, senão a CPU), a
    música tocando (some quando nada toca) e o card do sistema (CPU, memória, temperatura da GPU, disco, CPU do
    último minuto). As partes acendem em etapas ao abrir. O fundo é o wallpaper atual, desfocado, escurecido e em
    cinza, com grade de pontos e halftone no canto; por privacidade nada da tela é capturado (o `lock.sh` pergunta
    ao `awww` / `swww` qual imagem cada monitor mostra e passa só o caminho dela).
  - **Outros monitores**: o relógio e a data. O relógio diminui quando chegaria aos cards.
- **Senha**: PAM, pelo serviço do hyprlock (`/etc/pam.d/hyprlock`) quando existe, senão `login`. Enter confere, Esc
  limpa o campo; senha errada deixa o campo vermelho e ele treme; Caps Lock mostra um aviso; com vários layouts de
  teclado, o campo mostra o atual (clique para trocar).
- **Dados**: nada é pedido à rede. O clima é a última resposta que o shell guardou (`~/.cache/monolith/weather.txt`,
  mostrada com até 6 h), a contagem de notificações é pedida ao shell em execução (`qs ipc call notifs count`), as
  leituras do processador vêm do mesmo amostrador da barra (uma GPU dedicada dormindo nunca é acordada).
- **hyprlock como reserva**: Configurações > Sistema > *Tela de bloqueio* escolhe `MONOLITH` ou `hyprlock`
  (`hypr/hyprlock.conf`). O `lock.sh` também usa o hyprlock quando o bloqueio do MONOLITH não trava em 5 s e quando
  ele cai com a sessão bloqueada (`misc:allow_session_lock_restore` deixa o hyprlock assumir). O log fica em
  `$XDG_RUNTIME_DIR/monolith-lock/log`.
- **Testar com segurança**: deixe outro TTY logado (`Ctrl + Alt + F3`). Se a tela ficar bloqueada sem um campo que
  funcione, rode lá o `hyprlock` com `WAYLAND_DISPLAY` e `HYPRLAND_INSTANCE_SIGNATURE` da sessão, ou
  `hyprctl --instance 0 dispatch 'hl.dsp.exit()'` para encerrar a sessão.

## Autenticação (polkit)

Pedidos de senha de administrador (`pkexec`, limpeza do Armazenamento, discos, impressoras...) são respondidos pelo
agente polkit do próprio shell (`quickshell/polkit/`, o `Quickshell.Services.Polkit` do Quickshell); o
`lxqt-policykit` não é mais necessário nem iniciado.

- **Janela**: centralizada no monitor em foco, acima de tudo, com o teclado enquanto está aberta. Mostra quem pede
  (a mensagem e o id da ação vindos do polkit), como quem (Tab troca quando mais de um usuário pode responder) e o
  pedido. Enter responde, Esc ou **Cancelar** cancela. Uma senha errada sacode o campo (padrão) ou o pisca em
  vermelho (Nothing) e pede de novo; pedidos que chegam juntos aparecem um depois do outro. Cada tema tem a sua
  pele (`SkinDefault.qml`, `SkinNothing.qml`) sobre a mesma lógica (`AuthDialog.qml`).
- **A senha** vai direto para o helper do próprio polkit (o PAM roda lá): o shell não valida, não guarda e não
  registra nada, nunca a põe numa linha de comando e esvazia o campo assim que ela é enviada, depois de uma falha e
  quando o pedido termina. O polkitd não é substituído nem alterado.
- **Outro agente**: se já houver um na sessão (por exemplo o de um ambiente de desktop), o do shell não consegue se
  registrar: avisa uma vez e tenta de novo depois (15 s, depois mais, até 5 min). `MONOLITH_POLKIT=0` no ambiente
  do shell o desliga. Linhas do log: `[polkit]` no log do Quickshell.

## Captura e gravação de tela

`SUPER + SHIFT + Delete` (área), `SUPER + Delete` (monitor) e `SUPER + R` (gravar) abrem o overlay de captura do
shell no monitor em foco (`quickshell/capture/`, `services/Capture.qml`); `qs ipc call capture open
region|window|screen|record` também. A tela congela (o grim tira o quadro) e escurece fora da seleção.

- **Modos** (chips embaixo, `Tab` / `Shift + Tab`): região (arrastar), janela (a janela sob o ponteiro neste
  workspace, um clique captura; `Espaço` vai direto a ele), tela (um clique captura), gravar (arraste uma região, ou
  `Enter` para o monitor inteiro). Linhas-guia cruzam a tela no ponteiro; a lupa amplia os pixels sob ele, com a
  posição e a cor.
- **Teclas**: `Enter` captura, `E` captura e abre o editor, `C` copia a cor sob a lupa (hex), `T` alterna o timer
  (desligado / 3 / 10 s; com timer a tela ao vivo é capturada depois da contagem), `Esc` ou o botão direito cancela.
  O atalho de captura de novo durante uma contagem a cancela.
- **Depois da captura**: um flash curto, o arquivo na pasta das capturas, a imagem na área de transferência e um card
  no canto (abrir, editar, copiar o caminho, apagar) que some sozinho; clicar na imagem abre o editor.
- **Editor**: caneta, seta, retângulo, pixelizar, texto (`P A R B T`); vermelho, branco, preto, cinza (`1`-`4`);
  três espessuras (`[` `]`); `Ctrl + Z` desfaz; `Enter` / `Ctrl + S` salva por cima e copia; `Esc` descarta as
  marcas. `qs ipc call capture edit <arquivo.png>` o abre em qualquer imagem.
- **Gravação**: gpu-screen-recorder, região ou monitor, com o timer; um ponto vermelho e o tempo na barra (clique
  para parar); `SUPER + R` de novo para; um card mostra o vídeo. Ele usa a GPU que liga o monitor (uma GPU dedicada
  dormindo não é acordada). Se não começar, uma notificação mostra o erro (log em
  `$XDG_RUNTIME_DIR/monolith-capture/rec.log`).
- **Configurações > Captura**: pasta das capturas (vazio = `~/Pictures/Screenshots`), nome do
  arquivo (`%Y %m %d %H %M %S`, `%F`, `%T`), copiar para a área de transferência, som ao capturar (o som
  `screen-capture` do freedesktop com `pw-play`, quando o tema de sons está instalado), congelar a tela ao
  selecionar, tempo do card (0 = sem card); organização (abaixo); pasta das gravações (vazio = pasta de vídeos do XDG, senão `~/Videos`),
  áudio (nenhum, saída, microfone, ambos), quadros por segundo, qualidade, cursor, codec.
- **Sem o shell** as mesmas teclas mantêm o fluxo antigo: `grim` + `slurp`, salvo onde o `monolith-shots` indicar
  (abaixo; `~/Pictures/Screenshots` sem ele), e o `hypr/scripts/toggle-gsr.sh` para gravar (mesmo arquivo de pid,
  então um para o que o outro começou).

### Capturas organizadas por jogo / aplicativo

O `~/.local/bin/monolith-shots` (Python, só a biblioteca padrão) guarda cada captura numa subpasta da pasta das
capturas: uma por jogo, e `desktop/` para o resto (navegadores, terminais, janelas, a área de trabalho e tudo o que
for incerto), por exemplo `~/Pictures/Screenshots/rocket-league/`, `terraria/`, `desktop/`. A pasta é criada na
primeira vez que um jogo novo aparece.

- **Decidido antes de gravar o arquivo**: o shell (e os atalhos sem o shell) pedem o caminho ao
  `monolith-shots path`, então uma captura nova nunca é movida depois (o card, o editor e a área de transferência
  continuam com ela). O card mostra a pasta (`região · rocket-league · 15:30`).
- **Qual janela**: a escolhida no modo janela; numa região, a janela que está por cima em pelo menos 60 % dela; no
  modo tela, a janela em tela cheia, ou uma que esteja por cima em 90 % do monitor. Fora isso, `desktop`. Uma
  janela capturada no modo janela conta como tela cheia: o app ganha a própria pasta (`mpv/`, `discord/`), a não
  ser que seja navegador, terminal, gerenciador de arquivos ou editor (`desktop`).
- **Vários sinais, com pesos** (vence o mais forte; um segundo colocado próximo, de outra pasta, é contradição e vai
  para `desktop`, assim como o que fica abaixo do mínimo): suas regras (100); o app id do Steam, pelo ambiente do
  jogo (`SteamAppId`), pelo lançador do Steam (`reaper … AppId=N`) ou pela pasta em `steamapps/common`, com o nome do
  manifesto da biblioteca (90); o processo (executável, linha de comando) contra os jogos conhecidos (80); a classe
  da janela (75); apps de desktop pela classe (60, para `desktop`); o título da janela (55); um jogo rodando por
  Wine / Proton / gamescope / Lutris / Heroic, com o nome do título ou do executável (45); um app em tela cheia ou
  uma janela capturada no modo janela, com o nome da classe (40). Rocket League e Terraria (e tModLoader) são reconhecidos em qualquer loja. Uma janela do
  gamescope ou do Wine é investigada pelos processos filhos.
- **Suas regras**: `~/.config/monolith/screenshot-rules.json`, expressões regulares (sem diferenciar maiúsculas):
  `{"rules": [{"folder": "minecraft", "class": "^Minecraft"}, {"folder": "osu", "exe": "osu!"}], "desktop":
  ["^obsidian$"]}` (`class`, `title`, `exe`, e `name` para o nome / metadados das capturas antigas).
- **Capturas antigas e soltas**: o `monolith-shots sort` organiza as imagens deixadas no topo da pasta e as capturas
  no topo de `~/Pictures` e da pasta de imagens do XDG (só nomes que uma ferramenta de captura escreve: o formato do
  shell, o do grim, "Screenshot…", "Captura de tela…"), com nomes padronizados (o formato do nome aplicado à data do
  nome, dos metadados ou do arquivo; um nome sem data é mantido depois dela). Elas não têm registro da janela, então
  só o nome e os metadados (texto do PNG, EXIF) podem situá-las; senão, `desktop`. O tamanho da imagem comparado aos
  monitores indica uma tela inteira. Roda uma vez por sessão (20 s depois que o shell inicia), um pouco depois de cada
  captura e por Configurações > Captura; arquivos com menos de 30 s ficam onde estão.
- **Duplicadas**: arquivos idênticos (SHA-256) não ficam duas vezes: a cópia mais nova vai para `_duplicates/`, para
  você conferir. Nada é apagado ou recodificado; uma mudança para outro sistema de arquivos é copiada, conferida e só
  então removida. Um arquivo que já está numa subpasta nunca é movido de novo (mova um à mão e ele fica lá).
- **Transparente e reversível**: cada movimento fica em `~/.local/state/monolith/screenshots/moves.jsonl`;
  `monolith-shots undo` (ou *Desfazer a última organização* nas Configurações) desfaz a última execução.
  `monolith-shots status` lista as pastas, `explain <arquivo>` diz por que um arquivo está onde está, `classify`
  mostra a decisão para a tela agora com as evidências, `move <arquivo> <pasta>` corrige um, `sort --dry-run` mostra o
  que seria movido. Títulos de janela nunca são guardados.
- **Configurações > Captura > Organização das capturas**: organizar por jogo / aplicativo (desligado = tudo no topo
  da pasta, e nada é movido sozinho), pastas próprias para *jogos, apps em tela cheia e janelas* ou *todos os apps*, separar
  por tipo (`<pasta>/region|window|screen/`), organizar agora, desfazer, abrir a pasta.

## Histórico da área de transferência

`SUPER + V` abre o histórico da área de transferência (`quickshell/clip/`, `services/Clipboard.qml`; `qs ipc call
clipboard toggle` também): o overlay do lançador (mesmo tamanho e lugar; uma gaveta da moldura com a barra
moldura), uma coluna. Sem o shell, a mesma tecla lista o histórico no rofi.

- **Armazenamento**: [cliphist](https://github.com/sentriz/cliphist). `hypr/scripts/clipboard.sh watch`, iniciado
  por `hypr/modules/autostart.lua`, roda um `wl-paste --watch` para texto e um para imagens; cada cópia passa por
  `clipboard.sh store`, que a ignora com o histórico pausado, com a sessão bloqueada (a tela de bloqueio do MONOLITH
  ou o hyprlock), quando ela é marcada como sensível (gerenciadores de senha: `x-kde-passwordManagerHint = secret`)
  e quando a classe da janela focada está nos apps ignorados. Cada cópia guardada acrescenta seu horário em
  `~/.local/state/monolith/clip-times`, que o shell observa: a lista se atualiza sozinha, sem consultas periódicas.
- **Lista**: busca e filtros em chips (tudo, texto, links, imagens, fixados; `Tab` / `Shift + Tab`). Uma linha
  baixa por item: o tipo (texto, código, link, arquivo; uma cor aparece como amostra dela mesma, uma imagem como
  miniatura), o conteúdo em uma linha, tipo / tamanho / há quanto tempo, a marca de fixado e o índice. Um contador
  discreto embaixo à direita.
- **Prévia**: sem painel lateral. Quando as setas param, a linha selecionada cresce ali mesmo: até 6 linhas do
  texto, ou uma miniatura maior. Só o texto dessa linha é decodificado, e as imagens só das linhas na tela
  (miniaturas em `$XDG_RUNTIME_DIR/monolith-clip/thumbs`, apagadas ao sair da sessão).
- **Teclas**: `Enter` cola (copia o item e envia `Ctrl + V` para a janela que estava focada, ou `Ctrl + Shift + V`
  num terminal, pelo Hyprland: sem `wtype` nem `ydotool`), `Shift + Enter` só copia, `Ctrl + P` fixa / desafixa,
  `Del` apaga (duas vezes num item fixado), `Ctrl + Del` limpa o que não está fixado (`Enter` confirma), `Esc`
  fecha. Um clique é `Enter`; o clique direito abre as ações.
- **Fixados** ficam à parte, em `~/.local/share/monolith/clip-pins/` (um arquivo por item mais `index.json`):
  sobrevivem ao limite de itens e à limpeza do histórico.
- **Configurações > Área de transferência**: guardar o histórico (desligado = pausado), limite de itens (os
  fixados não contam), `Enter` cola ou só copia, limpar o histórico (dois cliques), ignorar cópias sensíveis, apps
  ignorados (classes de janela, separadas por vírgula; KeePassXC, Bitwarden e 1Password por padrão).
- Abrir com 500 itens leva cerca de 40 ms na primeira vez e cerca de 10 ms depois, até o overlay estar montado
  (mais um quadro para desenhar).

## Reconexão automática do Bluetooth

O BlueZ guarda o pareamento entre reinicializações, mas não pede conexão depois do boot. O `monolith-bt-reconnect`,
um serviço de usuário do systemd (`~/.config/systemd/user/monolith-bt-reconnect.service`, habilitado pelo
instalador junto com o `bluetooth.service`), faz isso sem o shell:

- **Quais dispositivos**: os que estavam conectados e continuam pareados e **confiáveis** (o menu Bluetooth marca
  o dispositivo como confiável ao conectar; para um pareado em outro lugar, `bluetoothctl trust <endereço>`). A
  lista fica em `~/.local/state/monolith/bt-reconnect.json`. Na primeira execução, ele adota os dispositivos
  conectados naquele momento.
- **Quando**: no login, quando o adaptador aparece ou liga, depois que o `bluetoothd` reinicia, ao voltar da
  suspensão, quando a busca encontra o dispositivo e após uma perda de link (fora de alcance). Um dispositivo
  desligado é tentado de novo em intervalos crescentes (2 s, 5 s, 10 s … até 2 min, e 5 min depois de meia hora;
  teclados, mouses e controles, que se reconectam sozinhos ao computador, com menos frequência). Fones esperam o
  PipeWire subir. Uma conexão por vez.
- **O que ele respeita**: um dispositivo desconectado neste computador (menu, Configurações, `bluetoothctl`) fica
  desconectado até ser conectado de novo; um que desliga por conta própria (desligado, ou trocado para o celular)
  não é chamado repetidamente, e volta no próximo boot ou retomada, ou quando ele mesmo se reconecta. Desligar o
  Bluetooth ou suspender não esquece nada. Um dispositivo esquecido, despareado ou que deixa de ser confiável sai
  da lista. A confiança e o `/etc/bluetooth/main.conf` nunca são alterados.
- **Verificar / logs**: `~/.local/bin/monolith-bt-reconnect --status` lista os dispositivos pareados e quais são
  restaurados; `journalctl --user -u monolith-bt-reconnect` mostra cada tentativa. Para desligar:
  `systemctl --user disable --now monolith-bt-reconnect` (NixOS: `monolith.bluetooth.autoReconnect = false`).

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
