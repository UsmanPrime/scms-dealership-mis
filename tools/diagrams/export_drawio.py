"""Export the actual draw.io pages. The installed CLI uses 1-based page indexes."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--drawio", default=os.environ.get("DRAWIO_EXE", r"D:\tools\drawio\draw.io.exe"))
    parser.add_argument("--pages", nargs="*", type=int)
    parser.add_argument("--profile", default=os.environ.get("DRAWIO_PROFILE"))
    args = parser.parse_args()
    source = ROOT / "01_ERD/ERD.drawio"
    preview = Path(os.environ.get("SCMS_LOCAL_ROOT", r"D:\SCMS_Local")) / "temp" / "scms-final-erd-review"
    preview.mkdir(parents=True, exist_ok=True)
    diagrams = ET.parse(source).getroot().findall("diagram")
    commands = []
    profile = args.profile or str(preview / "drawio-profile")

    def run(options):
        command = [args.drawio, "--disable-gpu", f"--user-data-dir={profile}", "--timeout", "60",
                   *options, str(source)]
        result = subprocess.run(command, capture_output=True, text=True, timeout=120,
                                creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
        commands.append(command)
        if result.returncode:
            raise RuntimeError(result.stdout + result.stderr)
        print(result.stdout.strip(), flush=True)

    for index, diagram in enumerate(diagrams, 1):
        if args.pages and index not in args.pages:
            continue
        output = preview / f"erd_page_{index:02}.png"
        output.unlink(missing_ok=True)
        run(["--export", "--format", "png", "--page-index", str(index), "--size", "page",
             "--border", "20", "--theme", "light", "--output", str(output)])
        assert output.is_file() and output.stat().st_size > 10000, output
        print(f"Page {index}: {diagram.get('name')}", flush=True)
    if not args.pages:
        run(["--export", "--format", "pdf", "--all-pages", "--crop", "--border", "20",
             "--theme", "light", "--output", str(ROOT / "01_ERD/ERD.pdf")])
    record = {"drawio": args.drawio, "page_index_convention": "1-based, verified from --help",
              "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(), "commands": commands}
    (preview / "export_manifest.json").write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
