"""Shared hourly aggregate keys keep repeated local hours distinct in the archive."""

import datetime as dt
from device_store import integer


def hour_key(entry):
    return (dt.date.fromisoformat(entry["date"]).isoformat(),
            integer(entry["hour"], 0, 23), integer(entry["utc_offset"], -86399, 86399))
