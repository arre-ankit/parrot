"""Builds Resources/packs.json from the pinned TinyASR revision on Hugging Face.
Reads only the first 20 KB of each pack, enough for its language codes."""
import json, re, sys, urllib.request, zlib
from concurrent.futures import ThreadPoolExecutor
REPO = "TelegramMessenger/TinyASR"
REV = "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239"

def get(url, **h):
    return urllib.request.urlopen(urllib.request.Request(url, headers=h), timeout=30).read()

def pack(f):
    url = f"https://huggingface.co/{REPO}/resolve/{REV}/{f['path']}"
    head = zlib.decompressobj(31).decompress(get(url, Range="bytes=0-20000"))
    codes = {}
    for m in re.finditer(rb"[\x06\x07]\x00lang\.(\d)([\x02-\x18]\x00)(?=[a-z]{2})", head, re.S):
        n = int.from_bytes(m.group(2), "little")
        codes[int(m.group(1))] = head[m.end():m.end() + n].decode()
    return {"id": f["path"][7:-7], "size": f["size"], "sha256": f["lfs"]["oid"],
            "langs": [codes[k] for k in sorted(codes)]}

files = [f for f in json.loads(get(f"https://huggingface.co/api/models/{REPO}/tree/{REV}/models"))
         if f["path"].endswith(".tzf.gz")]
with ThreadPoolExecutor(12) as ex:
    packs = list(ex.map(pack, files))
json.dump({"repo": REPO, "revision": REV, "packs": packs}, open(sys.argv[1], "w"), indent=1)
for p in packs: print(p["id"], p["langs"])
