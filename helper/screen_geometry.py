"""Map compositor output geometry to logical and physical display coordinates."""

from dataclasses import dataclass
from hashlib import sha256
import math

from screen_grid import COLUMNS, ROWS


def label(hex_text):
    return "".join(char for char in bytes.fromhex(hex_text).decode("utf-8", "replace") if char.isprintable()).strip()[:160]


@dataclass(frozen=True)
class Output:
    connector: str
    name: str
    model_id: str
    x: float
    y: float
    width: float
    height: float
    pixel_width: float
    pixel_height: float
    mm_width: float
    mm_height: float
    refresh: float
    scale: float
    transform: int
    on: bool
    mirror: bool
    port_model: str = ""

    @classmethod
    def parse(cls, line):
        connector, name, make, model, serial, *numbers = line.split("\t")
        *geometry, transform, flags = numbers
        values = tuple(map(float, geometry))
        if len(values) != 10 or any(not math.isfinite(value) for value in values):
            raise ValueError("Invalid output geometry")
        if serial and label(serial).strip("0 -"):
            model_id = f"edid:{make}:{model}:{serial}"
        else:
            model_id = ""
        flags = int(flags)
        return cls(connector, label(name) or label(connector) or "Display", model_id, *values,
                   int(transform), bool(flags & 1), bool(flags & 2), f"{make}:{model}")

    @property
    def interactive(self):
        return self.on and not self.mirror and self.width > 0 and self.height > 0

    def metadata(self, identifier):
        return {"id": identifier, "name": self.name, "connector": label(self.connector),
                "width": self.pixel_width, "height": self.pixel_height,
                "mm_width": self.mm_width, "mm_height": self.mm_height, "refresh": self.refresh,
                "scale": self.scale, "transform": self.transform, "on": self.on, "mirror": self.mirror,
                "geometry_observed": self.width > 0 and self.height > 0}

    def contains(self, position):
        x, y = position
        return self.interactive and self.x <= x < self.x + self.width and self.y <= y < self.y + self.height

    def normalized(self, position):
        x, y = (position[0] - self.x) / self.width, (position[1] - self.y) / self.height
        # Keep heatmaps aligned to the panel's native orientation across layout changes.
        if self.transform & 1:
            x, y = y, x
        if self.transform in (2, 3, 4, 5):
            x = 1 - x
        if self.transform in (1, 2, 5, 6):
            y = 1 - y
        return x, y

    def metres(self, dx, dy):
        if self.mm_width <= 0 or self.mm_height <= 0:
            return None
        width, height = (self.mm_height, self.mm_width) if self.transform & 1 else (self.mm_width, self.mm_height)
        return math.hypot(dx * width / self.width, dy * height / self.height) / 1000

    def segment(self, start, end):
        low, high = 0.0, 1.0
        for first, last, edge, size in zip(start, end, (self.x, self.y), (self.width, self.height)):
            step = last - first
            if step:
                a, b = sorted(((edge - first) / step, (edge + size - first) / step))
                low, high = max(low, a), min(high, b)
            elif not edge <= first < edge + size:
                return None
        return (low, high) if high > low else None


def identities(outputs, previous):
    def identifier(key):
        return sha256(("digital-activity:screen:" + key).encode()).hexdigest()

    # Keep live assignments first so connecting an identical panel does not move history.
    assigned = {}
    for connector, output in outputs.items():
        prior = previous.get(connector)
        if prior and (output.model_id, output.port_model) == (prior[1].model_id, prior[1].port_model):
            assigned[connector] = prior[0], output
    used = {identifier for identifier, _ in assigned.values()}
    for connector, output in sorted(outputs.items()):
        if connector not in assigned:
            serial_key = identifier(output.model_id) if output.model_id else None
            key = serial_key if serial_key and serial_key not in used else identifier(f"port:{connector}:{output.port_model}:{output.model_id}")
            assigned[connector] = key, output
            used.add(key)
    return {connector: assigned[connector] for connector in outputs}


def cell_at(position):
    x, y = position
    col = min(COLUMNS - 1, max(0, int(x * COLUMNS)))
    row = min(ROWS - 1, max(0, int(y * ROWS)))
    return row * COLUMNS + col


def segment_cells(start, end):
    breakpoints = {0.0, 1.0}
    for first, last, divisions in zip(start, end, (COLUMNS, ROWS)):
        if last != first:
            for edge in range(1, divisions):
                fraction = (edge / divisions - first) / (last - first)
                if 0 < fraction < 1:
                    breakpoints.add(fraction)
    ordered = sorted(breakpoints)
    for low, high in zip(ordered, ordered[1:]):
        center = (low + high) / 2
        yield cell_at(tuple(a + (b - a) * center for a, b in zip(start, end))), high - low
