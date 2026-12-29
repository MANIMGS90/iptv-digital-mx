"""Baja los logos originales (base publica iptv-org) y los deja en assets/logos
para que vayan DENTRO del APK. Si algo falla, el APK se compila igual."""
import hashlib, io, json, pathlib, re, subprocess, sys, tempfile, urllib.request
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


# Segunda fuente (va primero): github.com/tv-logo/tv-logos, hechos para fondo oscuro.
REPO = "https://github.com/tv-logo/tv-logos.git"
FOLDERS = ["mexico", "world-latin-america", "argentina", "united-states"]


def repo_logos(Image):
    """Lista de ([nombre], png) del repositorio; vacia si no se puede bajar."""
    out = []
    try:
        tmp = tempfile.mkdtemp()
        subprocess.run(["git", "clone", "--quiet", "--depth", "1", "--filter=blob:none",
                        "--sparse", REPO, tmp], check=True, timeout=180)
        subprocess.run(["git", "-C", tmp, "sparse-checkout", "set",
                        *["countries/" + f for f in FOLDERS]], check=True, timeout=300)
        for folder in FOLDERS:
            for path in sorted(pathlib.Path(tmp, "countries", folder).rglob("*.png")):
                # "cartoon-network-mx.png" -> "cartoon network"
                name = re.sub(r"-[a-z]{2,3}$", "", path.stem).replace("-", " ")
                if folder not in ("mexico", "world-latin-america") and not POPULAR.search(name):
                    continue
                try:
                    img = Image.open(path).convert("RGBA")
                    img.thumbnail((160, 160))
                    buf = io.BytesIO()
                    img.save(buf, "PNG", optimize=True)
                    out.append(([name], buf.getvalue()))
                except Exception:
                    pass
    except Exception as e:
        print("No se pudo bajar tv-logos:", e)
    return out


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

    def save(names, data, ident):
        nonlocal total
        if total + len(data) > MAX_BYTES:
            return
        name = hashlib.md5(ident.encode()).hexdigest()[:12] + ".png"
        (OUT / name).write_bytes(data)
        total += len(data)
        index.append({"n": names, "f": name})

    # primero tv-logos: la app usa el primer logo que encuentra con ese nombre
    if Image:
        for n, (names, data) in enumerate(repo_logos(Image)):
            save(names, data, f"repo{n}")
    print(f"Logos de tv-logos: {len(index)}")
    with ThreadPoolExecutor(12) as pool:
        for result in pool.map(download, wanted):
            if not result:
                continue
            c, data = result
            save([c["name"], *(c.get("alt_names") or [])], data, c["id"])
    (OUT / "index.json").write_text(json.dumps(index), encoding="utf-8")
    print(f"Logos dentro del APK: {len(index)} ({total // 1024} KB)")


try:
    main()
except Exception as e:  # nunca detiene la compilacion
    print("No se pudieron bajar los logos:", e)
