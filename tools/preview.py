"""Serve the bundled game from a stable localhost origin so browser saves survive restarts."""

import argparse
import errno
from functools import partial
from http.client import HTTPConnection, HTTPException
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import socket
import sys
import threading
import webbrowser

HOST = "127.0.0.1"
PORT = 8879
ORIGIN = f"http://{HOST}:{PORT}"
DOCS = Path(__file__).resolve().parents[1] / "docs"


class PreviewServer(ThreadingHTTPServer):
    # On Windows SO_REUSEADDR can allow two servers to listen on the same port.
    allow_reuse_address = os.name != "nt"

    def server_bind(self):
        if os.name == "nt":
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()


def preview_is_running():
    connection = HTTPConnection(HOST, PORT, timeout=2)
    try:
        connection.request("GET", "/")
        response = connection.getresponse()
        page = response.read(32_768)
        return (response.status == 200 and b"<title>Naval Fleet Command" in page
                and b'href="play/"' in page)
    except (OSError, HTTPException):
        return False
    finally:
        connection.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--overview", action="store_true", help="open the overview before playing")
    args = parser.parse_args()
    url = ORIGIN + ("/" if args.overview else "/play/")
    open_browser = os.environ.get("NFC_PREVIEW_NO_BROWSER") != "1"
    handler = partial(SimpleHTTPRequestHandler, directory=str(DOCS))
    try:
        server = PreviewServer((HOST, PORT), handler)
    except OSError as error:
        if error.errno == errno.EADDRINUSE or (os.name == "nt" and error.errno == errno.EACCES):
            if preview_is_running():
                print(f"The Naval Fleet Command preview is already running.\n{url}", flush=True)
                if open_browser:
                    webbrowser.open(url)
                return 0
            print(f"Another application is using port {PORT}. Close it and launch again to use your saved missions.", file=sys.stderr)
        else:
            print(f"Cannot start the preview at {url}: {error}", file=sys.stderr)
        return 1

    with server:
        print(f"Naval Fleet Command\n{url}\nPress Ctrl+C or close this window to stop.", flush=True)
        if open_browser:
            threading.Timer(0.1, webbrowser.open, args=(url,)).start()
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
