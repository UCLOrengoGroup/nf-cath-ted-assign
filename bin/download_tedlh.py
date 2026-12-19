#!/usr/bin/env python3
"""Download the TED-LH profile HMM database from Figshare and check the md5 of every file.

TED-LH (TED Library of HMMs) was made by Claudia Alvarez-Carreno and colleagues:
  Data:  https://doi.org/10.6084/m9.figshare.28531754 (Figshare version 4, TED-LH v1.2)
  Paper: https://doi.org/10.1093/bioinformatics/btag470

lite: one HH-suite database of 50,221 profiles, one per CATH domain (1.4 GB)
full: three HH-suite databases, one per CATH class, 934,186 profiles in total (7.5 GB to download)
"""

import argparse
import hashlib
import sys
import tarfile
import time
import urllib.error
import urllib.request
from pathlib import Path

FIGSHARE_URL = "https://ndownloader.figshare.com/files"

# File name, Figshare file ID and md5, from https://api.figshare.com/v2/articles/28531754/versions/4
FILES = {
    "lite": [
        ("tedlh_lite_a3m.ffdata", 67286384, "ac98c148c73678fefaead236ed17c7c1"),
        ("tedlh_lite_a3m.ffindex", 67286357, "95af0bdaa9724658bdc64a4d084f35b3"),
        ("tedlh_lite_cs219.ffdata", 67286369, "63884fa4293287e9283f4679cd0d3cff"),
        ("tedlh_lite_cs219.ffindex", 67286360, "39e10dbd28a314573369cf3404462452"),
        ("tedlh_lite_hhm.ffdata", 67286387, "0a5256c5c603a37f4744d9139021fe07"),
        ("tedlh_lite_hhm.ffindex", 67286372, "5d61026342e578e3f6cd4464d047d38a"),
    ],
    "full": [
        ("tedlh_class1.tar.gz", 65287074, "be5dcd155967b6a22b2dce36bea1c4a7"),
        ("tedlh_class2.tar.gz", 65287080, "4eddbd64726f2989d376fc6d93092fe6"),
        ("tedlh_class3.tar.gz", 65287095, "56cbbaddb4e4b3e01473576bd40d307f"),
    ],
}

BLOCK = 1024 * 1024


def md5sum(path):
    digest = hashlib.md5()
    with open(path, "rb") as handle:
        while block := handle.read(BLOCK):
            digest.update(block)
    return digest.hexdigest()


def fetch(url, path):
    """Download url to path, continuing a partial file. Returns True once the file is complete."""
    done = path.stat().st_size if path.exists() else 0
    request = urllib.request.Request(url, headers={"Range": f"bytes={done}-"} if done else {})
    with urllib.request.urlopen(request, timeout=120) as response:
        resumed = response.status == 206
        expected = int(response.headers["Content-Length"]) + (done if resumed else 0)
        with open(path, "ab" if resumed else "wb") as handle:
            while block := response.read(BLOCK):
                handle.write(block)
    return path.stat().st_size == expected


def download(url, path, md5, attempts=5, wait=30):
    """Download a file and check its md5, retrying if the connection drops or the file is damaged."""
    for attempt in range(1, attempts + 1):
        try:
            if fetch(url, path):
                if md5sum(path) == md5:
                    return
                print(f"{path.name}: wrong md5, downloading it again", file=sys.stderr)
                path.unlink()
        except (urllib.error.URLError, OSError) as error:
            print(f"{path.name}: attempt {attempt} failed: {error}", file=sys.stderr)
        if attempt < attempts:
            time.sleep(wait)
    sys.exit(f"Could not download {path.name} from {url} after {attempts} attempts")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--version", choices=sorted(FILES), required=True, help="Which TED-LH database to download")
    parser.add_argument("--outdir", type=Path, required=True, help="Folder to write the database to")
    args = parser.parse_args()

    args.outdir.mkdir(parents=True, exist_ok=True)
    for name, file_id, md5 in FILES[args.version]:
        path = args.outdir / name
        download(f"{FIGSHARE_URL}/{file_id}", path, md5)
        if name.endswith(".tar.gz"):
            with tarfile.open(path) as archive:
                archive.extractall(args.outdir, filter="data")
            path.unlink()


if __name__ == "__main__":
    main()
