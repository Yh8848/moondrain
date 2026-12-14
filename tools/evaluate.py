"""Compare partitions on pinned LogHub 2k labels; no dataset is vendored."""

import csv
import io
import json
import subprocess
import time
import hashlib
from collections import Counter
from pathlib import Path
from urllib.request import urlopen

from drain3.drain import Drain


ROOT = Path(__file__).resolve().parents[1]
REVISION = "d9d4180784cde9afef990eeeb458591011933f9b"
SOURCE = f"https://raw.githubusercontent.com/logpai/logparser/{REVISION}/data/loghub_2k"
DATASETS = ("HDFS", "Hadoop", "BGL", "Spark", "Zookeeper",
            "Linux", "Apache", "OpenStack", "OpenSSH", "HPC")


def moon_assignments(lines):
    result = subprocess.run(
        ["node", "tools/evaluate.cjs"],
        input=json.dumps(lines),
        cwd=ROOT,
        text=True,
        capture_output=True,
        check=True,
    )
    return json.loads(result.stdout)


def drain_assignments(lines):
    drain = Drain(
        depth=4, sim_th=0.7, max_children=32, max_clusters=1024,
        parametrize_numeric_tokens=True,
    )
    return [drain.add_log_message(line)[0].cluster_id for line in lines]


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
            file.write_text(text, encoding="utf-8")
            return text
        except OSError:
            if attempt == 3:
                raise
            time.sleep(1)


def metrics(expected, observed):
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
    }


def main():
    fixtures = [
        "service online now", "service online now", "service offline now",
        "job backup started today", "job backup started tomorrow",
        "job retry pending", "job retry pending",
    ]
    left, right = moon_assignments(fixtures), drain_assignments(fixtures)
    assert all((left[i] == left[j]) == (right[i] == right[j])
               for i in range(len(fixtures)) for j in range(i))
    print("Shared-configuration synthetic partition: match")
    scenarios = []
    for case in range(100):
        stem = "branch" + chr(65 + case % 26) + chr(65 + case // 26)
        scenarios.append([
            f"{stem} worker task alpha started",
            f"{stem} worker task alpha started",
            f"{stem} worker task beta started",
            f"{stem} worker warning beta stopped",
            f"{stem} worker task gamma started",
        ])
    moon = moon_assignments(scenarios)
    for case, lines in enumerate(scenarios):
        left, right = moon[case], drain_assignments(lines)
        assert all((left[i] == left[j]) == (right[i] == right[j])
                   for i in range(len(lines)) for j in range(i)), case
    print("100 shared-configuration synthetic scenarios: match", flush=True)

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
