"""Tests for bin/run_foldclass.py. The weights are random and TM-align is replaced by a fixed score,
because neither is available here. The FOLDCLASS_SEARCH nf-test runs the real ones."""

import pickle
import sys
from pathlib import Path

import numpy as np
import pytest
import torch

sys.path.insert(0, str(Path(__file__).parents[2] / "bin"))
import run_foldclass  # noqa: E402


def atom(number, name="CA", residue="ALA", chain="A", altloc=" ", x=0.0):
    return f"ATOM  {number:>5}  {name:<3}{altloc}{residue} {chain}{number:>4}    {x:>8.3f}{0:>8.3f}{0:>8.3f}  1.00  0.00\n"


@pytest.fixture
def weights(tmp_path):
    torch.manual_seed(0)
    layers = torch.nn.Sequential(*(run_foldclass.EGNN(128, 256) for _ in range(2)))
    state = {f"encode_ca_egnn.{key}": value for key, value in layers.state_dict().items()}
    state |= {"posenc_as.pe": torch.rand(1, 3000, 128), "linout_c.bias": torch.zeros(5)}
    torch.save(state, tmp_path / "model.pt")
    return tmp_path / "model.pt"


@pytest.fixture
def run(tmp_path, weights, monkeypatch):
    """Search one query against two CATH domains. The query is a copy of the second, 2wteA02."""
    rng = np.random.default_rng(0)
    helix, query = (np.round(rng.normal(size=(30, 3)) * 10, 3).astype(np.float32) for _ in range(2))
    network = run_foldclass.Foldclass(weights)
    with torch.inference_mode():
        torch.save(torch.stack([network(torch.from_numpy(c)) for c in (helix, query)]), tmp_path / "db.pt")
    targets = [("/cath/1nl0L01.pdb", helix, "A" * 30), ("/cath/2wteA02.pdb", query, "A" * 30)]
    (tmp_path / "db.targets").write_bytes(pickle.dumps(targets))
    (tmp_path / "pdbs").mkdir()
    run_foldclass.write_calpha(tmp_path / "pdbs" / "query_TED01.pdb", query, "A" * 30)

    def run(tmscore=0.8, args=(), cath="1nl0L01 2 60 40 10\n2wteA02 1 10 10 10\n"):
        (tmp_path / "cath.txt").write_text("# comment\n" + cath)
        monkeypatch.setattr(run_foldclass, "tmalign", lambda query, target: tmscore)
        monkeypatch.setattr(sys, "argv", [
            "run_foldclass.py", str(tmp_path / "pdbs"), "-o", str(tmp_path / "out.tsv"), "--model", str(weights),
            "--db", str(tmp_path / "db.pt"), "--index", str(tmp_path / "db.targets"),
            "--cath-list", str(tmp_path / "cath.txt"), *args,
        ])
        run_foldclass.main()
        return [line.split("\t") for line in (tmp_path / "out.tsv").read_text().splitlines()]

    return run


def test_assigns_topology_of_closest_domain(run):
    assert run() == [run_foldclass.COLUMNS, ["query_TED01", "1.10.10", "2wteA02", "1.0000", "0.8000"]]


def test_tmscore_must_be_above_the_cutoff(run):
    assert run(tmscore=0.5)[1] == ["query_TED01", "unknown", "2wteA02", "1.0000", "0.5000"]
    assert run(tmscore=0.5, args=["--min-tmscore", "0.4"])[1][1] == "1.10.10"


def test_file_without_calpha_atoms_is_unknown(run, tmp_path):
    (tmp_path / "pdbs" / "empty_TED01.pdb").write_text("END\n")

    assert run()[1] == ["empty_TED01", "unknown", "", "", ""]


def test_match_missing_from_cath_list_fails(run):
    with pytest.raises(SystemExit, match="2wteA02"):
        run(cath="1nl0L01 2 60 40 10\n")


def test_blocks_do_not_change_the_embedding(weights):
    layer = run_foldclass.Foldclass(weights).encode_ca_egnn[0]
    feats, coords = torch.rand(40, 128), torch.rand(40, 3) * 10
    with torch.inference_mode():
        whole, blocks = layer(feats, coords, block_pairs=1600), layer(feats, coords, block_pairs=100)

    assert torch.allclose(whole, blocks, atol=1e-5)


def test_read_calpha_takes_one_atom_per_residue_of_the_first_model(tmp_path):
    pdb = tmp_path / "domain.pdb"
    pdb.write_text(
        "MODEL        1\n"
        + atom(1, name="N") + atom(1, altloc="A", x=1) + atom(1, altloc="B", x=9)
        + atom(2, residue="MSE", x=2) + atom(2, residue="TRP", chain="B", x=3)
        + "ENDMDL\nMODEL        2\n" + atom(1, x=7) + "ENDMDL\n"
    )  # fmt: skip
    coords, seq = run_foldclass.read_calpha(pdb)

    assert seq == "AXW"
    assert coords[:, 0].tolist() == [1, 2, 3]


def test_database_files_must_match(run, tmp_path):
    torch.save(torch.rand(3, 128), tmp_path / "db.pt")

    with pytest.raises(SystemExit, match="not the same database"):
        run()


def test_index_with_other_objects_is_rejected(run, tmp_path):
    (tmp_path / "db.targets").write_bytes(pickle.dumps([Path("x")]))

    with pytest.raises(pickle.UnpicklingError, match="Unexpected object"):
        run()
