// Converts key-down events into hourly per-device counters before they can cross the socket.

use crate::discovery::{self, Interface};
use chrono::{DateTime, Local, Timelike};
use evdev::{EventType, InputEvent, KeyCode, SynchronizationCode, raw_stream::RawDevice};
use futures_util::future::select_all;
use hmac::{Hmac, Mac};
use serde::Serialize;
use sha2::Sha256;
use std::{
    cell::RefCell,
    collections::{BTreeMap, BTreeSet},
    fs::{File, OpenOptions},
    io,
    os::fd::{AsRawFd, RawFd},
    os::unix::fs::{FileTypeExt, MetadataExt, OpenOptionsExt},
    sync::LazyLock,
    time::SystemTime,
};
use tokio::io::unix::AsyncFd;

fn device_id(salt: &[u8], fingerprint: &str) -> String {
    let mut hash = Hmac::<Sha256>::new_from_slice(salt).expect("valid HMAC key");
    hash.update(fingerprint.as_bytes());
    hash.finalize()
        .into_bytes()
        .iter()
        .map(|byte| format!("{byte:02x}"))
        .collect()
}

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

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum KeyActivity {
    Press(u16),
    Repeat(u16),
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
            let counter = match activity {
                KeyActivity::Press(code) => counts.presses.entry(code).or_default(),
                KeyActivity::Repeat(code) => counts.repeats.entry(code).or_default(),
            };
            *counter = (*counter + 1).min(i64::MAX as u64);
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

static KEY_CODES: LazyLock<[bool; 768]> = LazyLock::new(|| {
    std::array::from_fn(|code| format!("{:?}", KeyCode(code as u16)).starts_with("KEY_"))
});

fn key_activity(held: &mut BTreeSet<KeyCode>, event: InputEvent) -> Option<KeyActivity> {
    if event.event_type() != EventType::KEY || event.code() == 0 {
        return None;
    }
    // The evdev catalog includes separate KEY_* and BTN_* namespaces.
    let code = event.code();
    if !KEY_CODES.get(usize::from(code)).copied().unwrap_or(false) {
        return None;
    }
    let key = KeyCode(code);
    match event.value() {
        0 => {
            held.remove(&key);
            None
        }
        1 => held.insert(key).then_some(KeyActivity::Press(code)),
        2 => Some(KeyActivity::Repeat(code)),
        _ => None,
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
    held: BTreeSet<KeyCode>,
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
        let held = raw.get_key_state()?.iter().collect();
        let device = AsyncFd::new(ReadOnlyDevice(RefCell::new(raw)))?;
        Ok(Self {
            interface: input,
            id,
            device,
            resync: false,
            held,
        })
    }

    fn read(&mut self, totals: &mut Aggregates) -> io::Result<()> {
        let resync = &mut self.resync;
        let held = &mut self.held;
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
                } else if let Some(activity) = key_activity(held, event) {
                    let _ = totals.observe(
                        &self.id,
                        &self.interface.name,
                        event.timestamp(),
                        Some(activity),
                    );
                }
            }
            if refresh_key_state {
                *held = raw.get_key_state()?.iter().collect();
                *resync = false;
            }
            Ok(())
        })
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
    pub fn refresh(&mut self, seat: &str, salt: &[u8]) {
        let (candidates, excluded) = discovery::interfaces().unwrap_or_default();
        self.excluded = excluded
            .iter()
            .filter(|item| item.seat == seat)
            .map(|item| device_id(salt, &item.fingerprint))
            .collect();
        let candidates: Vec<_> = candidates
            .into_iter()
            .filter(|item| item.seat == seat)
            .collect();
        self.readers.retain(|reader| {
            candidates.iter().any(|item| {
                item.node == reader.interface.node
                    && item.dev == reader.interface.dev
                    && item.fingerprint == reader.interface.fingerprint
            })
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

    pub fn close(&mut self) {
        self.readers.clear();
    }

    pub fn observe(&mut self, totals: &mut Aggregates) {
        let now = SystemTime::now();
        let hour = Hour::at(now);
        if self.observed_hour.as_ref() != Some(&hour) {
            self.observed_hour = Some(hour);
            self.observed_sources.clear();
        }
        for reader in &self.readers {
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
                self.readers.remove(index);
                false
            }
        }
    }
}

pub fn host_salt() -> io::Result<Vec<u8>> {
    use std::io::Read;
    let mut salt = Vec::new();
    File::open("/var/lib/digital-activity-collector/identity-key")?
        .take(33)
        .read_to_end(&mut salt)?;
    if salt.len() != 32 {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "Invalid identity key",
        ));
    }
    Ok(salt)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn held_keys_and_repeat_events_are_counted_separately() {
        let mut held = BTreeSet::new();
        for key in [
            KeyCode::KEY_LEFTSHIFT,
            KeyCode::KEY_A,
            KeyCode::KEY_F12,
            KeyCode::KEY_PLAYPAUSE,
        ] {
            let counts: Vec<_> = [1, 2, 1, 2, 0, 1, 0]
                .into_iter()
                .filter_map(|value| {
                    key_activity(&mut held, InputEvent::new(EventType::KEY.0, key.0, value))
                })
                .collect();
            assert_eq!(
                counts,
                [
                    KeyActivity::Press(key.0),
                    KeyActivity::Repeat(key.0),
                    KeyActivity::Repeat(key.0),
                    KeyActivity::Press(key.0)
                ]
            );
        }
        assert_eq!(
            key_activity(
                &mut held,
                InputEvent::new(EventType::KEY.0, KeyCode::BTN_LEFT.0, 1)
            ),
            None
        );
    }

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
        let mut held = BTreeSet::new();
        for index in 0..1_000_000 {
            let key = [30, 48, 46, 42, 88, 164][index / 3 % 6];
            let event = InputEvent::new(EventType::KEY.0, key, [1, 2, 0][index % 3]);
            if let Some(activity) = key_activity(&mut held, event) {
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
