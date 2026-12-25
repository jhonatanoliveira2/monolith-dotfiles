# Dependências e pacotes

[English](dependencies.md) · **Português (Brasil)**

A relação de pacotes em [`../packages.txt`](../packages.txt) é a fonte usada pelo instalador. Este guia resume os critérios e explica como interpretar as categorias.

## Como as categorias funcionam

- **Obrigatório**: usado por um atalho, serviço iniciado pela configuração, componente ativo do Quickshell ou script incluído.
- **Opcional**: necessário apenas para aplicativos ou recursos que não são iniciados automaticamente, ou para hardware específico.
- **AUR**: alguns pacotes podem existir nos repositórios oficiais. O instalador os procura com `pacman` antes de recorrer ao auxiliar do AUR. "Oficiais" são os repositórios do seu `pacman.conf`: no CachyOS, isso inclui os repositórios dele, que trazem muitos pacotes que no Arch só existem no AUR.
- **Conflitos**: um pacote que conflita com outro já instalado é ignorado e informado; o instalado é mantido (veja [Arch Linux e CachyOS](instalacao.md#arch-linux-e-cachyos)).
- **Manual**: itens que não são instalados pelo `pacman` ou pelo AUR. No manifesto atual, não há itens nesta categoria.

O instalador não executa `pacman -Sy`. Se um pacote não for encontrado, atualize o sistema com `sudo pacman -Syu` e tente novamente.

## Repositórios oficiais — obrigatórios

| Pacote | Uso principal |
|---|---|
| `hyprland`, `hyprlock`, `hypridle`, `xdg-desktop-portal-hyprland` | Compositor, bloqueio, inatividade e compartilhamento de tela |
| `xdg-desktop-portal-gtk`, `zenity` | Seletor de arquivos: o mesmo diálogo GTK para navegadores, apps Flatpak e os botões **Escolher** das Configurações (`xdg-desktop-portal/hyprland-portals.conf`) |
| `quickshell`, `upower` | Barra, menus e informações de bateria do shell gráfico |
| `qt6ct`, `dconf`, `materia-gtk-theme` | Preferências visuais (a janela de autenticação do polkit é do próprio shell) |
| `git`, `base-devel` | Dependências usadas no setup e compilação de pacotes quando necessário |
| `openssh` | `ssh-keygen`, que confere a assinatura das atualizações |
| `rofi` | Reserva do lançador, do seletor de wallpapers e do histórico quando o shell não está rodando; precisa de suporte a Wayland |
| `ghostty`, `fish`, `starship`, `atuin` | Terminal e ambiente de shell |
| `nautilus` | Gerenciador de arquivos associado a atalho |
| `ttf-jetbrains-mono-nerd` | Tipografia do desktop |
| `grim`, `slurp`, `wl-clipboard`, `libnotify`, `jq` | Capturas de tela, área de seleção, cópia, notificações e leitura de dados |
| `cliphist` | Histórico da área de transferência (Super+V): `hypr/scripts/clipboard.sh` guarda cada cópia, o shell lista |
| `ffmpeg` | Pré-visualizações do menu de wallpapers |
| `pipewire`, `pipewire-pulse`, `wireplumber`, `playerctl` | Áudio e controles de mídia |
| `brightnessctl` | Controle de brilho |
| `networkmanager`, `bluez`, `bluez-utils`, `python`, `python-gobject`, `curl` | Rede (iwd e systemd-networkd também funcionam), Bluetooth (bluetoothd; bluetoothctl é o agente de pareamento; `python-gobject` roda o `monolith-bt-reconnect`, que reconecta os dispositivos após reiniciar; o `python` também roda o `monolith-shots`, que organiza as capturas) e verificação de conectividade |
| `udisks2`, `pciutils`, `pacman-contrib` | Saúde dos discos, nome da GPU e limpeza do cache do pacman (Configurações) |

## Repositórios oficiais — opcionais

| Pacote | Quando é necessário |
|---|---|
| `fastfetch`, `btop`, `micro` | Ao usar esses aplicativos configurados manualmente |
| `neovim`, `gcc`, `tree-sitter-cli`, `ripgrep`, `fd` | Para o Neovim/LazyVim e seus recursos de busca e compilação de parsers |
| `nwg-look` | Para ajustar temas GTK pela interface gráfica |
| `pavucontrol` | Para abrir o mixer de áudio do menu do Quickshell |
| `cava` | Para ver o espectro real do áudio quando a música não tem letra (sem ele, as barras seguem o pico de volume) |
| `loupe`, `mpv`, `papers`, `libreoffice-fresh`, `ffmpegthumbnailer` | Para abrir arquivos pelo Nautilus: imagens, vídeos, PDFs e documentos de escritório, com miniaturas de vídeo (no NixOS: `libreoffice`) |
| `python-numpy`, `python-pillow` | Para ligar o [tema Nothing](nothing-theme.pt-br.md) (`scripts/nothing-theme.sh`): wallpapers em matriz de pontos e o cursor de LEDs |
| `noise-suppression-for-voice` | Para ativar a supressão de ruído do microfone em Configurações > Microfone (RNNoise, o motor padrão) |
| `deepfilternet-ladspa`, `noise-repellent`, `speexdsp` | Outros motores de supressão de ruído, instalados pelas Configurações > Microfone quando você pede ([detalhes](noise-suppression.pt-br.md); AUR: `deepfilternet-plus-bin`, `hushmic-bin`) |
| `power-profiles-daemon` | Para controles de perfil de energia em equipamentos compatíveis |
| `xorg-xwayland` | Para executar aplicativos X11 |

## AUR

| Pacote | Categoria | Uso |
|---|---|---|
| `awww`, `mpvpaper`, `wpgtk` | Obrigatório no manifesto | Wallpapers, integração de cores e temas |
| `ttf-material-icons-git` | Obrigatório no manifesto | Ícones do Quickshell |
| `zen-browser-bin`, `gpu-screen-recorder` | Opcional | Navegador associado a atalho e gravação de tela |

O manifesto é a referência final para a categoria de cada pacote e pode mudar conforme o projeto evolui.

## NVIDIA (só com GPU NVIDIA)

Não estão no `packages.txt`: o `install.sh` escolhe conforme a máquina ([GPUs NVIDIA](instalacao.md#gpus-nvidia)).

| Pacote | Uso |
|---|---|
| `nvidia-open`, `nvidia-open-lts`, `<kernel>-nvidia-open` ou `nvidia-open-dkms` + `<kernel>-headers` | Driver: módulos abertos do kernel (Turing e mais novas) |
| `nvidia-utils` | Bibliotecas do driver, `nvidia-smi` (uso e temperatura da GPU na barra) |
| `libva-nvidia-driver` | Decodificação de vídeo (VA-API) |
| `nvidia-prime` | Notebooks híbridos: `prime-run <app>` |
| `nvidia-580xx-dkms`, `nvidia-580xx-utils` (AUR) | Driver legado para placas Maxwell, Pascal e Volta; sugerido, não instalado |

## Conferir o sistema

```bash
./scripts/check-dependencies.sh
./scripts/check-dependencies.sh --list-missing=required
./scripts/check-dependencies.sh --strict
```

A primeira forma mostra o relatório completo. A segunda lista os pacotes obrigatórios ausentes. `--strict` retorna código diferente de zero quando falta uma dependência obrigatória. A verificação também aponta arquivos usados pela configuração que não estejam disponíveis.
