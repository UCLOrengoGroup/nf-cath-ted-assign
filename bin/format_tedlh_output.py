#!/usr/bin/env python3
"""Pick the best TED-LH hit for each domain from HHblits output (.hhr) and assign its CATH superfamily.

TED-LH profiles are named <superfamily>|<CATH domain>|<profile ID>|<CATH version>|<TED-LH version>,
e.g. 3.30.200.20|6j5tB01|S658607|cath_4_4_0|tedlh_v1.2. The first letter of the profile ID says how
the profile was linked to the CATH domain: P primary (direct), S secondary or T tertiary (through
other profiles). See https://doi.org/10.1093/bioinformatics/btag470.

A domain gets the superfamily of its lowest E-value hit that passes the cutoffs. The coverage cutoff
applies to both the domain (query) and the profile (template), as in the paper. If no hit passes, the
annotation is "unknown" and the row shows the lowest E-value hit.
"""

import argparse
import csv
import gzip
import re
import sys

COLUMNS = ["query_id", "annotation", "match_id", "evalue", "probability", "query_cov", "template_cov"]

# Row of the hit table: No Hit Prob E-value P-value Score SS Cols Query-HMM Template-HMM(length)
HIT_ROW = re.compile(
    r"^\s*(?P<no>\d+) .{30}\s*(?P<prob>[\d.]+)\s+(?P<evalue>\S+)\s+\S+\s+\S+\s+\S+\s+\d+"
    r"\s+(?P<qstart>\d+)-(?P<qend>\d+)\s+(?P<tstart>\d+)-(?P<tend>\d+)\s*\((?P<tlen>\d+)\)\s*$"
)
TEDLH_NAME = re.compile(r"^\d+\.\d+\.\d+\.\d+\|[^|]+\|[^|]+")


def named(query, hits):
    """Return the hits of one search, after checking that each has its full name from the alignment section."""
    if any("match_id" not in hit for hit in hits.values()):
        sys.exit(f"{query}: hits without an alignment. Run HHblits with -B at least as large as -Z")
    return query, list(hits.values())


def read_hhr(handle):
    """Yield (query ID, hits) for each search in a file of one or more concatenated .hhr reports."""
    query, length, hits, number = None, None, {}, None
    for line in handle:
        if line.startswith("Query  "):
            if query is not None:
                yield named(query, hits)
            query, length, hits, number = line.split()[1], None, {}, None
        elif line.startswith("Match_columns"):
            length = int(line.split()[1])
        elif line.startswith("No ") and line[3:].strip().isdigit():
            number = int(line[3:])
        elif line.startswith(">") and number in hits:
            # The hit table cuts names at 30 characters: take the full name from the alignment
            name = TEDLH_NAME.match(line[1:])
            if not name:
                sys.exit(f"Not a TED-LH profile name: {line[1:].strip()}")
            hits[number]["match_id"] = name.group()
            number = None
        elif row := HIT_ROW.match(line):
            start, end = int(row["qstart"]), int(row["qend"])
            tstart, tend = int(row["tstart"]), int(row["tend"])
            hits[int(row["no"])] = {
                "evalue": float(row["evalue"]),
                "probability": float(row["prob"]),
                "query_cov": (end - start + 1) / length,
                "template_cov": (tend - tstart + 1) / int(row["tlen"]),
            }
    if query is not None:
        yield named(query, hits)


def best_hit(hits, max_evalue, min_coverage):
    """Return (hit, passed): the lowest E-value hit that passes the cutoffs, or else the lowest E-value hit."""
    passing = [
        hit for hit in hits
        if hit["evalue"] <= max_evalue and min(hit["query_cov"], hit["template_cov"]) >= min_coverage
    ]
    candidates = passing or hits
    return (min(candidates, key=lambda hit: hit["evalue"]) if candidates else None), bool(passing)


def format_row(query, hit, passed):
    row = {"query_id": query, "annotation": "unknown"}
    if hit:
        row.update(
            match_id=hit["match_id"],
            evalue=f"{hit['evalue']:.2g}",
            probability=f"{hit['probability']:.1f}",
            query_cov=f"{hit['query_cov']:.3f}",
            template_cov=f"{hit['template_cov']:.3f}",
        )
        if passed:
            row["annotation"] = hit["match_id"].split("|")[0]
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("-i", "--input", required=True, help="HHblits output, one or more .hhr reports (.gz or plain text)")
    parser.add_argument("-e", "--evalue", type=float, default=1e-3, help="Maximum E-value to assign a superfamily (default: %(default)s)")
    parser.add_argument("-c", "--min-coverage", type=float, default=0.7, help="Minimum fraction of both the domain and the profile covered by the hit (default: %(default)s)")
    parser.add_argument("-o", "--output", required=True, help="Output TSV, one row per domain")
    args = parser.parse_args()

    opener = gzip.open if args.input.endswith(".gz") else open
    with opener(args.input, "rt") as handle:
        rows = [format_row(query, *best_hit(hits, args.evalue, args.min_coverage)) for query, hits in read_hhr(handle)]

    with open(args.output, "w", newline="") as handle:
        writer = csv.DictWriter(handle, COLUMNS, delimiter="\t", lineterminator="\n", restval="")
        writer.writeheader()
        writer.writerows(sorted(rows, key=lambda row: row["query_id"]))


if __name__ == "__main__":
    main()
