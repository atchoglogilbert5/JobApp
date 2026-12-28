#!/usr/bin/env python3
"""Update feature test statuses using Flutter's machine-readable test events."""
import argparse
import json
from pathlib import Path

def read_results(path):
    names, outcomes = {}, {}
    complete = False
    for line in Path(path).read_text().splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if not isinstance(event, dict):
            continue
        kind = event.get("type")
        if kind == "testStart":
            test = event["test"]
            names[test["id"]] = test["name"]
        elif kind == "testDone" and not event.get("hidden", False):
            name = names.get(event.get("testID"))
            if name:
                status = ("not_tested" if event.get("skipped") else
                          "passed" if event.get("result") == "success" else "failed")
                outcomes.setdefault(name, []).append(status)
        elif kind == "done":
            complete = True
    return outcomes, complete

def update(data, outcomes, complete, evidence):
    for feature in data["features"] + data.get("maintenance_tests", []):
        expected = feature["tests"]
        observed = [result for name in expected for result in outcomes.get(name, [])]
        if "failed" in observed:
            status = "failed"
        elif expected and complete and all(outcomes.get(name) and
                all(x == "passed" for x in outcomes[name]) for name in expected):
            status = "partial" if feature.get("test_scope") == "partial" else "passed"
        else:
            status = "not_tested"
        feature["test_status"] = status
        feature["test_evidence"] = evidence if expected else None
    return data

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("events")
    parser.add_argument("--tracker", default="features.json")
    parser.add_argument("--commit", required=True)
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--run-url", required=True)
    args = parser.parse_args()
    outcomes, complete = read_results(args.events)
    path = Path(args.tracker)
    data = json.loads(path.read_text())
    evidence = {"commit": args.commit, "run_id": args.run_id,
                "run_url": args.run_url, "source": "Flutter machine test events",
                "stream_complete": complete}
    update(data, outcomes, complete, evidence)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    for status in ("passed", "partial", "failed", "not_tested"):
        print(f"{status}: {sum(f['test_status'] == status for f in data['features'])}")

if __name__ == "__main__":
    main()
