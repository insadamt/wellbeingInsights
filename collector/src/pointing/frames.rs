// Normalizes evdev frames before the device collector aggregates them by hour.

use evdev::{AbsoluteAxisCode as Abs, EventType, InputEvent, RelativeAxisCode as Rel};
use std::collections::BTreeMap;

#[derive(Default)]
pub struct Frame {
    pub buttons: Vec<u16>,
    pub counts: f64,
    pub contact_mm: Option<f64>,
    pub scroll: [f64; 4],
    pub active: bool,
}

#[derive(Clone, Copy, Default)]
struct Contact {
    x: Option<i32>,
    y: Option<i32>,
}

impl Contact {
    fn delta(self, before: Self) -> Option<[f64; 2]> {
        Some([
            f64::from(self.x?) - f64::from(before.x?),
            f64::from(self.y?) - f64::from(before.y?),
        ])
    }
}

#[derive(Default)]
pub struct Frames {
    slot: i32,
    contacts: BTreeMap<i32, Contact>,
    before: BTreeMap<i32, Contact>,
    axes: [i64; 2],
    wheel: [i64; 2],
    high: [Option<i64>; 2],
    buttons: Vec<u16>,
    touch_changed: bool,
    touchpad: bool,
    resolution: Option<[f64; 2]>,
    multitouch: bool,
}

pub fn is_button(code: u16) -> bool {
    (0x110..=0x11f).contains(&code)
        || (0x100..=0x109).contains(&code)
        || (0x2c0..=0x2e7).contains(&code)
}

impl Frames {
    pub fn new(touchpad: bool, multitouch: bool, resolution: Option<[f64; 2]>) -> Self {
        Self {
            touchpad,
            resolution,
            multitouch,
            ..Self::default()
        }
    }

    pub fn reset(&mut self) {
        *self = Self::new(self.touchpad, self.multitouch, self.resolution);
    }

    pub fn event(&mut self, event: InputEvent) {
        let code = event.code();
        let value = event.value();
        match event.event_type() {
            EventType::KEY if is_button(code) && value == 1 => self.buttons.push(code),
            EventType::KEY if self.touchpad && !self.multitouch && code == 0x14a => {
                self.touch_changed = true;
                if value == 1 {
                    self.contacts.entry(0).or_default();
                } else if value == 0 {
                    self.contacts.remove(&0);
                }
            }
            EventType::RELATIVE => {
                let value = i64::from(value);
                match Rel(code) {
                    Rel::REL_X => self.axes[0] += value,
                    Rel::REL_Y => self.axes[1] += value,
                    Rel::REL_WHEEL => self.wheel[0] += value,
                    Rel::REL_HWHEEL => self.wheel[1] += value,
                    Rel::REL_WHEEL_HI_RES => *self.high[0].get_or_insert(0) += value,
                    Rel::REL_HWHEEL_HI_RES => *self.high[1].get_or_insert(0) += value,
                    _ => {}
                }
            }
            EventType::ABSOLUTE if self.touchpad => match Abs(code) {
                Abs::ABS_MT_SLOT if self.multitouch => self.slot = value,
                Abs::ABS_MT_TRACKING_ID if self.multitouch => {
                    self.touch_changed = true;
                    self.before.remove(&self.slot);
                    if value >= 0 {
                        self.contacts.insert(self.slot, Contact::default());
                    } else {
                        self.contacts.remove(&self.slot);
                    }
                }
                Abs::ABS_MT_POSITION_X | Abs::ABS_MT_POSITION_Y if self.multitouch => {
                    if let Some(contact) = self.contacts.get_mut(&self.slot) {
                        if code == Abs::ABS_MT_POSITION_X.0 {
                            contact.x = Some(value);
                        } else {
                            contact.y = Some(value);
                        }
                        self.touch_changed = true;
                    }
                }
                Abs::ABS_X | Abs::ABS_Y if !self.multitouch => {
                    if let Some(contact) = self.contacts.get_mut(&0) {
                        if code == Abs::ABS_X.0 {
                            contact.x = Some(value);
                        } else {
                            contact.y = Some(value);
                        }
                        self.touch_changed = true;
                    }
                }
                _ => {}
            },
            _ => {}
        }
    }

    pub fn finish(&mut self, high_resolution: [bool; 2]) -> Frame {
        let [x, y] = std::mem::take(&mut self.axes);
        let [vertical, horizontal] = std::array::from_fn(|axis| {
            let legacy = std::mem::take(&mut self.wheel[axis]);
            self.high[axis].take().map_or_else(
                || {
                    if high_resolution[axis] {
                        0.0
                    } else {
                        legacy as f64
                    }
                },
                |units| units as f64 / 120.0,
            )
        });
        let mut frame = Frame {
            buttons: std::mem::take(&mut self.buttons),
            counts: (x as f64).hypot(y as f64),
            ..Frame::default()
        };
        let mut scroll = [vertical, horizontal];
        let touched = std::mem::take(&mut self.touch_changed);
        if self.touchpad && touched {
            if let Some([units_x, units_y]) = self.resolution {
                let mut total = [0.0, 0.0];
                for (slot, contact) in &self.contacts {
                    if let Some([dx, dy]) = self
                        .before
                        .get(slot)
                        .and_then(|before| contact.delta(*before))
                    {
                        total[0] += dx / units_x;
                        total[1] += dy / units_y;
                    }
                }
                match self.contacts.len() {
                    1 => frame.contact_mm = Some(total[0].hypot(total[1])),
                    2 if scroll == [0.0, 0.0] && self.before.len() == 2 => {
                        // Estimate one wheel step per 5 mm of two-finger centroid travel.
                        scroll = [-total[1] / 10.0, total[0] / 10.0];
                    }
                    _ => {}
                }
            }
            self.before.clone_from(&self.contacts);
        }
        frame.scroll = [
            scroll[0].max(0.0),
            (-scroll[0]).max(0.0),
            (-scroll[1]).max(0.0),
            scroll[1].max(0.0),
        ];
        frame.active = touched
            || frame.counts > 0.0
            || !frame.buttons.is_empty()
            || frame.scroll.iter().any(|amount| *amount > 0.0);
        frame
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalizes_both_axes_and_suppresses_legacy_companions() {
        let mut frames = Frames::default();
        for (code, value) in [
            (Rel::REL_WHEEL, 1),
            (Rel::REL_WHEEL_HI_RES, 60),
            (Rel::REL_HWHEEL, -1),
            (Rel::REL_HWHEEL_HI_RES, -180),
        ] {
            frames.event(InputEvent::new(EventType::RELATIVE.0, code.0, value));
        }
        assert_eq!(frames.finish([true, true]).scroll, [0.5, 0.0, 1.5, 0.0]);
        frames.event(InputEvent::new(EventType::RELATIVE.0, Rel::REL_WHEEL.0, -2));
        assert_eq!(frames.finish([true, false]).scroll, [0.0; 4]);
        frames.event(InputEvent::new(EventType::RELATIVE.0, Rel::REL_WHEEL.0, -2));
        assert_eq!(frames.finish([false, false]).scroll, [0.0, 2.0, 0.0, 0.0]);
    }

    #[test]
    fn counts_diagonal_motion_and_only_initial_button_presses() {
        let mut frames = Frames::default();
        frames.event(InputEvent::new(EventType::RELATIVE.0, Rel::REL_X.0, 3));
        frames.event(InputEvent::new(EventType::RELATIVE.0, Rel::REL_Y.0, -4));
        for value in [1, 2, 0] {
            frames.event(InputEvent::new(EventType::KEY.0, 0x118, value));
        }
        let frame = frames.finish([false; 2]);
        assert_eq!(frame.counts, 5.0);
        assert_eq!(frame.buttons, [0x118]);
        assert!(frame.active);
    }
}
