"""Choose settings on the first 1000 lines, evaluate the last 1000."""
import argparse
import csv
import io
import json
from collections import Counter, defaultdict
from itertools import combinations
from evaluate import fetch_csv, metrics, moon_assignments


def report(split, expected, actual, **settings):
    # Count pairs of labels inside each predicted cluster without printing log content.
    by_cluster = defaultdict(Counter)
    for label, cluster in zip(expected, actual):
        by_cluster[cluster][label] += 1
    merges = Counter()
    splits = Counter()
    for counts in by_cluster.values():
        for a, b in combinations(sorted(counts), 2):
            merges[a, b] += counts[a] * counts[b]
    for label, total in Counter(expected).items():
        splits[label] = sum(counts[label] * (total - counts[label])
                            for counts in by_cluster.values()) // 2
    measured = metrics(expected, actual)
    assert sum(merges.values()) == measured["false_merge_pairs"]
    assert sum(splits.values()) == measured["false_split_pairs"]
    print(json.dumps({
        "split": split, **settings, **measured,
        "merge_examples": merges.most_common(2),
        "split_examples": (+splits).most_common(2),
    }), flush=True)


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("dataset", nargs="?", choices=["BGL", "Linux"], default="BGL")
dataset = parser.parse_args().dataset
rows = list(csv.DictReader(io.StringIO(fetch_csv(dataset))))
if len(rows) != 2000:
    raise ValueError(f"expected 2000 rows for {dataset}")
lines = [row["Content"] for row in rows]
labels = [row["EventId"] for row in rows]
best = None
for depth in (0, 1, 2):
    for threshold in (0.4, 0.5, 0.7):
        measured = metrics(labels[:1000], moon_assignments(
            lines[:1000], depth=depth, threshold=threshold,
        ))
        candidate = (measured["group_accuracy"], depth, threshold)
        if best is None or candidate[0] > best[0]:
            best = candidate
        print(json.dumps({
            "depth": depth, "threshold": threshold,
            "split": "first_1000", **measured,
        }), flush=True)
_, depth, threshold = best
report("held_out_last_1000", labels[1000:],
       moon_assignments(lines[1000:], depth=depth, threshold=threshold),
       depth=depth, threshold=threshold)
report("held_out_default", labels[1000:], moon_assignments(lines[1000:]))
report("full_default", labels, moon_assignments(lines))
