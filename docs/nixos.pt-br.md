# MONOLITH no NixOS

**Português (Brasil)** · [English](nixos.md)

No NixOS, o MONOLITH é um **flake Nix**: um módulo NixOS para o sistema, um módulo Home Manager para cada usuário e um boot com o mesmo visual (GRUB, animação e tela de login).

Este guia trata do **NixOS**. Arch Linux e CachyOS usam o instalador em shell ([instalacao.md](instalacao.md)).

## Conteúdo

- [Instalação](#instalação)
- [Opções](#opções)
- [Boot, animação e login](#boot-animação-e-login)
- [NVIDIA](#nvidia)
- [Observações](#observações)
- [Tema Nothing](#tema-nothing)
- [Modo de desenvolvimento](#modo-de-desenvolvimento)
- [Verificação e problemas](#verificação-e-problemas)

## Instalação

### Instalador guiado (ISO do NixOS, recomendado)

Inicie a ISO de instalação do NixOS (a mínima basta), conecte-se à rede e rode:

```bash
sudo nix --extra-experimental-features "nix-command flakes" \
  run github:jhonatanoliveira2/monolith-dotfiles#install
```

O instalador pergunta o idioma, o disco, o usuário, o hostname, o fuso, o locale, o teclado, a criptografia do disco (LUKS), a swap e o tema. Ele mostra um resumo e só apaga o disco depois que você digita o nome dele. No fim, define a senha do usuário e reinicia. O root fica bloqueado: use `sudo`.

- **Teste antes:** `-- --dry-run` mostra cada comando sem alterar nada.
- **Nunca oferecidos:** o pendrive da ISO, discos montados, discos em uso (swap, LUKS, LVM, RAID) e discos com menos de 20 GiB.
- **Se parar depois de o disco ser preparado**, rode o mesmo comando de novo: ele oferece retomar.
- **Outra branch:** rode com `?ref=<branch>`, e o sistema instalado segue essa branch. `MONOLITH_FLAKE=<flake ref>` escolhe outra origem.
- **Pouca RAM:** o instalador cria uma swap temporária e limita as compilações sozinho. À mão, crie um arquivo de swap antes do `nixos-install` e limite as compilações com `NIX_CONFIG=$'cores = 2\nmax-jobs = 1'`.
- **Depois de instalar**, aplique mudanças com `sudo nixos-rebuild switch --flake /etc/nixos`.

#### Ao lado de outro sistema (dual boot)

Escolha *partições existentes* em vez de um disco inteiro. Crie a partição antes (20 GiB ou mais) com o gparted ou o cfdisk, ou reduza a do Windows pelo próprio Windows. Só essa partição é formatada, e não há LUKS nesse modo.

- **Os outros sistemas ficam protegidos.** Partições com um sistema, um `/boot`, uma ESP, LUKS, LVM, RAID ou swap nunca são oferecidas. Uma com outros arquivos exige digitar `APAGAR` além do nome. Um sistema hibernado interrompe o instalador antes de qualquer escrita.
- **UEFI:** a partição EFI existente é mantida, e o NixOS escreve só na própria pasta `EFI/NixOS-*`. O outro sistema continua primeiro na ordem de boot. Os arquivos que já estavam lá são copiados para `/var/lib/monolith-install/esp-before.tar` e conferidos depois da instalação. Sem uma partição EFI, uma partição **vazia** que você escolher vira a ESP.
- **BIOS:** o MBR não é alterado, a não ser que você peça para substituí-lo.
- **Para iniciar o NixOS**, use o menu de boot do firmware (F12 / F11 / F8 / Esc) → "NixOS MONOLITH", ou acrescente ao GRUB do outro sistema a entrada que está em `/etc/nixos/DUAL-BOOT.txt`.
- **Instalou com uma versão anterior deste instalador?** Em `/etc/nixos/configuration.nix`, remova `useOSProber = true;` e defina `boot.loader.efi.canTouchEfiVariables = false;`, depois faça um rebuild. `sudo efibootmgr -o <ordem>` põe o outro sistema na frente de novo.

### Pela ISO de instalação do NixOS, à mão

Exemplo para uma máquina UEFI com um disco inteiro (`/dev/nvme0n1`, **apagado**; confira o nome com `lsblk`):

```bash
sudo -i                                    # tudo abaixo como root
export NIX_CONFIG="experimental-features = nix-command flakes"
[ -d /sys/firmware/efi ] && echo UEFI || echo BIOS

# 1. particionar, formatar, montar
parted /dev/nvme0n1 -- mklabel gpt
parted /dev/nvme0n1 -- mkpart ESP fat32 1MiB 1GiB
parted /dev/nvme0n1 -- set 1 esp on
parted /dev/nvme0n1 -- mkpart root ext4 1GiB 100%
mkfs.fat -F 32 -n boot /dev/nvme0n1p1
mkfs.ext4 -L nixos /dev/nvme0n1p2
mount /dev/disk/by-label/nixos /mnt
mkdir -p /mnt/boot && mount -o umask=077 /dev/disk/by-label/boot /mnt/boot

# 2. hardware-configuration.nix desta máquina (em /mnt/etc/nixos)
nixos-generate-config --root /mnt

# 3. o template do MONOLITH ao lado (substitui o configuration.nix gerado)
cd /mnt/etc/nixos && rm configuration.nix
nix flake init -t github:jhonatanoliveira2/monolith-dotfiles
nano configuration.nix                     # usuário, hostname, fuso, teclado (e BIOS, veja o arquivo)

# 4. instalar, definir a senha do usuário, reiniciar
nixos-install --flake /mnt/etc/nixos#monolith-pc
nixos-enter --root /mnt -c 'passwd alice'  # seu usuário: o greeter precisa de uma senha
reboot
```

Numa máquina BIOS, use tabela msdos e só a partição raiz. No `configuration.nix`, defina `boot.loader.grub.device = "/dev/sda"` (o disco), `efiSupport = false` e remova `canTouchEfiVariables`.

### Num NixOS já instalado

```bash
mkdir ~/nixos && cd ~/nixos
nix --extra-experimental-features "nix-command flakes" flake init -t github:jhonatanoliveira2/monolith-dotfiles
cp /etc/nixos/hardware-configuration.nix .
# edite configuration.nix: usuário, hostname, teclado, bootloader (mantenha o que você já usa)
sudo nixos-rebuild switch --flake .#monolith-pc
```

### Flake existente

Adicione a entrada e o módulo e ative as opções.

```nix
inputs.monolith = {
  url = "github:jhonatanoliveira2/monolith-dotfiles";
  inputs.nixpkgs.follows = "nixpkgs";
  inputs.home-manager.follows = "home-manager";
};
# em nixosSystem { modules = [ ... ]; }
home-manager.nixosModules.home-manager
monolith.nixosModules.default
```

```nix
monolith = {
  enable = true;
  homeUsers = [ "alice" ];
  boot.enable = true;
  greeter.enable = true;
};
home-manager.backupFileExtension = "pre-monolith";
```

O `backupFileExtension` renomeia os arquivos que já existem em `~/.config`, que senão bloqueariam o Home Manager.

O Home Manager avulso também funciona: importe `monolith.homeManagerModules.default` e defina `programs.monolith.enable = true`. O sistema ainda precisa de `programs.hyprland.enable` (ou `monolith.enable`).

## Opções

As mais usadas. As outras estão descritas em [`nix/modules/`](../nix/modules).

### NixOS (`monolith.*`)

| Opção | Padrão | O que faz |
|---|---|---|
| `enable` | `false` | Hyprland, PipeWire, NetworkManager, Bluetooth, UPower, udisks2, power-profiles-daemon, gvfs, polkit, portais (Hyprland + GTK), PAM do hyprlock, fontes, gpu-screen-recorder |
| `language` | `"pt"` | `pt` ou `en`: GRUB, mensagens do Plymouth, greeter |
| `homeUsers` | `[ ]` | usuários que recebem `programs.monolith.enable` (módulo NixOS do Home Manager) |
| `battery.chargeLimit` | `null` | limite de carga inicial em %; Configurações > Bateria muda depois |
| `gpuScreenRecorder` | `true` | gravação com SUPER+R, com as capabilities necessárias |
| `bluetooth.autoReconnect` | `true` | serviço de usuário que reconecta os dispositivos pareados e confiáveis que estavam conectados (boot, retomada, volta ao alcance); veja [Reconexão automática do Bluetooth](configuracao.md#reconexão-automática-do-bluetooth) |
| `boot.enable` | `false` | a experiência de boot abaixo |
| `boot.gpuModules` | `[ ]` | driver de vídeo no initrd (`i915`, `xe`, `amdgpu`, `nouveau`...): o splash começa na hora e não é cortado quando o driver carrega; o instalador guiado preenche |
| `boot.splashMinSeconds` | `6` | tempo mínimo da tela de carregamento: ao ligar, o splash dura até esse número de segundos após o kernel iniciar (boots rápidos em NVMe); ao reiniciar / desligar, pelo menos esse tempo; `0` = desliga. Valor inicial: **Configurações › Sistema › Inicialização** muda sem rebuild (`/var/lib/monolith/splash-min-seconds`) |
| `boot.grub.resolution` | `"1920x1080"` | tamanho para o qual o tema é desenhado; modo preferido do GRUB (com `,auto`) |
| `greeter.enable` | `false` | greeter em Quickshell no greetd |
| `greeter.background` | `null` | wallpaper atrás do login (preto por padrão, contínuo com o splash) |
| `greeter.output` | `null` | com vários monitores, o que mostra o login (ex.: `"HDMI-A-1"`); os outros mostram o céu. `null` = a tela do notebook, a menos que a tampa esteja fechada; senão o primeiro monitor |

### Home Manager (`programs.monolith.*`)

| Opção | Padrão | O que faz |
|---|---|---|
| `enable` | `false` | configs, shell, utilitários e pacotes |
| `optionalPackages` | `true` | o grupo opcional do `nix/packages.nix` (RNNoise, cava, pavucontrol, btop, neovim, e Loupe, mpv, Papers, LibreOffice e ffmpegthumbnailer para abrir arquivos pelo Nautilus...) |
| `micNoise.deepfilternet`, `micNoise.speex` | `false` | mais motores de supressão de ruído do microfone: DeepFilterNet 3 (`deepfilternet` do nixpkgs) e SpeexDSP (`nix/pkgs/speex-ladspa.nix`); ver [Supressão de ruído do microfone](noise-suppression.pt-br.md) |
| `defaultApps` | `optionalPackages` | aplicativos padrão (`~/.config/mimeapps.list`, gerenciado pelo Home Manager): imagens no Loupe, vídeos e áudio no mpv, PDFs no Papers, documentos, planilhas e apresentações no LibreOffice, pastas no Nautilus, arquivos de texto, scripts shell e código no micro dentro do terminal (`apps.terminal`, Ghostty; um `monolith-micro.desktop` oculto), links no Firefox (quando `browserPackage` é o Firefox). A tabela é o `nix/default-apps.nix`; troque um tipo com `xdg.mimeApps.defaultApplications."image/png" = "gimp.desktop";` |
| `extraPackages` | `[ ]` | mais pacotes |
| `apps` | `{ browser = "firefox"; }` | programas dos atalhos (`terminal`, `fileManager`, `ide`, `browser`, `lockScreen`) |
| `browserPackage` | `pkgs.firefox` | pacote de `apps.browser` (`null` se instalado de outro jeito, ex.: Zen pelo flake dele) |
| `updateCommand` | `null` | o que Configurações > Atualização > Atualizar agora executa num terminal |
| `mutableFiles` | btop, micro, nvim, nwg-look, GTK, wpg, HyprMod | copiados em vez de ligados |
| `fetch.enable` | `true` | [fetch](https://github.com/areofyl/fetch): o logo do NixOS girando em 3D ao lado das informações do sistema, nos cinzas do MONOLITH (`~/.config/fetch/`). Rode `fetch`; qualquer tecla para, o mouse gira o logo |
| `wallpapers` | `true` | copia `wallpapers/` para `~/Pictures/Wallpapers` e `~/Videos/wallpaper-live` |
| `gtk` | `true` | `Materia-dark`, o esquema de cores escuro e o tema de ícones `Monolith-Icons` (dconf) |
| `dev.enable`, `dev.source`, `dev.modules` | `false`, `null`, `null` | [modo de desenvolvimento](#modo-de-desenvolvimento): configuração ligada a um checkout editável |

## Boot, animação e login

`boot.enable` dá ao GRUB e à animação de boot o visual do shell, e `greeter.enable` acrescenta a tela de login. A senha do disco (LUKS) é pedida durante a animação.

Na tela de login, Cima / Baixo escolhem o usuário, Ctrl+Esquerda / Direita a sessão, e Esc cancela. O último usuário e a última sessão são lembrados.

**Se algo der errado**

- O GRUB mantém todas as gerações. A entrada **recovery** inicia sem animação nem login gráfico, com todas as mensagens.
- Esc durante a animação mostra o log do boot.
- Se a tela de login não carregar, ou não mostrar nada por 25 s, uma em texto (**tuigreet**) assume.
- Ctrl+Alt+F2… levam aos outros consoles.
- Cada etapa pode ser desligada sozinha (`boot.plymouth.enable`, `boot.grub.enable`, `greeter.enable`).

## NVIDIA

O instalador guiado encontra a placa, pergunta e escreve estas opções. À mão:

| Opção | Padrão | O que faz |
|---|---|---|
| `nvidia.enable` | `false` | o driver da NVIDIA, com o que o Hyprland e a suspensão precisam, e VA-API |
| `nvidia.open` | `true` | módulos abertos do kernel (Turing / GTX 16xx e mais novas); `false` para placas mais antigas |
| `nvidia.package` | `nvidiaPackages.stable` | ramo do driver (`config.boot.kernelPackages.nvidiaPackages.<nome>`) |
| `nvidia.prime.nvidiaBusId`, `intelBusId`, `amdgpuBusId` | `""` | notebook híbrido: PRIME offload (`PCI:1:0:0`, em decimal); o instalador guiado preenche |

Num notebook híbrido com os IDs de barramento `prime`, a GPU integrada desenha o desktop, a NVIDIA fica desligada quando não está em uso, e `nvidia-offload <app>` abre um app nela.

Os pacotes do driver não são livres e precisam ser liberados:

```nix
nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "nvidia-x11" "nvidia-settings" "nvidia-persistenced" ];
```

Ponha seus outros pacotes não livres nessa mesma lista, porque um segundo `allowUnfreePredicate` substitui o primeiro. Se o build disser que o driver não suporta a placa, escolha um ramo legado em `nvidia.package` (veja a página NVIDIA da wiki do NixOS).

## Observações

- **Editar um arquivo em `~/.config`:** a maioria é um link para a store, que é somente leitura. Mude no seu fork, coloque o arquivo em `mutableFiles` ou use o [modo de desenvolvimento](#modo-de-desenvolvimento). O que o app de Configurações escreve continua gravável.
- **Atualizações:** Configurações > Atualização compara a revisão fixada com o GitHub. "Atualizar agora" executa o `updateCommand` num terminal.
- **Armazenamento:** Configurações > Armazenamento faz a coleta de lixo do Nix e mantém as gerações recentes.
- **Outro navegador:** defina `apps.browser` e `browserPackage`. O Zen não está no nixpkgs: use o flake dele e `browserPackage = null`.

## Tema Nothing

Um visual opcional de matriz de pontos, desligado por padrão: `monolith.nothingTheme.enable = true;`. Veja [`nothing-theme.pt-br.md`](nothing-theme.pt-br.md).

## Modo de desenvolvimento

Liga a configuração a um checkout do repositório em vez da store somente leitura, para as mudanças valerem sem rebuild:

```bash
git clone https://github.com/jhonatanoliveira2/monolith-dotfiles ~/monolith-dotfiles
```

```nix
# configuration.nix, dentro de home-manager.users.<você>.programs.monolith
dev = {
  enable = true;
  source = "/home/<você>/monolith-dotfiles";   # uma string (um caminho Nix seria copiado para a store)
  # modules = [ "quickshell" "hypr" "fastfetch" ];   # só estes; null (padrão) = tudo
};
```

Rode `sudo nixos-rebuild switch --flake /etc/nixos` uma vez. A partir daí:

| Você edita (no checkout) | Vale |
|---|---|
| `configs/.config/quickshell/...` | na hora (o Quickshell recarrega sozinho) |
| `configs/.config/hypr/...` | `hyprctl reload` |
| `configs/.config/fastfetch/...`, `fish/...`, `ghostty/...` | na próxima execução do programa |
| um arquivo **novo** fora de `quickshell/` | depois de um rebuild (ele ganha o link) |

- Um rebuild nunca escreve no checkout. Pacotes, serviços e arquivos gerados continuam vindo do flake.
- Mantenha o checkout na branch da qual o sistema é construído. Depois de um push, `nix flake update monolith` traz a versão publicada para a store.
- `dev.enable = false` e um rebuild trazem de volta os links da store.

## Verificação e problemas

```bash
nix flake check                         # compila todos os pacotes e avalia uma máquina de exemplo completa
nix build .#greeter .#grub-theme        # um pacote
nixos-rebuild build-vm --flake .#host   # testa o boot inteiro numa VM
```

- **"Existing file ... is in the way"**: defina `home-manager.backupFileExtension`.
- **O shell não pegou a versão nova**: saia da sessão e entre de novo.
- **A tela de login caiu para a de texto**: `journalctl -u greetd -b` mostra o motivo.
- **Sem animação com LUKS**: confira `monolith.boot.plymouth.enable`, e se o driver de vídeo carrega no initrd (`monolith.boot.gpuModules`, ex.: `amdgpu`, `i915`).
- **Texto do GRUB pequeno ou grande demais**: ajuste `monolith.boot.grub.resolution` para a resolução da tela.
- **`grub rescue>` com "file '/grub/x86_64-efi/normal.mod' not found" logo depois de instalar no disco inteiro**: um instalador antigo apagava os arquivos de boot da partição EFI do NixOS quando outro disco tinha um sistema. O sistema instalado está intacto. Restaure os arquivos de boot a partir de uma ISO live:

  ```bash
  mount /dev/nvme0n1p2 /mnt && mount /dev/nvme0n1p1 /mnt/boot      # raiz (ext4 "nixos"), ESP (FAT32 "BOOT")
  nixos-enter --root /mnt -c 'NIXOS_INSTALL_BOOTLOADER=1 /nix/var/nix/profiles/system/bin/switch-to-configuration boot'
  # outra ISO live (Arch): for d in dev proc sys; do mount --rbind /$d /mnt/$d; done
  #   chroot /mnt /nix/var/nix/profiles/system/sw/bin/bash, depois /nix/var/nix/profiles/system/activate
  #   e o mesmo NIXOS_INSTALL_BOOTLOADER=1 ... switch-to-configuration boot
  ```
