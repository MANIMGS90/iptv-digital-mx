"""Baja los logos originales (base publica iptv-org) y los deja en assets/logos
para que vayan DENTRO del APK. Si algo falla, el APK se compila igual."""
import hashlib, io, json, pathlib, re, subprocess, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

API = "https://iptv-org.github.io/api/"
OUT = pathlib.Path("assets/logos")
MAX_BYTES = 45 * 1024 * 1024  # tope para que el APK no crezca demasiado
# De Mexico van todos; despues las cadenas mas comunes y al final el resto de Latinoamerica.
OTHERS = ["US", "AR", "CO", "ES"]
LATAM = ["AR", "CO", "CL", "PE", "VE", "EC", "DO", "PR", "GT", "CR", "PA", "UY",
         "BO", "PY", "HN", "SV", "NI", "ES"]
MAX_LOGOS = 2800  # para que la compilacion no tarde demasiado
POPULAR = re.compile(
    r"\b(a&e|amc|axn|adult swim|animal planet|azteca|bein|boomerang|cartoon|cinecanal|"
    r"cinemax|cnn|comedy central|discovery|disney|espn|food network|fox|fx|golden|hbo|"
    r"history|h&h|investigation|mtv|nat ?geo|national geographic|nbc|nick|paramount|"
    r"sony|space|star|studio universal|syfy|telemundo|tnt|tbs|tudn|univision|universal|"
    r"unimas|warner|galavision|tlc|e!|cinelatino|de pelicula|bandamax|telehit)", re.I)


# Logos con direccion fija: van primero en la lista, asi le ganan a cualquier otro.
FIXED = {
    "Cartoon Network": "https://upload.wikimedia.org/wikipedia/commons/thumb/8/80/"
                       "Cartoon_Network_2010_logo.svg/250px-Cartoon_Network_2010_logo.svg.png",
}


def get(url, timeout=30):
    agent = "IPTVDigitalMX-logos/1.0 (https://github.com/MANIMGS90/iptv-digital-mx)"
    req = urllib.request.Request(url, headers={"User-Agent": agent})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code != 429 or attempt == 2:
                raise
            time.sleep(3 * (attempt + 1))  # el sitio pide ir mas despacio


def as_png(url):
    """Direccion PNG/JPG de un logo, o None. Wikimedia convierte sus SVG a PNG."""
    if ".svg" not in url.lower():
        return url
    m = re.match(r"(https://upload\.wikimedia\.org/wikipedia/[^/]+)/([0-9a-f]/[0-9a-f]{2})/([^/?]+\.svg)$",
                 url, re.I)
    return m and f"{m[1]}/thumb/{m[2]}/{m[3]}/250px-{m[3]}.png"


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
    found = {}  # id de canal -> [(puntaje, url)]
    for l in json.loads(get(API + "logos.json", 120)):
        cid, url = l.get("channel"), l.get("url")
        png = url and as_png(url)
        if not cid or not png:
            continue
        # primero los que ya son imagen; los SVG convertidos quedan de reserva
        score = ((4 if png == url else 0) + (2 if l.get("in_use") else 0)
                 + (1 if not l.get("feed") else 0))
        found.setdefault(cid, []).append((score, png))
    best = {cid: [u for _, u in sorted(v, reverse=True)[:3]] for cid, v in found.items()}

    wanted = [c for c in channels if c.get("country") == "MX" and c["id"] in best]
    for country in OTHERS:
        wanted += [c for c in channels if c.get("country") == country
                   and c["id"] in best and POPULAR.search(c.get("name", ""))]

    for country in LATAM:
        wanted += [c for c in channels if c.get("country") == country and c["id"] in best]
    seen = set()
    wanted = [c for c in wanted if not (c["id"] in seen or seen.add(c["id"]))][:MAX_LOGOS]

    def convert(url):
        try:
            data = get(url)
            if Image:
                img = Image.open(io.BytesIO(data)).convert("RGBA")
                img.thumbnail((128, 128))
                buf = io.BytesIO()
                img.save(buf, "PNG", optimize=True)
                data = buf.getvalue()
            elif len(data) > 80_000:
                return None
            return data
        except Exception:
            return None

    def download(c):
        for url in best[c["id"]]:  # si una falla, prueba la siguiente
            data = convert(url)
            if data:
                return c, data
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

    for n, url in FIXED.items():
        data = convert(url)
        if data:
            save([n], data, "fijo " + n)

    with ThreadPoolExecutor(12) as pool:
        for result in pool.map(download, wanted):
            if not result:
                continue
            c, data = result
            save([c["name"], *(c.get("alt_names") or [])], data, c["id"])
    (OUT / "index.json").write_text(json.dumps(index), encoding="utf-8")
    have = {n.lower() for e in index for n in e["n"]}
    for n in ("Cartoon Network", "Disney Channel", "Golden", "Bandamax"):
        print(f"  {n}: {'si' if n.lower() in have else 'NO'}")
    print(f"Logos dentro del APK: {len(index)} ({total // 1024} KB)")


try:
    main()
except Exception as e:  # nunca detiene la compilacion
    print("No se pudieron bajar los logos:", e)
