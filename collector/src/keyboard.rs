// Aggregates evdev presses and repeats by device and local hour.

mod key_state;
mod volume;

pub use key_state::KeyActivity;
use key_state::KeyState;
use volume::VolumeKeys;

use crate::discovery::Interface;
use crate::identity::device_id;
use chrono::{DateTime, Local, Timelike};
use evdev::{EventType, SynchronizationCode, raw_stream::RawDevice};
use futures_util::future::select_all;
use serde::Serialize;
use std::{
    cell::RefCell,
    collections::{BTreeMap, BTreeSet},
    fs::OpenOptions,
    io,
    os::fd::{AsRawFd, RawFd},
    os::unix::fs::{FileTypeExt, MetadataExt, OpenOptionsExt},
    time::SystemTime,
};
use tokio::io::unix::AsyncFd;

#[derive(Clone, Ord, PartialOrd, Eq, PartialEq)]
struct Hour {
    date: String,
    hour: u32,
    utc_offset: i32,
}

impl Hour {
    fn at(time: SystemTime) -> Self {
        let local = DateTime::<Local>::from(time);
        Self {
            date: local.date_naive().to_string(),
            hour: local.hour(),
            utc_offset: local.offset().local_minus_utc(),
        }
    }
}

#[derive(Serialize)]
pub struct HourCounts {
    date: String,
    hour: u32,
    utc_offset: i32,
    counts: BTreeMap<u16, u64>,
    repeats: BTreeMap<u16, u64>,
}

#[derive(Serialize)]
pub struct DeviceCounts {
    id: String,
    name: String,
    hours: Vec<HourCounts>,
}

#[derive(Default)]
pub struct Aggregates(BTreeMap<String, DeviceTotals>);

struct DeviceTotals {
    name: String,
    hours: BTreeMap<Hour, KeyTotals>,
}

#[derive(Default)]
struct KeyTotals {
    presses: BTreeMap<u16, u64>,
    repeats: BTreeMap<u16, u64>,
}

impl Aggregates {
    pub fn observe(
        &mut self,
        id: &str,
        name: &str,
        time: SystemTime,
        activity: Option<KeyActivity>,
    ) -> bool {
        const MAX_DEVICES: usize = 64;
        if !self.0.contains_key(id) && self.0.len() >= MAX_DEVICES {
            return false;
        }
        let hours = &mut self
            .0
            .entry(id.into())
            .or_insert_with(|| DeviceTotals {
                name: name.into(),
                hours: BTreeMap::new(),
            })
            .hours;
        let hour = Hour::at(time);
        if hours.len() >= 8 && !hours.contains_key(&hour) {
            return false;
        }
        let counts = hours.entry(hour).or_default();
        if let Some(activity) = activity {
            let (counter, increase) = match activity {
                KeyActivity::Press(code) => (counts.presses.entry(code).or_default(), 1),
                KeyActivity::Repeat(code, amount) => {
                    (counts.repeats.entry(code).or_default(), amount)
                }
            };
            *counter = counter.saturating_add(increase).min(i64::MAX as u64);
        }
        true
    }

    pub fn is_empty(&self) -> bool {
        self.0.is_empty()
    }

    pub fn take(&mut self) -> Vec<DeviceCounts> {
        std::mem::take(&mut self.0)
            .into_iter()
            .map(|(id, device)| DeviceCounts {
                id,
                name: device.name,
                hours: device
                    .hours
                    .into_iter()
                    .map(|(hour, counts)| HourCounts {
                        date: hour.date,
                        hour: hour.hour,
                        utc_offset: hour.utc_offset,
                        counts: counts.presses,
                        repeats: counts.repeats,
                    })
                    .collect(),
            })
            .collect()
    }
}

struct ReadOnlyDevice(RefCell<RawDevice>);

impl AsRawFd for ReadOnlyDevice {
    fn as_raw_fd(&self) -> RawFd {
        self.0.borrow().as_raw_fd()
    }
}

struct Reader {
    interface: Interface,
    id: String,
    device: AsyncFd<ReadOnlyDevice>,
    resync: bool,
    keys: KeyState,
    volume: VolumeKeys,
}

impl Reader {
    fn open(input: Interface, id: String) -> io::Result<Self> {
        let file = OpenOptions::new()
            .read(true)
            .custom_flags(libc::O_NOFOLLOW | libc::O_NONBLOCK)
            .open(&input.node)?;
        let metadata = file.metadata()?;
        if !metadata.file_type().is_char_device() || metadata.rdev() != input.dev {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "Input changed during discovery",
            ));
        }
        let raw = RawDevice::from_fd(file.into())?;
        let mut keys = KeyState::default();
        keys.recover(raw.get_key_state()?.iter().collect());
        let device = AsyncFd::new(ReadOnlyDevice(RefCell::new(raw)))?;
        Ok(Self {
            interface: input,
            id,
            device,
            resync: false,
            keys,
            volume: VolumeKeys::default(),
        })
    }

    fn read(&mut self, totals: &mut Aggregates) -> io::Result<()> {
        let resync = &mut self.resync;
        let keys = &mut self.keys;
        let volume = &mut self.volume;
        self.device.try_io(tokio::io::Interest::READABLE, |device| {
            let mut raw = device.0.borrow_mut();
            let mut events = raw.fetch_events()?.peekable();
            if events.peek().is_none() {
                return Err(io::Error::new(
                    io::ErrorKind::UnexpectedEof,
                    "Keyboard disconnected",
                ));
            }
            let mut refresh_key_state = false;
            for event in events {
                if *resync {
                    if event.event_type() == EventType::SYNCHRONIZATION
                        && event.code() == SynchronizationCode::SYN_REPORT.0
                    {
                        // Recover from the current kernel state after draining this read.
                        refresh_key_state = true;
                        break;
                    }
                } else if event.event_type() == EventType::SYNCHRONIZATION
                    && event.code() == SynchronizationCode::SYN_DROPPED.0
                {
                    *resync = true;
                    for (at, activity) in volume.settle(event.timestamp(), true) {
                        totals.observe(&self.id, &self.interface.name, at, Some(activity));
                    }
                } else if let Some(events) = volume.activity(event) {
                    for (at, activity) in events.into_iter().flatten() {
                        totals.observe(&self.id, &self.interface.name, at, Some(activity));
                    }
                } else if let Some(activity) = keys.activity(event, event.timestamp()) {
                    let _ = totals.observe(
                        &self.id,
                        &self.interface.name,
                        event.timestamp(),
                        Some(activity),
                    );
                }
            }
            if refresh_key_state {
                keys.recover(raw.get_key_state()?.iter().collect());
                *resync = false;
            }
            Ok(())
        })
    }
    fn settle_volume(&mut self, totals: &mut Aggregates, now: SystemTime, closing: bool) {
        for (at, activity) in self.volume.settle(now, closing) {
            totals.observe(&self.id, &self.interface.name, at, Some(activity));
        }
    }
}

#[derive(Default)]
pub struct Keyboards {
    readers: Vec<Reader>,
    denied: bool,
    pub excluded: BTreeSet<String>,
    observed_hour: Option<Hour>,
    observed_sources: BTreeSet<String>,
}

impl Keyboards {
    pub fn refresh(
        &mut self,
        candidates: Vec<Interface>,
        excluded: &[Interface],
        seat: &str,
        salt: &[u8],
        totals: &mut Aggregates,
    ) {
        self.excluded = excluded
            .iter()
            .filter(|item| item.seat == seat)
            .map(|item| device_id(salt, &item.fingerprint))
            .collect();
        let candidates: Vec<_> = candidates
            .into_iter()
            .filter(|item| item.seat == seat)
            .collect();
        self.readers.retain_mut(|reader| {
            let present = candidates.iter().any(|item| {
                item.node == reader.interface.node
                    && item.dev == reader.interface.dev
                    && item.fingerprint == reader.interface.fingerprint
            });
            if !present {
                reader.settle_volume(totals, SystemTime::now(), true);
            }
            present
        });
        self.denied = false;
        for item in candidates {
            if self
                .readers
                .iter()
                .any(|reader| reader.interface.node == item.node)
            {
                continue;
            }
            let id = device_id(salt, &item.fingerprint);
            match Reader::open(item, id) {
                Ok(reader) => self.readers.push(reader),
                Err(error) => self.denied |= error.kind() == io::ErrorKind::PermissionDenied,
            }
        }
    }

    pub fn close(&mut self, totals: &mut Aggregates) {
        for reader in &mut self.readers {
            reader.settle_volume(totals, SystemTime::now(), true);
        }
        self.readers.clear();
    }

    pub fn observe(&mut self, totals: &mut Aggregates) {
        let now = SystemTime::now();
        let hour = Hour::at(now);
        if self.observed_hour.as_ref() != Some(&hour) {
            self.observed_hour = Some(hour);
            self.observed_sources.clear();
        }
        for reader in &mut self.readers {
            reader.settle_volume(totals, now, false);
            if !self.observed_sources.contains(&reader.id)
                && totals.observe(&reader.id, &reader.interface.name, now, None)
            {
                self.observed_sources.insert(reader.id.clone());
            }
        }
    }

    pub fn status(&self) -> (&'static str, BTreeSet<&str>) {
        let ids = self
            .readers
            .iter()
            .map(|reader| reader.id.as_str())
            .collect();
        (
            if self.denied {
                "permission_denied"
            } else if self.readers.is_empty() {
                "no_keyboard"
            } else {
                "tracking"
            },
            ids,
        )
    }

    pub async fn ready(&self) -> usize {
        if self.readers.is_empty() {
            return std::future::pending().await;
        }
        let waits = self
            .readers
            .iter()
            .map(|reader| Box::pin(reader.device.readable()))
            .collect::<Vec<_>>();
        let (_, index, _) = select_all(waits).await;
        index
    }

    pub fn consume(&mut self, index: usize, totals: &mut Aggregates) -> bool {
        match self.readers[index].read(totals) {
            Ok(()) => true,
            Err(error) if error.kind() == io::ErrorKind::WouldBlock => true,
            Err(_) => {
                self.readers
                    .remove(index)
                    .settle_volume(totals, SystemTime::now(), true);
                false
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use evdev::InputEvent;
    #[test]
    fn aggregates_discard_order_and_leave_no_partial_after_take() {
        let mut counts = Aggregates::default();
        let now = SystemTime::now();
        for key in [30, 32, 30] {
            assert!(counts.observe("source", "Keyboard", now, Some(KeyActivity::Press(key))));
        }
        let batch = counts.take();
        assert_eq!(batch[0].hours[0].counts, BTreeMap::from([(30, 2), (32, 1)]));
        assert!(counts.take().is_empty());
        assert_eq!(device_id(&[12; 32], "test"), device_id(&[12; 32], "test"));
        assert_ne!(device_id(&[12; 32], "test"), device_id(&[12; 32], "other"));
    }
    #[test]
    #[ignore = "synthetic throughput benchmark"]
    fn benchmark_aggregate_hot_path() {
        let started = std::time::Instant::now();
        let now = SystemTime::now();
        let mut totals = Aggregates::default();
        let mut keys = KeyState::default();
        for index in 0..1_000_000 {
            let key = [30, 48, 46, 42, 88, 164][index / 3 % 6];
            let event = InputEvent::new(EventType::KEY.0, key, [1, 2, 0][index % 3]);
            if let Some(activity) = keys.activity(event, now) {
                assert!(totals.observe("source", "Keyboard", now, Some(activity)));
            }
        }
        let batch = totals.take();
        assert_eq!(
            batch[0].hours[0]
                .counts
                .values()
                .chain(batch[0].hours[0].repeats.values())
                .sum::<u64>(),
            666_667
        );
        println!(
            "1,000,000 event filters and 666,667 increments in {:.3} ms",
            started.elapsed().as_secs_f64() * 1000.0
        );
        for line in std::fs::read_to_string("/proc/self/smaps_rollup")
            .unwrap_or_default()
            .lines()
        {
            if line.starts_with("Rss:") || line.starts_with("Pss:") {
                println!("{line}");
            }
        }
    }
}
