import io
import json
from pathlib import Path
import tempfile
import unittest
import zipfile
from scripts.restore import restore, read_snapshot, LIMIT


def archive(path, data):
    blob = io.BytesIO()
    with zipfile.ZipFile(blob, "w", compression=zipfile.ZIP_DEFLATED) as file:
        file.writestr(path, data)
    return blob.getvalue()


class RestoreTest(unittest.TestCase):
    def test_only_previous_matching_runs(self):
        def item(n):
            return dict(id=n, created_at=str(n), name="snapshot", expired=False, size_in_bytes=40,
                        workflow_run=dict(id=n, head_repository_id=10, head_branch="main"))

        entries = [item(n) for n in range(1, 8)]
        entries[2]["expired"] = True
        entries[3]["workflow_run"]["head_branch"] = "other"
        entries[4]["workflow_run"]["head_repository_id"] = 11
        entries[5]["name"] = "other"

        def fetch(path):
            if path == "artifacts?name=snapshot&per_page=100":
                return json.dumps({"artifacts": entries})
            self.assertEqual("artifacts/2/zip", path)
            return archive("trend.json", b"[]")

        with tempfile.TemporaryDirectory() as prior:
            restore(dict(PRIOR=prior, HISTORY="1", GITHUB_REF_NAME="main", GITHUB_RUN_ID="7",
                         HISTORY_NAME="snapshot", HEAD_REPOSITORY_ID="10"), fetch)
            self.assertEqual((Path(prior) / "2.json").read_bytes(), b"[]")

    def test_unsafe_snapshot(self):
        for blob in [archive("../trend.json", b"[]"), archive("trend.json", b"x" * (LIMIT + 1))]:
            with self.assertRaises(ValueError):
                read_snapshot(blob)
