"""Ses kayıtlarının ortalama perdesini (F0) ölçer: erkek ~85-160 Hz, kadın ~165-260 Hz."""
import sys, glob, wave, numpy as np
for f in sorted(glob.glob(sys.argv[1] + '/*.wav')):
    try:
        w = wave.open(f); sr = w.getframerate(); n = w.getnframes(); ch = w.getnchannels(); sw = w.getsampwidth()
        x = np.frombuffer(w.readframes(n), dtype=np.int16 if sw == 2 else np.uint8).astype(np.float32)
        if ch > 1: x = x.reshape(-1, ch).mean(1)
        fl = int(sr * 0.04); hop = fl // 2; f0s = []
        thr = np.percentile(np.abs(x), 90) * 0.3
        for i in range(0, len(x) - fl, hop):
            fr = x[i:i + fl] - x[i:i + fl].mean()
            if np.sqrt((fr ** 2).mean()) < thr: continue
            ac = np.correlate(fr, fr, 'full')[fl - 1:]
            lo, hi = int(sr / 400), int(sr / 60)
            if hi >= len(ac): continue
            k = lo + np.argmax(ac[lo:hi])
            if ac[k] > 0.3 * ac[0]: f0s.append(sr / k)
        med = float(np.median(f0s)) if f0s else 0
        print(f"PERDE {f.split('/')[-1]} sure={n/sr:.1f}s F0={med:.0f}Hz -> {'ERKEK' if 0 < med < 160 else 'KADIN' if med else '?'}")
    except Exception as e:
        print('PERDE', f, 'hata', e)
