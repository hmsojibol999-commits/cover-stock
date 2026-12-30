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
    (r"sam[sa]ung(?: galaxy)?", "Samsung", "Galaxy "), (r"galaxy", "Samsung", "Galaxy "),
    (r"(?:apple )?iphone", "iPhone", ""), (r"(?:apple )?ipad", "iPad", ""),
    (r"(?:google )?pixel", "Google Pixel", ""), (r"(?:motorola )?moto", "Motorola", "Moto "),
    (r"motorola", "Motorola", ""), (r"(?:one ?plus|1\+)", "OnePlus", ""), (r"nord", "OnePlus", "Nord "),
    (r"(?:huawei )?hono[re]r?", "Honor", ""), (r"huawei", "Huawei", ""), (r"(?:rea?lme )?narzo", "Realme", "Narzo "),
    (r"rea?lme", "Realme", ""), (r"oppo", "Oppo", ""), (r"vivo", "Vivo", ""), (r"tecno|tenoc", "Tecno", ""),
    (r"infinix|inifinix|inifinx|infinx|infini", "Infinix", ""), (r"itel", "Itel", ""),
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

def parse(token):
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
    groups, skipped, rows = [], [], 0
    with zipfile.ZipFile(archive) as z:
        for filename, item_type, title in FILES:
            path = next(n for n in z.namelist() if n.endswith("data/" + filename))
            for row in csv.DictReader(io.StringIO(z.read(path).decode("utf-8-sig"))):
                rows += 1
                members = {}
                for token in split_models(row["source_group_text"]):
                    found = parse(token)
                    if not found:
                        skipped.append(token)
                        continue
                    brand, name = found
                    key = (brand, re.sub(r"[^a-z0-9]", "", name.lower().replace("+", "plus")))
                    tablet = brand == "iPad" or re.search(r"\b(tab|pad)\b", name, re.I)
                    members[key] = {"brand": brand, "model": name, **({"deviceKind": "TABLET"} if tablet else {})}
                if len(members) < 2:
                    continue
                groups.append({"itemType": item_type, "label": f"{title} {row['group_id']}",
                               "confidence": "NINETY", "evidenceUrls": [row["source_url"]],
                               "evidenceNote": f"{row['source']} public list, not tested on a real phone.",
                               "members": list(members.values())})
    return groups, skipped, rows

def main():
    found = sorted(glob.glob(str(ROOT / "**" / "combo_glass_cover_data*.zip"), recursive=True))
    if not found:
        print("No combo data zip in the repository; nothing to import.")
        return
    groups, skipped, rows = convert(found[-1])
    if not groups:
        sys.exit("Combo zip produced no groups")
    path = ROOT / "assets" / "compatibility_catalog.json"
    catalog = json.loads(path.read_text(encoding="utf-8"))
    catalog["groups"] += groups
    catalog["catalogVersion"] += f"+combo-{len(groups)}"
    path.write_text(json.dumps(catalog, ensure_ascii=False), encoding="utf-8")
    models = {(m["brand"], m["model"].lower()) for g in groups for m in g["members"]}
    print(f"rows={rows} groups={len(groups)} models={len(models)} skipped={len(skipped)}")

if __name__ == "__main__":
    main()
