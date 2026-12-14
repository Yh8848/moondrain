"""Choose BGL settings on the first 1000 lines, evaluate the last 1000."""
import csv
import io
import json
import os
from evaluate import fetch_csv, metrics, moon_assignments

rows = list(csv.DictReader(io.StringIO(fetch_csv("BGL"))))
lines = [row["Content"] for row in rows]
labels = [row["EventId"] for row in rows]
best = None
for depth in (0, 1, 2):
    for threshold in (0.4, 0.5, 0.7):
        os.environ["MOONDRAIN_DEPTH"] = str(depth)
        os.environ["MOONDRAIN_THRESHOLD"] = str(threshold)
        measured = metrics(labels[:1000], moon_assignments(lines[:1000]))
        candidate = (measured["group_accuracy"], depth, threshold)
        if best is None or candidate[0] > best[0]:
            best = candidate
        print(json.dumps({
            "depth": depth, "threshold": threshold,
            "split": "first_1000", **measured,
        }), flush=True)
_, depth, threshold = best
os.environ["MOONDRAIN_DEPTH"] = str(depth)
os.environ["MOONDRAIN_THRESHOLD"] = str(threshold)
print(json.dumps({
    "split": "held_out_last_1000",
    "depth": depth, "threshold": threshold,
    **metrics(labels[1000:], moon_assignments(lines[1000:])),
}), flush=True)
os.environ["MOONDRAIN_DEPTH"] = "2"
os.environ["MOONDRAIN_THRESHOLD"] = "0.7"
print(json.dumps({
    "split": "held_out_default",
    **metrics(labels[1000:], moon_assignments(lines[1000:])),
}), flush=True)
