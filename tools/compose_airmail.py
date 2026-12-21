"""Original score for the valley. Run with NumPy and ffmpeg on PATH.
Existing Last Colony sample instruments plus synthesized reed, viola and bass.
Each arrangement is circular, including releases, echo and stereo reflections.
"""
from pathlib import Path
import re
import subprocess
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[1] / "audio"
SR = 32000
TAU = np.pi * 2
with wave.open(str(OUT/"score.wav")) as audio:
    assert audio.getframerate() == 22050
    pcm = audio.readframes(audio.getnframes())
bank = {}
for key, start, end in re.findall(r'"(\w+)": Vector2i\((\d+), (\d+)\)', (OUT/"score_atlas.gd").read_text()):
    bank[key] = np.frombuffer(pcm[int(start):int(end)], "<i2").reshape(-1, 2)/32768.

# Bass and inner voices. Keep common tones around D and A for transitions.
chords = {
    "D": (38, 54, 57, 64), "Bm": (35, 54, 59, 62), "G": (31, 50, 59, 57),
    "A": (33, 52, 57, 61), "Em": (40, 55, 59, 62), "As": (33, 52, 57, 62),
    "F#m": (42, 57, 61, 64), "C": (36, 52, 55, 62), "Dm": (38, 53, 57, 64),
    "Bb": (34, 53, 58, 62), "F": (41, 53, 57, 60), "Gm": (31, 50, 58, 65),
    "Am": (33, 52, 57, 60), "Eb": (39, 51, 58, 65), "E": (40, 52, 56, 59),
}

# Written in eighth-note subdivisions. Each line contains eight bars.
pieces = [
 ("morning", 72, 8, [
  ("D G Bm As D Em G A", "6--69-6-|b-9-7---|6-24-6--|4-------|6--9e-d9|7-4---2-|4-679-76|4-------"),
  ("Bm F#m G D Em Bm G As", "2-69b---|9-64-6--|7-9be--b|d-9---6-|4-7b-9--|6-4-2---|7-69e-db|4---2---"),
  ("G A Bm D G Em As A", "b---9-76|4--69---|b-9-6-4-|2-------|4-679--b|e-b-976-|4---2---|1---4---"),
  ("D G Bm A Em G As D", "6--69-6-|b-9-7---|6-24-6--|4---1---|2-4-7-9-|b---7-9-|7-6-4---|2-------")]),
 ("trail", 94, 6, [
  ("G D Em Bm G D A As", "7-9-b-|d-9-6-|4-79--|6---2-|7-9-be|d-96--|4---1-|2-----"),
  ("Bm G A D Bm G Em A", "2-4-6-|7---b-|9-61--|2-----|6-9-bd|e-b-9-|7-64--|1---4-"),
  ("G Em Bm F#m G D As A", "b-9-76|4---7-|6---2-|1---6-|7-9-be|d-9-d-|e---9-|4-----"),
  ("D A Bm G D Em G As", "6-9-d-|9-4-1-|2-46--|7---4-|6-9-d-|b-97--|6-4---|2-----"),
  ("G D Em Bm G D A As", "7-9-b-|d-9-6-|4-79--|6---2-|7---b-|d-96--|4---1-|2-----")]),
 ("rain", 69, 8, [
  ("Am F C G Dm Am F E", "9---e-c-|9-----5-|7---4---|2-------|5--79-c-|b-9---4-|5-74-2--|4-------"),
  ("F C G Am Dm F E Am", "c---9-7-|4---7---|b-9-7-2-|4-------|5-9-c-e-|h-e-c---|b-8-4---|9-------"),
  ("Am G F C Dm Am E E", "9-7-4---|2-4-7---|9---5---|4-------|2-5-9-7-|4-----0-|b---8-4-|--------")]),
 ("watch", 58, 8, [
  ("Dm Bb F C Gm Dm Bb As", "e-----9-|a---5---|9---7-5-|4-------|2---5-7-|9-----5-|2-------|4-------"),
  ("Gm Bb Dm Am Bb Gm As Dm", "7-----a-|9-5-----|4---2---|0-------|2-5-a---|7---5---|4-------|2-------"),
  ("Bb C Am Dm Gm Bb As As", "a---9---|7-----4-|5---4-0-|2-------|7---a-e-|h---e-a-|9-------|--------")]),
 ("signal", 112, 8, [
  ("Dm Dm Bb As Dm Eb Gm As", "2--2-9--|5---4---|2--5-a--|9-------|2--2-9--|a---3---|7-5--2--|4-------"),
  ("Gm Bb Dm C Bb Gm Eb As", "7--a-9--|5---2---|4--5-9--|7-------|a---5--2|7---5---|3--7-a--|9-------"),
  ("Dm As Bb C Dm Gm Eb As", "e-----9-|4-------|a---9-5-|7-------|2-45-9--|a---7---|3---2---|4-------"),
  ("Dm Eb Dm As Gm Bb As As", "2--2-9--|a---3---|2--5-9--|4-------|7-5--2--|a---9---|4---2---|--------")])
]

def oscillator(inst, note, length, pan):
    t = np.arange(round(length*SR))/SR
    f = 440 * 2**((note-69)/12)
    lead = inst == "reed"
    attack = min(length*.18, .082 if lead else .32)
    envelope = np.sin(np.minimum(1, t/attack)*np.pi/2)**2
    envelope *= np.sin(np.clip((length-t)/min(length*.45, .55),0,1)*np.pi/2)**2
    stereo = []
    for side in [-1, 1]:
        phase = TAU*f*(t*(1+.0009*side) + .000068*np.sin(TAU*(4.67+.1*side)*t))
        if inst == "bass":
            voice = .85*np.sin(phase)+.17*np.sin(2*phase)
        elif lead:
            voice = np.sin(phase)+.26*np.sin(2*phase)+.13*np.sin(3*phase+.3)+.032*np.sin(5*phase)
            voice *= .75+.25*np.exp(-2*t)+.028*np.sin(31*t)
        else:
            voice = sum(np.sin(phase*k + side*k*.35)/(k**1.66) for k in range(1,8))
            voice *= .63+.19*np.sin(3.2*t+side)
        stereo.append(voice*envelope*(1+pan*side))
    return np.stack(stereo, axis=1)

def compose(name, bpm, steps, form):
    rng = np.random.default_rng(9382)
    beat = 30/bpm
    n = round(SR*len(form)*8*steps*beat)
    mix = np.zeros((n, 2))
    def play(at, inst, note, level, length, pan=0):
        length *= beat
        if inst in ["viola","bass","reed"]:
            x = oscillator(inst, note, length, pan)
        else:
            if inst in bank:
                clip, rate = bank[inst], 1
            else:
                root = min([int(k.split("_")[1]) for k in bank if k.startswith(inst+"_")], key=lambda k: abs(k-note))
                clip, rate = bank[inst+"_"+str(root)], 2**((note-root)/12)
            src = np.arange(0, len(clip)-1, rate*22050/SR)[:round(length*SR)]
            idx = src.astype(int)
            x = clip[idx]+(clip[idx+1]-clip[idx])*(src-idx)[:,None]
            tail = min(round(.25*SR),len(x)//2)
            x[-tail:] *= np.cos(np.linspace(0,np.pi/2,tail))[:,None]**2
            x *= [1-pan,1+pan]
        start = round((at*beat+rng.uniform(-.012,.013))*SR)%n
        x *= level*rng.uniform(.94,1.05)
        size = min(n-start,len(x))
        mix[start:start+size] += x[:size]
        mix[:len(x)-size] += x[size:]
    for section,(progression, theme) in enumerate(form):
        for bar, (chord,line) in enumerate(zip(progression.split(),theme.split("|"),strict=True)):
            assert len(line)==steps, (name,line)
            base = (section*8+bar)*steps
            def hit(t,*args): play(base+t,*args)
            bass, lo, mid, hi = chords[chord]
            danger = name=="signal"
            hit(0,"bass",bass,.125 if danger else .083, steps+1)
            hit(.04,"trem" if danger else "bow",bass,.42,steps+2,-.18)
            if section or name in ["rain","watch"]:
                hit(.27,"viola",lo,.076,steps+1,.32)
                hit(.5,"viola",mid,.051,steps+2,-.4)
            if name=="morning":
                for t,k in enumerate([bass+12,lo,mid,hi,mid,lo,hi,mid]):
                    if section==0 and t%2: continue
                    hit(t,"nylon",k,.20 if t%2 else .29,5,-.35)
                if section==2: hit(0,"skin",0,.25,4)
            elif name=="trail":
                for t,k in enumerate([bass+12,mid,hi,lo,mid,hi]):
                    hit(t,"nylon",k,.44 if t%3==0 else .26,4,-.23)
                if section in [1,2,3]:
                    hit(0,"skin",0,.52,4)
                    hit(3,"rim",0,.2,3,.32)
                    hit(5.5,"rim",0,.084,2,.28)
            elif name=="rain":
                for t,k in [(0,lo),(1.5,mid),(3,hi),(5,lo),(6.5,mid)]:
                    hit(t,"felt",k,.33,6,-.26)
                hit(4,"glass",hi+12,.145,7,.54)
            elif name=="watch":
                hit(1.5,"nylon",mid,.32,7,-.52)
                hit(4,"felt",lo,.36,7,-.3)
                if bar%2==0: hit(6,"glass",hi+12,.17,7,.48)
            else:
                for t in (0,3,6):
                    hit(t,"skin",0,.78 if t==0 else .56,4)
                    hit(t,"nylon",lo-12,.52,2)
                    hit(t+.02,"trem",lo,.35,2.4,-.35)
                if section!=2:
                    for t in [1.5,4,5.5,7]: hit(t,"rim",0,.23,2,.31)
                    for t in [1,2,4,5,7]: hit(t,"felt",mid,.33,1.8,.26)
            onsets = [i for i,k in enumerate(line) if k!="-"]
            for i,t in enumerate(onsets):
                k = 60+int(line[t], 20)
                span = (onsets+[steps])[i+1]-t
                hit(t,"nylon" if name=="rain" else "felt",k,.69,span+3,.19)
                if (name=="trail" and section in [1,2,4]) or (name=="morning" and section in [1,2]):
                    hit(t+.04,"reed",k,.115,span+.16,.17)
                if danger: hit(t,"viola",k-12,.19,span+.4,.3)
                if name=="watch" or (section==2 and i==0):
                    hit(t+.07,"glass",k if name=="watch" else k+12,.26,span+4,.3)
    # Cross-channel tape echoes and a diffuse stereo tail. Use circular convolution.
    for side in [0,1]:
        t = np.arange(SR*3)/SR
        ir = rng.normal(size=len(t))*np.exp(-2.31*t)*(1-np.exp(-19*t))
        ir = np.convolve(ir,np.ones(10)/10,mode="same")
        ir *= .265/np.linalg.norm(ir)
        ir[int(.039*SR)] += .14
        ir[int((3.0+.03*side)*beat*SR)] += .14
        mix[:,side] += np.fft.irfft(np.fft.rfft(mix[:,1-side])*np.fft.rfft(ir,n),n)
    mix = .89*np.tanh(mix*(.172/np.std(mix)))
    subprocess.run(["ffmpeg","-v","error","-y","-f","f32le","-ar",str(SR),"-ac","2","-i","pipe:0",
                    "-c:a","libvorbis","-q:a","5",str(OUT/(name+".ogg"))], input=mix.astype("<f4").tobytes(),check=True)
    print(name,round(n/SR,2),"s, RMS",round(np.std(mix),3),"peak",round(np.abs(mix).max(),3))

if __name__=="__main__":
    for piece in pieces: compose(*piece)
