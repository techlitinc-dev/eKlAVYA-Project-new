"""
JEE Advanced official paper extractor (staging only — never writes to the live bank).

Reads the uploaded official PDFs from PYQ/jee advance/, extracts questions per
year/paper/subject/section with page numbers, matches the embedded official
Final Answer Key where present (2025 Paper 1), and emits one staging JSON per
year under PYQ/staging/.

Honesty rules implemented:
- correctOption is null unless an official key line exists in the PDF.
- contentType 'official' ONLY for questions backed by paper + embedded final key.
- Chapter/topic are NOT guessed: null + needsChapterMapping=true.
- Broken math/OCR heuristics set needsReview=true.
"""
import json
import os
import re
import subprocess
import sys
from collections import Counter, defaultdict

SRC_DIR = "/home/techlit/Documents/eKlAVYA-Project-main/PYQ/jee advance"
OUT_DIR = "/home/techlit/Documents/eKlAVYA-Project-main/PYQ/staging"

SUBJECTS = {"Physics": ("physics", "Physics"), "Chemistry": ("chemistry", "Chemistry"),
            "Mathematics": ("mathematics", "Mathematics")}

Q_RE = re.compile(r"^\s*Q\.(\d+)(?:\s+(.*))?$")
SECTION_RE = re.compile(r"SECTION\s+(\d+)(?:\s*\(Maximum Marks:\s*(\d+)\))?")
OPT_MARK = re.compile(r"\(([A-D])\)")
ANSWER_RE = re.compile(r"^\s*Answer:\s*(.+?)\s*$")


def pdftotext_pages(path):
    txt = subprocess.run(["pdftotext", "-layout", path, "-"],
                         capture_output=True, text=True).stdout
    return txt.split("\f")  # form-feed page breaks


def classify_section(bullets):
    b = " ".join(bullets).lower()
    if "only one of these four options" in b:
        qtype = "MCQ"
    elif "one or more than one" in b:
        qtype = "MCQ_MULTIPLE"
    elif "numerical" in b or "non-negative integer" in b or "decimal" in b:
        qtype = "NAT"
    elif "match" in b:
        qtype = "MATCHING"
    else:
        qtype = "UNKNOWN"
    full = re.search(r"full marks\s*:?\s*\+?(\d+(?:\.\d+)?)", b)
    neg = re.search(r"negative marks\s*:?\s*[−-]?(\d+(?:\.\d+)?)", b)
    return qtype, (float(full.group(1)) if full else None), (float(neg.group(1)) if neg else 0.0)


GARBLED = re.compile(r"(?:^|\s)[\d()/+−-]{1,3}(?:\s+[\d()/+−-]{1,3}){4,}(?:\s|$)")


def looks_garbled(text):
    if len(text) < 25:
        return True
    if GARBLED.search(text):
        return True
    # many single isolated letters/digits (broken fractions/superscripts)
    tokens = text.split()
    singles = sum(1 for t in tokens if len(t) == 1 and t.isalnum())
    return len(tokens) > 12 and singles / len(tokens) > 0.28


def parse_options(lines):
    """Extract (A)-(D) options from layout text; handles two-per-line columns."""
    opts = {}
    consumed = set()
    for i, ln in enumerate(lines):
        marks = list(OPT_MARK.finditer(ln))
        if not marks:
            continue
        for j, m in enumerate(marks):
            key = m.group(1)
            start = m.end()
            end = marks[j + 1].start() if j + 1 < len(marks) else len(ln)
            txt = ln[start:end].strip()
            if key not in opts:
                opts[key] = txt
                consumed.add(i)
    return opts, consumed


def extract_paper(pdf_path, year, paper_no):
    pages = pdftotext_pages(pdf_path)
    questions = []
    cur_subject = None
    cur_section = None  # dict(num, qtype, full, neg, bullets)
    cur_q = None        # dict(num, lines[], page)
    pending_section_bullets = []

    def flush_q(page_end):
        nonlocal cur_q
        if not cur_q:
            cur_q = None
            return
        block = cur_q["lines"]
        answer = None
        bonus = False
        body = []
        for ln in block:
            m = ANSWER_RE.match(ln)
            if m:
                answer = m.group(1)
                continue
            # inline key at end of a text line (2025 P2 style: "... is ___ . Answer: X")
            mi = re.match(r"^(.*?)\s+Answer:\s*(.+?)\s*$", ln)
            if mi and mi.group(1).strip():
                body.append(mi.group(1))
                answer = mi.group(2)
                continue
            if "MARKS TO ALL" in ln.upper():
                bonus = True
                continue
            body.append(ln)
        opts, consumed = parse_options(body)
        stmt_lines = [ln for i, ln in enumerate(body) if i not in consumed]
        statement = " ".join(x.strip() for x in stmt_lines if x.strip())
        statement = re.sub(r"\s+", " ", statement).strip()
        sid, sname = SUBJECTS.get(cur_subject, (None, None))
        qtype = cur_section["qtype"] if cur_section else "UNKNOWN"
        opts_list = [{"key": k, "html": opts[k]} for k in ("A", "B", "C", "D") if k in opts]
        needs_review = False
        reasons = []
        if qtype in ("MCQ", "MCQ_MULTIPLE") and len(opts_list) < 4:
            needs_review = True
            reasons.append("options_incomplete")
        if looks_garbled(statement):
            needs_review = True
            reasons.append("statement_ocr_math")
        if qtype in ("UNKNOWN", "MATCHING"):
            needs_review = True
            reasons.append(f"section_type_{qtype.lower()}")
        # normalize key
        key = None
        if answer:
            a = answer.strip().upper().rstrip(".")
            if qtype == "MCQ" and re.fullmatch(r"[A-D]", a):
                key = a
            elif qtype == "MCQ_MULTIPLE" and re.fullmatch(r"[A-D](?:\s*,\s*[A-D])*", a):
                key = a
            elif qtype == "NAT":
                key = answer.strip()
            else:
                needs_review = True
                reasons.append("key_format_unparsed")
        has_key = key is not None
        if bonus:
            needs_review = True
            reasons.append("official_marks_to_all")
        questions.append({
            "id": f"ja_{year}_p{paper_no}_{sid or 'gen'}_q{cur_q['num']}",
            "examId": "jee_advanced",
            "exam": "JEE Advanced",
            "year": year,
            "shift": f"Paper {paper_no}",
            "originalQuestionNumber": cur_q["num"],
            "subjectId": sid,
            "bonusQuestion": bonus,
            "subject": sname,
            "section": cur_section["num"] if cur_section else None,
            "type": qtype,
            "correctMarks": cur_section["full"] if cur_section else None,
            "negativeMarks": cur_section["neg"] if cur_section else 0,
            "statementHtml": statement,
            "options": opts_list if qtype in ("MCQ", "MCQ_MULTIPLE") else [],
            "correctOption": key,
            "solutionHtml": "",
            "chapter": None,
            "chapterId": None,
            "topic": None,
            "topicId": None,
            "needsChapterMapping": True,
            "sourcePdf": os.path.basename(pdf_path),
            "sourcePage": cur_q["page"],
            "contentType": "official" if has_key else "unverified",
            "sourceRef": (f"Official JEE Advanced {year} Paper {paper_no} ({os.path.basename(pdf_path)}), p.{cur_q['page']}"
                          + ("; embedded Final Answer Key" if has_key else "; answer key not present in PDF")),
            "needsReview": needs_review or not has_key,
            "reviewReasons": reasons + ([] if (has_key or bonus) else ["missing_answer_key"]),
            "published": False,
        })
        cur_q = None

    for pno, page in enumerate(pages, start=1):
        for raw in page.splitlines():
            line = raw.rstrip()
            stripped = line.strip()
            subj_hit = None
            if stripped in SUBJECTS:
                subj_hit = stripped
            else:
                m2 = re.match(r"^(Physics|Chemistry|Mathematics)\s{2,}JEE \(Advanced\)", stripped)
                m3 = re.match(r"^JEE \(Advanced\)\s+\d{4}\s{2,}(Physics|Chemistry|Mathematics)", stripped)
                if m2 or m3:
                    subj_hit = (m2 or m3).group(1)
            if subj_hit:
                flush_q(pno)
                cur_subject = subj_hit
                cur_section = None
                continue
            msec = SECTION_RE.search(stripped)
            if msec:
                flush_q(pno)
                cur_section = {"num": int(msec.group(1)), "max": msec.group(2),
                               "qtype": "UNKNOWN", "full": None, "neg": 0.0}
                pending_section_bullets = []
                continue
            if cur_section is not None and cur_q is None and stripped.startswith(("•", "\uf0b7", "-", "Full", "Zero", "Negative", "Partial")):
                pending_section_bullets.append(stripped)
                qt, fm, nm = classify_section(pending_section_bullets)
                cur_section["qtype"] = qt
                if fm is not None:
                    cur_section["full"] = fm
                cur_section["neg"] = nm
                continue
            mq = Q_RE.match(line)
            if mq:
                flush_q(pno)
                cur_q = {"num": int(mq.group(1)), "lines": [mq.group(2)] if mq.group(2) else [], "page": pno}
                continue
            if cur_q is not None:
                cur_q["lines"].append(line)
    flush_q(len(pages))
    # Papers without subject headers (2020/2021): numbering restarts per
    # subject block in documented P -> C -> M order. Assign by block position.
    if questions and all(q["subjectId"] is None for q in questions):
        block_idx = -1
        prev_n = 0
        for q in questions:
            if q["originalQuestionNumber"] <= prev_n:
                block_idx += 1
            prev_n = q["originalQuestionNumber"]
            sid, sname = [("physics", "Physics"), ("chemistry", "Chemistry"),
                          ("mathematics", "Mathematics")][min(block_idx, 2)]
            q["subjectId"], q["subject"] = sid, sname
            q["id"] = f"ja_{year}_p{paper_no}_{sid}_q{q['originalQuestionNumber']}"
            q["subjectSource"] = "positional (headerless paper: subject blocks in P, C, M order)"
            q["needsReview"] = True
            q.setdefault("reviewReasons", []).append("subject_assigned_positionally")
    return questions


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    files = sorted(f for f in os.listdir(SRC_DIR) if f.endswith(".pdf"))
    by_year = defaultdict(list)
    for f in files:
        m = re.match(r"(\d{4})_(\d)_English\.pdf", f)
        if m:
            by_year[int(m.group(1))].append((int(m.group(2)), os.path.join(SRC_DIR, f)))

    report = {"years": {}, "duplicates": [], "validation": {}}
    seen_hashes = {}

    for year in sorted(by_year):
        year_doc = {"year": year, "examId": "jee_advanced", "exam": "JEE Advanced",
                    "stagingStatus": "AWAITING_APPROVAL", "papers": {}}
        for paper_no, path in sorted(by_year[year]):
            qs = extract_paper(path, year, paper_no)
            for q in qs:
                norm = re.sub(r"[^a-z0-9]", "", q["statementHtml"].lower())[:160]
                if norm and len(norm) > 40:
                    if norm in seen_hashes:
                        report["duplicates"].append({"id": q["id"], "duplicateOf": seen_hashes[norm]})
                    else:
                        seen_hashes[norm] = q["id"]
            year_doc["papers"][f"paper_{paper_no}"] = {
                "sourcePdf": os.path.basename(path),
                "totalQuestions": len(qs),
                "questions": qs,
            }
        out_path = os.path.join(OUT_DIR, f"jee_advanced_{year}.json")
        with open(out_path, "w", encoding="utf-8") as f:
            json.dump(year_doc, f, indent=2, ensure_ascii=False)
        # per-year stats
        stats = {}
        for pno, pdata in year_doc["papers"].items():
            qs = pdata["questions"]
            stats[pno] = {
                "total": len(qs),
                "bySubject": dict(Counter(q["subject"] for q in qs)),
                "byType": dict(Counter(q["type"] for q in qs)),
                "withOfficialKey": sum(1 for q in qs if q["correctOption"]),
                "needsReview": sum(1 for q in qs if q["needsReview"]),
            }
        report["years"][year] = stats
        print(f"{year}: " + " | ".join(
            f"P{p}: {s['total']}q key:{s['withOfficialKey']} review:{s['needsReview']}"
            for p, s in stats.items()))

    with open(os.path.join(OUT_DIR, "_extraction_report.json"), "w") as f:
        json.dump(report, f, indent=2)
    print(f"\nDuplicates: {len(report['duplicates'])}")
    print(f"Staging files written to {OUT_DIR}")


if __name__ == "__main__":
    main()
