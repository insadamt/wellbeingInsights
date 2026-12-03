"""Aggregate private compositor events in memory using display-local axes and calendar buckets."""

from collections import defaultdict
import datetime as dt
import math
import time

from screen_geometry import Output, cell_at, identities, segment_cells

IDLE_US = 5_000_000
MAX_GAP_US = 2_500_000
DURATIONS = ("connected_ms", "on_ms", "focused_ms", "active_ms", "cursor_ms", "interactive_ms", "dimensioned_ms")
COUNTERS = ("pixels", "metres", "unknown_pixels", "clicks", "cursor_switches", "focus_switches")
METRICS = (*DURATIONS, *COUNTERS)
GRID_METRICS = ("click", "movement", "presence")


def bucket(wall_ms):
    local = dt.datetime.fromtimestamp(wall_ms / 1000).astimezone()
    date, hour = local.date().isoformat(), local.hour
    offset = int(local.utcoffset().total_seconds())
    next_hour = wall_ms + 3_600_000 - (local.minute * 60_000 + local.second * 1000 + local.microsecond // 1000)
    return (date, hour, offset), next_hour


class Activity:
    def __init__(self, wall_offset_ms=None):
        self.wall_offset_ms = wall_offset_ms if wall_offset_ms is not None else time.time_ns() // 1_000_000 - time.monotonic_ns() // 1_000_000
        self.outputs = {}
        self.descriptions = {}
        self.hours = defaultdict(lambda: dict.fromkeys(METRICS, 0))
        self.grid = defaultdict(lambda: dict.fromkeys(GRID_METRICS, 0))
        self.at = None
        self.cursor = None
        self.focus = ""
        self.enabled = False
        self.last_use = 0
        self.last_motion = 0
        self.dirty = False

    def local_bucket(self, at):
        return bucket(at // 1000 + self.wall_offset_ms)[0]

    def hour(self, at, monitor):
        return self.hours[(monitor, *self.local_bucket(at))]

    def cell(self, date, monitor, position):
        identifier, output = monitor
        return self.grid[(identifier, date, cell_at(output.normalized(position)))]

    def advance(self, now):
        before, self.at = self.at, now
        if before is None or not 0 <= now - before <= MAX_GAP_US:
            self.clear_input()
            return

        cursor = self.at_position(self.cursor)
        position = before // 1000
        end_ms = now // 1000
        while position < end_ms:
            (date, hour, offset), edge = bucket(position + self.wall_offset_ms)
            end = min(end_ms, edge - self.wall_offset_ms)
            interval = end - position
            for connector, (identifier, output) in self.outputs.items():
                totals = self.hours[identifier, date, hour, offset]
                totals["connected_ms"] += interval
                totals["on_ms"] += interval if output.on else 0
                if self.enabled and output.interactive:
                    totals["interactive_ms"] += interval
                    if output.mm_width > 0 and output.mm_height > 0:
                        totals["dimensioned_ms"] += interval
                if self.enabled and output.interactive and connector == self.focus:
                    totals["focused_ms"] += interval
                    totals["active_ms"] += max(0, min(end, (self.last_use + IDLE_US) // 1000) - position) if self.last_use else 0
                if self.enabled and cursor and cursor[0] == identifier:
                    totals["cursor_ms"] += max(0, min(end, (self.last_motion + IDLE_US) // 1000) - position) if self.last_motion else 0
                    self.cell(date, cursor, self.cursor)["presence"] += interval
            position = end

    def clear_input(self):
        self.cursor = None
        self.focus = ""
        self.last_use = 0
        self.last_motion = 0

    def at_position(self, position):
        if position is None:
            return None
        return next((monitor for monitor in self.outputs.values() if monitor[1].contains(position)), None)

    def focus_changed(self, at, connector):
        previous, self.focus = self.outputs.get(self.focus), connector
        incoming = self.outputs.get(connector)
        if previous and incoming and previous[0] != incoming[0] and incoming[1].interactive:
            self.hour(at, incoming[0])["focus_switches"] += 1

    def snapshot(self, at, active, focus, position, raw_outputs):
        outputs = identities(raw_outputs, self.outputs)
        if self.outputs != outputs:
            for identifier, output in outputs.values():
                self.descriptions[identifier] = output.metadata(identifier)
            # Geometry changes can move the cursor without a physical traversal.
            self.cursor = None
            self.dirty = True
        self.outputs = outputs
        if not active:
            self.clear_input()
        elif not self.enabled:
            self.cursor, self.focus = position, focus
        else:
            self.focus_changed(at, focus)
            self.move(at, position, input_event=False)
        self.enabled = active

    def move(self, at, position, input_event=True):
        previous, self.cursor = self.cursor, position
        if previous is None or position == previous:
            return
        origin, target = self.at_position(previous), self.at_position(position)
        if origin and target and origin[0] != target[0]:
            self.hour(at, target[0])["cursor_switches"] += 1
        if input_event:
            self.last_use = self.last_motion = at
        self.add_distance(at, previous, position)

    def add_distance(self, at, start, end):
        date = self.local_bucket(at)[0]
        dx, dy = (b - a for a, b in zip(start, end))
        full_length = math.hypot(dx, dy)
        # When outputs overlap, credit each part of the path only once.
        spans = []
        for identifier, output in self.outputs.values():
            span = output.segment(start, end) if output.interactive else None
            if span:
                spans.append((*span, identifier, output))
        edges = sorted({edge for low, high, _, _ in spans for edge in (low, high)})
        for low, high in zip(edges, edges[1:]):
            center = (low + high) / 2
            monitor = next(((identifier, output) for a, b, identifier, output in spans if a <= center < b), None)
            if not monitor:
                continue
            identifier, output = monitor
            fraction = high - low
            length = full_length * fraction
            totals = self.hour(at, identifier)
            totals["pixels"] += length
            metres = output.metres(dx * fraction, dy * fraction)
            totals["unknown_pixels" if metres is None else "metres"] += length if metres is None else metres
            normalized = [output.normalized((start[0] + dx * t, start[1] + dy * t)) for t in (low, high)]
            for cell, share in segment_cells(*normalized):
                self.grid[identifier, date, cell]["movement"] += length * share

    def click(self, at, position):
        # The compositor gives the actual button position, including touchpad taps.
        self.move(at, position)
        self.last_use = self.last_motion = at
        monitor = self.at_position(position)
        if monitor:
            self.hour(at, monitor[0])["clicks"] += 1
            self.cell(self.local_bucket(at)[0], monitor, position)["click"] += 1

    def receive(self, at, payload):
        self.advance(at)
        command, *fields = payload[0].split("\t")
        if command == "S":
            active, focus, x, y = fields
            outputs = [Output.parse(line) for line in payload[1:]]
            self.snapshot(at, active == "1", focus, (float(x), float(y)), {out.connector: out for out in outputs})
        elif self.enabled:
            if command == "M":
                self.move(at, tuple(map(float, fields)))
            elif command == "C":
                self.click(at, tuple(map(float, fields)))
            elif command == "F":
                self.focus_changed(at, fields[0])
            elif command == "A":
                self.last_use = at

    def pause(self):
        self.outputs.clear()
        self.enabled = False
        self.at = None
        self.clear_input()
        self.dirty = True

    def bundle(self, available):
        rows = [[identifier, date, hour, offset, *(totals[key] for key in METRICS)]
                for (identifier, date, hour, offset), totals in self.hours.items()]
        grid = [[identifier, date, cell, *(totals[key] for key in GRID_METRICS)]
                for (identifier, date, cell), totals in self.grid.items()]
        self.hours.clear()
        self.grid.clear()
        self.dirty = False
        devices = list(self.descriptions.values())
        self.descriptions = {identifier: output.metadata(identifier) for identifier, output in self.outputs.values()}
        return {"devices": devices, "present": [key for key, _ in self.outputs.values()],
                "available": available, "hours": rows, "grid": grid}
