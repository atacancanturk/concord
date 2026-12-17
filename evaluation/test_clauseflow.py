import unittest
from io import BytesIO

from clauseflow import extract, read_pdf, Sentinel


class ExtractionTests(unittest.TestCase):
    def test_only_scoped_limit_is_suggested(self):
        result = extract(["Kişi başı 150 TL\nLimit: 500.000,75 TL\nVade: 30 gün\nKoşul: Yazılı onay"])
        self.assertEqual(result["limit_minor"], 50_000_075)
        self.assertEqual(result["days"], 30)
        self.assertEqual(result["conditions"], ["Yazılı onay"])
        self.assertEqual(result["evidence"][0]["page"], 1)
        self.assertEqual(result["decision"], "review")

    def test_conflict_is_never_resolved_by_guessing(self):
        result = extract(["Limit: 500000 TRY", "Limit: 550000 TL"])
        self.assertEqual(result["reason"], "conflict")
        self.assertIsNone(result["limit_minor"])
        self.assertEqual(len(result["evidence"]), 2)
        for bad in ["Limit: 50?.000 TL", "Limit: 500 USD", "Kişi başı 400 TL", "Limit: -25 TL"]:
            self.assertEqual(extract([bad])["decision"], "abstain")

    def test_guard(self):
        gate = Sentinel("test")
        for operation in ("send", "approve", "write", "fetch"):
            with self.assertRaises(PermissionError):
                gate.allow("test", operation, 0)
        with self.assertRaises(PermissionError):
            gate.allow("unrelated", "extract", 0)
        with self.assertRaises(PermissionError):
            gate.allow("test", "extract", 5000)
        gate.allow("test", "extract", 50)
        self.assertNotIn("text", gate.events[-1])

    def test_pdf(self):
        from reportlab.pdfgen.canvas import Canvas
        buf = BytesIO()
        doc = Canvas(buf)
        doc.drawString(20, 800, "Limit: 500000 TRY")
        doc.save()
        self.assertEqual(extract(read_pdf(buf.getvalue()))["limit_minor"], 50_000_000)

    @unittest.skipUnless(__import__("os").name == "nt", "Requires Windows OCR")
    def test_scan(self):
        from PIL import Image, ImageDraw, ImageFont
        from reportlab.pdfgen.canvas import Canvas
        from reportlab.lib.utils import ImageReader
        image = Image.new("RGB", (1000, 150), "white")
        ImageDraw.Draw(image).text((25, 25), "Limit: 500000 TRY", font=ImageFont.truetype("arial.ttf", 60), fill="black")
        buf = BytesIO()
        doc = Canvas(buf, pagesize=(500, 75))
        doc.drawImage(ImageReader(image), 0, 0, width=500, height=75)
        doc.save()
        self.assertEqual(extract(read_pdf(buf.getvalue()))["limit_minor"], 50_000_000)
