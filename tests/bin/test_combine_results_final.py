"""Tests for the contrasTED and Foldclass columns in bin/combine_results_final.py, run as a script the way COLLECTRESULTSFINAL calls it."""

import csv
import subprocess
import sys
from pathlib import Path


SCRIPT = Path(__file__).parents[2] / "bin" / "combine_results_final.py"

DOM1 = "AF-P12345-F1-model_v4_TED01"
DOM2 = "AF-P12345-F1-model_v4_TED02"


def write_tsv(path, rows):
    path.write_text("".join("\t".join(map(str, row)) + "\n" for row in rows))
    return path


def write_inputs(tmp_path):
    """Two domains of one chain, with the inputs COLLECTRESULTSFINAL always passes."""
    return {
        "-t": write_tsv(tmp_path / "transform.tsv", [
            ["uniprot_id", "md5_domain", "consensus_level", "chopping", "nres_domain"],
            [DOM1, "md5a", "high", "1-100", 100],
            [DOM2, "md5b", "medium", "101-200", 100],
        ]),
        "-g": write_tsv(tmp_path / "globularity.tsv", [
            ["model_id", "chopping", "md5", "packing_density", "normed_radius_gyration"],
            [DOM1, "1-100", "md5a", 11.0, 0.30],
            [DOM2, "101-200", "md5b", 9.0, 0.40],
        ]),
        "-p": write_tsv(tmp_path / "plddt.tsv", [
            [f"{DOM1}.pdb", 90.0, "md5a"],
            [f"{DOM2}.pdb", 70.0, "md5b"],
        ]),
        "-q": write_tsv(tmp_path / "quality.tsv", [
            ["PDB_ID,Chain_ID,Sequence_MD5,Dom_Domain_Count,DomQual"],
            [f"{DOM1},A,md5a,1,0.9"],
            [f"{DOM2},A,md5b,1,0.8"],
        ]),
        "-f": write_tsv(tmp_path / "foldseek.tsv", [
            ["query_id", "target_id", "evalue", "tmscore", "code", "type", "qcov", "tcov"],
            [DOM1, "1abcA01", 0.001, 0.8, "1.10.10.10", "H", 0.9, 0.9],
        ]),
    }


def run_combine(tmp_path, contrasted_rows=None, foldclass_rows=None):
    args = [sys.executable, SCRIPT]
    for flag, path in write_inputs(tmp_path).items():
        args += [flag, path]
    if contrasted_rows is not None:
        args += ["-c", write_tsv(tmp_path / "contrasted.tsv", contrasted_rows)]
    if foldclass_rows is not None:
        args += ["--foldclass", write_tsv(tmp_path / "foldclass.tsv", foldclass_rows)]
    output = tmp_path / "final_results.tsv"
    subprocess.run(args + ["-o", output], check=True, capture_output=True, text=True)
    with open(output, newline="") as handle:
        return list(csv.DictReader(handle, delimiter="\t"))


def test_without_contrasted_has_no_contrasted_columns(tmp_path):
    rows = run_combine(tmp_path)

    assert [row["uniprot_id"] for row in rows] == [DOM1, DOM2]
    assert not any(col.startswith("contrasted_") for col in rows[0])
    assert list(rows[0])[-1] == "Q_score"


def test_contrasted_columns_join_on_domain_id_before_q_score(tmp_path):
    rows = run_combine(tmp_path, [
        ["query_id", "predicted_annotation", "distance"],
        [DOM2, "unknown", 0.40],
        [DOM1, "1.10.10.10", 0.05],
    ])

    by_domain = {row["uniprot_id"]: row for row in rows}
    assert len(rows) == 2
    assert by_domain[DOM1]["contrasted_annotation"] == "1.10.10.10"
    assert by_domain[DOM1]["contrasted_distance"] == "0.05"
    assert by_domain[DOM2]["contrasted_annotation"] == "unknown"
    assert list(rows[0])[-3:] == ["contrasted_annotation", "contrasted_distance", "Q_score"]


def test_domain_without_contrasted_row_is_empty(tmp_path):
    rows = run_combine(tmp_path, [
        ["query_id", "predicted_annotation", "distance"],
        [DOM1, "1.10.10.10", 0.05],
    ])

    by_domain = {row["uniprot_id"]: row for row in rows}
    assert by_domain[DOM2]["contrasted_annotation"] == ""
    assert by_domain[DOM2]["contrasted_distance"] == ""


def test_later_contrasted_columns_pass_through_with_prefix(tmp_path):
    rows = run_combine(tmp_path, [
        ["query_id", "predicted_annotation", "nearest_domain", "distance", "length_ratio"],
        [DOM1, "1.10.10.10", "1abcA01", 0.05, 0.95],
    ])

    assert list(rows[0])[-5:] == [
        "contrasted_annotation", "contrasted_nearest_domain", "contrasted_distance", "contrasted_length_ratio", "Q_score",
    ]
    assert rows[0]["contrasted_nearest_domain"] == "1abcA01"


def test_q_score_is_unchanged_by_contrasted(tmp_path):
    (tmp_path / "without").mkdir()
    (tmp_path / "with").mkdir()
    without = run_combine(tmp_path / "without")
    with_contrasted = run_combine(tmp_path / "with", [
        ["query_id", "predicted_annotation", "distance"],
        [DOM1, "1.10.10.10", 0.05],
        [DOM2, "unknown", 0.40],
    ])

    assert [row["Q_score"] for row in without] == [row["Q_score"] for row in with_contrasted]


def test_foldclass_columns_join_on_domain_id_after_contrasted(tmp_path):
    rows = run_combine(
        tmp_path,
        contrasted_rows=[["query_id", "predicted_annotation", "distance"], [DOM1, "1.10.10.10", 0.05]],
        foldclass_rows=[
            ["query_id", "annotation", "match_id", "cosine_similarity", "tmscore"],
            [DOM2, "3.30.200", "6yz4A01", "0.7830", "0.5359"],
            [DOM1, "unknown", "3hztA01", "0.6617", "0.4249"],
        ],
    )

    by_domain = {row["uniprot_id"]: row for row in rows}
    assert by_domain[DOM1]["foldclass_annotation"] == "unknown"
    assert by_domain[DOM2]["foldclass_annotation"] == "3.30.200"
    assert by_domain[DOM2]["foldclass_tmscore"] == "0.5359"
    assert list(rows[0])[-7:] == [
        "contrasted_annotation", "contrasted_distance",
        "foldclass_annotation", "foldclass_match_id", "foldclass_cosine_similarity", "foldclass_tmscore", "Q_score",
    ]


def test_without_foldclass_has_no_foldclass_columns(tmp_path):
    assert not any(col.startswith("foldclass_") for col in run_combine(tmp_path)[0])
