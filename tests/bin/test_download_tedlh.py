"""Tests for bin/download_tedlh.py against a local web server."""

import hashlib
import importlib.util
import io
import sys
import tarfile
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

import pytest


spec = importlib.util.spec_from_file_location("download_tedlh", Path(__file__).parents[2] / "bin" / "download_tedlh.py")
download_tedlh = importlib.util.module_from_spec(spec)
spec.loader.exec_module(download_tedlh)

CONTENT = bytes(range(256)) * 20
MD5 = hashlib.md5(CONTENT).hexdigest()


@pytest.fixture
def server():
    """Serves server.files, with byte ranges. Each item of server.cut ends one response early."""

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            content = self.server.files[self.path]
            start = int(self.headers.get("Range", "bytes=0-")[6:-1])
            self.server.starts.append(start)
            body = content[start:]
            self.send_response(206 if start else 200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body[: self.server.cut.pop(0)] if self.server.cut else body)

        def log_message(self, *args):
            pass

    httpd = HTTPServer(("127.0.0.1", 0), Handler)
    httpd.files, httpd.cut, httpd.starts = {"/file": CONTENT}, [], []
    httpd.url = f"http://127.0.0.1:{httpd.server_port}"
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    yield httpd
    httpd.shutdown()
    httpd.server_close()


def test_dropped_connection_is_resumed(server, tmp_path):
    server.cut = [1000]
    download_tedlh.download(f"{server.url}/file", tmp_path / "file", MD5, wait=0)

    assert (tmp_path / "file").read_bytes() == CONTENT
    assert server.starts == [0, 1000]


def test_wrong_md5_is_an_error_and_leaves_no_file(server, tmp_path):
    with pytest.raises(SystemExit, match="Could not download file"):
        download_tedlh.download(f"{server.url}/file", tmp_path / "file", "0" * 32, attempts=2, wait=0)

    assert server.starts == [0, 0]
    assert not (tmp_path / "file").exists()


def test_archives_are_unpacked_and_removed(server, tmp_path, monkeypatch):
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w:gz") as archive:
        info = tarfile.TarInfo("tedlh_class1/tedlh_class1_cs219.ffdata")
        info.size = len(CONTENT)
        archive.addfile(info, io.BytesIO(CONTENT))
    server.files["/1"] = buffer.getvalue()
    monkeypatch.setattr(download_tedlh, "FIGSHARE_URL", server.url)
    monkeypatch.setattr(download_tedlh, "FILES", {"full": [("tedlh_class1.tar.gz", 1, hashlib.md5(buffer.getvalue()).hexdigest())]})
    monkeypatch.setattr(sys, "argv", ["download_tedlh.py", "--version", "full", "--outdir", str(tmp_path / "db")])
    download_tedlh.main()

    assert [str(path.relative_to(tmp_path / "db")) for path in (tmp_path / "db").rglob("*") if path.is_file()] == ["tedlh_class1/tedlh_class1_cs219.ffdata"]
