"""LastColony V5 · original stereo instruments for the adaptive score.
Run with Python and NumPy. No samples, soundfonts or network services.
Musical phrasing, orchestration and transitions live in audio_score.gd.
"""
from pathlib import Path
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[1] / "audio"
RATE = 22050
TAU = np.pi * 2
rng = np.random.default_rng(639381)
bank = {}


def noise(t, low, high):
    bins = np.fft.rfftfreq(len(t), 1 / RATE)
    profile = np.minimum(1, (bins / max(.01, low))**3) / np.sqrt(1 + (bins/high)**8)
    y = np.fft.irfft(np.fft.rfft(rng.standard_normal(len(t))) * profile, len(t))
    return y / np.std(y)


def fade(t, attack, hold, release):
    return np.sin(np.minimum(1, t / attack) * np.pi/2)**2 * np.cos(
        np.clip((t-hold)/release, 0, 1) * np.pi/2)**2


def space():
    # Short wooden reflections and a gently diffusing, darker tail.
    t = np.arange(int(RATE * 1.93)) / RATE
    ir = []
    for side in (-1, 1):
        y = noise(t, 137, 3200) * .0078 * fade(t, .105, 1.4, .49) * np.exp(-3.2*t)
        for onset, gain in [(.014, .163), (.029, -.093), (.044, .108), (.071, .071), (.113, -.042)]:
            y[int(RATE*(onset+side*rng.uniform(-.003, .003)))] += gain
        ir.append(y)
    return ir


room = space()


def store(key, mono, pan, wet=.8):
    n = len(mono)
    size = 1 << (n+len(room[0])).bit_length()
    spec = np.fft.rfft(mono, size)
    stereo = []
    for k in range(2):
        dry = mono * (1+(1 if k else -1)*pan)
        tail = np.fft.irfft(spec * np.fft.rfft(room[k], size), size)[:n]
        stereo.append(dry + wet*tail)
    y = np.stack(stereo, axis=1)
    y[:24] *= np.linspace(0, 1, 24)[:, None]
    y[-1024:] *= np.linspace(1, 0, 1024)[:, None]
    y = np.tanh(.94 * y / np.max(np.abs(y)))
    bank[key] = np.round(y*32767).astype('<i2').tobytes()


def keys(midi, guitar):
    t = np.arange(round(RATE * (4.72 if guitar else 5.84))) / RATE
    f = 440 * 2**((midi-69)/12)
    y = np.zeros_like(t)
    for k in range(1, min(23, int(9100/f))):
        # Slightly stretched partials, double strings and a soft hammer.
        stretch = .000031 if guitar else .000116
        freq = k*f*np.sqrt(1 + k*k*stretch)
        phase = freq*TAU*(t+.0001*(1-np.exp(-21*t))) + rng.uniform(-.7, .7)
        if guitar:
            osc = np.sin(phase)
            amp = np.sin(np.pi*.19*k) * np.sin(.79*k) / k**1.33
            decay = .93 / (1 + .26*(k-1))
        else:
            osc = .56*np.sin(phase) + .44*np.sin(phase*1.00096)
            amp = np.abs(np.cos(k*1.05)) / k**1.34
            decay = 1.46 / (1 + .27*(k-1))
        y += amp*osc*np.exp(-t/decay)
    y *= fade(t,.003 if guitar else .008, 2.45 if guitar else 3.64,.58)
    if guitar:
        y += .046*noise(t,1230,3360)*np.exp(-125*t) + .019*noise(t,310,1490)*np.exp(-48*t)
    else:
        y += .038*noise(t,113,1290)*np.exp(-80*t) + .009*noise(t,46,216)*np.exp(-38*t)
    store(("nylon_" if guitar else "felt_")+str(midi), y, .21 if guitar else -.14)


def bow(midi, tremolo=False):
    t = np.arange(round(RATE*7.61)) / RATE
    f = 440 * 2**((midi-69)/12)
    y = np.zeros_like(t)
    for chair in range(3):
        curve = 1 + .00097*(chair-1)+.00093*noise(t, .1, 1.74)
        curve += .0014 * np.sin(TAU*(t*(4.71+.121*chair)+.036*np.sin(3*t))+chair) * np.minimum(1,t)
        phase = np.cumsum(curve)*(f*TAU/RATE)
        player = np.zeros_like(t)
        for k in range(1, min(36, int(8450/f))):
            fc = k*f
            amp = (.48 + .68*np.exp(-((fc-429)/211)**2) + .46*np.exp(-((fc-1250)/391)**2))
            amp *= .2+abs(np.sin(.267*k))
            player += amp/k**1.08 * np.sin(phase*k + rng.uniform(-1.6,1.6))
        y += player*(.88+.09*noise(t,.01,1.85))
    y += .023*noise(t,1220,5310)+.017*noise(t,362,980)
    if tremolo:
        y *= .69+.22*np.sin(TAU*5.31*t+.42*np.sin(7*t))+.09*noise(t,1.1,7.44)
    y *= fade(t, .36 if tremolo else .93,3.54,2.1) * (.93+.11*np.sin(t*2.7))
    store(("trem_" if tremolo else "bow_")+str(midi),y,-.075 if midi<51 else .13,1.17)


def glass(midi):
    t = np.arange(round(RATE*5.17))/RATE
    freq = 440 * 2**((midi-69)/12)
    y = np.zeros_like(t)
    for ratio, decay, gain in [(1,1.25,1), (2.002,.86,.27), (3.018,.49,.08), (4.219,.28,.04)]:
        y += gain*np.exp(-t/decay)*np.sin(TAU*ratio*freq*t)
    y *= fade(t,.037,3.06,.91)
    store("glass_"+str(midi),y,.095,1.23)


def percussive():
    t = np.arange(round(RATE*2.3))/RATE
    for name, f in [("skin",72),("rim",186)]:
        y = np.sin(TAU*f*(t+.009*(1-np.exp(-61*t))))*np.exp(-t*8)
        y += .22*np.sin(TAU*f*1.483*t)*np.exp(-t*14) + .18*noise(t,290,2400)*np.exp(-t*55)
        y += .24*noise(t,78,496)*np.exp(-t*13)
        store(name,y*fade(t,.004,1.1,.12),-.09 if f<95 else .1,.72)
    t = np.arange(round(RATE*.69))/RATE
    hiss = noise(t,490,3830)
    signal = hiss * (.19 + .083*noise(t,0,38)) * fade(t,.012,.27,.11)
    signal += .34*np.sin(TAU*917*t)*fade(t,.034,.064,.03)
    signal += .23*np.sin(TAU*1218*t)*fade(np.maximum(0,t-.127),.024,.071,.016)
    signal += .73*noise(t,125,920)*np.exp(-113*np.maximum(0,t-.339))*(t>=.339)
    store("radio",signal,0.,.07)


def render():
    for midi in [50,57,64,71]:
        keys(midi, False)
        keys(midi, True)
    for midi in [38,45,52,59]:
        bow(midi)
    for midi in [38,45]:
        bow(midi,True)
    for midi in [62,69,76]:
        glass(midi)
    percussive()
    manifest = ["# Generated by tools/synthesize_score.py. PCM16 stereo, byte offsets.",
                "extends RefCounted", "", f"const RATE := {RATE}", "const REGIONS := {"]
    end = 0
    with wave.open(str(OUT/"score.wav"),"wb") as file:
        file.setparams((2,2,RATE,0,"NONE",""))
        for key, raw in bank.items():
            manifest.append(f'\t"{key}": Vector2i({end}, {end+len(raw)}),')
            file.writeframesraw(raw)
            end += len(raw)
    manifest.append("}\n")
    (OUT/"score_atlas.gd").write_text("\n".join(manifest),encoding="utf-8",newline="\n")
    print(f"{len(bank)} instruments and cues, {end/4/RATE:.2f} s, {end} bytes")


if __name__ == "__main__":
    render()
