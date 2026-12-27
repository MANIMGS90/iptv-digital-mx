"""Baja los logos originales (base publica iptv-org) y los deja en assets/logos
para que vayan DENTRO del APK. Si algo falla, el APK se compila igual."""
import hashlib, io, json, pathlib, re, subprocess, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor

API = "https://iptv-org.github.io/api/"
OUT = pathlib.Path("assets/logos")
MAX_BYTES = 25 * 1024 * 1024  # tope para que el APK no crezca demasiado
# De Mexico van todos; de otros paises solo las cadenas mas comunes.
OTHERS = ["US", "AR", "CO", "ES"]
POPULAR = re.compile(
    r"\b(a&e|amc|axn|adult swim|animal planet|azteca|bein|boomerang|cartoon|cinecanal|"
    r"cinemax|cnn|comedy central|discovery|disney|espn|food network|fox|fx|golden|hbo|"
    r"history|h&h|investigation|mtv|nat ?geo|national geographic|nbc|nick|paramount|"
    r"sony|space|star|studio universal|syfy|telemundo|tnt|tbs|tudn|univision|universal|"
    r"unimas|warner|galavision|tlc|e!|cinelatino|de pelicula|bandamax|telehit)", re.I)


def get(url, timeout=30):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def main():
    try:
        from PIL import Image
    except ImportError:
        subprocess.run([sys.executable, "-m", "pip", "install", "--quiet", "pillow"])
        try:
            from PIL import Image
        except ImportError:
            Image = None

    channels = json.loads(get(API + "channels.json", 120))
    best = {}  # id de canal -> (puntaje, url)
    for l in json.loads(get(API + "logos.json", 120)):
        cid, url = l.get("channel"), l.get("url")
        if not cid or not url or str(l.get("format")).upper() == "SVG" or ".svg" in url.lower():
            continue
        score = (2 if l.get("in_use") else 0) + (1 if not l.get("feed") else 0)
        if score > best.get(cid, (-1, ""))[0]:
            best[cid] = (score, url)

    wanted = [c for c in channels if c.get("country") == "MX" and c["id"] in best]
    for country in OTHERS:
        wanted += [c for c in channels if c.get("country") == country
                   and c["id"] in best and POPULAR.search(c.get("name", ""))]

    def download(c):
        try:
            data = get(best[c["id"]][1])
            if Image:
                img = Image.open(io.BytesIO(data)).convert("RGBA")
                img.thumbnail((160, 160))
                buf = io.BytesIO()
                img.save(buf, "PNG", optimize=True)
                data = buf.getvalue()
            elif len(data) > 80_000:
                return None
            return c, data
        except Exception:
            return None

    OUT.mkdir(parents=True, exist_ok=True)
    index, total = [], 0
    with ThreadPoolExecutor(12) as pool:
        for result in pool.map(download, wanted):
            if not result or total + len(result[1]) > MAX_BYTES:
                continue
            c, data = result
            name = hashlib.md5(c["id"].encode()).hexdigest()[:12] + ".png"
            (OUT / name).write_bytes(data)
            total += len(data)
            index.append({"n": [c["name"], *(c.get("alt_names") or [])], "f": name})
    (OUT / "index.json").write_text(json.dumps(index), encoding="utf-8")
    print(f"Logos dentro del APK: {len(index)} ({total // 1024} KB)")


try:
    main()
except Exception as e:  # nunca detiene la compilacion
    print("No se pudieron bajar los logos:", e)
