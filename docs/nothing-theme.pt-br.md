# Tema Nothing (LED / matriz de pontos)

**Português (Brasil)** · [English](nothing-theme.md)

O tema Nothing é uma identidade visual opcional do MONOLITH Shell, inspirada no
[NIHIL Shell](https://github.com/poligle/Nihil-Shell) (MIT) e no visual de matriz de pontos dos aparelhos
Nothing. Ele vem **desligado por padrão** e funciona nos dois caminhos de instalação, a partir das mesmas
fontes: no **NixOS** uma linha (`monolith.nothingTheme.enable = true;`) o ativa; no **Arch Linux / CachyOS** um
comando (`./scripts/nothing-theme.sh on`, veja [abaixo](#arch-linux--cachyos)). Sem ele o
shell é exatamente o MONOLITH padrão.

> Este projeto não é afiliado à Nothing Technology Limited. Nenhum logotipo da Nothing nem fonte proprietária
> (Ndot) é usado; as fontes são Doto, Space Grotesk e Space Mono (SIL OFL). Créditos:
> [`THIRD-PARTY-CREDITS.md`](../THIRD-PARTY-CREDITS.md).

## O que muda

| Área | Tema Nothing |
|---|---|
| Cores | cinzas do preto OLED a `#F2F2F2`; vermelho `#D71921` **só** em alertas críticos |
| Fontes | Space Mono na interface, Space Grotesk nos títulos, Doto nos relógios |
| Barra e menus | uma moldura preta em volta da tela, com a barra na esquerda na primeira vez (Configurações › Barra muda); sliders, medidores e barras de progresso viram LEDs |
| Lançador, área de transferência, captura | campos em pílula, um LED aceso na seleção, rótulos em maiúsculas |
| Tela de bloqueio | um painel sobre o wallpaper atual, com desfoque leve, relógio em Doto e campo de senha em LEDs; um cadeado de LEDs fecha ao bloquear e abre ao desbloquear |
| Boot e login | o progresso do boot e a senha como fileiras de LEDs |
| Cursor e ícones | **MONOLITH Dots** e **MONOLITH Dots Icons**, no Hyprland e nos apps GTK |
| Terminal | Ghostty com 80 % de opacidade, fastfetch e cava desenhados com LEDs |
| Notificações | uma luz opcional que percorre a borda da tela |
| Wallpapers | imagens estáticas exibidas como matriz de LEDs na resolução de cada monitor; os arquivos originais nunca são alterados, e os vídeos ficam como estão |

Configurações › Barra › **Sem transparência no shell** deixa a barra, os menus e os widgets opacos, com ou sem o tema.

## Ativar

### Arch Linux / CachyOS

No clone do MONOLITH (o mesmo de onde o `install.sh` rodou):

```sh
./scripts/nothing-theme.sh on        # liga, ou atualiza
./scripts/nothing-theme.sh status    # o que ele instalou
./scripts/nothing-theme.sh off       # desliga e devolve o que substituiu
./scripts/install.sh --theme nothing # ou junto com a instalação (ele também pergunta)
```

Ele trabalha na sua pasta pessoal e oferece `python-numpy` e `python-pillow` quando faltam. Um arquivo seu que ele
substitui fica guardado em `~/.local/state/monolith-dotfiles/nothing-theme/saved` e volta com `off`. Para deixar uma parte
de fora: `--no-cursor`, `--no-icons`, `--no-nautilus`, `--no-fastfetch`, `--no-cava`. `--cursor-size 32` define o tamanho
do cursor. A animação de boot e a tela de login são à parte:
[`scripts/boot-theme.sh install --nothing`](instalacao.md#animação-de-boot-e-tela-de-login).

### NixOS

Uma instalação nova pela ISO pergunta o tema. Fora isso, acrescente a opção à configuração em `/etc/nixos` e reconstrua:

```nix
monolith.nothingTheme.enable = true;   # false = o visual padrão do MONOLITH
```

```sh
sudo nixos-rebuild switch --flake /etc/nixos
```

Um sistema instalado a partir de uma das branches antigas (`feature/nixos-support`, `feature/nothing-theme`): veja
[Atualizar a partir de uma branch antiga](migracao.md#nixos).

Nos dois sistemas, saia e entre na sessão para carregar as fontes novas e o cursor.

## Configurações

**Configurações › Temas › Nothing** liga e desliga o tema e muda os LEDs e os wallpapers na hora. **Restaurar padrões do tema**
descarta as suas mudanças. A seção só aparece quando o `~/.config/monolith/nothing.json` existe.

No NixOS estas são as opções de `monolith.nothingTheme` (ou `programs.monolith.nothingTheme` no Home Manager). O primeiro
grupo é só o padrão de onde as Configurações partem; o segundo exige rebuild.

| Opção | Padrão | Efeito |
|---|---|---|
| `led.size`, `led.spacing`, `led.shape` | `6`, `3`, `"circle"` | tamanho e espaço em px; `circle`, `rounded` ou `square` |
| `monochrome` | `true` | shell e wallpapers em cinza; desligado: o tema de cores e as cores da imagem |
| `edgeGlow` | `true` | luz na borda da tela nas notificações |
| `wallpaper.style` | `"dotmatrix"` | `dotmatrix` ou `original` |
| `wallpaper.dither`, `wallpaper.levels`, `wallpaper.invert` | `"none"`, `2`, `false` | `none`, `floyd` ou `bayer`; níveis de brilho; acende as partes escuras |
| `wallpaper.contrast`, `wallpaper.brightness` | `100`, `100` | em %, de 50 a 200 |
| **Exigem rebuild** | | |
| `cursor.enable`, `cursor.size` | `true`, `24` | o cursor de LEDs |
| `icons`, `nautilus`, `fastfetch`, `cava` | `true` | cada uma dessas partes |
| `wallpaper.colors.{lit,off,background}` | `f2f2f2`, `141414`, `000000` | cores dos LEDs dos wallpapers |
| `wallpaper.outputs`, `wallpaper.dirs` | `{ }`, os wallpapers do projeto | monitores e pastas convertidos no build |

## Wallpapers

Escolha um wallpaper como sempre: ele é convertido para cada monitor e guardado em `~/.cache/monolith/dotmatrix`. O
seletor já mostra os estáticos em LEDs.

Para converter uma imagem à mão (`monolith-dotmatrix --help` lista as opções):

```sh
monolith-dotmatrix foto.jpg -o foto-dots.png --resolution 2560x1440 --size 5 --shape square
```

Mude o estilo para `original` antes de usar o resultado como wallpaper, senão ele é convertido de novo.

## Arquivos

- `nix/nothing/`: cores, fontes, conversor de wallpapers, cursor e ícones, usados pelos dois sistemas.
- `~/.config/monolith/nothing.json`: escrito pelo Nix ou pelo `scripts/nothing-theme.sh` e lido por
  `quickshell/core/Nothing.qml`. Sem ele o tema fica desligado.

## Problemas comuns

- **Quadrados no lugar das fontes:** saia e entre na sessão. No Arch, confira se o `nothing-theme.sh status` lista as
  fontes.
- **O wallpaper continua o original:** confira Configurações › Temas › Nothing › Wallpaper = Matriz de LEDs, e se o
  `monolith-dotmatrix --help` funciona no terminal. Imagens animadas e vídeos nunca são convertidos.
- **Uma conversão parece desatualizada:** Configurações › Temas › Nothing › Apagar wallpapers convertidos, e escolha a
  imagem de novo.
- **A seção não aparece nas Configurações:** o tema está desligado. Rode `./scripts/nothing-theme.sh on` (Arch / CachyOS),
  ou defina `monolith.nothingTheme.enable = true;` e reconstrua (NixOS).
