#!/usr/bin/env python3
"""Trains the small note-beginning model of `packages/ostinato_audio` (NeuralOnsetDetector).

Data: GuitarSet 1.1.0 (CC BY 4.0), Zenodo record 3371780: `audio_mono-mic.zip` and
`annotation.zip`, unpacked together into one directory outside the repository.
Attribution: Xi, Bittner, Pauwels, Ye, Bello: "GuitarSet: A Dataset for Guitar
Transcription", ISMIR 2018. Changes: filtered as the app filters, turned into band
energies; gain and noise varied while training.

Players 00-02 train the model and choose its threshold. Players 03-05 are never read
here, so measurements on them are on recordings nobody tuned on.

Needs: numpy, scipy, jax[cpu], optax.
Run:   python3 -I tool/onset_model/train.py <data dir> assets_out.bin
"""
import glob
import json
import os
import struct
import sys
import time
import wave

import jax
import jax.numpy as jnp
import numpy as np
import optax
from scipy.signal import lfilter

FRAME_S, HOP_S, BANDS, LOW_HZ, HIGH_HZ = 0.046, 0.010, 48, 50.0, 8000.0
SCALE = 100.0
STEPS, BATCH, CROP = 18000, 16, 300


def biquad(kind, rate, hz, q):
    w = 2 * np.pi * hz / rate
    alpha, c = np.sin(w) / (2 * q), np.cos(w)
    b = [(1 - c) / 2, 1 - c, (1 - c) / 2] if kind == "lp" else [1, -2 * c, 1]
    return b, [1 + alpha, -2 * c, 1 - alpha]


def app_filter(x, rate):
    """ClickBandReject of the practice path."""
    for b, a in (
        biquad("lp", rate, 4800, 0.5412),
        biquad("lp", rate, 4800, 1.3066),
        biquad("notch", rate, 6000, 2),
    ):
        x = lfilter(b, a, x)
    return x


def filterbank(rate, size):
    freqs = np.fft.rfftfreq(size, 1 / rate)
    edges = np.geomspace(LOW_HZ, HIGH_HZ, BANDS + 2)
    bank = np.zeros((BANDS, len(freqs)), np.float32)
    for i in range(BANDS):
        up = (freqs - edges[i]) / (edges[i + 1] - edges[i])
        down = (edges[i + 2] - freqs) / (edges[i + 2] - edges[i + 1])
        bank[i] = np.maximum(0, np.minimum(up, down))
        if bank[i].sum() == 0:
            bank[i, np.argmin(abs(freqs - edges[i + 1]))] = 1
    return bank


def load(path):
    with wave.open(path) as w:
        rate = w.getframerate()
        x = np.frombuffer(w.readframes(w.getnframes()), np.int16) / 32768
    size, hop = int(round(FRAME_S * rate)), int(round(HOP_S * rate))
    x = np.pad(app_filter(x, rate), (size // 2, size))
    window = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(size) / (size - 1))
    frames = np.lib.stride_tricks.sliding_window_view(x, size)[::hop] * window
    energy = np.abs(np.fft.rfft(frames)) @ filterbank(rate, size).T / (size / 4)
    with open(path.replace("_mic.wav", ".jams")) as f:
        jams = json.load(f)
    onsets = np.sort(
        [n["time"] for a in jams["annotations"] if a["namespace"] == "note_midi" for n in a["data"]]
    )
    target = np.zeros(len(energy), np.float32)
    for s in onsets:
        k = int(round(s * rate / hop))
        for d, v in ((0, 1.0), (-1, 0.5), (1, 0.5)):
            if 0 <= k + d < len(target):
                target[k + d] = max(target[k + d], v)
    return energy.astype(np.float32), target, onsets, hop / rate


def net(p, energy):
    """energy: (batch, frames, BANDS), linear. Returns one logit per frame."""
    s = jnp.log1p(SCALE * energy)
    d = jnp.maximum(s - jnp.concatenate([s[:, :1], s[:, :-1]], 1), 0)
    h = jnp.stack([s, d], 1)

    def conv(h, w, b, dilation):
        out = jax.lax.conv_general_dilated(
            h, w, (1, 1), "SAME", rhs_dilation=(dilation, 1),
            dimension_numbers=("NCHW", "OIHW", "NCHW"))
        return jax.nn.relu(out + b[:, None, None])

    def pool(h):
        return jax.lax.reduce_window(h, -jnp.inf, jax.lax.max, (1, 1, 1, 3), (1, 1, 1, 3), "VALID")

    h = pool(conv(h, p["w1"], p["b1"], 1))
    h = pool(conv(h, p["w2"], p["b2"], 2))
    batch, channels, frames, bands = h.shape
    h = h.transpose(0, 2, 1, 3).reshape(batch, frames, channels * bands)
    h = jax.nn.relu(h @ p["w3"].T + p["b3"])
    # A look 40 ms back and ahead, added to the frame itself.
    around = jax.lax.conv_general_dilated(
        h.transpose(0, 2, 1), p["w5"], (1,), "SAME", rhs_dilation=(4,),
        dimension_numbers=("NCH", "OIH", "NCH")).transpose(0, 2, 1)
    h = h + jax.nn.relu(around + p["b5"])
    return (h @ p["w4"].T + p["b4"])[..., 0]


def init(key):
    keys = jax.random.split(key, 5)

    def he(k, shape, fan):
        return jax.random.normal(k, shape) * np.sqrt(2 / fan)

    return {
        "w1": he(keys[0], (16, 2, 3, 7), 42), "b1": jnp.zeros(16),
        "w2": he(keys[1], (32, 16, 3, 3), 144), "b2": jnp.zeros(32),
        "w3": he(keys[2], (64, 32 * 5), 160), "b3": jnp.zeros(64),
        "w5": he(keys[4], (64, 64, 3), 192) * 0.5, "b5": jnp.zeros(64),
        "w4": he(keys[3], (1, 64), 64), "b4": jnp.zeros(1),
    }


def peaks(prob, threshold):
    """The same peak picking as the Dart detector."""
    found = []
    for i in range(len(prob)):
        if prob[i] > threshold and prob[i] == prob[max(0, i - 2) : i + 3].max():
            if not found or i - found[-1] >= 3:
                found.append(i)
    return found


def match(ref, det, tol=0.05):
    i = j = m = 0
    while i < len(ref) and j < len(det):
        x = det[j] - ref[i]
        if x < -tol:
            j += 1
        elif x > tol:
            i += 1
        else:
            m, i, j = m + 1, i + 1, j + 1
    return m


def main(data_dir, out_path):
    names = sorted(
        p for p in glob.glob(os.path.join(data_dir, "*_mic.wav"))
        if os.path.basename(p)[:2] in ("00", "01", "02")
    )
    data = [load(p) for p in names]
    solo = [i for i, p in enumerate(names) if "_solo_" in p]
    print(len(data), "training recordings", flush=True)
    params = init(jax.random.PRNGKey(0))
    opt = optax.adam(optax.cosine_onecycle_schedule(STEPS, 4e-3))
    state = opt.init(params)

    def loss(p, x, y):
        return jnp.mean(optax.sigmoid_binary_cross_entropy(net(p, x), y))

    @jax.jit
    def step(p, st, x, y):
        value, grad = jax.value_and_grad(loss)(p, x, y)
        update, st = opt.update(grad, st)
        return optax.apply_updates(p, update), st, value

    rng = np.random.default_rng(0)
    start = time.time()
    for it in range(STEPS):
        xs, ys = [], []
        for n in range(BATCH):
            # Three quarters solo lines: that is what single-note practice sounds like.
            i = rng.choice(solo) if n % 4 else rng.integers(len(data))
            energy, target = data[i][0], data[i][1]
            a = rng.integers(0, len(energy) - CROP)
            gain = 10 ** rng.uniform(-1.2, 0.5)
            floor = 10 ** rng.uniform(-5.5, -2.5)
            noise = floor * rng.exponential(1.0, (CROP, BANDS)) ** 0.5
            tilt = 10 ** (rng.uniform(-0.3, 0.3) * np.linspace(-1, 1, BANDS))
            crop = energy[a : a + CROP]
            # Log-spaced bands: moving them is playing a few semitones higher
            # or lower.
            shift = rng.integers(-3, 4)
            if shift:
                crop = np.roll(crop, shift, axis=1)
                crop[:, slice(0, shift) if shift > 0 else slice(shift, None)] = 0
            x = crop * gain * tilt + noise
            y = target[a : a + CROP].copy()
            # Sound that is no note: a noise that sets in, half the time right
            # after digital silence (a microphone that opens).
            if rng.random() < 0.25:
                length = rng.integers(50, 200)
                s = rng.integers(0, CROP - length)
                level = 10 ** rng.uniform(-5.0, -2.0)
                x[s : s + length] = level * rng.exponential(1.0, (length, BANDS)) ** 0.5
                before = max(0, s - rng.integers(20, 60)) if rng.random() < 0.5 else s
                x[before:s] = 0
                y[before : s + length] = 0
            xs.append(x)
            ys.append(y)
        params, state, value = step(
            params, state, jnp.array(np.stack(xs), jnp.float32), jnp.array(np.stack(ys)))
        if it % 1000 == 0:
            print(it, float(value), int(time.time() - start), "s", flush=True)

    apply = jax.jit(net)
    probs = [np.array(jax.nn.sigmoid(apply(params, jnp.array(data[i][0][None])))[0]) for i in solo]

    def score(threshold):
        m = r = d = 0
        for q, i in zip(probs, solo):
            found = np.array(peaks(q, threshold)) * data[i][3]
            ref = data[i][2]
            m, r, d = m + match(ref, found), r + len(ref), d + len(found)
        return 2 * m / (r + d), 1 - m / r

    table = {t: score(t) for t in (0.1, 0.15, 0.2, 0.25, 0.3, 0.35, 0.4, 0.45, 0.5)}
    for t, (f, miss) in table.items():
        print(f"train solos, threshold {t}: F {f:.3f}, missed {100 * miss:.1f} %")
    # The best F among the thresholds that miss at most 9.5 %: the limit is
    # 10 % missed, and players nobody trained on do a little worse.
    low = [t for t, (_, miss) in table.items() if miss <= 0.095] or list(table)
    threshold = max(low, key=lambda t: table[t][0])

    # File: magic, threshold, then the arrays in this order as little-endian float32.
    with open(out_path, "wb") as f:
        f.write(b"ONS2" + struct.pack("<f", threshold))
        for key in ("w1", "b1", "w2", "b2", "w3", "b3", "w5", "b5", "w4", "b4"):
            f.write(np.asarray(params[key], "<f4").tobytes())
    print("threshold", threshold, "bytes", os.path.getsize(out_path))


if __name__ == "__main__":
    main(*sys.argv[1:3])
