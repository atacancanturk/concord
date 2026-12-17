"""Offline, read-only suggestions on synthetic fixtures."""
import io
import re
import subprocess
import time
from pathlib import Path


class Sentinel:
    def __init__(self, scope):
        self.scope = scope
        self.start = time.monotonic()
        self.events = []
        self.used = 0

    def allow(self, scope, operation, budget):
        allowed = (bool(scope) and scope == self.scope and operation in {"extract", "compare", "validate"}
                   and 0 <= budget <= 2048 - self.used and len(self.events) < 8
                   and time.monotonic() - self.start < 30)
        self.events.append({"operation": operation, "allowed": allowed, "budget": budget})
        if not allowed:
            raise PermissionError("Review required")
        self.used += budget


def ocr(image):
    buf = io.BytesIO()
    image.save(buf, format="PNG")
    proc = subprocess.run(["powershell.exe", "-NoProfile", "-NonInteractive", "-File",
                           str(Path(__file__).with_name("ocr.ps1"))],
                          input=buf.getvalue(), timeout=25, capture_output=True, check=True)
    return proc.stdout.decode("utf-8-sig").strip()


def read_pdf(data):
    import pypdfium2 as pdf
    if not data.startswith(b"%PDF-") or len(data) > 10_000_000:
        raise ValueError("Invalid fixture")
    doc = pdf.PdfDocument(data)
    pages = []
    try:
        if len(doc) > 20:
            raise ValueError("Page budget exceeded")
        for page in doc:
            text = page.get_textpage().get_text_bounded().strip()
            if not text:
                scale = min(3, 3000 / max(page.get_size()))
                text = ocr(page.render(scale=scale).to_pil())
            pages.append(text)
    finally:
        doc.close()
    return pages


def extract(pages):
    values, dates, evidence, conditions = set(), set(), [], []
    problem = None
    for number, page in enumerate(pages, 1):
        for line in page.splitlines():
            line = line.strip()
            if re.match(r"(?i)^(?:harcama )?limit[i]?\b", line):
                evidence.append({"page": number, "span": line})
                match = re.fullmatch(r"(?i)(?:harcama )?limit[i]?\s*:?\s*(\d{1,3}(?:\.\d{3})*|\d+)(?:,(\d{2}))?\s*(TRY|TL)", line)
                if not match or len(match[1]) > 25:
                    problem = "unreadable_or_unsupported"
                    continue
                value = int(match[1].replace(".", "")) * 100 + int(match[2] or 0)
                if value > 2**63 - 1:
                    problem = "overflow"
                values.add(value)
            elif match := re.fullmatch(r"(?i)vade\s*:\s*(\d{1,4})\s*gün", line):
                dates.add(int(match[1]))
                evidence.append({"page": number, "span": line})
            elif match := re.fullmatch(r"(?i)(?:koşul|şart)\s*:\s*(.+)", line):
                conditions.append(match[1])
                evidence.append({"page": number, "span": line})
    if len(values) > 1 or len(dates) > 1:
        problem = "conflict"
    if not values and not problem:
        problem = "missing"
    return {"limit_minor": None if problem else next(iter(values)), "currency": None if problem else "TRY",
            "days": next(iter(dates)) if len(dates) == 1 else None, "conditions": conditions,
            "decision": "abstain" if problem else "review", "reason": problem, "evidence": evidence}
