"""Downloads Poly Haven models (CC0) as glTF with their textures into assets/models/ph/<id>/.
python tools/fetch_polyhaven.py [--res 1k] id [id ...]
Skips models that are already there. Poly Haven refuses Python's default user agent, so one is set."""
import sys, os, json, urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "models", "ph")
UA = {"User-Agent": "texture-fetch/1.0"}


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
        return r.read()


def fetch(mid, res):
    dst = os.path.join(OUT, mid)
    if os.path.exists(os.path.join(dst, mid + ".gltf")):
        print("have", mid)
        return
    files = json.loads(get("https://api.polyhaven.com/files/" + mid))
    g = files["gltf"].get(res) or files["gltf"]["1k"]
    g = g["gltf"]
    os.makedirs(dst, exist_ok=True)
    total = 0
    for rel, info in g["include"].items():
        p = os.path.join(dst, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        data = get(info["url"])
        open(p, "wb").write(data)
        total += len(data)
    data = get(g["url"])
    open(os.path.join(dst, mid + ".gltf"), "wb").write(data)
    total += len(data)
    print("got", mid, "%.1f MB" % (total / 1e6))


if __name__ == "__main__":
    args = sys.argv[1:]
    res = "1k"
    if args and args[0] == "--res":
        res = args[1]
        args = args[2:]
    for mid in args:
        try:
            fetch(mid, res)
        except Exception as e:
            print("FAILED", mid, e)
