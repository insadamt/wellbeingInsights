"""Relay framed keyboard aggregates between a DMS child process and the root-owned Unix socket."""

import errno
import json
import os
import selectors
import socket
import stat
import struct
import sys
from pathlib import Path

SOCKET_PATH = Path("/run/digital-activity/keyboard.sock")
LIMIT = 16 * 1024 * 1024


def emit(message):
    print(json.dumps(message, separators=(",", ":")), flush=True)


def connect(path):
    info = path.lstat()
    if not stat.S_ISSOCK(info.st_mode) or info.st_uid != 0:
        raise PermissionError("Untrusted collector socket")
    client = socket.socket(socket.AF_UNIX)
    try:
        client.settimeout(3)
        client.connect(str(path))
        _, uid, _ = struct.unpack("3i", client.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
        if uid != 0:
            raise PermissionError("Untrusted collector listener")
        return client
    except OSError:
        client.close()
        raise


def relay(client, control):
    with selectors.DefaultSelector() as sources:
        sources.register(client, selectors.EVENT_READ, (client.fileno(), bytearray(), LIMIT))
        sources.register(control, selectors.EVENT_READ, (control, bytearray(), 32768))
        for_event = {control: client.sendall, client.fileno(): sys.stdout.buffer.write}
        while True:
            for key, _ in sources.select():
                fd, pending, maximum = key.data
                data = os.read(fd, 8192)
                if not data:
                    return
                pending.extend(data)
                if len(pending) > maximum:
                    raise ValueError("Collector frame too large")
                while (end := pending.find(b"\n")) >= 0:
                    for_event[fd](bytes(pending[:end + 1]))
                    del pending[:end + 1]
                if fd != control:
                    sys.stdout.buffer.flush()


def main():
    try:
        with connect(SOCKET_PATH) as client:
            hello = {"type": "hello", "version": 4, "session": os.environ.get("XDG_SESSION_ID", "")}
            client.sendall((json.dumps(hello) + "\n").encode())
            relay(client, sys.stdin.fileno())
    except OSError as error:
        if error.errno in (errno.ENOENT, errno.ECONNREFUSED):
            state = "setup_required"
        elif isinstance(error, PermissionError):
            state = "permission_denied"
        else:
            state = "unavailable"
        emit({"type": "status", "state": state})
    except ValueError:
        emit({"type": "status", "state": "incompatible"})


if __name__ == "__main__":
    main()
