// Keeps only per-hour pointer totals and short session state for each open physical reader.

use super::frames::Frame;
use crate::discovery::PointingKind;
use chrono::{DateTime, Local, Timelike};
use serde::Serialize;
use std::{
    collections::BTreeMap,
    time::{Duration, SystemTime},
};

const IDLE: Duration = Duration::from_secs(5);
const DOUBLE_CLICK: Duration = Duration::from_millis(500);

#[derive(Clone, Eq, Ord, PartialEq, PartialOrd)]
struct Hour(String, u32, i32);

impl Hour {
    fn at(time: SystemTime) -> Self {
        let local = DateTime::<Local>::from(time);
        Self(
            local.date_naive().to_string(),
            local.hour(),
            local.offset().local_minus_utc(),
        )
    }
}

#[derive(Default, Serialize)]
struct Totals {
    buttons: BTreeMap<u16, u64>,
    doubles: u64,
    counts: f64,
    distance_observed: bool,
    scroll_axes: [bool; 2],
    contact_mm: f64,
    scroll: [f64; 4],
    active_ms: u64,
    sessions: BTreeMap<u64, u64>,
}

#[derive(Default)]
pub struct Aggregates {
    devices: BTreeMap<String, (String, PointingKind, BTreeMap<Hour, Totals>)>,
    next_session: u64,
}

#[derive(Serialize)]
pub struct Device {
    id: String,
    name: String,
    kind: PointingKind,
    hours: Vec<DeviceHour>,
}

#[derive(Serialize)]
struct DeviceHour {
    date: String,
    hour: u32,
    utc_offset: i32,
    #[serde(flatten)]
    totals: Totals,
}

impl Aggregates {
    fn hour(
        &mut self,
        id: &str,
        name: &str,
        kind: PointingKind,
        now: SystemTime,
    ) -> Option<&mut Totals> {
        if self.devices.len() >= 64 && !self.devices.contains_key(id) {
            return None;
        }
        let hours = &mut self
            .devices
            .entry(id.into())
            .or_insert_with(|| (name.into(), kind, BTreeMap::new()))
            .2;
        let hour = Hour::at(now);
        if hours.len() >= 8 && !hours.contains_key(&hour) {
            return None;
        }
        Some(hours.entry(hour).or_default())
    }

    pub fn is_empty(&self) -> bool {
        self.devices.is_empty()
    }

    pub fn take(&mut self) -> Vec<Device> {
        std::mem::take(&mut self.devices)
            .into_iter()
            .map(|(id, (name, kind, hours))| Device {
                id,
                name,
                kind,
                hours: hours
                    .into_iter()
                    .map(|(Hour(date, hour, utc_offset), totals)| DeviceHour {
                        date,
                        hour,
                        utc_offset,
                        totals,
                    })
                    .collect(),
            })
            .collect()
    }
}

pub struct Activity {
    pub id: String,
    pub name: String,
    pub kind: PointingKind,
    pub distance_observed: bool,
    scroll_axes: [bool; 2],
    previous_click: BTreeMap<u16, SystemTime>,
    session: Option<(u64, SystemTime, SystemTime)>,
}

impl Activity {
    pub fn new(
        id: String,
        name: String,
        kind: PointingKind,
        distance_observed: bool,
        scroll_axes: [bool; 2],
    ) -> Self {
        Self {
            id,
            name,
            kind,
            distance_observed,
            scroll_axes,
            previous_click: BTreeMap::new(),
            session: None,
        }
    }

    pub fn frame(&mut self, aggregates: &mut Aggregates, now: SystemTime, frame: Frame) {
        if frame.active {
            let continuing = self
                .session
                .is_some_and(|(_, last, _)| now.duration_since(last).is_ok_and(|gap| gap < IDLE));
            self.observe(aggregates, now);
            if continuing {
                if let Some((_, last, _)) = &mut self.session {
                    *last = now;
                }
            } else {
                aggregates.next_session += 1;
                self.session = Some((aggregates.next_session, now, now));
            }
        }
        if let Some(hour) = aggregates.hour(&self.id, &self.name, self.kind, now) {
            hour.distance_observed |= self.distance_observed;
            for (observed, supported) in hour.scroll_axes.iter_mut().zip(self.scroll_axes) {
                *observed |= supported;
            }
            for code in frame.buttons {
                *hour.buttons.entry(code).or_default() += 1;
                let previous = self.previous_click.remove(&code);
                if previous
                    .and_then(|at| now.duration_since(at).ok())
                    .is_some_and(|gap| gap <= DOUBLE_CLICK)
                {
                    hour.doubles += 1;
                } else {
                    self.previous_click.insert(code, now);
                }
            }
            hour.counts += frame.counts;
            hour.contact_mm += frame.contact_mm.unwrap_or(0.0);
            for (counter, amount) in hour.scroll.iter_mut().zip(frame.scroll) {
                *counter += amount;
            }
            if frame.active {
                *hour.sessions.entry(self.session.unwrap().0).or_default() += 0;
            }
        }
    }

    pub fn observe(&mut self, aggregates: &mut Aggregates, now: SystemTime) {
        if let Some((id, last, mut recorded)) = self.session {
            let end = now.min(last + IDLE);
            while recorded < end {
                let local = DateTime::<Local>::from(recorded);
                let remainder_ms = 3_600_000
                    - (u64::from(local.minute()) * 60_000
                        + u64::from(local.second()) * 1_000
                        + u64::from(local.timestamp_subsec_millis()));
                let boundary = end.min(recorded + Duration::from_millis(remainder_ms));
                if let Some(hour) = aggregates.hour(&self.id, &self.name, self.kind, recorded) {
                    let ms = boundary.duration_since(recorded).unwrap().as_millis() as u64;
                    hour.distance_observed |= self.distance_observed;
                    for (observed, supported) in hour.scroll_axes.iter_mut().zip(self.scroll_axes) {
                        *observed |= supported;
                    }
                    hour.active_ms += ms;
                    *hour.sessions.entry(id).or_default() += ms;
                }
                recorded = boundary;
            }
            self.session = (now < last + IDLE).then_some((id, last, recorded));
        }
        if let Some(hour) = aggregates.hour(&self.id, &self.name, self.kind, now) {
            hour.distance_observed |= self.distance_observed;
            for (observed, supported) in hour.scroll_axes.iter_mut().zip(self.scroll_axes) {
                *observed |= supported;
            }
        }
    }

    pub fn reset(&mut self, aggregates: &mut Aggregates, now: SystemTime) {
        self.observe(aggregates, now);
        self.session = None;
        self.previous_click.clear();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counts_double_click_pairs_and_splits_sessions_at_five_seconds() {
        let mut totals = Aggregates::default();
        let mut device = Activity::new(
            "mouse".into(),
            "Mouse".into(),
            PointingKind::Mouse,
            true,
            [true, false],
        );
        let start = SystemTime::UNIX_EPOCH + Duration::from_secs(92);
        for offset in [0, 200, 400, 5400] {
            device.frame(
                &mut totals,
                start + Duration::from_millis(offset),
                Frame {
                    buttons: vec![0x110],
                    active: true,
                    ..Frame::default()
                },
            );
        }
        device.observe(&mut totals, start + Duration::from_secs(12));
        let batch = totals.take();
        assert_eq!(batch[0].hours[0].totals.doubles, 1);
        assert_eq!(batch[0].hours[0].totals.active_ms, 10400);
        assert_eq!(
            batch[0].hours[0].totals.sessions,
            [(1, 5400), (2, 5000)].into()
        );
    }
}
