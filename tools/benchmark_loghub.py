"""Time three independent passes over the pinned evaluation inputs."""
import hashlib
import json
import subprocess
from statistics import median

from evaluate import DATASETS, ROOT, REVISION, log_rows, normalized_csv, source_bytes


def load_samples():
    reference = (ROOT / "docs" / "evaluation-v08.jsonl").read_text(encoding="utf8")
    records = list(map(json.loads, reference.splitlines()[1:]))
    batches = []
    for dataset, record in zip(DATASETS, records):
        raw = source_bytes(dataset)
        if record["dataset"] != dataset or hashlib.sha256(raw).hexdigest() != record["raw_sha256"]:
            raise ValueError(f"{dataset}: unexpected dataset or SHA-256")
        lines = [row["Content"] for row in log_rows(normalized_csv(raw))]
        if len(lines) != record["lines"]:
            raise ValueError(f"{dataset}: unexpected line count")
        batches.append({"dataset": dataset, "lines": lines, "clusters": record["moondrain"]["clusters"]})
    if len(batches) != len(DATASETS) or len(records) != len(DATASETS):
        raise ValueError("incomplete dataset list")
    return batches


def main():
    payload = json.dumps(load_samples())
    runs = []
    for _ in range(3):
        result = subprocess.run(
            ["node", "tools/evaluate.cjs", "--loghub"], input=payload,
            cwd=ROOT, encoding="utf8", stdout=subprocess.PIPE, check=True,
        )
        runs.append(json.loads(result.stdout))
    print(json.dumps({
        "revision": REVISION, "datasets": DATASETS, "runs": runs,
        "medianLinesPerSecond": median(run["linesPerSecond"] for run in runs),
        "maxPeakRssKiB": max(run["peakRssKiB"] for run in runs),
    }, indent=2))


if __name__ == "__main__":
    main()
