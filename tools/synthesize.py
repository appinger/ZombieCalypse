"""Generate the original 22.05 kHz mono sound bank for Die siebte Nacht."""
from pathlib import Path
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[1] / 'audio'
OUT.mkdir(exist_ok=True)
R = 22050
rng = np.random.default_rng(7633)
pi = np.pi


def timeline(seconds):
    global t, n
    n = round(seconds * R)
    t = np.arange(n) / R


def noise(f, low=0):
    bins = np.fft.rfftfreq(n, 1/R)
    spectrum = np.fft.rfft(rng.normal(size=n))
    curve = (1+(bins / f)**6)**-.5
    if low:
        curve *= 1-(1+(bins/low)**4)**-.5
    y = np.fft.irfft(spectrum*curve, n)
    return y / np.std(y)


def tone(f):
    return np.sin(2*pi/R*np.cumsum(np.broadcast_to(f, t.shape)))


def hit(decay, at=0, attack=.002):
    u = np.maximum(0, t-at)
    return (1-np.exp(-u/attack))*np.exp(-u/decay)


def save(name, y, loop=False):
    if not loop:
        y *= np.clip((t[-1]-t)*38, 0, 1)
    pcm = np.round(28000*y/max(abs(y))).astype('<i2')
    with wave.open(str(OUT / (name+'.wav')), 'wb') as stream:
        stream.setparams((1, 2, R, n, 'NONE', ''))
        stream.writeframes(pcm.tobytes())


timeline(.56)
for key,f in [('axe',126), ('build',208), ('breach',59), ('thud',89), ('hurt',77), ('step',105)]:
    w = tone(f*(1+.7*np.exp(-t*85)))+.33*tone(f*2.39)+.27*tone(f*3.71)
    save(key, w*hit(.06) + noise(3200)*hit(.018)*.86 + .74*noise(440)*hit(.046,.032) +
         noise(1800,600)*hit(.059,.11)*(.42 if key in ['axe','breach'] else .13))
for key,f in [('bow',189), ('bolt',327), ('pulse',572)]:
    twang = tone(f*(.71+.62*np.exp(-t*28)) + 6*np.cos(110*t))
    save(key, twang*hit(.082)+noise(6100,2200)*hit(.023)+.43*noise(1900,860)*hit(.11,.031,.023)
         +tone(f*2.41)*.28*hit(.093))
save('splash',noise(3300,460)*hit(.13,0,.026)+.6*noise(900)*hit(.072,.107))
timeline(1.43)
for key,f in [('finish',523),('care',393),('loot',659),('craft',775),('loss',130)]:
    y = np.zeros(n)
    for i,ratio in enumerate([1,.749,.5] if key=='loss' else [1,1.25,1.5]):
        y += (tone(ratio*f)+.34*tone(2.018*f*ratio)+.13*tone(4.34*f*ratio))*hit(.22,.098*i,.008)
    save(key,y)
for key,f in [('growl',77),('fall',56)]:
    pitch = f*(1+.33*np.sin(t*5)+.047*noise(34)-.29*t)
    voice = sum(tone(pitch*k)*(np.exp(-((k-5)/2)**2)+.32*np.exp(-((k-12)/3)**2)) for k in range(1,17))
    save(key,np.tanh(.53*voice+noise(1700,100)*.29)*hit(.34,0,.089)*(1+.44*np.sin(174*t)))
save('alarm',sum((tone(179+i*40+2*np.sin(t*25))+.39*tone(360+i*80))*hit(.39,i*.46,.05) for i in [0,1]))
timeline(6)
save('wind', (noise(440,99)+.23*noise(1950,480))*(1+.25*tone(1/3)+.13*tone(5/6)),True)
save('rain', noise(7000,1700)+1.4*noise(990,270)+.5*noise(3200,1400)*noise(41),True)
pop = np.zeros(n)
for onset in rng.uniform(.03,5.86,90):
    pop+=rng.uniform(.24,2.4)*hit(.012,onset,.0005)
save('fire', noise(270)+.28*noise(1300)+noise(5900)*pop,True)
