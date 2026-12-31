"""What an adversarial review of kit.py on 2026-12-31 got through."""
import contextlib
import io
import shutil
import tempfile
import unittest
from unittest import mock

import kit

WAV = b"RIFF\0\0\0\0WAVE" + b"\0" * 20_000


class Deletion(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.store = kit.Store(tmp.name)
        self.code = self.store.join("Gone Person")
        self.store.save(self.code, "site", "a-ru-01", WAV)

    def traces(self):
        return [str(f.relative_to(self.store.dir)) for f in self.store.dir.rglob("*") if f.is_file()
                and (self.code in str(f) or self.code in f.read_text("utf-8", "ignore"))]

    def test_a_score_named_with_dots_is_deleted_too(self):
        texts = self.store.dir / "heard.tsv"
        texts.write_text(f"{self.code}/site/a-ru-01.wav\tсделай крышу\n")
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                kit.score(self.store, "..", str(texts))
        except SystemExit:
            pass  # refusing the name is a fix
        texts.unlink()
        self.store.delete(self.code)
        self.assertEqual(self.traces(), [])

    def test_a_clip_sent_while_deleting_does_not_stay(self):
        real = shutil.rmtree

        def rmtree(path):
            real(path)
            self.store.save(self.code, "site", "a-ru-02", WAV)  # the page is still open

        with mock.patch("shutil.rmtree", rmtree):
            try:
                self.store.delete(self.code)
            except ValueError:
                pass  # refusing the clip is a fix
        self.assertEqual(self.traces(), [])


if __name__ == "__main__":
    unittest.main()
