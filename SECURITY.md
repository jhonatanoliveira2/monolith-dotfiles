# Security policy

**English** · [Português (Brasil)](#política-de-segurança)

## Reporting a vulnerability

Report it privately: on GitHub, open the **Security** tab of this repository and choose [**Report a vulnerability**](https://github.com/jhonatanoliveira2/monolith-dotfiles/security/advisories/new). Please do not open a public issue before there is a fix.

Say what an attacker can do, how to reproduce it, your system (Arch, CachyOS or NixOS) and the installed version (Settings > Update). Remove passwords, tokens and personal data from logs and screenshots.

## Supported version

Only the latest revision of `main` receives fixes. They arrive through Settings > Update.

## What matters most

- Lock screen, login screen (greeter) and the password dialog (polkit)
- Installers, and anything that runs with `sudo` or `pkexec`
- Updates and their signature check
- Text that comes from other programs or from the network: notifications, media, Wi-Fi names, lyrics

A flaw in a program the shell uses (Hyprland, Quickshell, PAM…) should be reported to that project.

---

# Política de segurança

[English](#security-policy) · **Português (Brasil)**

## Como relatar uma falha

Relate em particular: no GitHub, abra a aba **Security** deste repositório e escolha [**Report a vulnerability**](https://github.com/jhonatanoliveira2/monolith-dotfiles/security/advisories/new). Não abra uma issue pública antes de existir uma correção.

Diga o que um atacante consegue fazer, como reproduzir, o seu sistema (Arch, CachyOS ou NixOS) e a versão instalada (Configurações > Atualização). Retire senhas, tokens e dados pessoais de logs e capturas de tela.

## Versão com suporte

Só a revisão mais recente da `main` recebe correções. Elas chegam por Configurações > Atualização.

## O que mais importa

- Tela de bloqueio, tela de login (greeter) e a janela de senha (polkit)
- Instaladores e tudo o que roda com `sudo` ou `pkexec`
- Atualizações e a verificação da assinatura
- Textos que vêm de outros programas ou da rede: notificações, mídia, nomes de Wi-Fi, letras de música

Uma falha em um programa que o shell usa (Hyprland, Quickshell, PAM…) deve ser relatada àquele projeto.
