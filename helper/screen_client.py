"""Relay private Hyprland events as bounded, acknowledged screen aggregate batches."""

import fcntl
import json
import os
from pathlib import Path
import selectors
import socket
import stat
import struct
import sys
import time
import uuid

from screen_activity import Activity, MAX_GAP_US

DEFAULT_INTERVAL = 60
RETRY_SECONDS = 5
MAX_PACKET = 60_000
CLOCK_DISCONTINUITY_MS = 500


def emit(message):
    print(json.dumps(message, separators=(",", ":"), allow_nan=False), flush=True)


class Collector:
    def __init__(self):
        self.activity = Activity()
        self.session = uuid.uuid4().hex
        self.last_packet = 0
        self.last_received = 0
        self.sender = None
        self.available = False
        self.paused = False
        self.waiting_barrier = False
        self.sequence = 0
        self.pending = None
        self.interval = DEFAULT_INTERVAL
        self.flush_at = time.monotonic() + self.interval
        self.sent_at = 0
        self.accept_after = 0

    def packet(self, message, sender):
        header, sequence, at, payload = message.decode().split("\t", 3)
        if header != "1":
            return
        sequence, at = int(sequence), int(at)
        received = time.monotonic_ns() // 1000
        if self.paused or at < self.accept_after or abs(received - at) > MAX_GAP_US:
            return
        self.last_received = received
        # Compositor timestamps use CLOCK_MONOTONIC, which stops during suspend.
        # Detect wall-clock steps (including resume) without attributing the
        # unobserved interval or moving already accumulated calendar buckets.
        wall_offset = time.time_ns() // 1_000_000 - received // 1000
        if abs(wall_offset - self.activity.wall_offset_ms) >= CLOCK_DISCONTINUITY_MS:
            self.activity.wall_offset_ms = wall_offset
            self.activity.at = None
            self.activity.clear_input()
        if self.sender != sender or (self.last_packet and sequence != self.last_packet + 1):
            # Missing datagrams leave a gap, so don't infer a click path or a focus switch.
            self.activity.clear_input()
            self.activity.at = None
        self.last_packet, self.sender = sequence, sender
        self.activity.receive(at, payload.splitlines())
        if payload.startswith("S\t"):
            self.status(True)

    def status(self, available):
        if available != self.available:
            self.available = available
            self.activity.dirty = True
            emit({"type": "status", "state": "tracking" if available else "unavailable"})

    def control(self, command):
        kind = command.get("type")
        if kind == "ack" and self.pending and command.get("sequence") == self.sequence:
            self.pending = None
        elif kind == "set_interval":
            seconds = command.get("seconds")
            if type(seconds) is int and 1 <= seconds <= 3600 and seconds != self.interval:
                self.interval = seconds
                self.flush_at = time.monotonic() + seconds
        elif kind == "barrier":
            self.paused = True
            self.waiting_barrier = True
            # A backup retains the inventory that was current at the boundary.
            self.activity.clear_input()
            self.activity.at = None
        elif kind == "resume":
            self.accept_after = time.monotonic_ns() // 1000
            self.paused = False
            self.last_packet = 0
            self.last_received = self.accept_after

    def tick(self):
        clock = time.monotonic()
        if not self.paused and self.available and time.monotonic_ns() // 1000 - self.last_received > MAX_GAP_US:
            self.activity.pause()
            self.status(False)
        if self.pending is None and self.has_updates() and (self.waiting_barrier or not self.sequence or clock >= self.flush_at):
            self.sequence += 1
            self.pending = {"type": "batch", "session": self.session, "sequence": self.sequence,
                            "observed_at": time.time(), **self.activity.bundle(self.available)}
            self.sent_at = clock - RETRY_SECONDS
            self.flush_at = clock + self.interval
        if self.pending and clock >= self.sent_at + RETRY_SECONDS:
            emit(self.pending)
            self.sent_at = clock
        if self.waiting_barrier and not self.pending:
            self.waiting_barrier = False
            emit({"type": "barrier"})

    def has_updates(self):
        return bool(self.activity.dirty or self.activity.hours or self.activity.grid)

    def wait_seconds(self):
        deadlines = []
        if self.available and not self.paused:
            deadlines.append((self.last_received + MAX_GAP_US) / 1_000_000)
        if self.pending:
            deadlines.append(self.sent_at + RETRY_SECONDS)
        elif self.has_updates():
            deadlines.append(self.flush_at)
        return max(0, min(deadlines) - time.monotonic()) if deadlines else None

    def run(self, receiver):
        emit({"type": "hello", "session": self.session})
        emit({"type": "status", "state": "awaiting_provider"})
        commands = bytearray()
        with selectors.DefaultSelector() as selector:
            selector.register(receiver, selectors.EVENT_READ, "event")
            selector.register(sys.stdin.fileno(), selectors.EVENT_READ, "control")
            while True:
                for key, _ in selector.select(self.wait_seconds()):
                    if key.data == "control":
                        incoming = os.read(sys.stdin.fileno(), 8192)
                        if not incoming:
                            return
                        commands.extend(incoming)
                        if len(commands) > 4096:
                            return
                        while (end := commands.find(b"\n")) >= 0:
                            self.control(json.loads(commands[:end]))
                            del commands[:end + 1]
                    else:
                        self.drain(receiver)
                self.tick()

    def drain(self, receiver):
        for _ in range(128):
            try:
                data, ancillary, flags, _ = receiver.recvmsg(MAX_PACKET, socket.CMSG_SPACE(12))
            except BlockingIOError:
                return
            if flags & (socket.MSG_TRUNC | socket.MSG_CTRUNC):
                continue
            for level, code, value in ancillary:
                if level == socket.SOL_SOCKET and code == socket.SCM_CREDENTIALS:
                    pid, uid, _ = struct.unpack("3i", value)
                    if uid == os.getuid():
                        try:
                            self.packet(data, pid)
                        except (ValueError, OverflowError, UnicodeError, IndexError):
                            self.activity.clear_input()


def listen():
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    instance = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if not runtime or not instance:
        emit({"type": "status", "state": "unsupported"})
        return
    if not all(char.isalnum() or char in "_-" for char in instance):
        raise ValueError("Invalid Hyprland runtime")
    path = Path(runtime) / ("digital-activity-" + instance[-24:] + ".sock")
    lock = path.with_suffix(".lock")
    descriptor = os.open(lock, os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if path.exists():
            if not stat.S_ISSOCK(path.lstat().st_mode):
                raise ValueError("Screen event path is already in use")
            path.unlink()
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM | socket.SOCK_NONBLOCK) as receiver:
            receiver.setsockopt(socket.SOL_SOCKET, socket.SO_PASSCRED, 1)
            receiver.bind(str(path))
            try:
                Collector().run(receiver)
            finally:
                path.unlink(missing_ok=True)
    finally:
        os.close(descriptor)


if __name__ == "__main__":
    os.umask(0o077)
    try:
        listen()
    except (OSError, ValueError):
        emit({"type": "status", "state": "unavailable"})
