"""Compare partitions on pinned LogHub 2k labels; no dataset is vendored."""

import argparse
import csv
import io
import json
import os
import subprocess
import hashlib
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


def fetch_csv(dataset):
    cache = ROOT / "_build" / "evaluation" / REVISION
    cache.mkdir(parents=True, exist_ok=True)
    file = cache / f"{dataset}.csv"
    if file.exists():
        return file.read_text(encoding="utf-8-sig")
    url = f"{SOURCE}/{dataset}/{dataset}_2k.log_structured.csv"
    for attempt in range(4):
        try:
            with urlopen(url, timeout=30) as response:
                text = response.read().decode("utf-8-sig")
            text = text.replace("\r\n", "\n").replace("\r", "\n")
            file.write_bytes(text.encode("utf-8"))
            return text
        except OSError:
            if attempt == 3:
                raise
            time.sleep(1)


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
        ("unicode-prefix", ["北京 服务 ready", "上海 服务 ready", "北京 服务 ready"]),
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
    print(json.dumps({"shared_trace_scenarios": len(scenarios),
                      "shared_trace_steps": sum(len(lines) for _, lines in scenarios)}), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--synthetic-only", action="store_true",
                        help="verify shared traces without downloading datasets")
    options = parser.parse_args()
    verify_differential()
    if options.synthetic_only:
        return
    for dataset in DATASETS:
        csv_text = fetch_csv(dataset)
        rows = [row for row in csv.DictReader(io.StringIO(csv_text)) if row["Content"].strip()]
        lines = [row["Content"] for row in rows]
        labels = [row["EventId"] for row in rows]
        print(json.dumps({
            "dataset": dataset, "lines": len(lines),
            "sha256": hashlib.sha256(csv_text.encode("utf-8")).hexdigest(),
            "moondrain": metrics(labels, moon_assignments(lines)),
            "drain3": metrics(labels, drain_assignments(lines)),
        }), flush=True)


if __name__ == "__main__":
    main()
