# Microphone noise suppression

[Português](noise-suppression.pt-br.md)

Settings → **Microphone** → **Noise suppression**. Turn the switch on and pick one engine. It filters your
microphone, and apps get the result as the **Monolith Mic** input. Everything runs on your machine: no audio leaves the
computer, and nothing needs a network connection once the engine is installed.

One engine runs at a time. Each keeps its own settings, and the 5-band equalizer runs after it.

## Engines

| Engine | Good for | CPU ¹ | Delay | Arch / CachyOS | NixOS |
|---|---|---|---|---|---|
| **DeepFilterNet 3** | the best all-rounder: typing and fans, and it changes the voice the least | 18 % | 20 ms | `deepfilternet-ladspa` | `micNoise.deepfilternet` |
| **DeepFilterNet Plus** | the same, with processing that never blocks the audio | 18 % | 30 ms | `deepfilternet-plus-bin` (AUR) | — |
| **DPDFNet (HushMic)** | the strongest: silences fans, changes the voice more | 14 % (Light: 6.7 %) | 90 ms | `hushmic-bin` (AUR) | — ² |
| **RNNoise** | fans, at almost no CPU cost; does not stop typing | 1.6 % | 30 ms | `noise-suppression-for-voice` | `optionalPackages` |
| **WebRTC** | fans, and the echo of your speakers | 1.8 % | 30 ms | comes with PipeWire | comes with PipeWire |
| **SpeexDSP** | a gentle reduction that leaves the voice alone | 0.5 % | 20 ms | built on request (`speexdsp`, `gcc`) | `micNoise.speex` |
| **Noise Repellent** | does not load with the current Arch packages ³ | — | — | `noise-repellent` | — |

¹ Of one core of a Ryzen 7 5700X. Voices behind you are hard for every engine, because they are speech too. Try two or
three with your own microphone: **Listen to the mic**, on the same page, plays what apps hear.
² HushMic has its own flake (`github:Fovty/hushmic-nix`); the shell finds the plugin if you install it from there.
³ The shell checks every plugin before using it, says why it does not load and leaves it out. The microphone keeps
working.

With RNNoise and a fan, the **voice threshold** matters most: 50 to 70 % is a good range. A higher one cuts the start of
quiet speech.

If HushMic, EasyEffects or NoiseTorch is open, the page warns you: two suppressors in a row make the voice robotic.
PulseAudio without PipeWire is not supported.

## Installing and removing

Each row has **Install** / **Build** and **Remove**. They open a terminal, where `sudo` or the AUR helper asks for
confirmation. AUR packages need `yay` or `paru`. DeepFilterNet 3 and Plus ship the same file, so installing one removes
the other. SpeexDSP goes to your home folder, without root.

On NixOS, packages come from the configuration:

```nix
programs.monolith.optionalPackages = true;        # RNNoise (default)
programs.monolith.micNoise.deepfilternet = true;  # DeepFilterNet 3
programs.monolith.micNoise.speex = true;          # SpeexDSP
```

## From a script or a key binding

```sh
qs ipc call micnoise toggle
qs ipc call micnoise engine deepfilter     # rnnoise deepfilter deepfilterplus dpdfnet webrtc speex noiserepellent
qs ipc call micnoise param rnnoise vad 60
qs ipc call micnoise status
```

## Files and logs

- `quickshell/services/MicFx.qml`: the engines and the audio chain.
- `quickshell/scripts/micnoise/micnoise.sh`: `detect`, `install <engine>` and `remove <engine>` from a terminal.
- `monolith-micfx`: the user service that runs the filter, even without the shell. Logs:
  `journalctl --user -u monolith-micfx` and `qs log`.
- `tests/bench-micnoise.sh speech.wav`: compares the installed engines with your own recording (25 s or more).
