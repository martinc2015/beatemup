"""Render Sombra del Eclipse's original music and sound effects into Godot's audio assets."""

import argparse
from dataclasses import dataclass
from functools import cache
import json
from pathlib import Path
import subprocess
import wave

from imageio_ffmpeg import get_ffmpeg_exe
import numpy as np


RATE = 32000
TAU = 2 * np.pi
AUDIO = Path(__file__).resolve().parents[1] / "ninja" / "assets" / "audio"
CONTACTS = {"hit": 0.17, "hit_heavy": 0.24, "down": 0.29}


@dataclass(frozen=True)
class Cue:
    bpm: int
    root: int
    scale: tuple[int, ...]
    chords: tuple[int, ...]
    motif: tuple[int, ...]
    energy: float
    lead: str = "flute"


HIRAJOSHI = (0, 2, 3, 7, 8)
IN = (0, 1, 5, 7, 8)
YO = (0, 2, 5, 7, 9)
CUES = {
    "menu": Cue(86, 52, HIRAJOSHI, (0, 3, 4, 0), (0, 1, 3, 2, 1, 0, -1, 0), 0.35),
    "stage0": Cue(112, 50, YO, (0, 2, -1, 3), (0, 2, 4, 5, 4, 2, 0, 1), 0.67),          # puerto: abierto, aventurero
    "stage1": Cue(96, 48, IN, (0, 2, -1, 0), (3, 4, 3, 1, 0, 2, 1, 0), 0.46),           # bosque: tenso, ritual
    "stage2": Cue(128, 53, HIRAJOSHI, (0, -1, 2, 3), (3, 5, 4, 1, 3, 2, 1, 0), 0.84, "shamisen"), # tormenta: urgente
    "stage3": Cue(108, 47, IN, (0, 3, 1, -1), (0, 1, 3, 5, 6, 4, 1, 0), 0.74),           # santuario: místico
    "boss0": Cue(128, 48, HIRAJOSHI, (0, -1, 0, 3), (0, 0, 2, 1, 3, 2, 1, 0), 0.92, "shamisen"), # Bronce: marcial
    "boss1": Cue(120, 45, IN, (0, 1, -1, 3), (0, 1, 0, 3, 2, 1, 4, 5), 0.84),           # Sombra: acecho
    "boss2": Cue(138, 51, HIRAJOSHI, (0, -1, 3, 2), (0, 2, 0, 4, 5, 3, 2, 1), 0.96, "shamisen"), # Mujin: frenético
    "boss3": Cue(142, 46, IN, (0, 3, 1, -1), (0, 3, 1, 0, 5, 6, 4, 1), 1.0),             # Regente: final
    "over": Cue(76, 48, IN, (0, 1, -1, 0), (4, 3, 1, 0, 2, 1, 0, -1), 0.05),
    "win": Cue(100, 55, YO, (0, 2, 3, 0), (0, 2, 3, 5, 4, 3, 2, 0), 0.53),
}


def frames(seconds):
    return np.arange(round(seconds * RATE), dtype=np.float64) / RATE


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def note_at(cue, degree):
    octave, index = divmod(degree, len(cue.scale))
    return cue.root + octave * 12 + cue.scale[index]


def band_noise(t, low, high, seed):
    rng = np.random.default_rng(seed)
    frequencies = np.fft.rfftfreq(t.size, 1 / RATE)
    spectrum = np.fft.rfft(rng.standard_normal(t.size))
    band = (frequencies / (frequencies + low)) ** 3 / (1 + (frequencies / high) ** 4)
    sound = np.fft.irfft(spectrum * band, t.size)
    return sound / max(np.std(sound), 1e-6)


def bend(t, start, end, speed):
    return TAU * (end * t + (start - end) * (1 - np.exp(-speed * t)) / speed)


@cache
def instrument(kind, note, seconds):
    t = frames(seconds)
    frequency = hz(note)
    attack = 1 - np.exp(-t / 0.004)
    release = np.clip((seconds - t) / 0.055, 0, 1)
    if kind == "flute":
        breath = band_noise(t, 580, 4200, note + 400)
        drift = (0.09 + 0.30 * np.clip(t - 0.11, 0, 1)) * np.sin(TAU * 4.8 * t)
        phase = bend(t, frequency * 0.955, frequency, 28) + drift
        tone = np.sin(phase) + 0.27 * np.sin(2 * phase) + 0.11 * np.sin(3 * phase)
        air = breath * (0.027 + 0.075 * np.exp(-t * 12))
        return (tone * 0.61 + air) * (1 - np.exp(-t / 0.046)) * release * (1 - 0.23 * t / seconds)
    if kind in ("taiko", "rim"):
        return drum(t, frequency, kind == "rim", note)
    bright = kind == "shamisen"
    string = np.zeros(t.size)
    for harmonic in range(1, 12):
        strength = np.sin(harmonic * (0.42 if bright else 0.55)) / harmonic ** 1.05
        partial = frequency * harmonic * (1 + 0.00011 * harmonic ** 2)
        decay = (3.8 if bright else 1.65) + 1.35 * harmonic
        string += strength * np.sin(bend(t, partial * 1.008, partial, 42)) * np.exp(-decay * t)
    pick = band_noise(t, 940, 6100, note + (19 if bright else 0)) * np.exp(-t * 94)
    body = (0.18 if bright else 0.27) * np.sin(TAU * frequency * t) * np.exp(-t * 2.4)
    return (string * (1.16 if bright else 1.07) + body + pick * 0.12) * attack * release


def drum(t, frequency, rim, seed):
    factor = 1.8 if rim else 1
    low = np.sin(bend(t, frequency * 2.05, frequency, 35)) * np.exp(-t * 7.5 * factor)
    skin = np.sin(bend(t, frequency * 4.9, frequency * 2.67, 53)) * np.exp(-t * 18 * factor)
    strike = band_noise(t, 570 if rim else 230, 4500, seed) * np.exp(-t * 58)
    return (0.62 * low + 0.29 * skin + 0.28 * strike) * (1 - np.exp(-t * 620))


def add(mix, sound, seconds, gain, pan=0):
    start = round(seconds * RATE) % len(mix)
    stereo = np.array([np.sqrt((1 - pan) / 2), np.sqrt((1 + pan) / 2)]) * gain
    first = min(sound.size, len(mix) - start)
    mix[start:start + first] += sound[:first, None] * stereo
    mix[:sound.size - first] += sound[first:, None] * stereo


def score(name, cue):
    beat = 60 / cue.bpm
    bars = 64
    mix = np.zeros((round(bars * 4 * beat * RATE), 2), dtype=np.float32)
    rng = np.random.default_rng(sum(map(ord, name)))

    def play(kind, degree, position, length, gain, pan, octave=0):
        note = note_at(cue, degree) + octave
        duration = round(length * beat, 3)
        accent = rng.uniform(0.88, 1.12)
        add(mix, instrument(kind, note, duration), position * beat, gain * accent, pan)

    contours = (0, 2, 1, -1, 2, -1, 1, 0)
    for bar in range(bars):
        section, local = divmod(bar, 8)
        beat0 = bar * 4
        root = cue.chords[(local // 2 + (section // 2 if section not in (0, 7) else 0)) % 4]
        intensity = cue.energy * (0.58, 0.85, 0.74, 0.45, 0.94, 0.67, 1, 0.71)[section]
        turnaround = local in (3, 7)
        # Low drone / bass pulse (differentiates mood per track)
        if local % 2 == 0:
            play("taiko", root, beat0, 2.6, 0.10 + 0.06*intensity, 0.0, -36)
        if section in (2,4,6) and local % 2 == 1:
            play("koto", root, beat0 + 0.0, 0.9, 0.12, -0.1, -12)
        if local % 2 == 0 or section in (1, 4, 6):
            play("koto", root, beat0, 2.8, 0.36, -0.29, -12)
        pattern = (0.5, 1.5, 2.75, 3.5) if section in (1, 2, 4, 6) else (0.75, 2.5)
        for step, offset in enumerate(pattern):
            degree = root + (3, 5, 2, 4)[(step + local) % 4]
            play("koto", degree, beat0 + offset, 1.55, 0.39 if step == 0 else 0.31, -0.36, 12)
        # Counter-arpeggio for richer harmony
        if section in (1,2,4,5,6):
            arp = (0.0, 1.0, 2.0, 3.0) if cue.energy > 0.7 else (0.0, 2.0)
            for ai, offset in enumerate(arp):
                deg = root + (0,2,4,5)[(ai + local) % 4]
                play("flute" if ai % 2 else "koto", deg, beat0 + offset + 0.25, 0.35, 0.10 + 0.03*intensity, 0.32, 0)
        if cue.energy > 0.45 and section in (1, 2, 4, 6):
            for offset in (1.25, 2.25, 3.25):
                play("shamisen", root + (2 if offset == 2.25 else 0), beat0 + offset, 0.42, 0.18, 0.35)
        if local not in (3, 7) or section in (4, 6):
            motif = (local * 2 + (2 if section in (3, 5) else 0)) % len(cue.motif)
            transpose = contours[section] if section != 7 else 0
            phrase = ((0.0, 0.40), (0.52, 0.42), (1.1, 0.62), (2.12, 0.94)) if cue.lead == "shamisen" else (
                (0.14, 1.05), (1.24, 0.35), (1.68, 0.58), (2.52, 0.91))
            lead = cue.lead if section not in (3, 5) else "flute"
            for index, (offset, length) in enumerate(phrase):
                degree = cue.motif[(motif + index) % len(cue.motif)] + transpose
                play(lead, degree, beat0 + offset, length, 0.50 if lead == "flute" else 0.45, 0.19, 12)
            # Answer phrase (call/response) for boss/high energy
            if cue.energy > 0.75 and section in (2,4,6) and local % 2 == 1:
                for index, (offset, length) in enumerate(((0.5,0.25),(1.0,0.25),(1.5,0.5))):
                    degree = cue.motif[(motif + 3 - index) % len(cue.motif)] + transpose
                    play("shamisen", degree, beat0 + offset, length, 0.22, -0.18, 12)
        elif local == 7:
            play("flute", 0 if section == 7 else 2, beat0 + 0.3, 2.18, 0.48, 0.18, 12)
        if intensity > 0.13:
            hits = [0.0, 2.5] if intensity > 0.43 else [0.0]
            if turnaround and intensity > 0.45:
                hits += [3.0, 3.5]
            # extra fill at end of sections
            if local == 7 and section in (1,3,5):
                hits += [3.75]
            for hit in hits:
                play("taiko", 0, beat0 + hit, 1.35, (0.65 if hit == 0 else 0.40) * intensity, -0.07, -24)
            if intensity > 0.39:
                for hit in (1.0, 2.0, 3.25):
                    play("rim", 3, beat0 + hit, 0.52, 0.21 * intensity, 0.35, -12)
            # fast percussion on boss climaxes
            if cue.energy > 0.8 and section in (4,6) and local >= 6:
                for hit in (0.5,1.5,2.5,3.5):
                    play("rim", 5, beat0 + hit, 0.18, 0.10*intensity, 0.25, -12)
    room = np.roll(mix[:, ::-1], round(0.037 * RATE), axis=0) * 0.13
    room += np.roll(mix, round(0.071 * RATE), axis=0) * 0.10
    room += np.roll(mix[:, ::-1], round(0.132 * RATE), axis=0) * 0.07
    mix += room
    mix *= min(0.154 / np.sqrt(np.mean(mix ** 2)), 0.94 / np.max(np.abs(mix)))
    return np.tanh(mix * 1.14).astype(np.float32)


def whoosh(t, seed, center, direction=1):
    peak = 0.04 + (0.08 if direction < 0 else 0)
    envelope = np.exp(-((t - peak) / (0.021 + center / 90000)) ** 2)
    air = band_noise(t, center * 0.36, center * 2.1, seed)
    return air * envelope * 0.57


def metal(t, base, decay):
    return sum(np.sin(TAU * base * ratio * t) * np.exp(-decay * ratio ** 0.44 * t) / ratio
               for ratio in (1, 1.43, 2.18, 3.57, 5.31))


def impact(t, frequency, seed, crunch=0.4):
    thump = np.sin(bend(t, frequency * 2.4, frequency, 55)) * np.exp(-t * 23)
    snap = band_noise(t, 420, 3300, seed) * np.exp(-t * 63)
    return 0.79 * thump + crunch * snap


def sword_contact(t, seed, weight):
    # A short crack carries the contact over music. The body decays before the next cut.
    snap = band_noise(t, 780, 4500, seed) * np.exp(-t * 152)
    crunch = band_noise(t, 250, 2400, seed + 1) * np.exp(-t * (50 - 10 * weight))
    low = np.sin(bend(t, 172 - 31 * weight, 102 - 30 * weight, 62))
    body = low * np.exp(-t * (29 - 9 * weight))
    thump = np.sin(bend(t, 96 - 18 * weight, 58 - 10 * weight, 48)) * np.exp(-t * (22 - 6 * weight))
    wood = np.sin(TAU * (305 - 45 * weight) * t) * np.exp(-t * 39)
    blade = metal(t, 1750 - 210 * weight, 86)
    return 0.58 * snap + 0.47 * crunch + (0.77 + 0.28 * weight) * body + 0.28 * thump + 0.22 * wood + 0.16 * blade


def chime(t, notes, separation):
    result = np.zeros_like(t)
    for index, note in enumerate(notes):
        start = round(index * separation * RATE)
        if start < t.size:
            part = t[:t.size - start]
            result[start:] += metal(part, hz(note), 8.0) * (1 - np.exp(-part * 410)) / (1 + 0.25 * index)
    return result


def effect(name, seconds, seed):
    t = frames(seconds)
    cut = band_noise(t, 660, 6800, seed)
    match name:
        case "evade":
            sound = whoosh(t, seed, 2400, -1) * 0.48 + chime(t, (83, 88), 0.043) * 0.64
        case "streak":
            sound = impact(t, 136, seed, 0.18) + metal(t, 1244, 22) * 0.35
        case _ if name.startswith("seal_"):
            cue = CUES["boss" + name[-1]]
            degrees = (0, 2, 3, 5) if int(name[-1]) % 2 == 0 else (5, 3, 4, 0)
            notes = [note_at(cue, degree) + 12 for degree in degrees]
            sound = chime(t, notes, 15 / cue.bpm) + impact(t, hz(cue.root - 12), seed, 0.19)
        case "swing":
            sound = whoosh(t, seed, 1620) * 1.05 + metal(t, 1530, 51) * 0.18 + band_noise(t, 1200, 5200, seed+3) * np.exp(-t*70) * 0.12
        case "hit":
            sound = sword_contact(t, seed, 0.0)
        case "hit_heavy":
            sound = sword_contact(t, seed, 0.72)
        case "hurt":
            sound = impact(t, 69, seed, 0.48) + np.sin(bend(t, 280, 125, 25)) * np.exp(-t * 18) * 0.25
        case "clang":
            sound = metal(t, 1210, 12) * 0.64 + cut * np.exp(-t * 130) * 0.33
        case "guard":
            sound = impact(t, 148, seed, 0.44) * 0.64 + metal(t, 760, 26) * 0.48
        case "shuriken":
            flutter = (0.58 + 0.42 * np.cos(bend(t, 54, 24, 13))) * np.exp(-t * 11)
            sound = cut * flutter * 0.42 + metal(t, 2600, 36) * 0.55 + np.sin(bend(t, 900, 1400, 30)) * np.exp(-t*22) * 0.08
        case "shot":
            sound = whoosh(t, seed, 1890) * 0.70 + impact(t, 207, seed + 1, 0.30) * 0.46
        case "jump":
            sound = whoosh(t, seed, 780) * 0.44 + impact(t, 127, seed + 1, 0.23) * 0.65
        case "dodge":
            sound = whoosh(t, seed, 1050, -1) + metal(t, 970, 39) * 0.09
        case "dive":
            sound = whoosh(t, seed, 1040, -1) + np.sin(bend(t, 570, 125, 15)) * np.exp(-t * 13) * 0.26
        case "down":
            sound = sword_contact(t, seed, 1.0)
        case "special":
            sound = whoosh(t, seed, 1820, -1) + impact(t, 54, seed + 1, 0.48)
            sound += 0.42 * chime(t, (57, 62, 69), 0.060)
        case "warning":
            stab = np.sin(bend(t, 520, 980, 28)) * np.exp(-t * 18)
            ring = metal(t, 1320, 55) * 0.18
            sound = stab * 0.62 + chime(t, (65, 61), 0.10) * 0.30 + ring
        case "trap":
            sound = impact(t, 84, seed, 0.42) + 0.38 * cut * np.exp(-t * 6)
        case "boss":
            growl = np.sin(bend(t, 74, 42, 18)) * np.exp(-t * 6.5)
            sound = drum(t, 58, False, seed) + 0.41 * chime(t, (49, 48), 0.18) + 0.22 * growl
        case "menu":
            sound = impact(t, 170, seed, 0.18) * 0.40 + chime(t, (69, 76), 0.04) * 0.28
        case "pickup":
            sound = chime(t, (69, 74, 76, 81), 0.055) + whoosh(t, seed, 900) * 0.08
        case "clear":
            sound = chime(t, (62, 69, 74, 78, 81), 0.096) * 0.76 + np.sin(bend(t,220,440,10))*np.exp(-t*4)*0.08
        case _:
            index = int(name[-1]) if name.startswith("foot_") else 0
            sole = impact(t, (100, 82, 128, 73)[index], seed, 0.31)
            grit = cut * (0.48 + 0.52 * np.sin(TAU * (28 + index * 7) * t) ** 2) * np.exp(-t * 30)
            sound = 0.65 * sole + (0.35, 0.50, 0.20, 0.13)[index] * grit
    envelope = np.clip(t / 0.002, 0, 1) * np.clip((seconds - t) / 0.035, 0, 1)
    sound *= envelope
    peak = 0.46 if name in ("menu", "step", "jump") or name.startswith("foot_") else 0.86
    return (sound * peak / np.max(np.abs(sound))).astype(np.float32)


def pcm(sound):
    return np.int16(np.clip(sound, -1, 1) * 32767)


def write_ogg(path, sound):
    subprocess.run(
        [get_ffmpeg_exe(), "-hide_banner", "-loglevel", "error", "-y",
         "-f", "s16le", "-ar", str(RATE), "-ac", "2", "-i", "pipe:0",
         "-c:a", "libvorbis", "-q:a", "6", str(path)],
        input=pcm(sound).tobytes(), check=True,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )


def main(output):
    output.mkdir(parents=True, exist_ok=True)
    manifest = {}
    for name, cue in CUES.items():
        music = score(name, cue)
        path = output / f"{name}.ogg"
        write_ogg(path, music)
        manifest[name] = {
            "seconds": round(len(music) / RATE, 3), "bpm": cue.bpm,
            "peak": round(float(np.max(np.abs(music))), 5),
            "rms": round(float(np.sqrt(np.mean(music ** 2))), 5),
        }
        instrument.cache_clear()
        print(name, manifest[name], flush=True)
    (output / "score.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    write_effects(output, {
        "swing": 0.19, "hit": 0.21, "hurt": 0.26, "clang": 0.39, "guard": 0.24,
        "shuriken": 0.27, "shot": 0.19, "jump": 0.23, "dodge": 0.26, "dive": 0.30,
        "down": 0.32, "special": 0.75, "warning": 0.40, "trap": 0.51, "boss": 0.72,
        "menu": 0.13, "pickup": 0.38, "clear": 0.74, "step": 0.14,
        "foot_0": 0.16, "foot_1": 0.18, "foot_2": 0.16, "foot_3": 0.18,
    }, skip_contacts=True)
    write_contacts(output)
    write_accents(output)


def write_accents(output):
    effects = {"evade": 0.32, "streak": 0.22, **{f"seal_{i}": 0.78 for i in range(4)}}
    write_effects(output, effects, seed_offset=177)


def write_contacts(output):
    write_effects(output, CONTACTS, seed_offset=110)


def write_effects(output, effects, *, seed_offset=55, skip_contacts=False):
    for index, (name, seconds) in enumerate(effects.items()):
        if skip_contacts and name in CONTACTS:
            continue
        with wave.open(str(output / f"{name}.wav"), "wb") as destination:
            destination.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
            destination.writeframes(pcm(effect(name, seconds, seed_offset + index)).tobytes())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=AUDIO)
    parser.add_argument("--accents-only", action="store_true")
    parser.add_argument("--contacts-only", action="store_true", help="Render only confirmed-hit effects.")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    if args.accents_only:
        write_accents(args.output)
    elif args.contacts_only:
        write_contacts(args.output)
    else:
        main(args.output)
