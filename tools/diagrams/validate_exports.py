"""Validate actual PNG and PDF exports with Pillow and PyMuPDF in the diagram venv."""
import hashlib
import json
import html
import os
import re
from pathlib import Path
import xml.etree.ElementTree as ET

from PIL import Image, ImageChops, ImageStat
import pymupdf

ROOT = Path(__file__).resolve().parents[2]
PREVIEW = Path(os.environ.get("SCMS_LOCAL_ROOT", r"D:\SCMS_Local")) / "temp" / "scms-final-erd-review"


def main():
    diagrams = ET.parse(ROOT / "01_ERD/ERD.drawio").getroot().findall("diagram")
    pdf_path = ROOT / "01_ERD/ERD.pdf"
    assert pdf_path.read_bytes().startswith(b"%PDF-")
    doc = pymupdf.open(pdf_path)
    assert len(doc) == len(diagrams) == 11
    assert not doc.is_repaired and not doc.needs_pass
    hashes, results = set(), []
    manifest = json.loads((PREVIEW / "export_manifest.json").read_text(encoding="utf-8"))
    assert manifest["source_sha256"] == hashlib.sha256((ROOT / "01_ERD/ERD.drawio").read_bytes()).hexdigest()
    for index, (diagram, page) in enumerate(zip(diagrams, doc), 1):
        png = PREVIEW / f"erd_page_{index:02}.png"
        with Image.open(png) as original:
            original.verify()
        img = Image.open(png).convert("RGB")
        width, height = img.size
        model = diagram.find("mxGraphModel")
        expected_width, expected_height = int(model.get("pageWidth")), int(model.get("pageHeight"))
        assert abs(width - expected_width - 40) <= 4 and abs(height - expected_height - 40) <= 4, (index, img.size)
        digest = hashlib.sha256(png.read_bytes()).hexdigest()
        assert digest not in hashes, f"Duplicate page PNG {index}"
        hashes.add(digest)
        ink = ImageChops.difference(img, Image.new("RGB", img.size, "white")).convert("L")
        red, green, blue = img.split()
        # Chromium may use coloured subpixel antialiasing on black text.
        # Source colour violations are checked on every XML style by check_layout.py.
        subpixel_difference = max(ImageChops.difference(red, green).getextrema()[1],
                                  ImageChops.difference(red, blue).getextrema()[1])
        bounds = ink.getbbox()
        assert bounds and bounds[0] > 4 and bounds[1] > 4 and bounds[2] < width - 4 and bounds[3] < height - 4, (index, bounds)
        assert ImageStat.Stat(ink).mean[0] > 0.5, f"Blank PNG {index}"
        text = page.get_text()
        normalized = " ".join(text.split())
        assert " ".join(diagram.get("name").split()) in normalized, (index, normalized[-600:])
        assert "Smart Car Showroom MIS" in normalized
        assert "24i-2038" in normalized and "24i-2036" in normalized
        for cell in diagram.findall("mxGraphModel/root/mxCell"):
            if cell.get("vertex") != "1" or not cell.get("value"):
                continue
            value = html.unescape(cell.get("value")).replace("<br>", " ")
            value = " ".join(re.sub(r"<[^>]+>", "", value).split())
            assert value in normalized, (index, "Missing exported text", value)
        blocks = page.get_text("dict")["blocks"]
        spans = [span for block in blocks if "lines" in block for line in block["lines"] for span in line["spans"]]
        assert len(spans) > 30 and len(page.get_drawings()) > 30, f"Blank PDF page {index}"
        for span in spans:
            assert page.rect.contains(pymupdf.Rect(span["bbox"])), (index, span["text"], span["bbox"])
        # At 72 dpi PDF rasterization, text and lines must still produce nonblank content.
        pixmap = page.get_pixmap(matrix=pymupdf.Matrix(.4, .4), colorspace=pymupdf.csGRAY)
        assert min(pixmap.samples) < 100
        page.get_pixmap(matrix=pymupdf.Matrix(1, 1)).save(PREVIEW / f"pdf_page_{index:02}.png")
        results.append({"page": index, "title": diagram.get("name"), "png_dimensions": [width, height],
                        "png_ink_bounds": bounds, "png_sha256": digest,
                        "subpixel_channel_difference": subpixel_difference,
                        "pdf_points": [round(page.rect.width, 2), round(page.rect.height, 2)],
                        "pdf_text_spans": len(spans), "result": "PASS"})
    result = {"pdf": "01_ERD/ERD.pdf", "pdf_bytes": pdf_path.stat().st_size,
              "pdf_sha256": hashlib.sha256(pdf_path.read_bytes()).hexdigest(),
              "source_sha256": manifest["source_sha256"],
              "pdf_pages": len(doc), "pdf_repaired": doc.is_repaired, "pages": results,
              "result": "PASS"}
    (ROOT / "tools/diagrams/export_validation.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
