#!/usr/bin/env python3
"""Test signals and scores for tests/bench-micnoise.sh (numpy only).

  micnoise_bench.py prepare SPEECH.wav [BABBLE.wav] OUTDIR
      48 kHz mono test clip: for each noise (fan, keyboard, room: pink noise and voices behind), 3 s of the noise
      alone then 6 s of speech with it, then 6 s of clean speech. Writes input.wav, clean.wav and meta.json.
  micnoise_bench.py score OUTDIR RECORDED.wav [BASELINE_MS]
      RECORDED.wav is stereo, one stream: left the microphone as the chain got it, right Monolith Mic. Aligns both
      with the clean speech (cross-correlation), then prints JSON: chain_ms (right behind left), latency_ms (that
      minus BASELINE_MS, the chain_ms of a plain copy: the engine's own latency), noise reduction on the
      noise-only parts, SI-SDR gain on the noisy speech, and the SI-SDR / level change of clean speech (how much
      the voice itself is altered). A part turned into digital silence reads as a reduction of 100 dB.

WAV files are 16-bit PCM (what pw-cat writes by default); any rate is resampled linearly to 48 kHz.
"""
import json
import os
import sys
import wave

import numpy as np

RATE = 48000


def read(path, channel=None):
    with wave.open(path, "rb") as w:
        ch, width, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    dt = {2: np.int16, 4: np.int32}[width]
    x = np.frombuffer(raw, dtype=dt).astype(np.float64) / float(np.iinfo(dt).max)
    x = x.reshape(-1, ch)
    x = x[:, channel] if channel is not None and channel < ch else x.mean(axis=1)
    if rate != RATE:
        t = np.arange(int(len(x) * RATE / rate)) * rate / RATE
        x = np.interp(t, np.arange(len(x)), x)
    return x


def write(path, x):
    y = np.clip(x, -1, 1)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((y * 32767).astype(np.int16).tobytes())


def rms(x):
    return float(np.sqrt(np.mean(x * x) + 1e-20))


def db(x):
    return 20 * np.log10(max(x, 1e-5))   # floor: -100 dBFS


def pink(n, rng):
    # Voss-McCartney style: white noise shaped by 1/sqrt(f) in the frequency domain
    f = np.fft.rfftfreq(n, 1 / RATE)
    spec = rng.standard_normal(len(f)) + 1j * rng.standard_normal(len(f))
    spec[1:] /= np.sqrt(f[1:])
    spec[0] = 0
    y = np.fft.irfft(spec, n)
    return y / rms(y)


def fan(n, rng):
    # broadband airflow (brown-ish) plus the motor's hum and blade tones
    t = np.arange(n) / RATE
    air = pink(n, rng)
    air = np.convolve(air, np.ones(8) / 8, mode="same")
    hum = sum(a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) for f, a in ((120, 0.5), (240, 0.3), (720, 0.2), (1440, 0.1)))
    y = air / rms(air) + 0.6 * hum / rms(hum)
    return y / rms(y)


def keyboard(n, rng):
    # key presses: short resonant clicks at typing speed (6-9 per second), random level
    y = np.zeros(n)
    pos = int(rng.uniform(0.02, 0.1) * RATE)
    k = np.arange(int(0.025 * RATE))
    while pos < n - len(k):
        f = rng.uniform(1800, 4500)
        click = rng.uniform(0.5, 1) * np.exp(-k / (0.004 * RATE)) * (np.sin(2 * np.pi * f * k / RATE) + 0.6 * rng.standard_normal(len(k)))
        y[pos:pos + len(k)] += click
        # the release, softer, 60-120 ms later
        rel = pos + int(rng.uniform(0.06, 0.12) * RATE)
        if rel < n - len(k):
            y[rel:rel + len(k)] += 0.4 * click
        pos += int(RATE / rng.uniform(6, 9))
    return y / (np.max(np.abs(y)) + 1e-9)


def room(n, rng, babble):
    y = pink(n, rng)
    if babble is not None and len(babble) > n:
        b = babble[:n]
        y = y + 1.5 * b / rms(b)
    return y / rms(y)


def prepare(speech_path, babble_path, out):
    rng = np.random.default_rng(7)
    sp = read(speech_path)
    babble = read(babble_path) if babble_path else None
    sp = sp / (rms(sp[np.abs(sp) > 0.01]) + 1e-9) * 10 ** (-23 / 20)    # active speech around -23 dBFS RMS
    lead, seg = 3 * RATE, 6 * RATE
    need = 4 * seg
    if len(sp) < need:
        sys.exit("the speech file must be at least 24 s long")
    noisy, clean, parts = [], [], []
    at = 0
    # noise RMS against speech at -23 dBFS: about 7 dB SNR for the fan and the room, 9 dB for typing (peaks near -10)
    for i, (name, gen, level) in enumerate((("fan", fan, -30), ("keyboard", keyboard, -32), ("room", None, -30))):
        s = sp[i * seg:(i + 1) * seg]
        nz = gen(lead + seg, rng) if gen else room(lead + seg, rng, babble)
        nz = nz * 10 ** (level / 20) / rms(nz)
        parts.append({"noise": name, "noise_only": [at, at + lead], "speech": [at + lead, at + lead + seg]})
        noisy.append(nz[:lead]); clean.append(np.zeros(lead))
        noisy.append(s + nz[lead:]); clean.append(s)
        at += lead + seg
    s = sp[3 * seg:4 * seg]
    parts.append({"noise": "none", "speech": [at, at + seg]})
    noisy.append(s); clean.append(s)
    # one second of silence at both ends: room for the chain to start and for its latency
    pad = np.zeros(RATE)
    x = np.concatenate([pad] + noisy + [pad])
    c = np.concatenate([pad] + clean + [pad])
    for p in parts:
        for k in ("noise_only", "speech"):
            if k in p:
                p[k] = [p[k][0] + RATE, p[k][1] + RATE]
    os.makedirs(out, exist_ok=True)
    write(os.path.join(out, "input.wav"), x)
    write(os.path.join(out, "clean.wav"), c)
    with open(os.path.join(out, "meta.json"), "w") as f:
        json.dump({"rate": RATE, "length": len(x), "parts": parts}, f)
    print(json.dumps({"seconds": len(x) / RATE, "parts": [p["noise"] for p in parts]}))


def delay_of(y, x):
    # lag of y behind x, by FFT cross-correlation (searched up to 1.5 s)
    n = 1 << int(np.ceil(np.log2(len(x) + len(y))))
    r = np.fft.irfft(np.fft.rfft(y, n) * np.conj(np.fft.rfft(x, n)), n)
    lim = int(1.5 * RATE)
    cand = np.concatenate([r[:lim], r[-lim:]])
    lags = np.concatenate([np.arange(lim), np.arange(-lim, 0)])
    return int(lags[np.argmax(np.abs(cand))])


def si_sdr(est, ref):
    ref = ref - ref.mean()
    est = est - est.mean()
    a = np.dot(est, ref) / (np.dot(ref, ref) + 1e-20)
    t = a * ref
    return float(10 * np.log10((np.dot(t, t) + 1e-20) / (np.dot(est - t, est - t) + 1e-20)))


def score(d, rec_path, base_ms):
    meta = json.load(open(os.path.join(d, "meta.json")))
    x, c = read(os.path.join(d, "input.wav")), read(os.path.join(d, "clean.wav"))
    # align on the clean speech (the noisy input would favour an engine that keeps the noise)
    lag_in, y = delay_of(read(rec_path, 0), c), read(rec_path, 1)
    lag = delay_of(y, c)
    y = y[lag:] if lag >= 0 else np.concatenate([np.zeros(-lag), y])
    y = np.concatenate([y, np.zeros(max(0, len(x) - len(y)))])[:len(x)]
    res = {"chain_ms": round((lag - lag_in) / RATE * 1000, 1)}
    if base_ms is not None:
        res["latency_ms"] = round(res["chain_ms"] - base_ms, 1)
    skip = RATE // 2    # the first half second of each part: adaptive engines settle
    for p in meta["parts"]:
        a, b = p["speech"]
        if p["noise"] == "none":
            res["clean_si_sdr"] = round(si_sdr(y[a:b], c[a:b]), 1)
            res["clean_level_db"] = round(db(rms(y[a:b])) - db(rms(c[a:b])), 1)
            continue
        na, nb = p["noise_only"]
        res[p["noise"] + "_reduction_db"] = round(db(rms(x[na + skip:nb])) - db(rms(y[na + skip:nb])), 1)
        res[p["noise"] + "_si_sdr_gain"] = round(si_sdr(y[a:b], c[a:b]) - si_sdr(x[a:b], c[a:b]), 1)
        res[p["noise"] + "_si_sdr_in"] = round(si_sdr(x[a:b], c[a:b]), 1)
    print(json.dumps(res))


if __name__ == "__main__":
    if len(sys.argv) >= 4 and sys.argv[1] == "prepare":
        prepare(sys.argv[2], sys.argv[3] if len(sys.argv) == 5 else None, sys.argv[-1])
    elif len(sys.argv) in (4, 5) and sys.argv[1] == "score":
        score(sys.argv[2], sys.argv[3], float(sys.argv[4]) if len(sys.argv) == 5 else None)
    else:
        sys.exit(__doc__)
