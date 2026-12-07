"""Check corpora/renders/v2 (unitsml-ts#2 render layer).

Rows extend the generation-1 render corpus (corpora/renders/
expected-renders.json) with the MathML, LaTeX, HTML and Unicode renders.
They come from archive/capture-renders.rb run twice at unitsml-ruby
8638625 (0.6.14) in separate processes. The two payloads must be
byte-equal, every archived file must match its seal, expected-renders.json
must re-derive byte-equal from generation 1 plus the first payload, and
its asciimath/xml columns must equal generation 1 row for row.

  python -I scripts/renders.py check | build
"""
import hashlib, json, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GEN = ROOT / "corpora/renders/v2"
V1 = ROOT / "corpora/renders/expected-renders.json"
A = GEN / "archive/renders-08638625-run-a.jsonl"
B = GEN / "archive/renders-08638625-run-b.jsonl"
OUT = ("mathml", "latex", "html", "unicode")
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()


def expected():
    v1 = json.loads(V1.read_text(encoding="utf-8"))
    captured = {}
    for line in A.read_text(encoding="utf-8").splitlines():
        row = json.loads(line)
        captured[row["input"]] = row
    cases = []
    for case in v1["cases"]:
        row = captured[case["input"]]
        if row["kind"] != case["kind"]:
            raise SystemExit(f"kind disagreement for {case['input']!r}: "
                             f"v1 {case['kind']} capture {row['kind']}")
        out = {"input": case["input"], "kind": case["kind"], "renders": dict(case.get("renders", {}))}
        if row["kind"] == "render":
            missing = [k for k in OUT if k not in row["renders"]]
            if missing:
                raise SystemExit(f"{case['input']!r}: capture missing {missing}")
            out["renders"].update({k: row["renders"][k] for k in OUT})
        else:
            out["error_class"] = row["error_class"]
            out["error_message"] = row["error_message"]
        cases.append(out)
    return json.dumps({
        "format": "unitsml-render-oracle/v2",
        "source": "generation 1 (unitsml-ruby 0.6.11 conv specs) + "
                  "archive/capture-renders.rb at unitsml-ruby 8638625 (0.6.14)",
        "frozen": "2026-12-07",
        "notes": v1["notes"] + [
            "mathml, latex, html and unicode come from archive/capture-renders.rb "
            "(two byte-equal runs, sealed in archive/).",
            "mathml comparison is semantic like xml; a TypeScript renderer backed "
            "by plurimath/mml serializes the same document with character data "
            "where unitsml-ruby preserves entity references, and unified attribute "
            "quoting.",
        ],
        "cases": cases,
    }, ensure_ascii=False, indent=2) + "\n"


def check():
    ix = json.loads((GEN / "index.json").read_text(encoding="utf-8"))
    bad = [p for p, h in ix["archive_seals"].items() if "sha256:" + sha(GEN / p) != h]
    v2 = json.loads((GEN / "expected-renders.json").read_text(encoding="utf-8"))
    v1 = json.loads(V1.read_text(encoding="utf-8"))
    same_kind = len(v2["cases"]) == len(v1["cases"]) and all(
        c["kind"] == o["kind"] for c, o in zip(v2["cases"], v1["cases"]))
    columns_equal = all(
        c["renders"][k] == o["renders"][k]
        for c, o in zip(v2["cases"], v1["cases"]) if c["kind"] == "render"
        for k in ("norm_text", "asciimath", "xml"))
    res = {"bad_seals": bad,
           "runs_byte_equal": A.read_bytes() == B.read_bytes(),
           "expected_rederived": expected() == (GEN / "expected-renders.json").read_text(encoding="utf-8"),
           "expected_sha": "sha256:" + sha(GEN / "expected-renders.json") == ix["files"]["expected-renders.json"],
           "row_count_matches_generation_1": same_kind and len(v2["cases"]) == len(v1["cases"]),
           "asciimath_and_xml_equal_generation_1": columns_equal}
    print(json.dumps(res))
    return 0 if not bad and all(v for k, v in res.items() if k != "bad_seals") else 1


def build():
    (GEN / "expected-renders.json").write_text(expected(), encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit({"check": check, "build": build}[sys.argv[1]]())
