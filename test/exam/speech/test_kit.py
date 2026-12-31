import contextlib
import io
import json
import tempfile
import unittest
from collections import Counter
from pathlib import Path

import kit

WAV = b"RIFF\0\0\0\0WAVE" + b"\0" * 20_000


class Lists(unittest.TestCase):
    def test_everybody_reads_thirty_and_each_has_its_case(self):
        rows = kit.sentences().values()
        self.assertEqual(Counter((s["id"][0], s["lang"]) for s in rows),
                         {(a, l): 10 for a in "ab" for l in ("kk", "ru", "mixed")})
        cases = {c["id"]: c for c in json.loads((kit.HERE.parent / "cases/dev.json").read_text("utf-8"))}
        for s in rows:
            self.assertEqual(len(cases[s["case"]]["say"]), 1, s["id"])

    def test_every_building_word_is_read_by_somebody(self):
        text = " ".join(s["text"] for s in kit.sentences().values())
        said = kit.building_words(text, kit.terms())
        self.assertGreater(len(said), .8 * len(kit.terms()))


class Numbers(unittest.TestCase):
    def test_written_and_spoken_numbers_are_the_same(self):
        for spoken, written in [("қабат биіктігін үш жарым метр қыл", "қабат биіктігін 3,5 метр қыл"),
                                ("он төрт метр", "14 м"), ("елу сантиметр", "50 см"), ("два восемьдесят", "2,80"),
                                ("двенадцать на тринадцать", "12 на 13"), ("төртке бес", "4-ке 5"),
                                ("үш с половиной метр", "3.5 м"), ("он миллион", "10 миллион"),
                                ("три метра десять", "3 метра 10")]:
            self.assertEqual(kit.numbers(spoken), kit.numbers(written), spoken)
        self.assertEqual(kit.numbers("подвинь на полметра")[1], [500])
        self.assertEqual(kit.numbers("жарты метр кеңейт")[1], [500])

    def test_a_wrong_number_is_seen(self):
        r = kit.compare("сделай окно два метра", "сделай окно три метра", kit.terms())
        self.assertEqual((r["numbers"], r["sizes"], r["terms"], r["words"]), ([0, 1], [0, 1], [1, 1], [1, 4]))


class Voices(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.store = kit.Store(tmp.name)

    def test_no_voice_without_consent(self):
        for code in ("p-000000", "../../x", ""):
            with self.assertRaises(ValueError):
                self.store.save(code, "quiet", "a-kk-01", WAV)
        self.assertEqual(self.store.clips(), [])

    def test_lists_take_turns_and_stay(self):
        codes = [self.store.join("Test Person") for _ in range(2)]
        lists = [self.store.list_for(c)[0]["id"][0] for c in codes]
        self.assertEqual(sorted(lists), ["a", "b"])
        self.store.save(codes[1], "quiet", self.store.list_for(codes[1])[0]["id"], WAV)
        self.store.delete(codes[0])
        self.assertEqual(self.store.list_for(codes[1])[0]["id"][0], lists[1])

    def test_scored_then_deleted_leaves_nothing_of_the_person(self):
        gone, stays = self.store.join("Gone Person"), self.store.join("Other Person")
        for code in (gone, stays):
            self.store.save(code, "site", "a-ru-01", WAV)
        texts = self.store.dir / "heard.tsv"
        texts.write_text(f"{gone}/site/a-ru-01.wav\tсделай крышу четырехскатной\n{stays}/site/a-ru-01.wav\tкрышу\n")
        with contextlib.redirect_stdout(io.StringIO()) as said:
            kit.score(self.store, "x", str(texts))
        self.assertIn("only 2 people", said.getvalue())
        texts.unlink()
        cases = json.loads((self.store.dir / "scores/x/cases.json").read_text())
        self.assertEqual(cases[0]["accept"], [[["design.set_roof", {"type": "hip"}]]])
        self.assertEqual(self.store.delete(gone), 1)
        left = [f for f in self.store.dir.rglob("*") if f.is_file()]
        self.assertFalse([f for f in left if gone in str(f) or gone in f.read_text("utf-8", "ignore")])
        self.assertTrue(any(stays in str(f) for f in left))

    def test_voices_never_lie_in_a_repository(self):
        with self.assertRaises(SystemExit):
            kit.Store(Path(__file__).parent)


if __name__ == "__main__":
    unittest.main()
