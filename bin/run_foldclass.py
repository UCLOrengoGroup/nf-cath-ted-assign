#!/usr/bin/env python3
"""Find the CATH domain closest to each query domain with Foldclass, and assign its CATH topology (fold).

Follows the Foldclass step of TED: embed the domain, take the CATH domain with the most similar
embedding (cosine similarity), and align the two with TM-align. The domain gets the topology
(C.A.T, e.g. 3.40.50) of that CATH domain if the TM-score, normalised by the length of the query
domain, is above the cutoff. Otherwise the annotation is "unknown". TED treats these matches as
topology level only, so the superfamily of the match is not used as an assignment.

Foldclass: Kandathil et al. 2025, https://doi.org/10.1093/bioinformatics/btaf277
TED:       Lau et al. 2024, https://doi.org/10.1126/science.adq4946

The network and the search are adapted from foldclass/embed in https://github.com/psipred/ted-tools
(MIT License, Copyright (c) 2024 University College London). The EGNN layer there is derived from
https://github.com/lucidrains/egnn-pytorch (MIT License). Changes: the distance matrix is processed
in blocks to limit memory, and TM-align uses the C-alpha coordinates stored in the database, so the
CATH PDB files are not needed.
"""

import argparse
import csv
import pickle
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import torch
from torch import nn
from torch.nn.functional import cosine_similarity

COLUMNS = ["query_id", "annotation", "match_id", "cosine_similarity", "tmscore"]

MAX_RESIDUES = 2000  # longer domains are cut, as in ted-tools
WIDTH = 128  # size of the embedding

THREE_TO_ONE = {
    "ALA": "A", "CYS": "C", "ASP": "D", "GLU": "E", "PHE": "F", "GLY": "G", "HIS": "H",
    "ILE": "I", "LYS": "K", "LEU": "L", "MET": "M", "ASN": "N", "PRO": "P", "GLN": "Q",
    "ARG": "R", "SER": "S", "THR": "T", "VAL": "V", "TRP": "W", "TYR": "Y",
}  # fmt: skip
ONE_TO_THREE = {one: three for three, one in THREE_TO_ONE.items()}


class EGNN(nn.Module):
    """Graph layer over all residue pairs. It uses distances only and does not move the coordinates."""

    def __init__(self, dim, m_dim):
        super().__init__()
        edge_dim = 2 * dim + 1
        self.edge_mlp = nn.Sequential(
            nn.Linear(edge_dim, edge_dim * 2), nn.SiLU(), nn.Linear(edge_dim * 2, m_dim), nn.SiLU()
        )
        self.edge_gate = nn.Sequential(nn.Linear(m_dim, 1), nn.Sigmoid())
        self.node_mlp = nn.Sequential(nn.Linear(dim + m_dim, dim * 2), nn.SiLU(), nn.Linear(dim * 2, dim))

    def forward(self, feats, coords, block_pairs=100_000):
        n, dim = feats.shape
        rows = max(1, block_pairs // n)
        messages = []
        for start in range(0, n, rows):
            block = slice(start, start + rows)
            size = feats[block].shape[0]
            distance = torch.linalg.norm(coords[block, None] - coords[None], dim=-1, keepdim=True)
            edges = torch.cat(
                (feats[block, None].expand(size, n, dim), feats[None].expand(size, n, dim), distance**2), dim=-1
            )
            m_ij = self.edge_mlp(edges)
            messages.append((m_ij * self.edge_gate(m_ij)).sum(dim=1))
        return self.node_mlp(torch.cat((feats, torch.cat(messages)), dim=-1)) + feats


class Foldclass(nn.Module):
    """Embeds the C-alpha coordinates of a domain as a vector of 128 numbers."""

    def __init__(self, weights):
        super().__init__()
        self.encode_ca_egnn = nn.Sequential(*(EGNN(WIDTH, WIDTH * 2) for _ in range(2)))
        # The classification heads in the file (linout_*) are only used in training
        state = torch.load(weights, map_location="cpu", weights_only=True)
        self.register_buffer("positions", state["posenc_as.pe"][0])
        self.load_state_dict(
            {k: v for k, v in state.items() if k.startswith("encode_ca_egnn.")} | {"positions": self.positions}
        )
        self.eval()

    def forward(self, coords):
        feats = self.positions[: len(coords)]
        for layer in self.encode_ca_egnn:
            feats = layer(feats, coords)
        return feats.mean(dim=0)


class ArrayUnpickler(pickle.Unpickler):
    """Reads the database index, a pickle, but only allows the NumPy arrays it is made of."""

    def find_class(self, module, name):
        if name == "_reconstruct" and module in ("numpy.core.multiarray", "numpy._core.multiarray"):
            return np.ndarray.__reduce__(np.empty(0))[0]
        if module == "numpy" and name in ("ndarray", "dtype"):
            return getattr(np, name)
        raise pickle.UnpicklingError(f"Unexpected object in the Foldclass index: {module}.{name}")


def read_database(embeddings, index):
    """Return the embeddings and the matching list of (domain ID, coordinates, sequence)."""
    vectors = torch.load(embeddings, map_location="cpu", weights_only=True)
    with open(index, "rb") as handle:
        targets = [(Path(name).stem, coords, seq) for name, coords, seq in ArrayUnpickler(handle).load()]
    if len(targets) != len(vectors):
        sys.exit(f"{embeddings} has {len(vectors)} domains but {index} has {len(targets)}: not the same database")
    return vectors, targets


def read_cath_list(path):
    """Return {domain ID: topology} from a CATH domain list (CathDomainList format)."""
    with open(path) as handle:
        rows = (line.split() for line in handle if not line.startswith("#"))
        return {row[0]: ".".join(row[1:4]) for row in rows if row}


def read_calpha(pdb):
    """Return the C-alpha coordinates and the sequence of a PDB file (first model, one atom per residue)."""
    coords, seq, seen = [], [], set()
    with open(pdb) as handle:
        for line in handle:
            if line.startswith("ENDMDL"):
                break
            residue = line[21:27]  # chain, residue number and insertion code
            if line.startswith("ATOM") and line[12:16] == " CA " and residue not in seen:
                seen.add(residue)
                coords.append([float(line[30:38]), float(line[38:46]), float(line[46:54])])
                seq.append(THREE_TO_ONE.get(line[17:20], "X"))
    return np.array(coords[:MAX_RESIDUES], dtype=np.float32), "".join(seq[:MAX_RESIDUES])


def write_calpha(path, coords, seq):
    """Write C-alpha atoms as a PDB file for TM-align."""
    with open(path, "w") as handle:
        for number, (xyz, residue) in enumerate(zip(coords, seq), start=1):
            handle.write(
                f"ATOM  {number:>5}  CA  {ONE_TO_THREE.get(residue, 'UNK')} A{number:>4}    "
                f"{xyz[0]:>8.3f}{xyz[1]:>8.3f}{xyz[2]:>8.3f}  1.00  0.00\n"
            )
        handle.write("END\n")


def tmalign(query, target):
    """Return the TM-score normalised by the length of the query. Each input is (coordinates, sequence)."""
    with tempfile.TemporaryDirectory(dir=".") as tmp:
        files = [f"{tmp}/query.pdb", f"{tmp}/target.pdb"]
        for path, (coords, seq) in zip(files, (query, target)):
            write_calpha(path, coords, seq)
        done = subprocess.run(["TMalign", *files, "-outfmt", "2"], capture_output=True, text=True)
    rows = [line.split("\t") for line in done.stdout.splitlines() if line and not line.startswith("#")]
    if done.returncode or len(rows) != 1:
        # Bioconda builds TM-align for processors with AVX2. Without it, the exit status is -4 (illegal instruction)
        sys.exit(f"TM-align failed with exit status {done.returncode}\n{done.stdout}{done.stderr}")
    return float(rows[0][2])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pdb_dir", type=Path, help="Folder with one PDB file per domain")
    parser.add_argument("-o", "--output", required=True, help="Output table (TSV)")
    parser.add_argument("--model", required=True, help="Foldclass weights (FINAL_foldclass_model.pt)")
    parser.add_argument("--db", required=True, help="Embeddings of the CATH domains (.pt)")
    parser.add_argument("--index", required=True, help="Names, coordinates and sequences of the CATH domains (.targets)")
    parser.add_argument("--cath-list", required=True, help="CATH codes of the domains (CathDomainList format)")
    parser.add_argument("-m", "--min-tmscore", type=float, default=0.5, help="TM-score cutoff (default: %(default)s)")
    parser.add_argument("-t", "--threads", type=int, default=1, help="CPU threads (default: %(default)s)")
    args = parser.parse_args()

    torch.set_num_threads(args.threads)
    network = Foldclass(args.model)
    vectors, targets = read_database(args.db, args.index)
    topologies = read_cath_list(args.cath_list)

    with open(args.output, "w", newline="") as handle, torch.inference_mode():
        writer = csv.DictWriter(handle, COLUMNS, delimiter="\t", lineterminator="\n")
        writer.writeheader()
        for pdb in sorted(args.pdb_dir.rglob("*.pdb")):
            coords, seq = read_calpha(pdb)
            if not seq:
                print(f"WARNING: no C-alpha atoms in {pdb.name}", file=sys.stderr)
                writer.writerow({"query_id": pdb.stem, "annotation": "unknown"})
                continue
            scores = cosine_similarity(vectors, network(torch.from_numpy(coords))[None], dim=-1)
            best = int(scores.argmax())
            match, match_coords, match_seq = targets[best]
            if match not in topologies:
                sys.exit(f"CATH domain {match} is in the Foldclass database but not in {args.cath_list}")
            tmscore = tmalign((coords, seq), (match_coords, match_seq))
            writer.writerow(
                {
                    "query_id": pdb.stem,
                    "annotation": topologies[match] if tmscore > args.min_tmscore else "unknown",
                    "match_id": match,
                    "cosine_similarity": f"{scores[best]:.4f}",
                    "tmscore": f"{tmscore:.4f}",
                }
            )


if __name__ == "__main__":
    main()
