"""Compare partitions on pinned LogHub 2k labels; no dataset is vendored."""

import argparse
import csv
import hashlib
import io
import json
import os
import subprocess
import time
from collections import Counter
from pathlib import Path
from urllib.request import urlopen


ROOT = Path(__file__).resolve().parents[1]
REVISION = "d9d4180784cde9afef990eeeb458591011933f9b"
SOURCE = f"https://raw.githubusercontent.com/logpai/logparser/{REVISION}/data/loghub_2k"
DATASETS = ("HDFS", "Hadoop", "BGL", "Spark", "Zookeeper",
            "Linux", "Apache", "OpenStack", "OpenSSH", "HPC")


def moon_assignments(lines, *, trace=False, depth=2, threshold=0.7):
    command = ["node", "tools/evaluate.cjs"]
    if trace:
        command.append("--trace")
    result = subprocess.run(
        command,
        input=json.dumps(lines),
        cwd=ROOT,
        encoding="utf-8",
        env={**os.environ, "MOONDRAIN_DEPTH": str(depth),
             "MOONDRAIN_THRESHOLD": str(threshold)},
        capture_output=True,
        check=True,
    )
    return json.loads(result.stdout)


def drain_assignments(lines, *, trace=False):
    from drain3.drain import Drain

    drain = Drain(
        depth=4, sim_th=0.7, max_children=32, max_clusters=1024,
        parametrize_numeric_tokens=True,
    )
    result = []
    for line in lines:
        cluster, _ = drain.add_log_message(line)
        result.append({
            "id": cluster.cluster_id,
            "template": cluster.get_template(),
            "count": cluster.size,
        } if trace else cluster.cluster_id)
    return result


def pairs(n):
    return n * (n - 1) // 2


def normalized_csv(raw):
    return raw.decode("utf-8-sig").replace("\r\n", "\n").replace("\r", "\n")


def source_bytes(dataset, *, fresh=False):
    cache = ROOT / "_build" / "evaluation" / REVISION
    cache.mkdir(parents=True, exist_ok=True)
    # Older .csv caches may contain an extra CR for every CRLF on Windows.
    file = cache / f"{dataset}.raw.csv"
    if not fresh and file.exists():
        return file.read_bytes()
    url = f"{SOURCE}/{dataset}/{dataset}_2k.log_structured.csv"
    for attempt in range(4):
        try:
            with urlopen(url, timeout=30) as response:
                raw = response.read()
            normalized_csv(raw)  # Reject invalid UTF-8 before caching.
            file.write_bytes(raw)
            return raw
        except OSError:
            if attempt == 3:
                raise
            time.sleep(1)


def fetch_csv(dataset):
    return normalized_csv(source_bytes(dataset))


def metrics(expected, observed):
    if not expected or len(expected) != len(observed):
        raise ValueError("expected equally sized, nonempty assignment sequences")
    groups = Counter(expected)
    clusters = Counter(observed)
    overlap = Counter(zip(expected, observed))
    true_pairs = sum(map(pairs, overlap.values()))
    predicted_pairs = sum(map(pairs, clusters.values()))
    actual_pairs = sum(map(pairs, groups.values()))
    precision = true_pairs / predicted_pairs if predicted_pairs else 0.0
    recall = true_pairs / actual_pairs if actual_pairs else 0.0
    correct = sum(n for (label, cluster), n in overlap.items()
                  if n == groups[label] == clusters[cluster])
    return {
        "clusters": len(clusters),
        "group_accuracy": round(correct / len(expected), 4),
        "pair_precision": round(precision, 4),
        "pair_recall": round(recall, 4),
        "pair_f1": round(2 * precision * recall / (precision + recall), 4)
        if precision + recall else 0.0,
        "false_merge_pairs": predicted_pairs - true_pairs,
        "false_split_pairs": actual_pairs - true_pairs,
    }


def normalize_trace(trace):
    """Compare cluster creation order without requiring identical ID numbering."""
    ids = {}
    return [{
        **entry,
        "id": ids.setdefault(entry["id"], len(ids) + 1),
    } for entry in trace]


def verify_differential():
    fixtures = [
        "service online now", "service online now", "service offline now",
        "job backup started today", "job backup started tomorrow",
        "job retry pending", "job retry pending",
    ]
    scenarios = [("baseline", fixtures)]
    for case in range(100):
        stem = "branch" + chr(65 + case % 26) + chr(65 + case // 26)
        scenarios.append((f"generalization-{case}", [
            f"{stem} worker task alpha started",
            f"{stem} worker task alpha started",
            f"{stem} worker task beta started",
            f"{stem} worker warning beta stopped",
            f"{stem} worker task gamma started",
        ]))
    scenarios.extend([
        ("length-groups", ["worker ready", "worker is ready", "worker ready", "worker is ready"]),
        ("unicode-prefix", ["鍖椾含 鏈嶅姟 ready", "涓婃捣 鏈嶅姟 ready", "鍖椾含 鏈嶅姟 ready"]),
        ("whitespace", ["peer  service ready", "peer\tservice\tready", "peer service ready"]),
        ("independent-prefixes", ["alpha service task ready", "beta service task ready",
                                  "alpha service task ready", "beta service task ready"]),
        ("two-step-generalization", ["worker task alpha state ready", "worker task beta state ready",
                                     "worker task gamma state waiting", "worker task gamma state ready"]),
    ])
    moon = moon_assignments([lines for _, lines in scenarios], trace=True)
    if len(moon) != len(scenarios):
        raise AssertionError("MoonDrain returned an unexpected number of scenario traces")
    for (name, lines), entries in zip(scenarios, moon):
        left = normalize_trace(entries)
        right = normalize_trace(drain_assignments(lines, trace=True))
        if len(left) != len(right):
            raise AssertionError(f"{name}: trace length differs: {len(left)} vs {len(right)}")
        for index, (actual, expected) in enumerate(zip(left, right)):
            if actual != expected:
                raise AssertionError(
                    f"{name}, step {index + 1}, input={lines[index]!r}: "
                    f"MoonDrain={actual!r}, Drain3={expected!r}"
                )
    return {"shared_trace_scenarios": len(scenarios),
            "shared_trace_steps": sum(len(lines) for _, lines in scenarios)}


def log_rows(csv_text):
    return [row for row in csv.DictReader(io.StringIO(csv_text)) if row["Content"].strip()]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--synthetic-only", action="store_true",
                        help="verify shared traces without downloading datasets")
    parser.add_argument("--fresh", action="store_true", help="download even when raw CSV is cached")
    parser.add_argument("--verify", action="store_true", help="compare traces, both digests and all metrics with the reference")
    options = parser.parse_args()
    if options.synthetic_only and (options.fresh or options.verify):
        parser.error("--synthetic-only excludes --fresh and --verify")
    trace = verify_differential()
    print(json.dumps(trace), flush=True)
    if options.synthetic_only:
        return
    reference = {}
    if options.verify:
        path = ROOT / "docs" / "evaluation-v08.jsonl"
        header, *records = map(json.loads, path.read_text(encoding="utf8").splitlines())
        if header != trace:
            raise ValueError("synthetic trace count differs")
        if [row["dataset"] for row in records] != list(DATASETS):
            raise ValueError("unexpected dataset list or order")
        reference = {row["dataset"]: row for row in records}
    for dataset in DATASETS:
        raw = source_bytes(dataset, fresh=options.fresh)
        csv_text = normalized_csv(raw)
        rows = log_rows(csv_text)
        lines = [row["Content"] for row in rows]
        labels = [row["EventId"] for row in rows]
        record = {
            "dataset": dataset, "lines": len(lines),
            "raw_sha256": hashlib.sha256(raw).hexdigest(),
            "sha256": hashlib.sha256(csv_text.encode("utf-8")).hexdigest(),
            "moondrain": metrics(labels, moon_assignments(lines)),
            "drain3": metrics(labels, drain_assignments(lines)),
        }
        if options.verify:
            expected = reference[dataset]
            mismatches = sorted(key for key in record.keys() | expected.keys()
                                if key not in record or key not in expected or record[key] != expected[key])
            if mismatches:
                raise ValueError(f"{dataset}: mismatched fields {mismatches}")
        print(json.dumps(record), flush=True)


if __name__ == "__main__":
    main()
