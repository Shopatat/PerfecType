# Sons de début et de fin d'écoute (v41) : synthèse en Python (numpy), puis conversion en AAC :
#   python3 outils/sons.py && ffmpeg -i <style>-debut.wav -c:a aac -b:a 96k sons/debut.m4a (idem fin)
# Le son de début reste court (0,3 s) : la session ne l'enregistre pas (ignorerJusqua dans Session.swift).
import numpy as np, wave
SR=44100
rng=np.random.default_rng(7)
def t(d): return np.arange(int(SR*d))/SR
def env(d,a=0.004,dec=8.0):
    x=t(d); e=np.exp(-x*dec); n=int(SR*a); e[:n]*=np.linspace(0,1,n); return e
def bell(f,d=0.9,dec=7,parts=((1,1),(2.0,.25),(3.01,.08),(4.2,.04))):
    x=t(d); s=sum(a*np.sin(2*np.pi*f*m*x)*np.exp(-x*dec*(1+0.6*(m-1))) for m,a in parts)
    n=int(SR*.003); s[:n]*=np.linspace(0,1,n); return s
def mix(*items,d=1.2):
    out=np.zeros(int(SR*d))
    for start,sig,g in items:
        i=int(SR*start); out[i:i+len(sig)]+=g*sig[:len(out)-i]
    return out
def reverb(s,wet=.18,ln=.6):
    ir=rng.standard_normal(int(SR*ln))*np.exp(-t(ln)*9); ir/=np.abs(ir).sum()/6
    r=np.convolve(s,ir)[:len(s)]; return s+wet*r
def fin(s,peak=.5):
    s=s/np.max(np.abs(s))*peak; fade=int(SR*.05); s[-fade:]*=np.linspace(1,0,fade); return s
def note(n): return 440*2**((n-69)/12)
styles={}
# A Cristal : deux notes de cloche douces, montantes / descendantes
styles['A-cristal']=(fin(reverb(mix((0,bell(note(76),.3,16),.8),(0.07,bell(note(83),.3,14),.9),d=.3),.12,.25)),
                     fin(reverb(mix((0,bell(note(83),.9,6),.8),(0.085,bell(note(76),.9,6),.9),d=.95))))
# B Goutte : petit glissando rond, vers le haut puis vers le bas
def goutte(f0,f1,d=.16):
    x=t(d); f=f0*(f1/f0)**(x/d); ph=2*np.pi*np.cumsum(f)/SR
    s=np.sin(ph)*env(d,.002,18); return np.concatenate([s,np.zeros(int(SR*.25))])
styles['B-goutte']=(fin(reverb(goutte(520,1150),.12,.4)),fin(reverb(goutte(1100,480),.12,.4)))
# C Velours : note de marimba feutrée, une seule, chaude
def marimba(f,d=.7):
    x=t(d); s=np.sin(2*np.pi*f*x)*np.exp(-x*7)+.35*np.sin(2*np.pi*f*3.98*x)*np.exp(-x*30)+.12*np.sin(2*np.pi*f*9.9*x)*np.exp(-x*60)
    n=int(SR*.002); s[:n]*=np.linspace(0,1,n); return s
styles['C-velours']=(fin(reverb(mix((0,marimba(note(72),.3),.7),(0.06,marimba(note(79),.3),.8),d=.3),.12,.25)),
                     fin(reverb(mix((0,marimba(note(79)),.7),(0.07,marimba(note(72)),.8),d=.8),.22)))
def w(name,s):
    s16=(np.clip(s,-1,1)*32767).astype(np.int16)
    with wave.open(name,'wb') as f: f.setnchannels(1); f.setsampwidth(2); f.setframerate(SR); f.writeframes(s16.tobytes())
for k,(a,b) in styles.items():
    w(f'{k}-debut.wav',a); w(f'{k}-fin.wav',b)
    demo=np.concatenate([np.zeros(int(SR*.3)),a,np.zeros(int(SR*1.6)),b,np.zeros(int(SR*.4))])
    w(f'{k}.wav',demo)
print('ok')
