"""Install reference data independently of member records. One process owns the refresh."""
import contextlib
import datetime
import json
import os
from pathlib import Path
import re
import shutil
import sqlite3
import tempfile
import threading
from urllib.request import urlopen
from zipfile import ZipFile

import ijson

ROOT = Path(os.getenv("FAMILYRX_DATA", "/data/database")).parent / "catalogs"
KINDS = ("rxnorm", "icd10cm", "ndc")
lock = threading.Lock()
states = {}

def get_json(url):
    with urlopen(url, timeout=90) as response:
        return json.load(response)

@contextlib.contextmanager
def archive(url):
    with tempfile.TemporaryFile(dir=ROOT) as tmp:
        with urlopen(url, timeout=120) as src:
            shutil.copyfileobj(src, tmp)
        with ZipFile(tmp) as z:
            yield z

def terms(kind):
    if kind == "rxnorm":
        for tty in ("SCD", "SBD", "IN", "BN"):
            data = get_json("https://rxnav.nlm.nih.gov/REST/Prescribe/allconcepts.json?tty="+tty)
            for concept in data["minConceptGroup"]["minConcept"]:
                yield concept["rxcui"], concept["name"]
    elif kind == "icd10cm":
        with archive("https://www.cms.gov/files/zip/2027-code-descriptions-tabular-order.zip") as z:
            filename = next(n for n in z.namelist() if Path(n).name=="icd10cm_codes_2027.txt")
            with z.open(filename) as src:
                for line in src:
                    code, label = line.decode("cp1252").strip().split(None, 1)
                    yield code[:3]+("."+code[3:] if len(code)>3 else ""), label
    else:
        with archive("https://download.open.fda.gov/drug/ndc/drug-ndc-0001-of-0001.json.zip") as z:
            with z.open(next(n for n in z.namelist() if n.endswith(".json"))) as src:
                for product in ijson.items(src,"results.item"):
                    label = product.get("brand_name") or product.get("generic_name")
                    if label:
                        for package in product.get("packaging",[]):
                            if package.get("package_ndc"):
                                yield package["package_ndc"], label

def refresh_all(missing_only):
    try:
        ROOT.mkdir(parents=True,exist_ok=True)
        for kind in KINDS:
            target = ROOT / (kind+".db")
            if missing_only and target.exists():
                continue
            staged = target.with_suffix(".staging")
            try:
                states[kind]="Downloading"
                staged.unlink(missing_ok=True)
                with contextlib.closing(sqlite3.connect(staged)) as db:
                    db.execute("CREATE VIRTUAL TABLE terms USING fts5(code,label)")
                    db.executemany("INSERT INTO terms VALUES(?,?)",terms(kind))
                    count=db.execute("SELECT count(*) FROM terms").fetchone()[0]
                    if count < 1000:
                        raise ValueError("Incomplete catalog")
                    db.execute("CREATE TABLE metadata(count INTEGER,installed TEXT)")
                    db.execute("INSERT INTO metadata VALUES(?,?)",(count,datetime.datetime.now(datetime.timezone.utc).isoformat()))
                    db.commit()
                    if db.execute("PRAGMA quick_check").fetchone()[0]!="ok":
                        raise ValueError("Catalog integrity check failed")
                os.replace(staged,target)
                states[kind]="Ready"
            except Exception as exc:
                staged.unlink(missing_ok=True)
                states[kind]="Download failed; retry in Settings"
                print(f"Catalog import failed for {kind}: {type(exc).__name__}",flush=True)
    finally:
        lock.release()

def start(missing_only=False):
    if lock.acquire(blocking=False):
        threading.Thread(target=refresh_all,args=(missing_only,),daemon=True).start()

def status():
    result={}
    for kind in KINDS:
        path=ROOT/(kind+".db")
        count=0
        if path.is_file():
            with contextlib.closing(sqlite3.connect(path)) as db:
                count=db.execute("SELECT count FROM metadata").fetchone()[0]
        result[kind]={"state":states.get(kind,"Ready" if count else "Waiting"),"count":count}
    return result

# Only collapse plain oral tablets/capsules with one explicitly stated strength.
# Preserve salts, brands, release mechanism and duration. Complex forms stay verbatim.
ORAL_SOLID = re.compile(
    r"(?:(?P<hours>[0-9]+) HR )?(?P<drug>[A-Za-z][A-Za-z -]*?) "
    r"(?P<strength>[0-9]+(?:[.][0-9]+)? (?:MG|MCG|GM)) "
    r"(?:(?P<release>Extended Release|Delayed Release) )?Oral (?P<form>Tablet|Capsule)"
    r"(?: (?P<brand>\[[^\]]+\]))?", re.I)

def oral_label(label):
    m=ORAL_SOLID.fullmatch(label)
    if not m:
        return None
    release={"extended release":" ER","delayed release":" DR"}.get((m["release"] or "").lower(),"")
    duration=f' ({m["hours"]} hr)' if m["hours"] else ""
    brand=" "+m["brand"] if m["brand"] else ""
    return f'{m["drug"]}{release}{duration}{brand}'

COMMON_CONDITIONS = {
    "bipolar": ["Bipolar I disorder", "Bipolar II disorder"],
    "adhd": ["ADHD"],
    "attention deficit": ["ADHD"],
    "tachycardia": ["Tachycardia"],
    "ptsd": ["PTSD"],
    "post traumatic stress": ["PTSD"],
    "post-traumatic stress": ["PTSD"],
}

def plain_condition(label):
    name=label.split(",",1)[0].strip()
    name=re.split(r"\s+(?:with|without|due to|associated with|in remission|current episode|mild|moderate|severe)\b",name,maxsplit=1,flags=re.I)[0].strip()
    if len(name)>65 or name.casefold().startswith(("other ","unspecified ")):
        return ""
    return name

def search(kind,query):
    path=ROOT/(kind+".db")
    if kind=="icd10cm":
        term=query.strip().casefold()
        for alias,names in COMMON_CONDITIONS.items():
            if len(term)>=2 and alias.startswith(term):
                return [{"code":"","label":name} for name in names]
    if kind=="rxnorm":
        query=re.sub(r"\bER\b","extended release",query,flags=re.I)
        query=re.sub(r"\bDR\b","delayed release",query,flags=re.I)
    tokens=re.findall(r"[^\W_]+",query[:120],re.UNICODE)[:8]
    if not tokens or not path.is_file():
        return []
    match=" AND ".join('"'+term+'"*' for term in tokens)
    with contextlib.closing(sqlite3.connect(path)) as db:
        results={}
        for code,label in db.execute("SELECT code,label FROM terms WHERE terms MATCH ? ORDER BY rank LIMIT 1500",(match,)):
            display=re.sub(r"^NDA[0-9]+\s+", "", label, flags=re.I) if kind=="rxnorm" else plain_condition(label) if kind=="icd10cm" else label
            if not display:
                continue
            parsed=ORAL_SOLID.fullmatch(display) if kind=="rxnorm" else None
            simple=oral_label(display) if parsed else None
            identity=("name",(simple or display).casefold()) if kind in ("rxnorm","icd10cm") else ("code",code)
            if identity not in results:
                if len(results)>=12:
                    continue
                results[identity]={"code":"" if simple or kind=="icd10cm" else code,"label":simple or display}
            if parsed:
                results[identity]["code"]=""
                form=parsed["form"].capitalize()
                forms=results[identity].setdefault("forms",[])
                if not any(item["code"]==code for item in forms):
                    forms.append({"label":form,"code":code,"strength":parsed["strength"].lower()})
        return list(results.values())
