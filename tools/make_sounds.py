"""Synthesises Zen Blocks' sound effects. All sounds are generated here from
sine partials and filtered noise, so they are original and royalty free.

Usage: python3 make_sounds.py OUT_DIR, then for each WAV:
  ffmpeg -i X.wav -c:a libvorbis -q:a 5 android/app/src/main/res/raw/X.ogg
"""
import sys, wave
import numpy as np

SR = 44100
rng = np.random.default_rng(7)

def t(d): return np.arange(int(SR * d)) / SR

def env(d, attack, decay):
    x = t(d)
    a = np.clip(x / attack, 0, 1)
    return a * np.exp(-x / decay)

def bell(freq, d, decay, partials=((1, 1.0), (2.0, 0.35), (3.01, 0.12))):
    x = t(d); out = np.zeros_like(x)
    for ratio, amp in partials:
        # higher partials die faster, like a real chime
        out += amp * np.sin(2 * np.pi * freq * ratio * x) * np.exp(-x / (decay / ratio ** 0.7))
    return out * np.clip(x / 0.003, 0, 1)

CHIME = ((1, 1.0), (2.76, 0.28), (5.40, 0.10), (8.93, 0.04))

def lowpass(sig, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR); y = np.zeros_like(sig); prev = 0.0
    for i, s in enumerate(sig):
        prev = (1 - a) * s + a * prev; y[i] = prev
    return y

def reverb(sig, length=0.9, mix=0.22, decay=0.28):
    ir = rng.standard_normal(int(SR * length)) * np.exp(-t(length) / decay)
    ir = lowpass(ir, 5000); ir /= np.sqrt(np.sum(ir ** 2))
    wet = np.convolve(sig, ir)[: len(sig) + int(SR * length)]
    dry = np.concatenate([sig, np.zeros(len(wet) - len(sig))])
    return dry * (1 - mix) + wet * mix

def mix_at(base, sig, at):
    i = int(SR * at); end = i + len(sig)
    if end > len(base): base = np.concatenate([base, np.zeros(end - len(base))])
    base[i:end] += sig; return base

def finish(sig, peak):
    sig = sig / np.max(np.abs(sig)) * peak
    fade = int(SR * 0.02); sig[-fade:] *= np.linspace(1, 0, fade)
    return sig

def note(n):  # MIDI note -> Hz
    return 440 * 2 ** ((n - 69) / 12)

def write(path, sig):
    data = (np.clip(sig, -1, 1) * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data.tobytes())

out = sys.argv[1]

# Placement: a soft wooden "tok" with a warm low bell under it.
d = 0.35
knock = lowpass(rng.standard_normal(len(t(d))), 1800) * env(d, 0.0008, 0.012) * 3
body = np.sin(2 * np.pi * 196 * t(d)) * env(d, 0.002, 0.05) * 0.8
tone = bell(note(74), d, 0.09, ((1, 0.5), (2.0, 0.15)))
write(f"{out}/place.wav", finish(reverb(knock + body + tone, 0.4, 0.12, 0.12), 0.7))

# Pick up: a tiny, quiet tick.
d = 0.08
tick = bell(note(88), d, 0.015, ((1, 1.0),)) + lowpass(rng.standard_normal(len(t(d))), 4000) * env(d, 0.0005, 0.004)
write(f"{out}/pickup.wav", finish(tick, 0.3))

# Piece snaps back: a soft low thud.
d = 0.18
thud = np.sin(2 * np.pi * 150 * t(d) * (1 - 0.3 * t(d) / d)) * env(d, 0.002, 0.04)
write(f"{out}/drop_back.wav", finish(thud, 0.35))

# Line clears: rising pentatonic chimes (D major pentatonic) with a breathy shimmer.
penta = [74, 76, 78, 81, 83, 86, 88, 90, 93]
def clear_sound(notes, gap, tail):
    sig = np.zeros(1)
    for i, n in enumerate(notes):
        sig = mix_at(sig, bell(note(n), tail, 0.45, CHIME) * (0.9 - 0.05 * i), i * gap)
    d = gap * len(notes) + 0.3
    shimmer = rng.standard_normal(len(t(d)))
    shimmer = (shimmer - lowpass(shimmer, 6000)) * env(d, d * 0.4, d * 0.5) * 0.08
    sig = mix_at(sig, shimmer, 0)
    return finish(reverb(sig, 1.2, 0.3, 0.4), 0.8)

write(f"{out}/clear1.wav", clear_sound(penta[0:3], 0.055, 1.1))
write(f"{out}/clear2.wav", clear_sound(penta[0:5], 0.05, 1.2))
write(f"{out}/clear3.wav", clear_sound(penta[0:7] + [penta[8]], 0.045, 1.3))

# Board cleared: a cascade of wind chimes.
sig = np.zeros(1)
for i in range(14):
    n = penta[int(rng.integers(2, 9))] + (12 if i % 4 == 3 else 0)
    sig = mix_at(sig, bell(note(n), 1.4, 0.6, CHIME) * rng.uniform(0.4, 0.8), i * 0.07 + rng.uniform(0, 0.03))
write(f"{out}/board_clear.wav", finish(reverb(sig, 1.5, 0.35, 0.5), 0.8))

# Level complete: a singing-bowl drone with a gentle melody over it.
d = 2.6
bowl = np.zeros(len(t(d)))
for ratio, amp in ((1, 1.0), (2.71, 0.35), (5.1, 0.12)):
    f = note(50) * ratio
    wobble = 1 + 0.2 * np.sin(2 * np.pi * 4.5 * t(d))
    bowl += amp * np.sin(2 * np.pi * f * t(d)) * wobble
bowl *= env(d, 0.05, 1.1) * 0.5
sig = bowl
for i, n in enumerate([74, 78, 81, 86, 85, 86]):
    sig = mix_at(sig, bell(note(n), 1.4, 0.5, CHIME) * 0.6, 0.15 + i * 0.16)
write(f"{out}/level_complete.wav", finish(reverb(sig, 1.6, 0.3, 0.5), 0.8))
