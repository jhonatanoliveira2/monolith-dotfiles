# Supressão de ruído do microfone

[English](noise-suppression.md)

Configurações → **Microfone** → **Supressão de ruído**. Ligue a chave e escolha um motor. Ele filtra o seu microfone, e
os aplicativos recebem o resultado pela entrada **Monolith Mic**. Tudo roda na sua máquina: nenhum áudio sai do
computador e, depois de instalado, nada precisa de internet.

Só um motor roda por vez. Cada um guarda os próprios ajustes, e o equalizador de 5 faixas roda depois dele.

## Motores

| Motor | Bom para | CPU ¹ | Atraso | Arch / CachyOS | NixOS |
|---|---|---|---|---|---|
| **DeepFilterNet 3** | o mais equilibrado: digitação e ventoinha, e é o que menos altera a voz | 18 % | 20 ms | `deepfilternet-ladspa` | `micNoise.deepfilternet` |
| **DeepFilterNet Plus** | o mesmo, com um processamento que nunca trava o áudio | 18 % | 30 ms | `deepfilternet-plus-bin` (AUR) | — |
| **DPDFNet (HushMic)** | o mais forte: cala a ventoinha, altera mais a voz | 14 % (Leve: 6,7 %) | 90 ms | `hushmic-bin` (AUR) | — ² |
| **RNNoise** | ventoinha, quase sem gastar CPU; não segura a digitação | 1,6 % | 30 ms | `noise-suppression-for-voice` | `optionalPackages` |
| **WebRTC** | ventoinha e o eco das suas caixas de som | 1,8 % | 30 ms | vem com o PipeWire | vem com o PipeWire |
| **SpeexDSP** | uma redução suave, que quase não mexe na voz | 0,5 % | 20 ms | compilado quando pedido (`speexdsp`, `gcc`) | `micNoise.speex` |
| **Noise Repellent** | não carrega com os pacotes atuais do Arch ³ | — | — | `noise-repellent` | — |

¹ De um núcleo de um Ryzen 7 5700X. Vozes ao fundo são difíceis para todos, porque também são fala. Teste dois ou três
com o seu microfone: **Ouvir o microfone**, na mesma página, toca o que os aplicativos ouvem.
² O HushMic tem um flake próprio (`github:Fovty/hushmic-nix`); o shell acha o plugin se você o instalar por ele.
³ O shell confere cada plugin antes de usar, mostra por que ele não carrega e o deixa de fora. O microfone continua
funcionando.

Com o RNNoise e uma ventoinha, o que mais pesa é o **limiar de voz**: de 50 a 70 % é uma boa faixa. Um valor maior corta
o começo de falas baixas.

Se o HushMic, o EasyEffects ou o NoiseTorch estiver aberto, a página avisa: dois supressores em série deixam a voz
robótica. PulseAudio sem PipeWire não é suportado.

## Instalar e remover

Cada linha tem **Instalar** / **Compilar** e **Remover**. Eles abrem um terminal, onde o `sudo` ou o ajudante do AUR pede
confirmação. Pacotes do AUR precisam do `yay` ou do `paru`. O DeepFilterNet 3 e o Plus instalam o mesmo arquivo, então
instalar um remove o outro. O SpeexDSP vai para a sua pasta pessoal, sem root.

No NixOS, os pacotes vêm da configuração:

```nix
programs.monolith.optionalPackages = true;        # RNNoise (padrão)
programs.monolith.micNoise.deepfilternet = true;  # DeepFilterNet 3
programs.monolith.micNoise.speex = true;          # SpeexDSP
```

## Por um script ou atalho

```sh
qs ipc call micnoise toggle
qs ipc call micnoise engine deepfilter     # rnnoise deepfilter deepfilterplus dpdfnet webrtc speex noiserepellent
qs ipc call micnoise param rnnoise vad 60
qs ipc call micnoise status
```

## Arquivos e logs

- `quickshell/services/MicFx.qml`: os motores e a cadeia de áudio.
- `quickshell/scripts/micnoise/micnoise.sh`: `detect`, `install <motor>` e `remove <motor>` por um terminal.
- `monolith-micfx`: o serviço de usuário que roda o filtro, mesmo sem o shell. Logs:
  `journalctl --user -u monolith-micfx` e `qs log`.
- `tests/bench-micnoise.sh fala.wav`: compara os motores instalados com uma gravação sua (25 s ou mais).
