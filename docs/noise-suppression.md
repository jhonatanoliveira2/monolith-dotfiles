# Microphone noise suppression

[Português](noise-suppression.pt-br.md)

Settings → **Microphone** → **Noise suppression**. Turn the switch on and pick one engine. The engine filters the
physical microphone, and apps get the result as the **Monolith Mic** input. Everything runs on your machine, in
PipeWire, without a DAW or an extra app. No audio leaves the computer, and nothing needs a network connection
once the engine is installed.

Only one engine runs at a time. Picking another one switches the chain on the spot (it restarts the chain for a
fraction of a second; nothing else restarts). Each engine keeps its own settings, saved in `settings.json`
(`micNoiseEngine`, `micNoiseParams`), even while another engine is in use. The 5-band equalizer runs after the
engine.

## Engines

| Engine | Technology | Format | Arch / CachyOS | NixOS | CPU ¹ | Latency ² | License |
|---|---|---|---|---|---|---|---|
| **RNNoise** | small recurrent network (Xiph) | LADSPA | `noise-suppression-for-voice` (official) | `optionalPackages` (`rnnoise-plugin`) | 1.6 % | 30 ms | GPL-3.0 / BSD-3-Clause |
| **DeepFilterNet 3** | neural network, ERB + deep filtering | LADSPA | `deepfilternet-ladspa` (official) | `micNoise.deepfilternet` | 18 % | 20 ms | MIT / Apache-2.0 |
| **DeepFilterNet Plus** | DeepFilterNet 3 fork with non-blocking real-time processing | LADSPA | `deepfilternet-plus-bin` (AUR) | — | 18 % | 30 ms | MIT / Apache-2.0 |
| **DPDFNet (HushMic)** | dual-path network of the DeepFilterNet line (Ceva), ONNX Runtime | LADSPA | `hushmic-bin` (AUR) | — ³ | 14 % (Light model: 6.7 %) | 90 ms | MIT / Apache-2.0, models Apache-2.0 |
| **Alt-Denoiser** | DeepFilterNet 3 in a JUCE plugin | LV2 | download of the official release (~125 MB) to `~/.lv2` | the same download | 8 % | 70 ms | GPL-3.0 |
| **WebRTC Audio Processing** | WebRTC spectral suppression + echo cancellation | PipeWire `echo-cancel` | comes with PipeWire (`pipewire-audio`) | comes with PipeWire | 1.8 % | 30 ms | BSD-3-Clause |
| **SpeexDSP** | Speex preprocessor: spectral subtraction, AGC, dereverberation | LADSPA (`configs/.config/quickshell/scripts/micnoise/speex_ladspa.c`) | compiled on request into `~/.local/lib/ladspa` (`speexdsp`, `gcc`) | `micNoise.speex` | 0.5 % | 20 ms | MIT (plugin), BSD-3-Clause (SpeexDSP) |
| **Noise Repellent** | adaptive spectral reduction (libspecbleach) | LV2 | `noise-repellent` (official) ⁴ | — ⁴ | not measured | not measured | LGPL-3.0 |

¹ % of one core of a Ryzen 7 5700X for the chain's whole process. ² the engine's own delay, on top of PipeWire's
buffering. Both come from `tests/bench-micnoise.sh` (27/11/2026, 48 kHz, quantum 1024).
³ HushMic has its own flake (`github:Fovty/hushmic-nix`); the shell finds the plugin in the Nix profiles if you
install it from there.
⁴ The current Arch package (0.2.5) does not load with `libspecbleach` 0.3.1: a symbol it calls is gone. The shell
checks every plugin before using it (`ldd -r`), says why in the engine's row and leaves it out of the chain, so
the microphone keeps working. nixpkgs ships a later rewrite whose settings PipeWire cannot reach.

### Settings of each engine

| Engine | Settings (live unless noted) |
|---|---|
| RNNoise | voice threshold (VAD), grace period, retroactive grace, dry mix (some of the original sound) |
| DeepFilterNet 3 / Plus | max reduction, the three processing thresholds, minimum buffer, post filter |
| DPDFNet | model: Quality or Light (restarts the chain), max reduction |
| Alt-Denoiser | none: its only setting is an LV2 parameter, which PipeWire's filter-chain cannot set (reduction stays at full) |
| WebRTC | high-pass filter, automatic gain (both restart the chain) |
| SpeexDSP | reduction (dB), room reverb reduction, automatic gain and its target level |
| Noise Repellent | reduction, strength, smoothing, whitening |

## Measured results

`tests/bench-micnoise.sh` runs every installed engine exactly as the shell builds its chain. Speech (an audiobook
read by a person) is mixed with three noises: a fan, typing and a room (pink noise and other voices behind). Each
noise plays alone for 3 s, then under speech for 6 s, then clean speech plays for 6 s.

| Engine | Fan: less noise | Fan: SI-SDR gain | Typing: less noise | Typing: SI-SDR gain | Room: less noise | Clean speech kept (SI-SDR) | Voice level |
|---|---|---|---|---|---|---|---|
| RNNoise | 31–40 dB | +4.8 dB | 5–25 dB ⁵ | −6.1 dB | 4.1 dB | 6.5 dB | −1.8 dB |
| DeepFilterNet 3 | 20 dB | +5.6 dB | 39 dB | **+8.6 dB** | 2.6 dB | **19.8 dB** | −0.7 dB |
| DeepFilterNet Plus | 21 dB | +6.9 dB | 42 dB | +4.8 dB | 3.4 dB | 17.4 dB | −1.0 dB |
| DPDFNet (Quality) | **silence** | **+7.6 dB** | 45 dB | −5.5 dB | 4.2 dB | 7.0 dB | −1.9 dB |
| Alt-Denoiser | 22 dB | +5.2 dB | 45 dB | +1.1 dB | **10.6 dB** | 19.3 dB | −6.8 dB |
| WebRTC | 21 dB | +0.1 dB | 3.3 dB | −9.8 dB | 5.6 dB | 3.2 dB | −2.4 dB |
| SpeexDSP | 4.2 dB | +2.2 dB | 0.3 dB | −1.1 dB | 1.9 dB | 15.5 dB | −1.2 dB |

*Less noise*: how much quieter the noise is when nobody speaks. *SI-SDR gain*: how much closer the noisy speech
gets to the clean speech (higher is better; a negative value means the voice suffered more than the noise left).
*Clean speech kept*: how much the engine changes speech that had no noise (higher is more natural).
⁵ RNNoise's voice detector takes some key presses for speech; the result changed between runs.

What this says, in short:

- **DeepFilterNet 3** is the best all-rounder: it removes typing and fans and changes clean speech the least. It
  costs the most CPU (about a fifth of a core).
- **DPDFNet** removes fans completely and has the strongest reduction overall, but changes the voice more and adds
  90 ms. Its Light model halves the CPU with the same scores.
- **RNNoise** and **WebRTC** are almost free on CPU and good with fans; neither stops typing. WebRTC also cancels
  the echo of what your speakers play.
- **SpeexDSP** is gentle: little reduction, little change to the voice.
- Voices behind you are hard for every engine: they are speech too.

These are objective scores on synthetic noise and one speaker, not a listening test. Try two or three engines with
your own microphone and room (**Listen to the mic** in the same page plays back what apps hear).

## How it works

```
mic ─► [ echo-cancel (WebRTC) ] ─► filter-chain: [ engine (LADSPA / LV2) ] ─► [ equalizer ] ─► Monolith Mic
```

- `services/MicFx.qml` holds the engine list (name, technology, measured cost, packages, settings) and builds the
  chain. `services/FxChain.qml` runs it as `pipewire -c ~/.local/state/quickshell-monolith/micfx.conf` in the user
  unit `monolith-micfx`, which starts with PipeWire, so the filter works even while the shell is stopped.
- LADSPA and LV2 engines are nodes of PipeWire's filter-chain. WebRTC is PipeWire's `echo-cancel` module with the
  webrtc library. It takes the default output's monitor as the echo reference and runs before the filter-chain.
  Without the equalizer it is Monolith Mic itself.
- Settings marked live are sent to the running filter (`pw-cli set-param`), so audio is not interrupted. A new
  engine, the DPDFNet model or a WebRTC option rewrites the chain and restarts it.
- DPDFNet gets its model through the unit's environment (`HUSHMIC_MODEL_PATH`, `ORT_DYLIB_PATH`), and LV2 engines
  get `LV2_PATH`.
- An engine that is missing or does not load is left out of the chain. The equalizer, if on, keeps running, and the
  microphone is never silenced by a broken plugin.
- If HushMic, EasyEffects or NoiseTorch is running, the page says so: two suppressors in a row make the voice
  robotic.
- PulseAudio apps see Monolith Mic through `pipewire-pulse`. A system running the PulseAudio daemon instead of
  PipeWire is not supported: the whole chain is PipeWire.

## Installing and removing

Each row has **Install** / **Download** / **Build** and **Remove**. They open a terminal running
`configs/.config/quickshell/scripts/micnoise/micnoise.sh`, where `sudo` or the AUR helper asks for confirmation; the page notices the change
by itself. Official repositories come first. AUR packages need `yay` or `paru`. DeepFilterNet 3 and DeepFilterNet
Plus ship the same file, so installing one removes the other. SpeexDSP and Alt-Denoiser go to your home folder
and need no root. WebRTC is part of PipeWire and is not removed from here.

```sh
~/.config/quickshell/scripts/micnoise/micnoise.sh detect          # what is installed, and what does not load
~/.config/quickshell/scripts/micnoise/micnoise.sh install deepfilter
~/.config/quickshell/scripts/micnoise/micnoise.sh remove speex
```

On NixOS the buttons explain which option to set instead (packages come from the configuration):

```nix
programs.monolith.optionalPackages = true;        # RNNoise (default)
programs.monolith.micNoise.deepfilternet = true;  # DeepFilterNet 3 (nixpkgs deepfilternet)
programs.monolith.micNoise.speex = true;          # SpeexDSP (nix/pkgs/speex-ladspa.nix)
```

From a script or a key binding:

```sh
qs ipc call micnoise toggle
qs ipc call micnoise engine deepfilter     # rnnoise deepfilter deepfilterplus dpdfnet altdenoiser webrtc speex noiserepellent
qs ipc call micnoise param rnnoise vad 60  # one setting (keys: `params` of services/MicFx.qml)
qs ipc call micnoise status                # engine, on/off, running, chain active, installed engines
```

With a fan, RNNoise's **voice threshold** matters most. On a desk microphone next to a PC fan (27/11/2026), the
room noise between words dropped by about 10 dB at 5 %, 13 dB at 50 % (the fan's hum below 300 Hz was gone) and
23 dB at 85 %. A higher threshold also cuts the start of quiet speech; 50 to 70 % is a good range. A bass boost in
the equalizer brings the hum back.

Logs: `[micfx]` in the Quickshell log (`qs log`), `journalctl --user -u monolith-micfx`.

## Evaluated and not integrated

| Plugin | Why |
|---|---|
| DeepFilterNet 2 | The LADSPA plugin embeds only model 3. Model 2 exists in the Python package and the `deep-filter` CLI, which clean files, not a live microphone. |
| Bertom Denoiser Classic | Free (pay what you want) but closed source, VST3 only, downloaded through an e-mail form. A VST3 needs a host (Carla, a DAW); it is not a PipeWire filter, and it cannot be installed automatically. |
| ReaFIR (ReaPlugs) | Closed source and Windows only (Wine + yabridge on Linux); its subtract mode needs a noise profile captured in its own GUI. |
| Krisp, NVIDIA Broadcast | Closed source; no Linux version (NVIDIA's Maxine SDK needs a license and an NVIDIA GPU). |
| EasyEffects, NoiseTorch | Whole apps with their own virtual microphone (EasyEffects even uses RNNoise and DeepFilterNet). Running one beside this chain would filter twice; the page warns when one is open. |
| GTCRN | A very small research model with no LADSPA / LV2 plugin. |

## Running the bench

```sh
tests/bench-micnoise.sh speech.wav [voices.wav]                 # any 16-bit WAV of 25 s of speech or more
ENGINES="rnnoise deepfilter" tests/bench-micnoise.sh speech.wav
MICNOISE_PARAMS='{"dpdfnet":{"model":"dpdfnet2"}}' tests/bench-micnoise.sh speech.wav
```

It needs PipeWire, `qs` and python3 with numpy, plays audio in real time (about 45 s per engine) and runs the
chains beside your own Monolith Mic under other node names. It leaves your defaults as they were. It is not part
of the CI. `tests/test-shell.sh` checks the generated chains of every engine instead (links, ports, live
controls, the unit environment, a missing or broken plugin left out).
