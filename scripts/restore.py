"""Fetch bounded JSON snapshots only. This step precedes all benchmark code."""
import io
import json
import os
from pathlib import Path
import subprocess
import zipfile

LIMIT = 1024 * 1024


def api(endpoint):
    path = f"repos/{os.environ['GITHUB_REPOSITORY']}/actions/{endpoint}"
    return subprocess.check_output(["gh", "api", path], timeout=15, cwd=os.environ["PRIOR"])


def read_snapshot(blob):
    if len(blob) > LIMIT:
        raise ValueError("oversize archive")
    with zipfile.ZipFile(io.BytesIO(blob)) as archive:
        if archive.namelist() != ["trend.json"]:
            raise ValueError("unexpected artifact contents")
        entry = archive.getinfo("trend.json")
        if entry.file_size > LIMIT:
            raise ValueError("oversize snapshot")
        return archive.read(entry)


def restore(env, fetch=api):
    name = env["HISTORY_NAME"]
    entries = json.loads(fetch(f"artifacts?name={name}&per_page=100"))["artifacts"]
    branch = env.get("GITHUB_HEAD_REF") or env["GITHUB_REF_NAME"]
    saved = set()
    for item in sorted(entries, key=lambda x: x["created_at"], reverse=True):
        run = item.get("workflow_run") or {}
        run_id = str(run.get("id"))
        if (item["expired"] or item["size_in_bytes"] > LIMIT or item["name"] != name
                or not run_id.isdecimal() or run_id == env["GITHUB_RUN_ID"] or run_id in saved
                or run.get("head_branch") != branch
                or str(run.get("head_repository_id")) != env["HEAD_REPOSITORY_ID"]):
            continue
        try:
            data = read_snapshot(fetch(f"artifacts/{int(item['id'])}/zip"))
            (Path(env["PRIOR"]) / f"{run_id}.json").write_bytes(data)
            saved.add(run_id)
        except (OSError, ValueError, RuntimeError, zipfile.BadZipFile, subprocess.SubprocessError):
            print("::warning::Skipping unavailable or invalid Professor Vim history artifact")
        if len(saved) >= int(env["HISTORY"]):
            break
    print(f"Retrieved {len(saved)} previous Professor Vim runs")


if __name__ == "__main__":
    try:
        restore(os.environ)
    except (OSError, KeyError, ValueError, subprocess.SubprocessError):
        raise SystemExit("Could not list previous benchmark artifacts") from None
