"""Exercise CSV download and cache semantics without network access."""
import io
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import evaluate


class CsvCacheTests(unittest.TestCase):
    def test_normalize_once(self):
        for ending in (b"\r", b"\r\n", b"\n"):
            data = b"\xef\xbb\xbf" + ending.join([b"header", b"", b"value", b""])
            self.assertEqual(evaluate.normalized_csv(data), "header\n\nvalue\n")

    def test_download_and_cached_reads_agree(self):
        data = b"header\r\nvalue\r\n"
        with TemporaryDirectory() as directory, patch.object(evaluate, "ROOT", Path(directory)):
            cache = Path(directory) / "_build" / "evaluation" / evaluate.REVISION
            cache.mkdir(parents=True)
            (cache / "HDFS.csv").write_bytes(data.replace(b"\n", b"\r\n"))
            with patch.object(evaluate, "urlopen", return_value=io.BytesIO(data)) as request:
                self.assertEqual(evaluate.fetch_csv("HDFS"), "header\nvalue\n")
                self.assertEqual(evaluate.source_bytes("HDFS"), data)
                self.assertEqual(evaluate.fetch_csv("HDFS"), "header\nvalue\n")
                request.assert_called_once()
            with patch.object(evaluate, "urlopen", return_value=io.BytesIO(b"fresh\n")):
                self.assertEqual(evaluate.source_bytes("HDFS", fresh=True), b"fresh\n")
                self.assertEqual(evaluate.source_bytes("HDFS"), b"fresh\n")


if __name__ == "__main__":
    unittest.main()
