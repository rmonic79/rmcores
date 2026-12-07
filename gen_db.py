#!/usr/bin/env python3
"""
Genera db.json.zip per il Downloader del MiSTer (custom database).

Scandisce _Arcade/, _Console/ e _Computer/, piu' i file fuori da quelle cartelle
elencati in EXTRA (il main dell'FM Towns nella radice della SD e lo script del
suo boot.rom), e produce il JSON con percorsi, MD5 e dimensioni, poi lo zippa.
Schema: MiSTer-devel/Downloader_MiSTer, docs/custom-databases.md.

Uso:
  python gen_db.py <sha_commit>

Il commit e' quello del ramo che CONTIENE i file (non il ramo db): finisce in
base_files_url, cosi' gli URL puntano a una revisione fissa e non cambiano
sotto i piedi degli utenti mentre scaricano.
"""
import hashlib, json, os, re, sys, time, zipfile

DB_ID = "rmonic79/rmcores"
REPO  = "rmonic79/rmcores"
ROOT  = os.path.dirname(os.path.abspath(__file__))

# I TAG SERVONO. Chi ha una riga "filter =" con termini positivi nel suo
# downloader.ini scarica SOLO cio' che contiene quei termini: un file senza tag
# non corrisponde a niente e viene saltato in silenzio, senza errori nel log.
# "arcade-cores" e' fra i termini piu' diffusi e normalizzato diventa
# "arcadecores": e' il motivo per cui i database taggati arrivano e gli altri no.
# Chiavi in minuscolo e senza - o _, come impone la specifica dei filtri.
TAG_ARCADE  = 0   # arcade / arcadecores: lo stesso indice per due termini
TAG_RMCORES = 1
TAG_MRA     = 2
TAG_CORES   = 3
TAG_RBFONLY = 4
TAG_ALTS    = 5
TAG_CONSOLE = 6   # console / consolecores: i core non arcade (NeoGeo)
TAG_COMPUTER = 7  # computer / computercores: i computer (FM Towns), in _Computer
TAGS = {"arcade": TAG_ARCADE, "arcadecores": TAG_ARCADE, "rmcores": TAG_RMCORES,
        "mra": TAG_MRA, "cores": TAG_CORES, "arcaderbfsonly": TAG_RBFONLY,
        "alternatives": TAG_ALTS,
        "console": TAG_CONSOLE, "consolecores": TAG_CONSOLE,
        "computer": TAG_COMPUTER, "computercores": TAG_COMPUTER}

# Tag in piu' per singolo core, oltre a quelli automatici. Servono a farsi
# trovare dai filtri che la gente usa davvero: il NeoGeo ufficiale e' taggato
# anche "consolecd" perche' include il Neo Geo CD, e chi filtra per quel
# termine altrimenti non lo vedrebbe. Chiave = nome del core normalizzato.
TAG_EXTRA = {"rmneogeo": ("consolecd",)}

# Le due radici scandite, con il tag di famiglia di ciascuna. Un core console
# (NeoGeo) NON va sotto _Arcade: sulla SD sta in _Console, e chi filtra per
# "console" nel downloader.ini non lo troverebbe con il tag arcade.
RADICI = (("_Arcade", TAG_ARCADE), ("_Console", TAG_CONSOLE),
          ("_Computer", TAG_COMPUTER))

# File fuori dalle radici, ognuno con il suo core e la sua famiglia. L'FM Towns
# vuole il suo main nella radice della SD (MiSTer.ini lo sceglie con main=) e lo
# script che costruisce il boot.rom e aggiunge quella sezione a MiSTer.ini.
EXTRA = (("MiSTer_FmTowns", "rmFmTownsIIMX", TAG_COMPUTER),
         ("Scripts/fmtowns_boot_rom.sh", "rmFmTownsIIMX", TAG_COMPUTER))

def tag_index(nome):
    """Indice del tag per un core, creandolo la prima volta che lo si incontra."""
    chiave = re.sub(r"[-_]", "", nome).lower()
    if chiave not in TAGS:
        TAGS[chiave] = max(TAGS.values()) + 1
    return TAGS[chiave]

def core_di(rel, full):
    """Nome del core: dal nome dell'RBF, o dal tag <rbf> dentro la MRA."""
    if rel.endswith(".rbf"):
        return os.path.basename(rel).split("_")[0]
    m = re.search(r"<rbf>([^<]+)</rbf>", open(full, encoding="utf-8", errors="replace").read())
    return m.group(1).strip() if m else None

def md5(p):
    h = hashlib.md5()
    with open(p, "rb") as f:
        for blk in iter(lambda: f.read(1 << 20), b""):
            h.update(blk)
    return h.hexdigest()

def aggiungi(files, folders, rel, full, tag_famiglia, core):
    """Voce del db per un file: MD5, dimensione, tag, tangle se e' un RBF; e
    le sue cartelle, con il tag di famiglia."""
    entry = {"hash": md5(full), "size": os.path.getsize(full)}
    tags = [tag_famiglia, TAG_RMCORES]
    if core:
        tags.append(tag_index(core))
        if core.lower().startswith("rm"):
            tags.append(tag_index(core[2:]))   # anche senza il prefisso rm
        for extra in TAG_EXTRA.get(re.sub(r"[-_]", "", core).lower(), ()):
            tags.append(tag_index(extra))
    # tangle: gli RBF sono datati, quindi se il nuovo non si scarica
    # quello vecchio NON va cancellato, o il core sparisce.
    if rel.endswith(".rbf"):
        base = os.path.basename(rel).split("_")[0].lower()
        entry["tangle"] = [base + "_core"]
        tags.append(TAG_CORES)
        if tag_famiglia == TAG_ARCADE:
            tags.append(TAG_RBFONLY)
    elif rel.endswith(".mra"):
        tags.append(TAG_MRA)
        if "/_alternatives/" in rel:
            tags.append(TAG_ALTS)
    entry["tags"] = sorted(set(tags))
    files[rel] = entry
    d = os.path.dirname(rel)
    while d and d not in folders:
        folders[d] = {"tags": [tag_famiglia, TAG_RMCORES]}
        d = os.path.dirname(d)

def main():
    if len(sys.argv) != 2:
        print(__doc__); return 1
    sha = sys.argv[1]
    files, folders = {}, {}
    for radice, tag_famiglia in RADICI:
        base_dir = os.path.join(ROOT, radice)
        if not os.path.isdir(base_dir):
            continue
        for dp, dn, fn in os.walk(base_dir):
            for f in fn:
                full = os.path.join(dp, f)
                rel  = os.path.relpath(full, ROOT).replace(os.sep, "/")
                aggiungi(files, folders, rel, full, tag_famiglia, core_di(rel, full))
    for rel, core, tag_famiglia in EXTRA:
        full = os.path.join(ROOT, rel)
        if not os.path.isfile(full):
            print("!! manca " + rel); return 1
        aggiungi(files, folders, rel, full, tag_famiglia, core)
    db = {
        "v": 1,
        "db_id": DB_ID,
        "timestamp": int(time.time()),
        "base_files_url": "https://raw.githubusercontent.com/%s/%s/" % (REPO, sha),
        "files": files,
        "folders": dict(sorted(folders.items())),
        "tag_dictionary": dict(sorted(TAGS.items())),
    }
    out_json = os.path.join(ROOT, "db.json")
    with open(out_json, "w", encoding="utf-8") as f:
        json.dump(db, f, indent=1, ensure_ascii=False, sort_keys=True)
    with zipfile.ZipFile(os.path.join(ROOT, "db.json.zip"), "w", zipfile.ZIP_DEFLATED) as z:
        z.write(out_json, "db.json")
    print("%d file, %d cartelle -> db.json.zip" % (len(files), len(folders)))
    for k in sorted(files):
        print("   ", k)
    return 0

if __name__ == "__main__":
    sys.exit(main())
