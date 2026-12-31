"""Records people reading the assistant's sentences, and scores a recognizer on them.

    python3 test/exam/speech/kit.py record                 # opens the recording page on this computer
    python3 test/exam/speech/kit.py status
    python3 test/exam/speech/kit.py delete p-ab12cd        # everything of one person
    python3 test/exam/speech/kit.py score --name now       # QAZSTT_URL, QAZSTT_KEY
    python3 test/exam/speech/kit.py score --name other --texts heard.tsv   # file<TAB>text, from any recognizer

Voices stay out of git, in ~/uisal-voices (or --folder). docs/ai/语音考试.md
"""
import argparse
import json
import os
import re
import secrets
import shutil
import sys
import time
import unicodedata
import urllib.error
import urllib.request
import webbrowser
from collections import Counter, defaultdict
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
CODE = re.compile(r"p-[0-9a-f]{6}")
PLACES = ("quiet", "site")
MAX_CLIP = 2_000_000  # a minute of 16 kHz PCM16


def sentences():
    rows = [l.split("\t") for l in (HERE / "sentences.tsv").read_text("utf-8").splitlines() if l and l[0] != "#"]
    return {i: {"id": i, "lang": lang, "case": case, "text": text} for i, lang, case, text in rows}


def terms():
    return [l.strip() for l in (HERE / "terms.txt").read_text("utf-8").splitlines() if l.strip() and l[0] != "#"]


# ---- the text of a sentence: words, numbers, sizes, building words

NUMBERS = {w: n for n, ws in {
    0: "ноль нөл", 1: "бір один одна одно одну", 2: "екі два две двух", 3: "үш три трёх трех", 4: "төрт четыре",
    5: "бес пять", 6: "алты шесть", 7: "жеті семь", 8: "сегіз восемь", 9: "тоғыз девять", 10: "он десять",
    12: "двенадцать", 13: "тринадцать", 14: "четырнадцать", 15: "пятнадцать", 20: "жиырма двадцать",
    30: "отыз тридцать", 40: "қырық сорок", 50: "елу пятьдесят", 60: "алпыс шестьдесят", 70: "жетпіс семьдесят",
    80: "сексен восемьдесят", 90: "тоқсан девяносто", 100: "жүз сто"}.items() for w in ws.split()}
MILLION = ("миллион",)
HALF = ("жарым", "половиной")
UNITS = (("миллиметр", 1), ("мм", 1), ("сантиметр", 10), ("см", 10), ("полметр", 0), ("метр", 1000), ("м", 1000))
# Numbers with an ending ("онға", "төртке"): the ending is dropped.
ENDINGS = ("ға", "ге", "қа", "ке", "ді", "ды", "ті", "ты", "мен", "ден", "дан")


def words(text):
    text = unicodedata.normalize("NFC", text).lower().replace("ё", "е")
    text = re.sub(r"(\d)[.,](\d)", r"\1·\2", text)
    text = re.sub(r"(\d)(?=[^\W\d])", r"\1 ", text)
    return re.sub(r"[^\w·]+", " ", text).split()


def _number(w):
    if re.fullmatch(r"\d+(·\d+)?", w):
        return float(w.replace("·", "."))
    for end in ("",) + ENDINGS:
        if w.endswith(end) and (stem := w[: len(w) - len(end)]) in NUMBERS:
            return float(NUMBERS[stem])
    return None


def _unit(w):
    for u, mm in UNITS:
        if w == u or (len(u) > 2 and w.startswith(u)):
            return mm
    return None


def numbers(text):
    """The numbers of a sentence, however written, and its sizes in millimetres."""
    ws, found, sizes, i = words(text), [], [], 0
    while i < len(ws):
        if _unit(ws[i]) == 0:  # полметра
            sizes.append(500.0)
        elif ws[i] in ("жарты",) and i + 1 < len(ws) and _unit(ws[i + 1]):
            sizes.append(.5 * _unit(ws[i + 1]))
            i += 1
        elif (n := _number(ws[i])) is not None:
            # "он төрт" is one number, "екі сексен" and "2,80" are two.
            while i + 1 < len(ws) and (m := _number(ws[i + 1])) is not None and 0 < m < 10 and n >= 10 and n % 10 == 0:
                n, i = n + m, i + 1
            j = i + 1
            if j < len(ws) and ws[j] == "с" and j + 1 < len(ws):
                j += 1
            if j < len(ws) and ws[j] in HALF:
                n, i = n + .5, j
            if i + 1 < len(ws) and ws[i + 1].startswith(MILLION):
                n, i = n * 1e6, i + 1
            whole, part = int(n), round(n * 100) % 100
            if part and part != 50 or re.search(r"·\d\d$", ws[i]):
                found += [float(whole), float(part)]
            else:
                found.append(n)
            if i + 1 < len(ws) and _unit(ws[i + 1]):
                sizes.append(n * _unit(ws[i + 1]))
                i += 1
        i += 1
    return found, sizes


def building_words(text, stems):
    plain = " " + " ".join(words(text))
    return [s for s in stems if " " + " ".join(words(s)) in plain]


def distance(a, b):
    prev = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        cur = [i]
        for j, y in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x != y)))
        prev = cur
    return prev[-1]


def kept(want, got):
    """How many of want are also in got, each counted once."""
    return sum((Counter(want) & Counter(got)).values())


def compare(want, got, stems):
    (wn, ws), (gn, gs) = numbers(want), numbers(got)
    wt = building_words(want, stems)
    return {"words": [distance(words(want), words(got)), len(words(want))],
            "numbers": [kept(wn, gn), len(wn)], "sizes": [kept(ws, gs), len(ws)],
            "terms": [kept(wt, building_words(got, stems)), len(wt)]}


def summary(rows):
    total = lambda k, i: sum(r[k][i] for r in rows)
    out = {"n": len(rows), "word errors": total("words", 0) / max(1, total("words", 1))}
    for k in ("numbers", "sizes", "terms"):
        out[k + " right"] = total(k, 0) / total(k, 1) if total(k, 1) else None
    return out


# ---- the voices on disk: consents/CODE.json, clips/CODE/PLACE/SENTENCE.wav, scores/NAME/

class Store:
    def __init__(self, folder):
        self.dir = Path(folder).expanduser().resolve()
        if any((p / ".git").exists() for p in (self.dir, *self.dir.parents)):
            sys.exit("the voices may not lie inside a git repository: choose another --folder")

    def consent(self, code):
        if not CODE.fullmatch(code):
            raise ValueError("no such code")
        return self.dir / "consents" / f"{code}.json"

    def join(self, name):
        code = "p-" + secrets.token_hex(3)
        file = self.consent(code)
        file.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        file.write_text(json.dumps({"code": code, "name": name, "signed": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
                                    "text": (HERE / "consent.txt").read_text("utf-8")}, ensure_ascii=False, indent=1))
        file.chmod(0o600)
        return code

    def list_for(self, code):
        """List a or b, by turns, and the same one at every visit."""
        codes = sorted((json.loads(f.read_text())["signed"], f.stem) for f in (self.dir / "consents").glob("p-*.json"))
        which = "ab"[[c for _, c in codes].index(code) % 2] if not (d := self.clips(code)) else d[0].stem[0]
        return [s for s in sentences().values() if s["id"][0] == which]

    def clips(self, code="*"):
        return sorted((self.dir / "clips").glob(f"{code}/*/*.wav"))

    def save(self, code, place, sentence, wav):
        if not self.consent(code).exists():
            raise ValueError("no consent")
        if place not in PLACES or sentence not in sentences():
            raise ValueError("no such sentence")
        if not (wav[:4] == b"RIFF" and wav[8:12] == b"WAVE" and 16_000 < len(wav) <= MAX_CLIP):
            raise ValueError("Тым қысқа не тым ұзын · Слишком коротко или длинно")
        file = self.dir / "clips" / code / place / f"{sentence}.wav"
        file.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        file.write_bytes(wav)

    def delete(self, code):
        """The voice, the consent with the name, and the texts heard in every score."""
        consent, n = self.consent(code), len(self.clips(code))
        if not consent.exists() and not n:
            raise ValueError("no such code")
        consent.unlink(missing_ok=True)  # first: a page still open can save no more
        if (self.dir / "clips" / code).exists():
            shutil.rmtree(self.dir / "clips" / code)
        # Rows of the scores, and of the exam run on what was heard, with its logs.
        for file in [f for f in (self.dir / "scores").rglob("*") if f.suffix in (".jsonl", ".txt")]:
            file.write_text("".join(l + "\n" for l in file.read_text("utf-8").splitlines() if code not in l))
        for file in (self.dir / "scores").glob("*/cases.json"):
            file.write_text(json.dumps([c for c in json.loads(file.read_text("utf-8")) if f"~{code}~" not in c["id"]],
                                       ensure_ascii=False))
        return n


def record(store, port):
    token = secrets.token_urlsafe(16)

    class Page(BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def answer(self, code, body, kind):
            self.send_response(code)
            self.send_header("Content-Type", kind + "; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            file = {"/": "page.html", "/consent": "consent.txt"}.get(self.path)
            if file is None:
                return self.answer(404, b"", "text/plain")
            self.answer(200, (HERE / file).read_bytes(), "text/html" if file == "page.html" else "text/plain")

        def do_POST(self):
            try:
                size = int(self.headers.get("Content-Length", 0))
                if size > MAX_CLIP or not secrets.compare_digest(self.headers.get("X-Kit", ""), token):
                    raise ValueError("refused")
                body = self.rfile.read(size)
                if self.path == "/clip":
                    store.save(self.headers["X-Code"], self.headers["X-Place"], self.headers["X-Sentence"], body)
                    out = {}
                elif self.path == "/start":
                    q = json.loads(body)
                    code = q["code"]
                    if code:
                        if not store.consent(code).exists():
                            raise ValueError("Код табылмады · Код не найден")
                    elif q["agree"] is True and len(q["name"]) > 2:
                        code = store.join(q["name"])
                    else:
                        raise ValueError("no consent")
                    out = {"code": code, "sentences": store.list_for(code)}
                else:
                    raise ValueError("refused")
                self.answer(200, json.dumps(out, ensure_ascii=False).encode(), "application/json")
            except (ValueError, KeyError) as e:
                self.answer(400, str(e).encode(), "text/plain")

    server = ThreadingHTTPServer(("127.0.0.1", port), Page)
    url = f"http://127.0.0.1:{server.server_port}/#{token}"
    print("recording page:", url, "\nCtrl-C to stop")
    webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


def transcribe(url, key, audio):
    req = urllib.request.Request(url.rstrip("/") + "/v1/transcribe", audio,
                                 {"Authorization": "Bearer " + key, "Content-Type": "application/octet-stream"})
    for wait in (2, 5, 10, None):  # 503 while its engines are busy
        try:
            return json.load(urllib.request.urlopen(req, timeout=60))["text"]
        except urllib.error.HTTPError as e:
            if e.code != 503 or wait is None:
                raise
            time.sleep(wait)


def score(store, name, texts):
    if not re.fullmatch(r"\w[\w.-]*", name):
        sys.exit("--name: letters and digits only")
    all_sentences, stems, rows, cases = sentences(), terms(), [], []
    exam = {c["id"]: c for c in json.loads((HERE.parent / "cases" / "dev.json").read_text("utf-8"))}
    heard = dict(l.split("\t", 1) for l in Path(texts).read_text("utf-8").splitlines()) if texts else None
    for clip in store.clips():
        s, code, place = all_sentences[clip.stem], clip.parts[-3], clip.parts[-2]
        t = time.time()
        got = heard.get(str(clip.relative_to(store.dir / "clips")), "") if texts else transcribe(
            os.environ["QAZSTT_URL"], os.environ["QAZSTT_KEY"], clip.read_bytes())
        rows.append({"person": code, "place": place, "lang": s["lang"], "sentence": s["id"], "want": s["text"],
                     "got": got, "seconds": None if texts else round(time.time() - t, 3),
                     **compare(s["text"], got, stems)})
        # The same case as heard: scripts/assistant_exam.sh says what house it makes.
        cases.append({**exam[s["case"]], "id": f"{s['id']}~{code}~{place}", "tags": [s["lang"], place],
                      "say": [got or "…"]})
    if not rows:
        sys.exit("no recordings yet")
    out = store.dir / "scores" / name
    out.mkdir(parents=True, exist_ok=True)
    (out / "rows.jsonl").write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows))
    (out / "cases.json").write_text(json.dumps(cases, ensure_ascii=False))
    people = {r["person"] for r in rows}
    if len(people) < 10:
        print(f"only {len(people)} people: too few to choose a recognizer by")
    groups = defaultdict(list)
    for r in rows:
        for k in ("all", r["lang"], r["place"], r["lang"] + " " + r["place"]):
            groups[k].append(r)
    for k, g in groups.items():
        print(f"{k:14}", "  ".join(f"{a} {'-' if b is None else b if a == 'n' else format(b, '.1%')}"
                                   for a, b in summary(g).items()))
    each = [summary([r for r in rows if r["person"] == p])["word errors"] for p in people]
    print(f"word errors by person: {min(each):.1%} to {max(each):.1%}")
    print(f"the house it makes: scripts/assistant_exam.sh --cases {out / 'cases.json'}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("do", choices=["record", "status", "delete", "score"])
    p.add_argument("code", nargs="?")
    p.add_argument("--folder", default="~/uisal-voices")
    p.add_argument("--port", type=int, default=0)
    p.add_argument("--name", default="now")
    p.add_argument("--texts")
    a = p.parse_args()
    store = Store(a.folder)
    if a.do == "record":
        record(store, a.port)
    elif a.do == "status":
        for f in sorted((store.dir / "consents").glob("p-*.json")):
            n = Counter(c.parts[-2] for c in store.clips(f.stem))
            print(f.stem, *(f"{p} {n[p]}/30" for p in PLACES))
    elif a.do == "delete":
        if not a.code or input(f"Delete everything of {a.code}? Type the code again: ") != a.code:
            sys.exit("nothing deleted")
        print("deleted", store.delete(a.code), "recordings")
    else:
        score(store, a.name, a.texts)


if __name__ == "__main__":
    main()
