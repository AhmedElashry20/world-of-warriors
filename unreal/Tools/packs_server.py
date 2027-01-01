"""A file server for a trial of the cities' packs on this machine (only this machine can reach it).

    python3 Tools/packs_server.py <folder made by split_packs.py> [port, default 8099] [--slow MB/s] [--drop N] [--spoil N [--times K]]

--slow: no faster than that. --drop: every Nth answer breaks off in the middle. --spoil: one byte of every
Nth answer is wrong, K times at most. (Python's own server does not know Range, which the game asks with.)
"""

import argparse
import http.server
import pathlib
import re
import time


def main() -> None:
    a = argparse.ArgumentParser()
    a.add_argument("folder", type=pathlib.Path)
    a.add_argument("port", type=int, nargs="?", default=8099)
    a.add_argument("--slow", type=float, default=0.0)
    a.add_argument("--drop", type=int, default=0)
    a.add_argument("--spoil", type=int, default=0)
    a.add_argument("--times", type=int, default=1 << 30)
    o = a.parse_args()
    root = o.folder.resolve()
    asked, spoiled = 0, 0

    class Files(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def do_GET(self) -> None:
            nonlocal asked, spoiled
            file = (root / self.path.lstrip("/").split("?")[0]).resolve()
            if root not in file.parents or not file.is_file():
                self.send_error(404)
                return
            whole = file.stat().st_size
            start, end, code = 0, whole - 1, 200
            if m := re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", "")):
                start, end, code = int(m[1]), min(int(m[2] or whole - 1), whole - 1), 206
                if start > end:
                    self.send_error(416)
                    return
            with open(file, "rb") as f:
                f.seek(start)
                data = bytearray(f.read(end - start + 1))
            if code == 206:
                asked += 1
                if o.spoil and asked % o.spoil == 0 and spoiled < o.times:
                    spoiled += 1
                    data[len(data) // 2] ^= 0xFF
            self.send_response(code)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Accept-Ranges", "bytes")
            if code == 206:
                self.send_header("Content-Range", f"bytes {start}-{end}/{whole}")
            self.end_headers()
            broken = code == 206 and o.drop and asked % o.drop == 0
            for at in range(0, len(data) // 2 if broken else len(data), 1 << 18):
                self.wfile.write(data[at:min(at + (1 << 18), len(data) // 2 if broken else len(data))])
                if o.slow:
                    time.sleep(0.25 / o.slow)
            if broken:
                self.close_connection = True

    print(f"{root} at http://127.0.0.1:{o.port}", flush=True)
    http.server.ThreadingHTTPServer(("127.0.0.1", o.port), Files).serve_forever()


if __name__ == "__main__":
    main()
