"""Synthesises Zen Blocks' sound effects: three sound sets plus two shared
UI sounds. Everything is generated here from sine partials and filtered
noise, so the sounds are original and royalty free. All sets are kept soft:
low registers, gentle attacks and a low-pass filter to take the edge off.

Usage: python3 make_sounds.py OUT_DIR, then for each WAV:
  ffmpeg -i X.wav -c:a libvorbis -q:a 5 android/app/src/main/res/raw/X.ogg

Sets (file prefix): wood_ (Warm wood, marimba), chime_ (Soft chimes),
bowl_ (Singing bowls). Each set has place, clear1, clear2, clear3,
board_clear and level_complete. pickup and drop_back are shared.
"""
import sys, wave
import numpy as np
from scipy.signal import butter, lfilter

SR = 44100
rng = np.random.default_rng(7)
OUT = sys.argv[1]

def t(d): return np.arange(int(SR * d)) / SR
def note(n): return 440 * 2 ** ((n - 69) / 12)

def lowpass(sig, cutoff, order=2):
    b, a = butter(order, cutoff / (SR / 2), btype="low")
    return lfilter(b, a, sig)

def highpass(sig, cutoff):
    b, a = butter(2, cutoff / (SR / 2), btype="high")
    return lfilter(b, a, sig)

def attack_env(d, attack, decay):
    x = t(d)
    a = 0.5 - 0.5 * np.cos(np.pi * np.clip(x / attack, 0, 1))  # smooth, click-free attack
    return a * np.exp(-x / decay)

def tone(freq, d, attack, decay, partials):
    x = t(d); out = np.zeros_like(x)
    for ratio, amp, dmul in partials:
        out += amp * np.sin(2 * np.pi * freq * ratio * x) * np.exp(-x / (decay * dmul))
    a = 0.5 - 0.5 * np.cos(np.pi * np.clip(x / attack, 0, 1))
    return out * a

def reverb(sig, length=1.2, mix=0.25, decay=0.35, tone_hz=3000):
    ir = rng.standard_normal(int(SR * length)) * np.exp(-t(length) / decay)
    ir = lowpass(ir, tone_hz); ir /= np.sqrt(np.sum(ir ** 2))
    wet = np.convolve(sig, ir)[: len(sig) + len(ir)]
    dry = np.concatenate([sig, np.zeros(len(wet) - len(sig))])
    return dry * (1 - mix) + wet * mix

def mix_at(base, sig, at):
    i = int(SR * at); end = i + len(sig)
    if end > len(base): base = np.concatenate([base, np.zeros(end - len(base))])
    base[i:end] += sig
    return base

def finish(sig, peak, cutoff):
    sig = lowpass(sig, cutoff)
    sig = sig / np.max(np.abs(sig)) * peak
    fade = int(SR * 0.04); sig[-fade:] *= np.linspace(1, 0, fade)
    return sig

def write(name, sig):
    data = (np.clip(sig, -1, 1) * 32767).astype("<i2")
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data.tobytes())

PENTA = [62, 64, 66, 69, 71, 74, 76, 78, 81, 83]  # D major pentatonic from D4

def arpeggio(make, notes, gap, gain_drop=0.04):
    sig = np.zeros(1)
    for i, n in enumerate(notes):
        sig = mix_at(sig, make(note(n)) * (1 - gain_drop * i), i * gap)
    return sig

# ---------------------------------------------------------------- shared UI
d = 0.09
tick = tone(note(79), d, 0.004, 0.018, [(1, 1, 1)])
write("pickup", finish(tick, 0.22, 3000))
d = 0.2
x = t(d)
thud = np.sin(2 * np.pi * 120 * x * (1 - 0.25 * x / d)) * attack_env(d, 0.006, 0.05)
write("drop_back", finish(thud, 0.3, 1500))

# ---------------------------------------------------------------- Warm wood (marimba)
def marimba(f, d=1.0, decay=0.32):
    # Marimba bars ring at the fundamental with a quiet 4th partial (ratio ~3.9) that dies fast.
    return tone(f, d, 0.004, decay, [(1, 1.0, 1), (3.93, 0.12, 0.18), (9.2, 0.02, 0.08)])

d = 0.5
knock = lowpass(rng.standard_normal(len(t(d))), 700) * attack_env(d, 0.002, 0.01) * 1.2
place = marimba(note(55), d, 0.14) + marimba(note(62), d, 0.12) * 0.35 + knock
write("wood_place", finish(reverb(place, 0.5, 0.15, 0.15, 2000), 0.75, 2500))
write("wood_clear1", finish(reverb(arpeggio(lambda f: marimba(f, 1.0), PENTA[0:3], 0.07), 1.0, 0.25, 0.3, 2500), 0.8, 3000))
write("wood_clear2", finish(reverb(arpeggio(lambda f: marimba(f, 1.1), PENTA[0:5], 0.065), 1.0, 0.25, 0.3, 2500), 0.8, 3000))
write("wood_clear3", finish(reverb(arpeggio(lambda f: marimba(f, 1.2), PENTA[0:8], 0.06), 1.1, 0.28, 0.35, 2500), 0.8, 3000))
roll = arpeggio(lambda f: marimba(f, 1.2) * 0.8, PENTA + PENTA[::-1][1:6], 0.05, 0.01)
write("wood_board_clear", finish(reverb(roll, 1.4, 0.3, 0.45, 2500), 0.8, 3000))
melody = np.zeros(1)
for i, n in enumerate([62, 66, 69, 74, 73, 74]):
    melody = mix_at(melody, marimba(note(n), 1.4, 0.45), 0.18 * i)
for n in (50, 57, 62):  # soft low chord under the last note
    melody = mix_at(melody, marimba(note(n), 2.0, 0.7) * 0.5, 0.9)
write("wood_level_complete", finish(reverb(melody, 1.6, 0.3, 0.5, 2500), 0.8, 3000))

# ---------------------------------------------------------------- Soft chimes
def chime(f, d=1.6, decay=0.6):
    return tone(f, d, 0.008, decay, [(1, 1.0, 1), (2.0, 0.18, 0.5), (2.76, 0.10, 0.35), (5.4, 0.02, 0.2)])

d = 0.6
place = chime(note(69), d, 0.16) * 0.6 + tone(note(57), d, 0.006, 0.08, [(1, 0.8, 1)])
write("chime_place", finish(reverb(place, 0.6, 0.2, 0.2, 3000), 0.7, 3500))
write("chime_clear1", finish(reverb(arpeggio(chime, PENTA[2:5], 0.08), 1.4, 0.3, 0.45, 3500), 0.75, 4000))
write("chime_clear2", finish(reverb(arpeggio(chime, PENTA[2:7], 0.075), 1.4, 0.3, 0.45, 3500), 0.75, 4000))
write("chime_clear3", finish(reverb(arpeggio(chime, PENTA[2:10], 0.07), 1.5, 0.32, 0.5, 3500), 0.75, 4000))
cascade = np.zeros(1)
for i in range(14):
    n = PENTA[int(rng.integers(3, 10))]
    cascade = mix_at(cascade, chime(note(n), 1.8, 0.7) * rng.uniform(0.4, 0.8), i * 0.085 + rng.uniform(0, 0.03))
write("chime_board_clear", finish(reverb(cascade, 1.6, 0.35, 0.55, 3500), 0.75, 4000))
melody = np.zeros(1)
for i, n in enumerate([69, 74, 78, 81, 79, 81]):
    melody = mix_at(melody, chime(note(n), 1.8, 0.6) * 0.7, 0.2 * i)
melody = mix_at(melody, tone(note(50), 2.8, 0.15, 1.2, [(1, 0.6, 1), (2, 0.15, 0.6)]), 0)
write("chime_level_complete", finish(reverb(melody, 1.8, 0.32, 0.55, 3500), 0.75, 4000))

# ---------------------------------------------------------------- Singing bowls (soft pads)
def bowl(f, d=3.0, decay=1.2, attack=0.04):
    x = t(d)
    wobble = 1 + 0.15 * np.sin(2 * np.pi * 3.5 * x)
    return tone(f, d, attack, decay, [(1, 1.0, 1), (2.71, 0.22, 0.6), (5.1, 0.04, 0.3)]) * wobble

def pad(notes, d=2.2, attack=0.12, decay=0.9):
    sig = np.zeros(len(t(d)))
    for n in notes:
        for detune in (-0.12, 0.12):  # two slightly detuned sines per note make it warm
            sig += tone(note(n + detune), d, attack, decay, [(1, 1.0, 1), (2, 0.12, 0.5)])
    return sig / len(notes)

d = 0.55
x = t(d)
bloop = np.sin(2 * np.pi * 200 * x * (1 + 0.6 * np.exp(-x / 0.03))) * attack_env(d, 0.01, 0.09)
write("bowl_place", finish(reverb(bloop, 0.7, 0.25, 0.25, 1800) * 1.0, 0.75, 1800))
write("bowl_clear1", finish(reverb(pad([62, 69, 74]), 1.5, 0.35, 0.55, 2000), 0.75, 2200))
mid = mix_at(pad([62, 66, 69, 74], 2.4), bowl(note(74), 2.0, 0.8) * 0.4, 0.1)
write("bowl_clear2", finish(reverb(mid, 1.5, 0.35, 0.55, 2000), 0.75, 2200))
big = pad([50, 62, 66, 69, 76], 2.8, 0.1, 1.1)
big = mix_at(big, bowl(note(62), 2.6, 1.0) * 0.5, 0.05)
write("bowl_clear3", finish(reverb(big, 1.6, 0.38, 0.6, 2000), 0.75, 2200))
swell = np.zeros(1)
for i, n in enumerate([62, 66, 69, 74, 78]):
    swell = mix_at(swell, bowl(note(n), 2.8, 1.1, 0.06) * 0.6, i * 0.14)
write("bowl_board_clear", finish(reverb(swell, 1.8, 0.4, 0.65, 2000), 0.75, 2200))
lvl = bowl(note(50), 3.4, 1.4, 0.08) + pad([57, 62, 66], 3.4, 0.4, 1.3) * 0.8
lvl = mix_at(lvl, bowl(note(69), 2.6, 1.1) * 0.35, 0.6)
write("bowl_level_complete", finish(reverb(lvl, 1.8, 0.35, 0.6, 2000), 0.75, 2200))
