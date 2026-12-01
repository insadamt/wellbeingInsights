"""Exercise the release collector handshake over a local socket pair without opening input devices."""

import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile


def handshake(binary, frame, expected, status=0):
    with tempfile.TemporaryDirectory(prefix="digital-activity-no-logind-") as folder:
        env = {**os.environ, "DBUS_SYSTEM_BUS_ADDRESS": "unix:path=" + str(Path(folder) / "missing")}
        context = socket.socketpair()
        with context[0] as client, context[1] as server:
            client.settimeout(5)
            with subprocess.Popen([binary, "serve"], stdin=server, stdout=subprocess.DEVNULL,
                                  stderr=subprocess.PIPE, env=env) as process:
                server.close()
                client.sendall(frame)
                with client.makefile("rb") as response:
                    data = response.readline()
                assert process.wait(timeout=5) == status
                assert (json.loads(data) if data else None) == expected, data


def main():
    binary = str(Path(sys.argv[1]).resolve())
    handshake(binary, b'{"type":"hello","version":99,"session":""}\n',
              {"type": "status", "state": "incompatible"})
    handshake(binary, b'{"type":"hello","version":2,"session":""}\n',
              {"type": "status", "state": "session_unavailable"})
    handshake(binary, b'{"type":"resume"}\n', None, status=1)
    print("PASS: incompatible protocol, unavailable logind, and unauthenticated commands fail closed")


if __name__ == "__main__":
    main()
