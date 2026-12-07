"""Check corpora/features/evaluator-modes/v1 (plurimath#543).

Rows come from archive/capture-evaluator-modes.rb run twice at plurimath
df19db709edde083658f0ea979c297c12fa752fa in separate processes. The two
payloads must be byte-equal, every archived file must match its seal, and
vectors.json must re-derive byte-equal from the payload.

  python -I scripts/evaluator_modes.py check | build
"""
import hashlib, json, sys
from pathlib import Path

GEN = Path(__file__).resolve().parents[1] / "corpora/features/evaluator-modes/v1"
A = GEN / "archive/evaluator-modes-df19db7-run-a.jsonl"
B = GEN / "archive/evaluator-modes-df19db7-run-b.jsonl"
INPUT = ("formula", "bindings", "mode")
EXPECTED = ("outcome", "value", "exact", "boundaries", "unevaluated", "residual_tree", "error_class")


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def vectors():
    cases = []
    for line in A.read_text(encoding="utf-8").splitlines():
        row = json.loads(line)
        cases.append({
            "id": row.pop("id"),
            "family": row.pop("family"),
            "input": {key: row[key] for key in INPUT if key in row},
            "expected": {key: row[key] for key in EXPECTED if key in row},
        })
    return json.dumps({
        "schema": "unitsml-testsuite-evaluator-modes/1",
        "count": len(cases),
        "comparison": {
            "values": "exact equality of the wire-encoded leaves (rational, decimal, binary64); "
                      "binary64 values compare by their IEEE 754 bits",
            "boundaries": "in order: operation, operands, operand_accuracy, action and result",
            "residual_tree": "AsciiMath text equality",
            "refusals": "error_class equality (message informative only)",
        },
        "cases": cases,
    }, ensure_ascii=False, indent=1) + "\n"


def check():
    index = json.loads((GEN / "index.json").read_text(encoding="utf-8"))
    bad = [path for path, digest in index["archive_seals"].items()
           if "sha256:" + sha(GEN / path) != digest]
    results = {
        "counts": index["counts"]["cases"] == len(vectors_cases()),
        "heads_byte_equal": A.read_bytes() == B.read_bytes(),
        "vectors_rederived": vectors() == (GEN / "vectors.json").read_text(encoding="utf-8"),
        "vectors_sha": "sha256:" + sha(GEN / "vectors.json") == index["files"]["vectors.json"],
        "ids_unique": len({case["id"] for case in vectors_cases()}) == len(vectors_cases()),
    }
    print(json.dumps({"bad_seals": bad, **results}))
    return 0 if not bad and all(results.values()) else 1


def vectors_cases():
    return json.loads(vectors())["cases"]


def build():
    (GEN / "vectors.json").write_text(vectors(), encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit({"check": check, "build": build}[sys.argv[1]]())
