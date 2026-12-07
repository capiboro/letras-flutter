"""Genera los sonidos del juego como WAV, con la misma receta que el juego HTML
(que los sintetizaba en el navegador con Web Audio).

Uso:  python tool/make_sounds.py   (desde la carpeta del proyecto)
"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "assets" / "sounds"


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def mix(buf, part, start):
    i0 = int(start * RATE)
    if len(buf) < i0 + len(part):
        buf.extend([0.0] * (i0 + len(part) - len(buf)))
    for i, v in enumerate(part):
        buf[i0 + i] += v


def biquad(samples, kind, freq, q=0.707):
    """Filtro biquad (mismas fórmulas que Web Audio BiquadFilterNode)."""
    w0 = 2 * math.pi * freq / RATE
    alpha = math.sin(w0) / (2 * q)
    cos = math.cos(w0)
    if kind == "bandpass":
        b0, b1, b2 = alpha, 0.0, -alpha
    else:  # lowpass
        b0 = b2 = (1 - cos) / 2
        b1 = 1 - cos
    a0, a1, a2 = 1 + alpha, -2 * cos, 1 - alpha
    out, x1, x2, y1, y2 = [], 0.0, 0.0, 0.0, 0.0
    for x in samples:
        y = (b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
        out.append(y)
        x2, x1, y2, y1 = x1, x, y1, y
    return out


def exp_ramp(v0, v1, t, dur):
    """Rampa exponencial de v0 a v1 en dur segundos (como exponentialRampToValueAtTime)."""
    return v0 * (v1 / v0) ** min(1.0, t / dur)


def tick(urgent):
    n = int(RATE * 0.04)
    noise = [(random.uniform(-1, 1)) * (1 - i / n) ** 3 for i in range(n)]
    f = biquad(noise, "bandpass", 3200 if urgent else 2400, q=4)
    g0 = 0.9 if urgent else 0.6
    return [v * exp_ramp(g0, 0.001, i / RATE, 0.04) for i, v in enumerate(f)]


def flip():
    n = int(RATE * 0.06)
    noise = [random.uniform(-1, 1) * (1 - i / n) ** 1.5 * 0.45 for i in range(n)]
    f = biquad(noise, "lowpass", 1800)
    return [v * exp_ramp(0.45, 0.001, i / RATE, 0.08) for i, v in enumerate(f)]


def ok():
    buf = silence(0.7)
    for freq, delay in [(523, 0), (659, 0.08), (784, 0.16), (1047, 0.26)]:
        part = []
        for i in range(int(RATE * 0.4)):
            t = i / RATE
            gain = 0.3 * t / 0.02 if t < 0.02 else exp_ramp(0.3, 0.001, t - 0.02, 0.33)
            part.append(math.sin(2 * math.pi * freq * t) * gain)
        mix(buf, part, delay)
    return buf


def saw(phase):
    return 2 * (phase - math.floor(phase + 0.5))


def fail():
    buf = silence(0.5)
    for f0, delay, f1 in [(220, 0, 180), (180, 0.1, 140), (140, 0.22, 100)]:
        part, phase = [], 0.0
        for i in range(int(RATE * 0.25)):
            t = i / RATE
            freq = f0 + (f1 - f0) * min(1.0, t / 0.18)
            phase += freq / RATE
            part.append(saw(phase) * exp_ramp(0.28, 0.001, t, 0.22))
        mix(buf, part, delay)
    return buf


def buzzer():
    part, phase = [], 0.0
    for i in range(int(RATE * 0.3)):
        t = i / RATE
        freq = exp_ramp(440, 880, t, 0.08)
        phase += freq / RATE
        square = 1.0 if (phase % 1) < 0.5 else -1.0
        gain = 0.4 * t / 0.01 if t < 0.01 else exp_ramp(0.4, 0.001, t - 0.01, 0.24)
        part.append(square * gain)
    return part


def save(name, samples):
    peak = max(1.0, max(abs(s) for s in samples))
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / peak * 32000)) for s in samples))


if __name__ == "__main__":
    random.seed(7)  # siempre los mismos archivos
    OUT.mkdir(parents=True, exist_ok=True)
    for name, samples in {
        "tick": tick(False),
        "tick_urgent": tick(True),
        "flip": flip(),
        "ok": ok(),
        "fail": fail(),
        "buzzer": buzzer(),
    }.items():
        save(name, samples)
        print(f"{name}.wav  {len(samples) / RATE:.2f} s")
