"""Tests for bin/format_tedlh_output.py, run as a script the way TEDLH_PROCESSRESULTS calls it."""

import csv
import gzip
import subprocess
import sys
from pathlib import Path

import pytest


SCRIPT = Path(__file__).parents[2] / "bin" / "format_tedlh_output.py"

# (profile name, probability, E-value, query range, template range, template length)
PARTIAL = ("3.30.200.20|6j5tB01|S658607", 99.7, "5.2E-22", "6-96", "35-123", 154)  # covers 58% of the profile
GOOD = ("3.30.200.20|2pzpA01|P573961", 98.5, "1.8E-11", "28-96", "6-82", 83)
OTHER = ("1.10.510.10|2j0jA02|T607218", 97.0, "2E-05", "1-90", "1-95", 100)
WEAK = ("1.10.10.10|3jw4A00|S104239", 45.6, "1.8", "1-96", "1-96", 96)


def report(query, hits, length=96):
    """An HHblits report, with the fixed-width hit table and 30-character names HH-suite writes."""
    lines = [f"Query         {query}", f"Match_columns {length}", "No_of_seqs    1 out of 1", "", " No Hit                             Prob E-value P-value  Score    SS Cols Query HMM  Template HMM"]
    for number, (name, prob, evalue, qrange, trange, tlen) in enumerate(hits, 1):
        full_name = f"{name}|cath_4_4_0|tedlh_v1.2"
        lines.append(f"{number:3d} {full_name[:30]:30s} {prob:5.1f} {evalue:>7s} 6.3E-26  140.7   0.0   85 {qrange:>7s}   {trange:>7s} ({tlen})")
    lines.append("")
    for number, (name, prob, evalue, *_) in enumerate(hits, 1):
        lines += [f"No {number}", f">{name}|cath_4_4_0|tedlh_v1.2", f"Probab={prob}  E-value={evalue}  Score=140.75  Aligned_cols=85", "", f"Q {query}           6 SFSFYEL   12 (96)", ""]
    return "\n".join(lines) + "\n"


def run(tmp_path, text, *args):
    hhr, out = tmp_path / "in.hhr.gz", tmp_path / "out.tsv"
    with gzip.open(hhr, "wt") as handle:
        handle.write(text)
    result = subprocess.run([sys.executable, SCRIPT, "-i", hhr, "-o", out, *args], capture_output=True, text=True)
    if result.returncode:
        return result
    with open(out, newline="") as handle:
        return list(csv.DictReader(handle, delimiter="\t"))


def test_best_hit_must_cover_domain_and_profile(tmp_path):
    (row,) = run(tmp_path, report("dom1", [PARTIAL, GOOD, OTHER]))

    assert row == {
        "query_id": "dom1", "annotation": "3.30.200.20", "match_id": "3.30.200.20|2pzpA01|P573961",
        "evalue": "1.8e-11", "probability": "98.5", "query_cov": "0.719", "template_cov": "0.928",
    }


def test_coverage_cutoff_is_settable(tmp_path):
    (row,) = run(tmp_path, report("dom1", [PARTIAL, GOOD]), "--min-coverage", "0.5")
    assert row["match_id"] == "3.30.200.20|6j5tB01|S658607"


@pytest.mark.parametrize("evalue, annotation", [("0.001", "unknown"), ("10", "1.10.10.10")])
def test_evalue_cutoff_is_settable(tmp_path, evalue, annotation):
    (row,) = run(tmp_path, report("dom1", [WEAK]), "--evalue", evalue)
    assert row["annotation"] == annotation
    assert row["match_id"] == "1.10.10.10|3jw4A00|S104239"  # the rejected hit is still shown


def test_one_row_per_domain_sorted_even_without_hits(tmp_path):
    rows = run(tmp_path, report("dom2", [GOOD]) + report("dom3", []) + report("dom1", [OTHER]))

    assert [(row["query_id"], row["annotation"]) for row in rows] == [("dom1", "1.10.510.10"), ("dom2", "3.30.200.20"), ("dom3", "unknown")]
    assert rows[2]["match_id"] == rows[2]["evalue"] == ""


def test_no_domains_gives_header_only(tmp_path):
    assert run(tmp_path, "") == []
    assert (tmp_path / "out.tsv").read_text().startswith("query_id\tannotation\t")


def test_other_database_is_an_error(tmp_path):
    result = run(tmp_path, report("dom1", [GOOD]).replace(">3.30.200.20|2pzpA01|P573961", ">UniRef100_P12345"))
    assert result.returncode != 0
    assert "Not a TED-LH profile name" in result.stderr
