// Owns approved evdev pointer descriptors, framing, and hotplug reconciliation.

use super::{
    activity::{Activity, Aggregates},
    frames::{Frame, Frames},
    touch_clicks::Clicks,
};
use crate::discovery::{Interface, PointingKind};
use evdev::{
    AbsoluteAxisCode as Abs, EventType, RelativeAxisCode as Rel, SynchronizationCode,
    raw_stream::RawDevice,
};
use futures_util::future::{pending, select_all};
use std::{
    cell::RefCell,
    collections::BTreeSet,
    fs::{File, OpenOptions},
    io,
    os::{
        fd::{AsRawFd, RawFd},
        unix::fs::{FileTypeExt, MetadataExt, OpenOptionsExt},
    },
    path::Path,
    time::{Duration, SystemTime},
};
use tokio::io::unix::AsyncFd;

pub type Specification = (Interface, String);

struct Descriptor(RefCell<RawDevice>);

impl AsRawFd for Descriptor {
    fn as_raw_fd(&self) -> RawFd {
        self.0.borrow().as_raw_fd()
    }
}

pub(super) fn open_input_node(path: &Path, expected_device: u64) -> io::Result<File> {
    let file = OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_NOFOLLOW | libc::O_NONBLOCK)
        .open(path)?;
    let metadata = file.metadata()?;
    if !metadata.file_type().is_char_device() || metadata.rdev() != expected_device {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "Input changed during discovery",
        ));
    }
    Ok(file)
}

#[derive(Clone, Copy)]
pub enum InputStream {
    Raw,
    TouchpadClicks,
}

struct Reader {
    interface: Interface,
    descriptor: AsyncFd<Descriptor>,
    clicks: Option<AsyncFd<Clicks>>,
    activity: Activity,
    frames: Frames,
    high_resolution: [bool; 2],
    resync: bool,
}

impl Reader {
    fn open((interface, id): Specification) -> io::Result<Self> {
        let raw = RawDevice::from_fd(open_input_node(&interface.node, interface.dev)?.into())?;
        let relative = raw.supported_relative_axes();
        let high_resolution = [Rel::REL_WHEEL_HI_RES, Rel::REL_HWHEEL_HI_RES]
            .map(|axis| relative.is_some_and(|axes| axes.contains(axis)));
        let touchpad = interface.pointing_kind == Some(PointingKind::Touchpad);
        let multitouch = raw
            .supported_absolute_axes()
            .is_some_and(|axes| axes.contains(Abs::ABS_MT_SLOT));
        let resolution = if touchpad {
            let axes = if multitouch {
                [Abs::ABS_MT_POSITION_X, Abs::ABS_MT_POSITION_Y]
            } else {
                [Abs::ABS_X, Abs::ABS_Y]
            };
            let values: Vec<_> = raw
                .get_absinfo()?
                .filter(|(axis, _)| axes.contains(axis))
                .collect();
            let units = |requested| {
                let resolution = values
                    .iter()
                    .find(|(axis, _)| *axis == requested)?
                    .1
                    .resolution();
                (resolution > 0).then_some(f64::from(resolution))
            };
            units(axes[0]).zip(units(axes[1])).map(|(x, y)| [x, y])
        } else {
            None
        };
        let scroll_axes = std::array::from_fn(|axis| {
            let legacy = [Rel::REL_WHEEL, Rel::REL_HWHEEL][axis];
            high_resolution[axis]
                || relative.is_some_and(|axes| axes.contains(legacy))
                || (touchpad && multitouch && resolution.is_some())
        });
        let activity = Activity::new(
            id,
            interface.name.clone(),
            interface.pointing_kind.unwrap(),
            if touchpad {
                resolution.is_some()
            } else {
                relative.is_some_and(|axes| axes.contains(Rel::REL_X) && axes.contains(Rel::REL_Y))
            },
            scroll_axes,
        );
        let clicks = if touchpad {
            Clicks::open(&interface.node, interface.dev)
                .and_then(AsyncFd::new)
                .ok()
        } else {
            None
        };
        Ok(Self {
            interface,
            clicks,
            descriptor: AsyncFd::new(Descriptor(RefCell::new(raw)))?,
            activity,
            frames: Frames::new(touchpad, multitouch, resolution),
            high_resolution,
            resync: false,
        })
    }

    async fn ready(&self) -> InputStream {
        if let Some(clicks) = &self.clicks {
            tokio::select! {
                _ = self.descriptor.readable() => InputStream::Raw,
                _ = clicks.readable() => InputStream::TouchpadClicks,
            }
        } else {
            let _ = self.descriptor.readable().await;
            InputStream::Raw
        }
    }

    fn consume(&mut self, stream: InputStream, totals: &mut Aggregates) -> io::Result<()> {
        if let InputStream::TouchpadClicks = stream {
            return self
                .clicks
                .as_ref()
                .unwrap()
                .try_io(tokio::io::Interest::READABLE, |reader| {
                    // The raw contact and button activity already contribute to the device session.
                    reader.drain(|button, at| {
                        self.activity.frame(
                            totals,
                            at,
                            Frame {
                                buttons: vec![button],
                                ..Frame::default()
                            },
                        )
                    })
                });
        }
        self.descriptor
            .try_io(tokio::io::Interest::READABLE, |descriptor| {
                let mut raw = descriptor.0.borrow_mut();
                let mut events = raw.fetch_events()?.peekable();
                if events.peek().is_none() {
                    return Err(io::ErrorKind::UnexpectedEof.into());
                }
                for event in events {
                    match (event.event_type(), SynchronizationCode(event.code())) {
                        (EventType::SYNCHRONIZATION, SynchronizationCode::SYN_DROPPED) => {
                            self.frames.reset();
                            self.activity.reset(totals, event.timestamp());
                            self.resync = true;
                        }
                        (EventType::SYNCHRONIZATION, SynchronizationCode::SYN_REPORT) => {
                            if !self.resync {
                                let mut frame = self.frames.finish(self.high_resolution);
                                if self.clicks.is_some() {
                                    // libinput reports both tap and hardware buttons for this touchpad.
                                    frame.buttons.clear();
                                }
                                if frame.active {
                                    let at = event
                                        .timestamp()
                                        .duration_since(SystemTime::UNIX_EPOCH)
                                        .unwrap_or_default();
                                    let at = SystemTime::UNIX_EPOCH
                                        + Duration::from_millis(at.as_millis() as u64);
                                    self.activity.frame(totals, at, frame);
                                }
                            }
                            self.resync = false;
                        }
                        _ if !self.resync => self.frames.event(event),
                        _ => {}
                    }
                }
                Ok(())
            })
    }
}

#[derive(Default)]
pub struct Readers(Vec<Reader>);

impl Readers {
    pub fn ids(&self) -> BTreeSet<&str> {
        self.0
            .iter()
            .map(|reader| reader.activity.id.as_str())
            .collect()
    }

    pub fn refresh(&mut self, candidates: Vec<Specification>, totals: &mut Aggregates) {
        let now = SystemTime::now();
        self.0.retain_mut(|reader| {
            let still_present = candidates.iter().any(|(interface, id)| {
                reader.interface.node == interface.node
                    && reader.interface.dev == interface.dev
                    && reader.activity.id == *id
            });
            if !still_present {
                reader.activity.reset(totals, now);
            }
            still_present
        });
        for candidate in candidates {
            if self.0.len() >= 64 {
                break;
            }
            if !self
                .0
                .iter()
                .any(|reader| reader.interface.node == candidate.0.node)
                && let Ok(reader) = Reader::open(candidate)
            {
                self.0.push(reader);
            }
        }
    }

    pub async fn ready(&self) -> (usize, InputStream) {
        if self.0.is_empty() {
            return pending().await;
        }
        let readers = self.0.iter().map(|reader| Box::pin(reader.ready()));
        let (stream, index, _) = select_all(readers).await;
        (index, stream)
    }

    pub fn consume(
        &mut self,
        (index, stream): (usize, InputStream),
        totals: &mut Aggregates,
    ) -> bool {
        match self.0[index].consume(stream, totals) {
            Ok(()) => true,
            Err(error) if error.kind() == io::ErrorKind::WouldBlock => true,
            Err(_) => {
                self.0
                    .swap_remove(index)
                    .activity
                    .reset(totals, SystemTime::now());
                false
            }
        }
    }

    pub fn observe(&mut self, totals: &mut Aggregates) {
        let now = SystemTime::now();
        for reader in &mut self.0 {
            reader.activity.observe(totals, now);
        }
    }

    pub fn close(&mut self, totals: &mut Aggregates) {
        let now = SystemTime::now();
        for mut reader in self.0.drain(..) {
            reader.activity.reset(totals, now);
        }
    }
}
