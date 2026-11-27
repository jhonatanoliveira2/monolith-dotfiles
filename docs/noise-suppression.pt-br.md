# Supressão de ruído do microfone

[English](noise-suppression.md)

Configurações → **Microfone** → **Supressão de ruído**. Ligue a chave e escolha um motor. Ele filtra o microfone
físico, e os apps recebem o resultado pela entrada **Monolith Mic**. Tudo roda na sua máquina, no PipeWire, sem
DAW nem app extra. Nenhum áudio sai do computador e, depois de instalado, nada precisa de internet.

Só um motor roda por vez. Escolher outro troca a cadeia na hora: ela reinicia por uma fração de segundo, e nada
mais reinicia. Cada motor guarda os próprios ajustes no `settings.json` (`micNoiseEngine`, `micNoiseParams`),
mesmo enquanto outro está em uso. O equalizador de 5 faixas roda depois do motor.

## Motores

| Motor | Tecnologia | Formato | Arch / CachyOS | NixOS | CPU ¹ | Latência ² | Licença |
|---|---|---|---|---|---|---|---|
| **RNNoise** | rede recorrente pequena (Xiph) | LADSPA | `noise-suppression-for-voice` (oficial) | `optionalPackages` (`rnnoise-plugin`) | 1,6 % | 30 ms | GPL-3.0 / BSD-3-Clause |
| **DeepFilterNet 3** | rede neural, ERB + deep filtering | LADSPA | `deepfilternet-ladspa` (oficial) | `micNoise.deepfilternet` | 18 % | 20 ms | MIT / Apache-2.0 |
| **DeepFilterNet Plus** | fork do DeepFilterNet 3 com processamento em tempo real sem bloqueio | LADSPA | `deepfilternet-plus-bin` (AUR) | — | 18 % | 30 ms | MIT / Apache-2.0 |
| **DPDFNet (HushMic)** | rede dual-path da linha DeepFilterNet (Ceva), ONNX Runtime | LADSPA | `hushmic-bin` (AUR) | — ³ | 14 % (modelo Leve: 6,7 %) | 90 ms | MIT / Apache-2.0, modelos Apache-2.0 |
| **Alt-Denoiser** | DeepFilterNet 3 num plugin JUCE | LV2 | download da release oficial (~125 MB) para `~/.lv2` | o mesmo download | 8 % | 70 ms | GPL-3.0 |
| **WebRTC Audio Processing** | supressão espectral do WebRTC + cancelamento de eco | `echo-cancel` do PipeWire | vem com o PipeWire (`pipewire-audio`) | vem com o PipeWire | 1,8 % | 30 ms | BSD-3-Clause |
| **SpeexDSP** | pré-processador do Speex: subtração espectral, AGC, dereverberação | LADSPA (`configs/.config/quickshell/scripts/micnoise/speex_ladspa.c`) | compilado quando pedido em `~/.local/lib/ladspa` (`speexdsp`, `gcc`) | `micNoise.speex` | 0,5 % | 20 ms | MIT (plugin), BSD-3-Clause (SpeexDSP) |
| **Noise Repellent** | redução espectral adaptativa (libspecbleach) | LV2 | `noise-repellent` (oficial) ⁴ | — ⁴ | não medido | não medido | LGPL-3.0 |

¹ % de um núcleo de um Ryzen 7 5700X para o processo inteiro da cadeia. ² o atraso do próprio motor, além do buffer
do PipeWire. Os dois vêm do `tests/bench-micnoise.sh` (27/11/2026, 48 kHz, quantum 1024).
³ O HushMic tem um flake próprio (`github:Fovty/hushmic-nix`); instalado por ele, o shell acha o plugin nos perfis
do Nix.
⁴ O pacote atual do Arch (0.2.5) não carrega com a `libspecbleach` 0.3.1: um símbolo que ele chama sumiu. O shell
confere cada plugin antes de usar (`ldd -r`), mostra o motivo na linha do motor e o deixa fora da cadeia, então o
microfone continua funcionando. O nixpkgs tem uma reescrita posterior cujos ajustes o PipeWire não alcança.

### Ajustes de cada motor

| Motor | Ajustes (ao vivo, salvo indicação) |
|---|---|
| RNNoise | limiar de voz (VAD), tempo de espera, início retroativo, som original (mistura) |
| DeepFilterNet 3 / Plus | redução máxima, os três limiares de processamento, buffer mínimo, pós-filtro |
| DPDFNet | modelo Qualidade ou Leve (reinicia a cadeia), redução máxima |
| Alt-Denoiser | nenhum: o único ajuste é um parâmetro LV2, que o filter-chain do PipeWire não define (a redução fica no máximo) |
| WebRTC | filtro passa-altas, ganho automático (os dois reiniciam a cadeia) |
| SpeexDSP | redução (dB), redução do eco da sala, ganho automático e o nível dele |
| Noise Repellent | redução, força, suavização, branqueamento |

## Resultados medidos

O `tests/bench-micnoise.sh` roda cada motor instalado exatamente como o shell monta a cadeia. Uma fala (audiolivro
lido por uma pessoa) é misturada com três ruídos: ventoinha, digitação e ambiente (ruído rosa e outras vozes ao
fundo). Cada ruído toca sozinho por 3 s e depois sob a fala por 6 s; no fim, 6 s de fala limpa.

| Motor | Ventoinha: menos ruído | Ventoinha: ganho de SI-SDR | Teclado: menos ruído | Teclado: ganho de SI-SDR | Ambiente: menos ruído | Fala limpa preservada (SI-SDR) | Nível da voz |
|---|---|---|---|---|---|---|---|
| RNNoise | 31–40 dB | +4,8 dB | 5–25 dB ⁵ | −6,1 dB | 4,1 dB | 6,5 dB | −1,8 dB |
| DeepFilterNet 3 | 20 dB | +5,6 dB | 39 dB | **+8,6 dB** | 2,6 dB | **19,8 dB** | −0,7 dB |
| DeepFilterNet Plus | 21 dB | +6,9 dB | 42 dB | +4,8 dB | 3,4 dB | 17,4 dB | −1,0 dB |
| DPDFNet (Qualidade) | **silêncio** | **+7,6 dB** | 45 dB | −5,5 dB | 4,2 dB | 7,0 dB | −1,9 dB |
| Alt-Denoiser | 22 dB | +5,2 dB | 45 dB | +1,1 dB | **10,6 dB** | 19,3 dB | −6,8 dB |
| WebRTC | 21 dB | +0,1 dB | 3,3 dB | −9,8 dB | 5,6 dB | 3,2 dB | −2,4 dB |
| SpeexDSP | 4,2 dB | +2,2 dB | 0,3 dB | −1,1 dB | 1,9 dB | 15,5 dB | −1,2 dB |

*Menos ruído*: quanto o ruído fica mais baixo quando ninguém fala. *Ganho de SI-SDR*: quanto a fala com ruído se
aproxima da fala limpa (maior é melhor; negativo quer dizer que a voz sofreu mais do que o ruído saiu).
*Fala limpa preservada*: quanto o motor altera uma fala sem ruído (maior é mais natural).
⁵ O detector de voz do RNNoise toma algumas teclas por fala; o resultado mudou entre execuções.

Em resumo:

- **DeepFilterNet 3** é o mais equilibrado: tira digitação e ventoinha e é o que menos altera a fala limpa. É o que
  mais gasta CPU (cerca de um quinto de núcleo).
- **DPDFNet** cala a ventoinha por completo e tem a redução mais forte, mas altera mais a voz e soma 90 ms. O
  modelo Leve usa metade da CPU com as mesmas notas.
- **RNNoise** e **WebRTC** quase não gastam CPU e vão bem com ventoinha; nenhum dos dois segura o teclado. O
  WebRTC também cancela o eco do que toca nas caixas.
- **SpeexDSP** é suave: pouca redução, pouca mudança na voz.
- Vozes ao fundo são difíceis para todos: elas também são fala.

São notas objetivas, com ruído sintético e um locutor, não um teste de audição. Teste dois ou três motores com o
seu microfone e o seu ambiente (**Ouvir o microfone**, na mesma página, toca o que os apps ouvem).

Com ventoinha, o que mais pesa no RNNoise é o **limiar de voz**. Num microfone de mesa ao lado da ventoinha de um
PC (27/11/2026), o ruído entre as palavras caiu cerca de 10 dB com 5 %, 13 dB com 50 % (o zumbido abaixo de
300 Hz sumiu) e 23 dB com 85 %. Um limiar alto também corta o começo de falas baixas; de 50 a 70 % é uma boa faixa.
Reforço de graves no equalizador traz o zumbido de volta.

## Como funciona

```
mic ─► [ echo-cancel (WebRTC) ] ─► filter-chain: [ motor (LADSPA / LV2) ] ─► [ equalizador ] ─► Monolith Mic
```

- O `services/MicFx.qml` tem a lista de motores (nome, tecnologia, custo medido, pacotes, ajustes) e monta a
  cadeia. O `services/FxChain.qml` a roda como `pipewire -c ~/.local/state/quickshell-monolith/micfx.conf` na unit
  de usuário `monolith-micfx`, que sobe com o PipeWire; o filtro funciona mesmo com o shell parado.
- Motores LADSPA e LV2 são nós do filter-chain do PipeWire. O WebRTC é o módulo `echo-cancel` do PipeWire com a
  biblioteca webrtc. Ele usa o monitor da saída padrão como referência do eco e roda antes do filter-chain. Sem o
  equalizador, ele mesmo é o Monolith Mic.
- Os ajustes ao vivo vão para o filtro em execução (`pw-cli set-param`), sem cortar o áudio. Um motor novo, o
  modelo do DPDFNet ou uma opção do WebRTC reescrevem a cadeia e a reiniciam.
- O DPDFNet recebe o modelo pelo ambiente da unit (`HUSHMIC_MODEL_PATH`, `ORT_DYLIB_PATH`), e os motores LV2
  recebem o `LV2_PATH`.
- Um motor ausente ou que não carrega fica fora da cadeia. O equalizador, se ligado, continua, e um plugin
  quebrado nunca deixa o microfone mudo.
- Se o HushMic, o EasyEffects ou o NoiseTorch estiver aberto, a página avisa: dois supressores em série deixam a
  voz robótica.
- Apps de PulseAudio veem o Monolith Mic pelo `pipewire-pulse`. Um sistema com o daemon do PulseAudio no lugar do
  PipeWire não é suportado: a cadeia inteira é PipeWire.

## Instalar e remover

Cada linha tem **Instalar** / **Baixar** / **Compilar** e **Remover**. Eles abrem um terminal com o
`configs/.config/quickshell/scripts/micnoise/micnoise.sh`, onde o `sudo` ou o ajudante do AUR pedem confirmação; a página percebe a mudança
sozinha. Os repositórios oficiais vêm primeiro. Pacotes do AUR precisam do `yay` ou do `paru`. O DeepFilterNet 3
e o DeepFilterNet Plus instalam o mesmo arquivo, então instalar um remove o outro. SpeexDSP e Alt-Denoiser vão
para a sua pasta pessoal, sem root. O WebRTC faz parte do PipeWire e não é removido por aqui.

```sh
~/.config/quickshell/scripts/micnoise/micnoise.sh detect          # o que está instalado e o que não carrega
~/.config/quickshell/scripts/micnoise/micnoise.sh install deepfilter
~/.config/quickshell/scripts/micnoise/micnoise.sh remove speex
```

No NixOS, os botões explicam qual opção definir (os pacotes vêm da configuração):

```nix
programs.monolith.optionalPackages = true;        # RNNoise (padrão)
programs.monolith.micNoise.deepfilternet = true;  # DeepFilterNet 3 (deepfilternet do nixpkgs)
programs.monolith.micNoise.speex = true;          # SpeexDSP (nix/pkgs/speex-ladspa.nix)
```

De um script ou atalho:

```sh
qs ipc call micnoise toggle
qs ipc call micnoise engine deepfilter     # rnnoise deepfilter deepfilterplus dpdfnet altdenoiser webrtc speex noiserepellent
qs ipc call micnoise param rnnoise vad 60  # um ajuste (chaves: `params` do services/MicFx.qml)
qs ipc call micnoise status                # motor, ligado/desligado, rodando, cadeia ativa, motores instalados
```

Logs: `[micfx]` no log do Quickshell (`qs log`), `journalctl --user -u monolith-micfx`.

## Avaliados e não integrados

| Plugin | Por quê |
|---|---|
| DeepFilterNet 2 | O plugin LADSPA só embute o modelo 3. O modelo 2 existe no pacote Python e na CLI `deep-filter`, que limpam arquivos, não um microfone ao vivo. |
| Bertom Denoiser Classic | Gratuito (pague quanto quiser), mas de código fechado, só VST3 e baixado por um formulário de e-mail. Um VST3 precisa de um host (Carla, uma DAW); não é um filtro do PipeWire e não dá para instalar automaticamente. |
| ReaFIR (ReaPlugs) | Código fechado e só Windows (Wine + yabridge no Linux); o modo de subtração precisa de um perfil de ruído capturado na interface dele. |
| Krisp, NVIDIA Broadcast | Código fechado; sem versão para Linux (o SDK Maxine da NVIDIA exige licença e GPU NVIDIA). |
| EasyEffects, NoiseTorch | Apps inteiros, com microfone virtual próprio (o EasyEffects usa até RNNoise e DeepFilterNet). Rodar um junto desta cadeia filtraria duas vezes; a página avisa quando um está aberto. |
| GTCRN | Modelo de pesquisa muito pequeno, sem plugin LADSPA / LV2. |

## Rodar o benchmark

```sh
tests/bench-micnoise.sh fala.wav [vozes.wav]                    # qualquer WAV de 16 bits com 25 s de fala ou mais
ENGINES="rnnoise deepfilter" tests/bench-micnoise.sh fala.wav
MICNOISE_PARAMS='{"dpdfnet":{"model":"dpdfnet2"}}' tests/bench-micnoise.sh fala.wav
```

Precisa do PipeWire, do `qs` e de python3 com numpy, toca áudio em tempo real (cerca de 45 s por motor) e roda as
cadeias ao lado do seu Monolith Mic, com outros nomes de nó. Seus padrões ficam como estavam. Não faz parte do CI.
O `tests/test-shell.sh` confere as cadeias geradas de todos os motores (ligações, portas, controles ao vivo,
ambiente da unit, plugin ausente ou quebrado fora da cadeia).
