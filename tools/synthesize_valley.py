"""Original Foley and ambience for LastColony's valley, numpy and stdlib only.

Run this script to regenerate audio/valley.wav and valley_atlas.gd.
The atlas stores mono, uncompressed PCM so Godot can slice it without codecs.
No recordings, soundfonts or network services required.
"""
from pathlib import Path
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[1] / "audio"
RATE = 32000
rng = np.random.default_rng(945763)
rand = rng.uniform
clips = {}
tau = 2*np.pi


def duration(seconds):
    global t, n, hz
    n = round(seconds*RATE)
    t = np.arange(n)/RATE
    hz = np.fft.rfftfreq(n, 1/RATE)


def tone(freq):
    if np.ndim(freq) == 0:
        return np.sin(t*tau*freq)
    return np.sin(np.cumsum(freq)*(tau/RATE))


def band(lo, hi):
    # Band-limited periodic noise, also safe for the ambience loops.
    response = 1/np.sqrt(1+(hz/hi)**8)
    if lo > 0:
        response *= np.minimum(1, (hz/lo)**3)
    response[0] = 0
    y = np.fft.irfft(np.fft.rfft(rng.standard_normal(n))*response, n)
    return y/np.std(y)


def struck(on, decay, attack=.0015):
    u = np.maximum(0., t-on)
    return -np.expm1(-u/attack)*np.exp(-u/decay)


def grains(count, start, end, size, freq, duration=.006):
    # Scattered asymmetric impulses, e.g. grit, glass, droplets or embers.
    seq = np.zeros(n)
    for when in rand(start, end, count):
        i = int(when*RATE)
        span = int(rand(.5, 1.5)*duration*RATE)
        u = t[:min(span*6, n-i)]
        carrier = rand(.7, 1.4)*freq
        r = np.sin(tau*u*carrier*rand(.87, 1.16))
        r += rng.standard_normal(len(u))*.6
        seq[i:i+len(u)] += size*rand(.21, 1.)*np.exp(-u*RATE/span)*np.minimum(1., u*3300)*r
    return seq


def room(y):
    # Early wall reflections, then a short, dark room tail.
    impulse = np.zeros(n)
    impulse[0] = 1
    for at, vol in [(.021, .24), (.029, -.17), (.042, .18), (.059, .1)]:
        impulse[int(at*RATE)] = vol
    impulse += .017*band(120, 4200)*struck(.05, .063, .027)
    return np.fft.irfft(np.fft.rfft(y)*np.fft.rfft(impulse), n)


def add(name, y, loop=False):
    y -= y.mean()
    assert name not in clips and np.all(np.isfinite(y))
    # Soft saturation retains quieter natural details without clipping.
    x = np.tanh(.205*y/np.std(y))
    if not loop:
        x *= np.minimum(1, 1500*t)*np.minimum(1, 31*(t[-1]-t))
    pcm = np.round(26700*x/np.max(abs(x))).astype('<i2')
    clips[name] = pcm.tobytes()


def footfalls():
    for ground in ("soil", "gravel", "asphalt", "wet", "plank", "hall"):
        for load in range(2):
            for variant in range(4):
                duration(.48 if ground != "hall" else .74)
                a, b = rand(.008, .02), rand(.073, .105)
                mass = rand(.91, 1.07) - .16*load
                # Heel, heel roll and toe. The load shifts weight, not just pitch.
                y = .88*tone(mass*(88+132*np.exp(-56*t)))*struck(a, .045)
                y += .55*band(60, 330)*struck(b, .039+.011*load)
                y += .28*band(160, 760)*struck(a, .03)
                if load:
                    y += .09*band(245, 2600)*struck(b+.043, .048, .022)
                    y += tone(rand(146, 242))*.16*struck(b+.053, .026)
                if ground in ("hall", "plank"):
                    f = rand(129, 167)
                    y += (.71*tone(f)+.31*tone(2.674*f)+.19*tone(4.44*f))*struck(a, .088)
                    y += .23*band(700, 4200)*struck(b, .019)
                    if ground == "hall":
                        y = room(y)
                elif ground == "soil":
                    y += .29*band(350, 1650)*struck(.035, .066, .027)
                    y += grains(14, a, .152, .084, 1870, .009)
                elif ground == "gravel":
                    y += grains(41, a, .172, .39, 2460)
                    y += .23*band(520, 3250)*struck(b, .073)
                else:
                    y += (.59*band(320, 3200)+.34*tone(rand(343, 461)))*struck(a, .02)
                    y += .17*band(890, 6500)*struck(b, .016)
                    if ground == "wet":
                        y += .39*band(980, 4800)*struck(a, .079, .032)
                        y += grains(21, b, .214, .18, 3360)
                add(f"step_{ground}_{load}_{variant}", y)


def timber():
    for kind in ("split", "saw", "hammer"):
        for variant in range(5):
            duration(.72)
            f = rand(116, 179)
            body = tone(f)+.5*tone(2.21*f)+.29*tone(5.18*f)
            if kind == "saw":
                y = band(580, 4200)*(.67+.43*tone(rand(67, 93)))
                y = (y+.21*body)*(struck(.012, .11, .049)+.85*struck(.283, .13, .063))
            else:
                y = body*struck(.012, .069)+.73*band(650, 3100)*struck(.009, .018)
                y += .48*band(59, 430)*struck(.034, .078)
                if kind == "split":
                    y += grains(26, .028, .167, .42, 1550, .013)
                    y += .47*tone(.75*f)*struck(.16, .061)
                else:
                    y += .21*tone(6.7*f)*struck(.009, .122)
                    y += .31*body*struck(.102, .042)
            add(f"{kind}_{variant}", y)


def voices():
    for kind, base, shape in (("walker", 99, [470, 1240]), ("runner", 152, [790, 1910]), ("brute", 62, [335, 890])):
        for index in range(3):
            duration(rand(.77, 1.48))
            f = base*rand(.92, 1.08)
            pitch = f*(1+.34*np.sin(4.2*t+index)+.069*band(0, 27)-.16*t)
            y = np.zeros(n)
            for k in range(1, 33):
                amp = .3/k + np.exp(-((f*k-shape[0])/182)**2) + .36*np.exp(-((f*k-shape[1])/320)**2)
                y += amp*tone(pitch*k)
            y = np.tanh(.63*y+.29*band(170, 2390))*(.76+.18*band(0, 23))
            y += band(480, 2150)*.24*struck(.17, .24)
            y *= struck(0, .41, rand(.044, .103))*(1+.25*tone(f*.42))
            add(f"{kind}_{index}", room(y))


def fixtures():
    duration(1.12)
    hinge = (tone(218+57*t+11*band(0, 13))+.25*tone(563+133*t))*struck(.093, .211, .085)
    y = hinge+grains(21, .01, .165, .62, 2410, .027)
    y += (band(120, 1800)+2.21*tone(94))*struck(.631, .083)
    y += .59*band(670, 4920)*struck(.731, .023)
    add("latch", y)
    y = band(440, 5800)*(.63+.21*band(0, 57))
    y *= struck(0, .149, .055)+.62*struck(.269, .21, .057)+.79*struck(.51, .103, .013)
    add("pages", y+grains(16, .021, .593, .14, 2280, .011))
    add("linen", band(170, 1570)*(.2+band(0, 19))*struck(0, .27, .157))
    add("twig", grains(7, .01, .074, 1., 1630, .013)+band(450, 3630)*struck(.032, .092)*.36)
    add("ember", grains(9, .009, .326, .7, 2170, .009)+band(159, 1090)*struck(0, .066)*.21)
    add("dish", sum(tone(f)*struck(a, .094)*v for f, a, v in
                    [(924, .009, 1), (2312, .009, .54), (1024, .115, .61), (1541, .32, .21)]))
    add("shutter", .39*hinge+(tone(122)+.3*tone(241)+.31*band(300, 2400))*struck(.32, .085))
    add("floor", room((tone(182+14*band(0, 11))+.55*tone(297+9*band(0, 28))+.23*band(90, 490))*struck(.01, .198, .099)))
    add("sign", room((tone(561+38*band(0, 9))+.63*tone(895+16*tone(5))+.24*band(110, 2310))*struck(.03, .254, .128)))
    for k in range(3):
        y = np.zeros(n)
        for onset in rand(.008, .69, 6):
            f = rand(440, 1080)
            y += rand(.18, .66)*(tone(f)+.59*tone(f*1.41)+.56*band(900, 4100))*struck(onset, .049)
        add(f"roof_{k}", y)
    for key, f, ratio, decay in [("select", 658, 1., .047), ("plan", 396, 1.5, .092),
                                 ("deny", 247, .84, .075), ("order", 503, 1.25, .048),
                                 ("find", 880, 1.335, .104), ("spark", 739, 2., .151)]:
        duration(.23+2*decay)
        y = sum((tone(ff)+.21*tone(ff*2.013)+.069*tone(ff*4.11))*struck(a, decay, .005)
                for ff, a in [(f, 0), (f*ratio, .074)])
        add(key, y+.39*band(270, 2840)*struck(0, .011))
    duration(2.32)
    y = sum((tone(f)+.27*tone(2.026*f)+.23*tone(4.012*f))*struck(a, .49, .017)
            for f, a in [(392, .013), (523.25, .149), (659.25, .367), (784, .621)])
    add("discovery", room(y))
    y = sum((tone(f)+.4*tone(2.707*f)+.11*tone(4.252*f))*struck(a, .43, .004)
            for f in (417, 422, 632) for a in (.017, .438, .811))
    add("bell", room(y))
    y = np.zeros(n)
    for onset in [.022, .19, .387, .846]:
        dt = t-onset
        y += (tone(2680+823*np.exp(-((dt-.056)/.052)**2)+44*tone(32))+.23*band(2490, 4380))*struck(onset, .041, .023)
    add("finch", y)


def weather():
    duration(9.)
    gust = (1+.28*tone(2/9)+.171*tone(5/9))
    add("needles", (band(320, 1790)+.4*band(1470, 5830))*gust*(.71+.1*band(0, 7)), True)
    duration(7.)
    add("creek", .72*band(95, 770)+.59*band(730, 3900)*(.93+.19*band(0, 11))+.18*band(2210, 6940), True)
    duration(8.)
    y = band(1090, 3100)*(.6+.31*tone(.375))
    y += .46*band(2910, 7550)*(.9+.17*band(0, 9))+grains(800, .013, 7.87, .36, 3970)
    add("drizzle", y, True)
    duration(11.)
    y = .32*band(80, 1190)
    for i, f in enumerate([2470, 3120, 3690]):
        y += band(f-55, f+50)*np.maximum(0, tone((11+i)/11))**4*(.32+.23*tone(24+i))
    add("crickets", y, True)
    duration(13.)
    # An uneasy, unresolved interval grows out of the wind, never a hard music cut.
    y = (.32*tone(64)+.25*tone(65)+.17*tone(97)+.12*tone(193))*(.61+.28*tone(1/13))
    y += band(49, 201)*.23+band(600, 835)*(.062+.037*tone(3/13))
    add("hollow", y, True)
    duration(6.)
    y = .15*band(160, 2210)+.39*band(45, 122)
    y += (.26*tone(71)+.23*tone(142)+.13*tone(277))*(.7+.26*tone(3))+.11*band(340, 820)*tone(8)
    add("motor", y, True)


def output():
    index = ["# Generated by tools/synthesize_valley.py. Byte bounds in PCM16 mono.", "extends RefCounted", "",
             "const RATE := %d" % RATE, "const REGIONS := {"]
    size = 0
    with wave.open(str(OUT/"valley.wav"), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", ""))
        for key, blob in clips.items():
            index.append(f'\t"{key}": Vector2i({size}, {size+len(blob)}),')
            file.writeframesraw(blob)
            size += len(blob)
    index.append("}\n")
    (OUT/"valley_atlas.gd").write_text("\n".join(index), encoding="utf-8", newline="\n")
    print(f"{len(clips)} sounds, {size/(RATE*2):.2f}s, {size} bytes")


if __name__ == "__main__":
    footfalls()
    timber()
    voices()
    fixtures()
    weather()
    output()
