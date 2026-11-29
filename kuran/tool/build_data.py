"""Kur'an metnini, okunuşu ve meali indirip uygulamanın veri dosyasını üretir.

Kaynak: api.alquran.cloud (Tanzil Uthmani metni, Elmalılı Hamdi Yazır meali, Türkçe okunuş).
Derleme sırasında GitHub sunucusunda çalışır.
"""
import json
import pathlib
import re
import sys
import time
import urllib.request

OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "assets/data/quran.js")
UA = {"User-Agent": "Mozilla/5.0 (VardiyamKuran build script)"}


def get(edition):
    url = f"https://api.alquran.cloud/v1/quran/{edition}"
    last = None
    for attempt in range(4):
        try:
            req = urllib.request.Request(url, headers=UA)
            with urllib.request.urlopen(req, timeout=180) as r:
                data = json.load(r)
            surahs = data["data"]["surahs"]
            if len(surahs) != 114:
                raise ValueError(f"{edition}: {len(surahs)} sure")
            total = sum(len(s["ayahs"]) for s in surahs)
            if total != 6236:
                raise ValueError(f"{edition}: {total} ayet")
            print(f"{edition}: tamam ({total} ayet)")
            return surahs
        except Exception as e:  # noqa: BLE001
            last = e
            print(f"{edition}: deneme {attempt + 1} başarısız: {e}")
            time.sleep(5 * (attempt + 1))
    raise SystemExit(f"{edition} indirilemedi: {last}")


DIAC = re.compile(r"[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]")


def norm(w):
    w = w.replace("\ufeff", "").replace("\u0671", "\u0627").replace("\u0640", "")
    return DIAC.sub("", w)


ar = get("quran-uthmani")
try:
    tr = get("tr.transliteration")
except SystemExit:
    print("Türkçe okunuş bulunamadı, Latin okunuşa geçiliyor")
    tr = get("en.transliteration")
ml = get("tr.yazir")

bism_words = [norm(w) for w in ar[0]["ayahs"][0]["text"].split()[:4]]
print("Besmele:", " ".join(bism_words))

surahs, ayahs = [], []
stripped = 0
for si in range(114):
    s = ar[si]
    surahs.append([s["name"], "Mekki" if s["revelationType"] == "Meccan" else "Medeni", len(s["ayahs"])])
    for ai, a in enumerate(s["ayahs"]):
        text = a["text"].replace("\ufeff", "").strip()
        if ai == 0 and si not in (0, 8):
            words = text.split()
            if [norm(w) for w in words[:4]] == bism_words:
                text = " ".join(words[4:])
                stripped += 1
        sajda = 1 if a.get("sajda") else 0
        ayahs.append([
            text,
            tr[si]["ayahs"][ai]["text"].replace("\ufeff", "").strip(),
            ml[si]["ayahs"][ai]["text"].replace("\ufeff", "").strip(),
            a["juz"],
            a["page"],
            sajda,
        ])

print(f"Besmele ayrılan sure sayısı: {stripped}")
if stripped < 100:
    raise SystemExit("Besmele ayrıştırma beklenenden az, metni kontrol et")

OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text("window.QURAN=" + json.dumps({"s": surahs, "a": ayahs}, ensure_ascii=False, separators=(",", ":")) + ";", encoding="utf-8")
print(f"Yazıldı: {OUT} ({OUT.stat().st_size // 1024} KB)")
