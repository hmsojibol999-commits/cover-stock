#!/usr/bin/env python3
"""Merge the owner's combo_glass_cover_data*.zip into the bundled compatibility catalogue."""
import csv, glob, io, json, re, sys, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = [("flat_glass_groups.csv", "GLASS", "Flat glass"),
         ("curved_glass_groups.csv", "GLASS", "Curved/UV glass"),
         ("cover_groups.csv", "COVER", "Cover")]
NOISE = re.compile(r"glass|screen|universal|compatible|tempered|version|coming soon|display|\blcd\b|notch|punch|side camera", re.I)
# (prefix pattern, brand, text put back in front of the model name)
BRANDS = [
    (r"(?:vivo )?iqoo", "iQOO", ""), (r"(?:xiaomi |mi )?redmi", "Redmi", ""),
    (r"(?:xiaomi |mi )?poco(?:phone)?", "Poco", ""), (r"xiaomi", "Xiaomi", ""), (r"mi", "Xiaomi", "Mi "),
    (r"sam[sa]ung(?: galaxy)?", "Samsung", ""), (r"galaxy", "Samsung", ""),
    (r"(?:apple )?iphone", "iPhone", ""), (r"(?:apple )?ipad", "iPad", ""),
    (r"(?:google )?pixel", "Google Pixel", ""), (r"(?:motorola )?moto", "Motorola", ""),
    (r"motorola", "Motorola", ""), (r"(?:one ?plus|1\+)", "OnePlus", ""), (r"nord", "OnePlus", "Nord "),
    (r"(?:huawei )?hon(?:or|er)", "Honor", ""), (r"huawei", "Huawei", ""), (r"(?:rea?lme )?narzo", "Realme", "Narzo "),
    (r"rea?lme|ralme", "Realme", ""), (r"oppo", "Oppo", ""), (r"vivo|viv", "Vivo", ""), (r"tecno|tenoc", "Tecno", ""),
    (r"infinix|infinxi|inifinix|inifinx|infinx|infini", "Infinix", ""), (r"itel", "Itel", ""), (r"htc", "HTC", ""),
    (r"nothing", "Nothing", ""), (r"nokia", "Nokia", ""), (r"symphony", "Symphony", ""),
    (r"walton", "Walton", ""), (r"lava", "Lava", ""), (r"asus", "Asus", ""), (r"sony", "Sony", ""),
    (r"lenovo", "Lenovo", ""), (r"micromax", "Micromax", ""), (r"gionee", "Gionee", ""), (r"lg", "LG", ""),
    (r"zte", "ZTE", ""), (r"m-horse", "M-Horse", ""), (r"tcl", "TCL", ""), (r"oukitel", "Oukitel", ""),
    (r"sharp", "Sharp", ""), (r"cubot", "Cubot", ""), (r"coolpad", "Coolpad", ""),
]

def split_models(text):
    # Keep "(2a)" style names; drop model codes and source notes in brackets.
    text = re.sub(r"\(new update\)-?", "", text, flags=re.I)
    text = re.sub(r"\((?!(?:\d[a-z]?(?: pro| plus)?|20\d\d)\))[^()]*\)?", "", text, flags=re.I)
    return [t for t in (re.sub(r"\s+", " ", p).strip(" .;-") for p in text.split(",")) if t]

# Unbranded names in the source; brands confirmed by the owner.
OWNER = {"f27 pro plus": ("Oppo", "F27 Pro Plus"), "y35 new": ("Vivo", "Y35"), "t2 5g": ("Vivo", "T2 5G"),
         "a1 5g": ("Oppo", "A1 5G"), "g54 power": ("Motorola", "G54 Power"), "spark 40c": ("Tecno", "Spark 40C"),
         "yuva 4": ("Lava", "Yuva 4"), "k40 pro": ("Redmi", "K40 Pro"), "rx 17 pro": ("Oppo", "RX17 Pro"),
         "wildfire e2": ("HTC", "Wildfire E2"), "wildfire x": ("HTC", "Wildfire X")}

def parse(token):
    if token.lower() in OWNER:
        return OWNER[token.lower()]
    if NOISE.search(token):
        return None
    for pattern, brand, lead in BRANDS:
        m = re.match(rf"(?:{pattern})(?![a-z])[ -]*", token, re.I)
        if not m:
            continue
        name = token[m.end():].strip()
        if not name:
            return None
        if brand == "Nothing":
            short = re.fullmatch(r"(?:phone )?\(?(\d[a-z]?)\)?(.*)", name, re.I)
            if short:
                name = f"Phone ({short[1].lower()}){short[2]}"
        if lead == "Galaxy " and name.lower().startswith("galaxy "):
            lead = ""
        return brand, lead + name
    return None  # No recognisable brand: never guess one.

def convert(archive):
    """Groups in the app's own format: {"type": ..., "brands": {brand: "a,b"}}."""
    groups, rows = [], 0
    with zipfile.ZipFile(archive) as z:
        for filename, kind in (("flat_glass_groups.csv", "flat"), ("curved_glass_groups.csv", "curved"),
                               ("cover_groups.csv", "cover")):
            path = next(n for n in z.namelist() if n.endswith("data/" + filename))
            for row in csv.DictReader(io.StringIO(z.read(path).decode("utf-8-sig"))):
                rows += 1
                brands, seen = {}, set()
                for token in split_models(row["source_group_text"]):
                    found = parse(token)
                    if not found:
                        continue
                    brand, name = found
                    key = (brand, re.sub(r"[^a-z0-9]", "", name.lower().replace("+", "plus")))
                    if key not in seen:
                        seen.add(key)
                        brands.setdefault(brand, []).append(name)
                if len(seen) > 1:
                    groups.append({"type": kind, "brands": {b: ",".join(n) for b, n in brands.items()}})
    return groups, rows

def main():
    found = sorted(glob.glob(str(ROOT / "combo_glass_cover_data*.zip")))
    if not found:
        sys.exit("Combo data zip is missing")
    new, rows = convert(found[-1])
    path = ROOT / "assets" / "data.json"
    own = json.loads(path.read_text(encoding="utf-8"))
    path.write_text(json.dumps(own + new, ensure_ascii=False), encoding="utf-8")
    kinds = {k: sum(g["type"] == k for g in new) for k in ("flat", "curved", "cover")}
    print(f"IMPORTED rows={rows} groups={len(new)} {kinds} own={len(own)}")

if __name__ == "__main__":
    main()
