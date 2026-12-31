#!/usr/bin/env python3
"""Makes the voices and screams of Night Smilers: mods-src/NightSmilers/sound/*.mp3 and Scripts/lines.lua.

    python3 tools/smilers_voices.py
Needs flite (the free CMU speech voices), sox and ffmpeg. The words come from flite; everything that makes
them a character (pitch, pace, a whisper underneath, echo) and all the screams are made here.
"""
import pathlib, subprocess, tempfile, wave
import numpy as np
from scipy.signal import lfilter, butter, resample_poly

ROOT = pathlib.Path(__file__).resolve().parent.parent / "mods-src" / "NightSmilers"
OUT, RATE, rng = ROOT / "sound", 22050, np.random.default_rng(3)
TMP = pathlib.Path(tempfile.mkdtemp())

# who: flite voice, pitch in cents, pace, how much whisper, extra sox effects, lines
CAST = {
    "worker":  ("rms", -140, .90, .22, "", ["Do you have a light, friend?", "It is cold out here. So cold.", "Why do you keep the door closed?", "Come. There is work for you."]),
    "clerk":   ("awb", -50, .94, .16, "highpass 260", ["You forgot to sign something.", "I only need a minute of your time.", "Smile. It is required.", "We have been expecting you."]),
    "soldier": ("awb", -260, .94, .12, "overdrive 3 5 highpass 200", ["Halt. Show me your papers.", "You are out after curfew.", "Stand still. This will not take long.", "Your friends already gave up."]),
    "miner":   ("rms", -300, .87, .22, "reverb 30 40 80", ["I found something in the dark. Come and see.", "It is warm, down there, under the trees.", "Did you hear the digging?", "There is room for one more."]),
    "grandpa": ("awb", 110, .84, .28, "tremolo 6 30", ["Have you seen my teeth?", "I used to live in your bunker.", "Sit down with me. Just for a while.", "You look just like my son."]),
    "granny":  ("slt", -200, .84, .25, "tremolo 5.5 28", ["Come inside, dear. The soup is still warm.", "You are so thin. So thin.", "Let me look at your face.", "Who left you out here, all alone?"]),
    "nurse":   ("slt", -40, .88, .30, "", ["You look sick. Let me help you.", "Hold still. This will only hurt once.", "It is time for your medicine.", "Breathe in. Good. Do not breathe out."]),
    "knitter": ("slt", 130, .92, .22, "", ["I made you a sweater. Come and try it on.", "Do not run. I just want to talk.", "I know a tree. Come with me.", "You have such a pretty smile."]),
}

def read(path):
    with wave.open(str(path)) as w: rate, data = w.getframerate(), np.frombuffer(w.readframes(w.getnframes()), np.int16) / 32768
    return resample_poly(data, RATE, rate) if rate != RATE else data
def write(path, data):
    with wave.open(str(path), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes((np.clip(data, -1, 1) * 32767).astype(np.int16).tobytes())
def sox(source, target, *effects): subprocess.run(["sox", str(source), str(target), *" ".join(effects).split()], check=True, stderr=subprocess.DEVNULL)

def whisper(x, order=26, frame=512, hop=128):
    """The same words without a voice: keeps the shape of the sound (linear prediction) and drives it with breath."""
    out, win = np.zeros(len(x) + frame), np.hanning(frame)
    for start in range(0, len(x) - frame, hop):
        piece = x[start:start + frame] * win
        r = np.correlate(piece, piece, "full")[frame - 1:frame + order]
        if r[0] < 1e-6: continue
        r[0] *= 1.001
        R = np.array([[r[abs(i - j)] for j in range(order)] for i in range(order)])
        a = np.linalg.solve(R + np.eye(order) * 1e-9, r[1:order + 1])
        gain = np.sqrt(max(r[0] - a @ r[1:order + 1], 0) / frame)
        out[start:start + frame] += lfilter([gain], np.concatenate([[1], -a]), rng.standard_normal(frame)) * win * .7
    return out[:len(x)]
def level(x, target=.13):
    x = x - x.mean(); loud = np.sqrt(np.mean(x[np.abs(x) > .02 * np.abs(x).max()] ** 2) + 1e-12)
    return np.tanh(x * target / loud * 1.1) * .95
def trim(x):
    on = np.where(np.abs(x) > .01 * np.abs(x).max())[0]
    return x[max(0, on[0] - 400):on[-1] + 2500] if len(on) else x
def fade(x, seconds=.05):
    n = int(RATE * seconds); x[:200] *= np.linspace(0, 1, 200); x[-n:] *= np.linspace(1, 0, n); return x
def save(name, x):
    write(TMP / "o.wav", fade(level(trim(x))))
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(TMP / "o.wav"), "-ac", "1", "-b:a", "56k", "-map_metadata", "-1", "-fflags", "+bitexact", str(OUT / f"{name}.mp3")], check=True)
    return len(x) / RATE

def speak(voice, pitch, pace, breath, extra, text):
    subprocess.run(["flite", "-voice", voice, "-t", text, "-o", str(TMP / "a.wav")], check=True)
    sox(TMP / "a.wav", TMP / "b.wav", f"pad 0.05 0.5 pitch {pitch} tempo -s {pace}")
    clean = read(TMP / "b.wav")
    sox(TMP / "a.wav", TMP / "c.wav", f"pad 0.05 0.5 pitch {pitch - 1100} tempo -s {pace}")
    deep = read(TMP / "c.wav"); n = min(len(clean), len(deep))
    air = whisper(clean[:n]); air *= np.abs(clean).max() / (np.abs(air).max() + 1e-9)
    late = np.concatenate([np.zeros(int(.045 * RATE)), air])[:n]
    x = clean[:n] * (1 - breath * .5) + late * breath * .9 + deep[:n] * .09
    write(TMP / "d.wav", x / (np.abs(x).max() + 1e-9) * .6)
    sox(TMP / "d.wav", TMP / "e.wav", "highpass 110", extra, "reverb 16 60 45 lowpass 7500")
    return read(TMP / "e.wav")

def formants(x, peaks):
    y = 0
    for f, width, gain in peaks:
        r = np.exp(-np.pi * width / RATE); y = y + gain * lfilter([1 - r], [1, -2 * r * np.cos(2 * np.pi * f / RATE), r * r], x)
    return y
def throat(pitch, rough):   # pitch: Hz per sample
    phase = np.cumsum(pitch * (1 + rough * .06 * np.repeat(rng.standard_normal(len(pitch) // 90 + 1), 90)[:len(pitch)])) / RATE
    saw = 2 * (phase % 1) - 1
    return saw * (1 + rough * .8 * np.sign(np.sin(np.pi * phase))) + rng.standard_normal(len(pitch)) * .35 * rough
def scream(seconds, top, seed):
    t = np.arange(int(seconds * RATE)) / RATE; u = t / seconds
    pitch = top * (.45 + .75 * np.clip(u / .16, 0, 1) - .42 * u ** 2) * (1 + .05 * np.sin(2 * np.pi * (7 + seed) * t))
    x = formants(throat(pitch, 1.2), ((950, 130, 1), (1650, 160, .9), (2900, 260, .7), (4100, 400, .4))) + .5 * formants(throat(pitch * .497, 1.6), ((520, 140, 1), (1250, 200, .7)))
    return np.tanh(x / np.abs(x).max() * 5) * np.clip(u / .03, 0, 1) * np.clip((1 - u) / .35, 0, 1)
def growl(seconds, base, seed):
    t = np.arange(int(seconds * RATE)) / RATE; u = t / seconds
    x = formants(throat(base * (1 + .25 * np.sin(np.pi * u)), 2.2), ((260, 90, 1), (620, 130, .8), (1350, 220, .5)))
    x *= .45 + .55 * (np.sin(2 * np.pi * (21 + 4 * seed) * t + 3 * np.sin(2 * np.pi * 3 * t)) > -.2)
    return np.tanh(x / np.abs(x).max() * 3) * np.sin(np.pi * np.clip(u, 0, 1)) ** .6
def echo(x, amount="reverb 45 50 85"):
    write(TMP / "f.wav", x / np.abs(x).max() * .6); sox(TMP / "f.wav", TMP / "g.wav", "pad 0 0.6", amount); return read(TMP / "g.wav")

OUT.mkdir(parents=True, exist_ok=True)
for old in OUT.glob("*.mp3"): old.unlink()
out = ["-- Made by tools/smilers_voices.py: what they say, by face, with how long each one takes in seconds.", "return {"]
for who, (voice, pitch, pace, breath, extra, lines) in CAST.items():
    out.append(f"  {who} = {{")
    for i, text in enumerate(lines, 1): out.append(f'    {{ "{text}", {save(f"{who}{i}", speak(voice, pitch, pace, breath, extra, text)):.1f} }},')
    out.append("  },")
noises = {"scream1": echo(scream(1.7, 760, 1)), "scream2": echo(scream(2.0, 610, 3)), "growl1": echo(growl(1.5, 62, 1), "reverb 25"), "growl2": echo(growl(2.0, 51, 2), "reverb 25"),
          "death": echo(np.concatenate([scream(.8, 520, 2), growl(1.4, 70, 1) * .8]))}
out.append("  noises = { " + ", ".join(f"{name} = {save(name, x):.1f}" for name, x in noises.items()) + " },")
(ROOT / "Scripts" / "lines.lua").write_text("\n".join(out + ["}", ""]))
print(len(list(OUT.glob("*.mp3"))), "sounds,", sum(f.stat().st_size for f in OUT.glob("*.mp3")) // 1024, "KB")
