<h1 align="center">MONOLITH</h1>

<p align="center">
  <em>Um desktop Hyprland monocromático: compositor, shell, terminal e ferramentas em um só repositório.</em>
</p>

<p align="center">
  <img alt="Arch Linux" src="https://img.shields.io/badge/Arch_Linux-111111?style=flat-square&logo=archlinux&logoColor=white">
  <img alt="CachyOS" src="https://img.shields.io/badge/CachyOS-111111?style=flat-square&logo=archlinux&logoColor=white">
  <img alt="NixOS" src="https://img.shields.io/badge/NixOS-111111?style=flat-square&logo=nixos&logoColor=white">
  <img alt="Hyprland 0.55+" src="https://img.shields.io/badge/Hyprland-0.55+-111111?style=flat-square&logo=hyprland&logoColor=white">
  <img alt="MIT" src="https://img.shields.io/badge/licen%C3%A7a-MIT-111111?style=flat-square">
</p>

<p align="center">
  <strong>Português (Brasil)</strong> &nbsp;·&nbsp; <a href="README.md">English</a>
</p>

## Instalação

**Arch Linux / CachyOS**

```bash
git clone https://github.com/jhonatanoliveira2/monolith-dotfiles.git
cd monolith-dotfiles && ./scripts/install.sh
```

Seus arquivos passam por backup antes; `./scripts/restore.sh` desfaz. [Guia de instalação](docs/instalacao.md)

As revisões são assinadas, e as atualizações pelas Configurações só são instaladas quando a assinatura confere. Chave:
`SHA256:KviAKSJ9dv9g743GSgeU47sIuj4oxH+1iQBA4SwSErg` ([como conferir](docs/instalacao.md#assinatura))

Conferir precisa do pacote `openssh`. Sem ele, Configurações > Atualização mostra o comando para instalá-lo e não atualiza nada.

<details>
<summary>Forks: trocar ou remover a chave de assinatura</summary>
<br>

Um fork vem com a chave deste projeto, então Configurações > Atualização recusa commits que não foram assinados com ela.
As chaves confiáveis ficam em [`allowed_signers`](configs/.config/quickshell/scripts/allowed_signers).

**Usar a sua chave**

1. Crie uma chave e configure o Git, no seu clone, para assinar com ela:

   ```bash
   ssh-keygen -t ed25519 -f ~/.ssh/my-signing-key
   git config gpg.format ssh
   git config user.signingkey ~/.ssh/my-signing-key.pub
   git config commit.gpgsign true
   cat ~/.ssh/my-signing-key.pub
   ```

2. No `allowed_signers`, troque a última linha por um nome sem espaços e as duas primeiras partes do que o `cat` mostrou:

   ```
   meu-fork namespaces="git" ssh-ed25519 AAAA...
   ```

3. Coloque a impressão digital da sua chave (`ssh-keygen -lf ~/.ssh/my-signing-key.pub`) nos READMEs e guias de instalação e faça o commit.
4. Rode `./scripts/install.sh` uma vez em cada computador que já tem o shell. O botão recusaria essa mudança, porque a
   chave instalada ali ainda é a antiga.

Guarde uma cópia da chave privada (`~/.ssh/my-signing-key`) e nunca a publique. Sem ela, não dá para assinar atualizações.

**Remover a chave**

Apague só a última linha do `allowed_signers`, faça o commit e rode `./scripts/install.sh` uma vez. As atualizações
passam a ser instaladas sem conferir quem as publicou. Não apague o arquivo: sem ele, as atualizações são recusadas.

**Trocar uma chave que já está em uso**

Adicione a chave nova em outra linha, faça o commit assinado com a chave **antiga** e publique. Só remova a linha antiga
depois que as pessoas tiverem atualizado.

</details>

**NixOS**, pela ISO de instalação:

```bash
sudo nix --extra-experimental-features "nix-command flakes" run github:jhonatanoliveira2/monolith-dotfiles#install
```

[Guia do NixOS](docs/nixos.pt-br.md)

Os dois instaladores perguntam o tema: **padrão** ou **Nothing** (LEDs e matriz de pontos). Instalou a partir de uma
branch antiga? [Atualizar a partir de uma branch antiga](docs/migracao.md).

## Atalhos

`SUPER` é o modificador principal. Toda combinação pode ser trocada em Configurações > Entrada ([Atalhos](docs/atalhos.md)).

<details>
<summary>Mostrar todos os atalhos</summary>
<br>

**Apps e shell**

| Atalho | Ação |
|---|---|
| `SUPER + Return` | Terminal (Ghostty) |
| `SUPER + X` | Gerenciador de arquivos |
| `SUPER + C` | Editor de código (VS Code / Cursor) |
| `SUPER + TAB` | Navegador |
| `SUPER + A` | Lançador de apps (rofi sem o shell) |
| `SUPER + D` | Seletor de wallpaper (`wallpaper-menu` sem o shell) |
| `SUPER + N` | Central de notificações |
| `SUPER + M` | Player de mídia |
| `SUPER + ,` | Configurações |
| `SUPER + Escape` | Menu rápido (sistema e sessão) |
| `SUPER + B` | Organizar os widgets da área de trabalho |

**Captura**

| Atalho | Ação |
|---|---|
| `SUPER + Delete` | Captura do monitor em foco (salva em `~/Pictures/Screenshots/<jogo ou app>` e copiada) |
| `SUPER + SHIFT + Delete` | Captura de uma área |
| `SUPER + R` | Iniciar / parar a gravação da tela (`~/Videos`) |

**Sessão**

| Atalho | Ação |
|---|---|
| `SUPER + Z` | Bloquear (hyprlock) |
| `SUPER + SHIFT + X` | Sair da sessão |

**Janelas**

| Atalho | Ação |
|---|---|
| `SUPER + Q` | Fechar |
| `SUPER + Space` | Flutuar e centralizar (70 % do monitor) |
| `SUPER + S` | Flutuar, sem centralizar |
| `SUPER + F` | Tela cheia |
| `SUPER + P` | Fixar em todos os workspaces |
| `SUPER + J` | Alternar a direção da divisão |
| `SUPER + G` | Grupo (abas) |
| `SUPER + clique esquerdo` | Arrastar |
| `SUPER + clique direito` | Redimensionar com o mouse |
| `SUPER + ←/→/↑/↓` | Foco |
| `SUPER + grave` | Janela urgente ou anterior |
| `SUPER + SHIFT + ←/→/↑/↓` | Mover |
| `SUPER + CTRL + H/J/K/L` | Trocar com a vizinha |
| `SUPER + ALT + ←/→/↑/↓` | Redimensionar |

**Workspaces e monitores**

| Atalho | Ação |
|---|---|
| `SUPER + 1…0` | Ir para o workspace 1–10 |
| `SUPER + SHIFT + 1…0` | Mover a janela para o workspace 1–10 |
| `SUPER + CTRL + ←/→` | Workspace ocupado anterior / seguinte |
| `SUPER + W` | Workspace especial |
| `SUPER + SHIFT + W` | Mover a janela para o workspace especial |
| `SUPER + ALT + W` | Mover a janela para o próximo monitor |

**Zoom**

| Atalho | Ação |
|---|---|
| `SUPER + roda para cima` / `SUPER + Numpad +` | Aproximar |
| `SUPER + roda para baixo` / `SUPER + Numpad -` | Afastar |

**Teclas de mídia e de hardware**

| Tecla | Ação |
|---|---|
| Volume +/-, mudo | Volume da saída (com o indicador na tela) |
| Mudo do microfone | Microfone |
| Brilho +/- | Brilho da tela |
| Luz do teclado +/- / liga-desliga | Luz do teclado |
| Tocar, pausar, próxima, anterior | Player de mídia |
| Liga-desliga do touchpad | Ligar / desligar o touchpad |

</details>

## Documentação

[Instalação](docs/instalacao.md) · [NixOS](docs/nixos.pt-br.md) · [Tema Nothing](docs/nothing-theme.pt-br.md) ·
[Atalhos](docs/atalhos.md) · [Configuração](docs/configuracao.md) · [Dependências](docs/dependencias.md) ·
[Problemas conhecidos](docs/problemas-conhecidos.md) · [Atualizar a partir de uma branch antiga](docs/migracao.md) ·
[Contribuindo](CONTRIBUTING.md)

<p align="center">
  <sub> <a href="LICENSE">MIT</a> · <a href="THIRD-PARTY-CREDITS.md">créditos de terceiros</a> </sub>
</p>
