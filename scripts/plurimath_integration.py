"""Build and check corpora/plurimath-integration/v1 (stdlib only).

The corpus freezes the UnitsML <-> Plurimath integration contract produced by
archive/capture-plurimath-integration.rb in two byte-equal runs. It carries
engine-neutral JSON rows: notation + input text, options, and expected
writer/XML strings. Row ids are stable and must remain unique.

  python -I scripts/plurimath_integration.py build | check
"""
import hashlib
import json
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GEN = ROOT / "corpora/plurimath-integration/v1"
A = GEN / "archive/run-a.json"
B = GEN / "archive/run-b.json"
CASES = GEN / "cases.json"
MANIFEST = GEN / "manifest.json"
SCHEMA = "unitsml-plurimath-integration/v1"
MANIFEST_SCHEMA = "unitsml-plurimath-integration-manifest/v1"
FROZEN = "2027-01-01"
WRITERS = ["asciimath", "latex", "unicodemath", "html", "mathml", "omml"]
KINDS = ["parse_render", "ractor", "error"]
NOTES = [
    "Input text uses the unitsml notation (Plurimath::Math.parse(text, :unitsml)) "
    "unless a case's input.notation says otherwise.",
    "options are passed as render options to the Plurimath writers; a JSON object "
    "with the single key 'symbol' encodes a Ruby Symbol (multiplier space/nospace).",
    "expected.unitsml_xml is Unitsml::Formula#to_xml; expected.plurimath.* is "
    "Plurimath::Math.parse(text, :unitsml) with the case options; "
    "mathml_with_unitsml_xml always uses to_mathml(unitsml: { xml: true }); "
    "expected.mathml_roundtrip.* reparses Unitsml::Formula#to_mathml as Plurimath "
    ":mathml before rendering.",
    "kind=ractor was verified in the main Ractor after "
    "Unitsml.warm_for_ractors!(plurimath: true) and in a worker Ractor; replays "
    "must check both against expected.",
    "openmath and content_mathml are recorded in unavailable_writers because the "
    "unitsml node raises Plurimath::Openmath::UnsupportedError for them at capture; "
    "openmath/content_mathml writers are included when available.",
]


def canonical(doc):
    return json.dumps(doc, ensure_ascii=False, indent=2) + "\n"


def sha(path):
    return "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest()


def counts(cases):
    counter = Counter(case["kind"] for case in cases)
    return {kind: counter.get(kind, 0) for kind in KINDS}


def manifest_for(doc):
    cases = doc["cases"]
    return {
        "schema": MANIFEST_SCHEMA,
        "corpus_schema": SCHEMA,
        "frozen": FROZEN,
        "producer": doc["producer"],
        "writers": doc["writers"],
        "unavailable_writers": doc["unavailable_writers"],
        "counts": counts(cases),
        "row_ids": [case["id"] for case in cases],
        "files": {"cases.json": sha(CASES)},
        "archive": {
            "archive/run-a.json": sha(A),
            "archive/run-b.json": sha(B),
        },
        "notes": NOTES,
    }


def build():
    if A.read_bytes() != B.read_bytes():
        raise SystemExit("archive runs differ; capture twice under the same pinned bundle")
    doc = json.loads(A.read_text(encoding="utf-8"))
    CASES.write_bytes(canonical(doc).encode("utf-8"))
    MANIFEST.write_bytes(canonical(manifest_for(doc)).encode("utf-8"))
    print(json.dumps({"built": str(GEN), "counts": counts(doc["cases"])}, sort_keys=True))


def check():
    failures = []

    def require(name, ok):
        display = "ok  " if ok else "FAIL"
        print(f"{display} {name}")
        if not ok:
            failures.append(name)

    require("archive runs exist", A.exists() and B.exists())
    if failures:
        return 1
    require("archive runs byte equal", A.read_bytes() == B.read_bytes())
    doc = json.loads(A.read_text(encoding="utf-8"))
    cases = doc.get("cases", [])

    require("schema", doc.get("schema") == SCHEMA)
    require("writer list", doc.get("writers") == WRITERS)
    unavailable = doc.get("unavailable_writers", {})
    require(
        "unavailable writers are typed",
        set(unavailable) <= {"openmath", "content_mathml"}
        and all(isinstance(value, str) and value for value in unavailable.values()),
    )
    require("cases canonical", CASES.exists() and CASES.read_bytes() == canonical(doc).encode("utf-8"))
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.exists() else {}
    require("manifest schema", manifest.get("schema") == MANIFEST_SCHEMA and manifest.get("corpus_schema") == SCHEMA)
    require("manifest producer", manifest.get("producer") == doc.get("producer"))
    require("manifest writers", manifest.get("writers") == WRITERS and manifest.get("unavailable_writers") == unavailable)
    require("manifest counts", manifest.get("counts") == counts(cases))
    ids = [case.get("id") for case in cases]
    require("row ids stable and unique", bool(ids) and all(isinstance(value, str) and value for value in ids)
            and len(ids) == len(set(ids)) and manifest.get("row_ids") == ids)
    require("manifest file seals", manifest.get("files") == {"cases.json": sha(CASES)}
            and manifest.get("archive") == {"archive/run-a.json": sha(A), "archive/run-b.json": sha(B)})

    problems = []
    for case in cases:
        cid = case.get("id", "<missing>")
        kind = case.get("kind")
        if kind not in KINDS:
            problems.append(f"{cid}: unknown kind {kind!r}")
            continue
        if kind == "error":
            expected = case.get("expected", {})
            if not isinstance(case.get("operation"), str) or not isinstance(case.get("input"), dict):
                problems.append(f"{cid}: incomplete error row")
            if not isinstance(expected.get("error_class"), str) or not expected["error_class"]:
                problems.append(f"{cid}: missing typed error class")
            continue
        input_row = case.get("input", {})
        if not isinstance(input_row.get("notation"), str) or not isinstance(input_row.get("text"), str):
            problems.append(f"{cid}: missing input notation/text")
        if not isinstance(case.get("options"), dict):
            problems.append(f"{cid}: options must be an object")
        expected = case.get("expected", {})
        if not isinstance(expected.get("unitsml_xml"), str):
            problems.append(f"{cid}: missing unitsml_xml")
        plurimath = expected.get("plurimath", {})
        writers = plurimath.get("writers", {})
        if set(writers) != set(WRITERS) or not all(isinstance(value, str) for value in writers.values()):
            problems.append(f"{cid}: incomplete plurimath writers")
        if not isinstance(plurimath.get("mathml_with_unitsml_xml"), str):
            problems.append(f"{cid}: missing mathml_with_unitsml_xml")
        roundtrip = expected.get("mathml_roundtrip", {}).get("writers", {})
        if set(roundtrip) != set(WRITERS) or not all(isinstance(value, str) for value in roundtrip.values()):
            problems.append(f"{cid}: incomplete mathml_roundtrip writers")
        if kind == "ractor":
            if not isinstance(case.get("warmup"), str) or not isinstance(case.get("check"), str):
                problems.append(f"{cid}: incomplete ractor row")
    require("row schemas", not problems)
    for problem in problems:
        print(f"  {problem}")
    require("non-empty corpus", len(cases) > 0)
    return 1 if failures else 0


if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else "check"
    if command == "build":
        build()
    elif command == "check":
        sys.exit(check())
    else:
        raise SystemExit("usage: plurimath_integration.py build | check")
