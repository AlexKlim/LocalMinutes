#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10,<3.13"
# dependencies = ["pyannote.metrics==3.2.1", "typing_extensions"]
# ///

import argparse
import json
import sqlite3
import sys
from pathlib import Path

from pyannote.core import Annotation, Segment
from pyannote.metrics.diarization import DiarizationErrorRate

STORE = Path.home() / "Library/Containers/com.jitera.Jiterka/Data/Library/Application Support/default.store"


def reference(path: Path) -> Annotation:
    annotation = Annotation(uri=path.stem)
    for number, line in enumerate(path.read_text().splitlines(), 1):
        if not line.strip() or line.startswith("\\"):
            continue
        try:
            start, end, speaker = line.split("\t", 2)
            annotation[Segment(float(start), float(end)), number] = speaker.strip()
        except ValueError:
            sys.exit(f"{path}:{number}: expected start<TAB>end<TAB>speaker, got {line!r}")
    return annotation


def transcripts(store: Path) -> dict[str, dict]:
    db = sqlite3.connect(store.as_uri() + "?mode=ro", uri=True)
    rows = db.execute("select ZFILEURL, ZTRANSCRIPTDATA from ZRECORDING where ZTRANSCRIPTDATA is not null")
    return {Path(url).stem: json.loads(data) for url, data in rows if url}


def hypothesis(name: str, transcript: dict) -> Annotation:
    annotation = Annotation(uri=name)
    for number, line in enumerate(transcript["lines"]):
        annotation[Segment(line["startTime"], line["endTime"]), number] = line["speakerId"]
    return annotation


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Diarization error rate of LocalMinutes transcripts against hand labels. "
        "Each labels file is an Audacity label export (start<TAB>end<TAB>speaker, in seconds) "
        "named after its recording: Meeting_2026-12-14_10-00-00.txt for Meeting_2026-12-14_10-00-00.m4a. "
        "Only the labelled span of each recording is scored."
    )
    parser.add_argument("labels", nargs="+", type=Path)
    parser.add_argument("--collar", type=float, default=0.5,
                        help="seconds around each reference boundary that are not scored, in total (default 0.5)")
    parser.add_argument("--store", type=Path, default=STORE, help="the app's SwiftData store")
    args = parser.parse_args()

    known = transcripts(args.store)
    metric = DiarizationErrorRate(collar=args.collar)

    print(f"{'recording':<32} {'DER':>7} {'missed':>7} {'false':>7} {'confused':>8}")
    for path in args.labels:
        if path.stem not in known:
            print(f"{path.stem:<32} no transcript in the store, skipped")
            continue
        ref = reference(path)
        result = metric(ref, hypothesis(path.stem, known[path.stem]), uem=ref.get_timeline().extent(), detailed=True)
        total = result["total"] or 1
        print(f"{path.stem:<32} {result['diarization error rate']:>7.1%} {result['missed detection'] / total:>7.1%} "
              f"{result['false alarm'] / total:>7.1%} {result['confusion'] / total:>8.1%}")

    if len(args.labels) > 1:
        print(f"{'all':<32} {abs(metric):>7.1%}")


if __name__ == "__main__":
    main()
