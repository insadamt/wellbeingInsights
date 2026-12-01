// Recognizes measured volume-button pulse trains without rewriting isolated taps.

use super::KeyActivity;
use evdev::{EventType, InputEvent, KeyCode};
use std::time::{Duration, SystemTime};

pub(super) type TimedActivity = (SystemTime, KeyActivity);

const PULSE_MAX: Duration = Duration::from_millis(2);
const FIRST_GAP: std::ops::RangeInclusive<u128> = 235..=280;
const REPEAT_GAP: std::ops::RangeInclusive<u128> = 20..=42;

#[derive(Default)]
pub(super) struct VolumeKeys([VolumeKey; 2]);

#[derive(Default)]
struct VolumeKey {
    down: Option<SystemTime>,
    native_repeat: bool,
    previous_pulse: Option<SystemTime>,
    candidate: Option<SystemTime>,
    repeating: bool,
}

impl VolumeKeys {
    pub(super) fn activity(&mut self, event: InputEvent) -> Option<[Option<TimedActivity>; 2]> {
        if event.event_type() != EventType::KEY {
            return None;
        }
        let key = match KeyCode(event.code()) {
            KeyCode::KEY_VOLUMEUP => &mut self.0[0],
            KeyCode::KEY_VOLUMEDOWN => &mut self.0[1],
            _ => return None,
        };
        let code = event.code();
        let at = event.timestamp();
        Some(match event.value() {
            1 => {
                if key.down.is_none() {
                    key.down = Some(at);
                    key.native_repeat = false;
                }
                [None, None]
            }
            2 => {
                key.native_repeat = true;
                [Some((at, KeyActivity::Repeat(code, 1))), None]
            }
            0 => key.release(code, at),
            _ => [None, None],
        })
    }

    pub(super) fn settle(
        &mut self,
        now: SystemTime,
        closing: bool,
    ) -> impl Iterator<Item = TimedActivity> + '_ {
        self.0
            .iter_mut()
            .zip([KeyCode::KEY_VOLUMEUP.0, KeyCode::KEY_VOLUMEDOWN.0])
            .flat_map(move |(key, code)| {
                let expired = key.candidate.is_some_and(|at| {
                    now.duration_since(at)
                        .is_ok_and(|age| age.as_millis() > *REPEAT_GAP.end())
                });
                let candidate = (expired || closing).then(|| key.candidate.take()).flatten();
                let down = if closing { key.down.take() } else { None };
                if closing {
                    *key = VolumeKey::default();
                }
                [candidate, down]
                    .into_iter()
                    .flatten()
                    .map(move |at| (at, KeyActivity::Press(code)))
            })
    }
}

impl VolumeKey {
    fn release(&mut self, code: u16, at: SystemTime) -> [Option<TimedActivity>; 2] {
        let Some(start) = self.down.take() else {
            return [None, None];
        };
        let pulse = !self.native_repeat
            && at
                .duration_since(start)
                .is_ok_and(|elapsed| elapsed <= PULSE_MAX);
        let gap_ms = self
            .previous_pulse
            .and_then(|last| start.duration_since(last).ok())
            .map(|elapsed| elapsed.as_millis());
        self.previous_pulse = pulse.then_some(start);

        // A single pulse at the initial delay could be a tap. Require the fast follow-up
        // before reclassifying it, and keep recording the original event times.
        let candidate = self.candidate.take();
        if pulse
            && gap_ms.is_some_and(|gap| REPEAT_GAP.contains(&gap))
            && (candidate.is_some() || self.repeating)
        {
            self.repeating = true;
            return [
                candidate.map(|at| (at, KeyActivity::Repeat(code, 1))),
                Some((start, KeyActivity::Repeat(code, 1))),
            ];
        }
        let start_candidate =
            pulse && !self.repeating && gap_ms.is_some_and(|gap| FIRST_GAP.contains(&gap));
        self.repeating = false;
        self.candidate = start_candidate.then_some(start);
        [
            candidate.map(|at| (at, KeyActivity::Press(code))),
            (!start_candidate).then_some((start, KeyActivity::Press(code))),
        ]
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(ms: u64) -> SystemTime {
        SystemTime::UNIX_EPOCH + Duration::from_millis(ms)
    }

    fn pulse(key: &mut VolumeKey, ms: u64) -> Vec<KeyActivity> {
        key.down = Some(at(ms));
        key.release(KeyCode::KEY_VOLUMEUP.0, at(ms))
            .into_iter()
            .flatten()
            .map(|(_, activity)| activity)
            .collect()
    }

    #[test]
    fn measured_hold_is_one_press_then_repeats() {
        let mut key = VolumeKey::default();
        let code = KeyCode::KEY_VOLUMEUP.0;
        assert_eq!(pulse(&mut key, 0), [KeyActivity::Press(code)]);
        assert!(pulse(&mut key, 255).is_empty());
        assert_eq!(
            pulse(&mut key, 285),
            [KeyActivity::Repeat(code, 1), KeyActivity::Repeat(code, 1)]
        );
        assert_eq!(pulse(&mut key, 315), [KeyActivity::Repeat(code, 1)]);
        assert_eq!(pulse(&mut key, 600), [KeyActivity::Press(code)]);
    }

    #[test]
    fn separated_taps_and_an_unconfirmed_candidate_remain_presses() {
        let mut keys = VolumeKeys::default();
        let code = KeyCode::KEY_VOLUMEUP.0;
        assert_eq!(pulse(&mut keys.0[0], 0), [KeyActivity::Press(code)]);
        assert!(pulse(&mut keys.0[0], 255).is_empty());
        assert_eq!(
            keys.settle(at(350), false).collect::<Vec<_>>(),
            [(at(255), KeyActivity::Press(code))]
        );
        assert_eq!(pulse(&mut keys.0[0], 500), []);
        assert_eq!(
            pulse(&mut keys.0[0], 620),
            [KeyActivity::Press(code), KeyActivity::Press(code)]
        );
    }

    #[test]
    fn ordinary_volume_press_with_native_repeats_stays_separate() {
        let mut keys = VolumeKeys::default();
        let code = KeyCode::KEY_VOLUMEDOWN.0;
        let event = |value| InputEvent::new(EventType::KEY.0, code, value);
        keys.activity(event(1));
        assert!(matches!(
            keys.activity(event(2)),
            Some([Some((_, KeyActivity::Repeat(_, 1))), None])
        ));
        assert!(matches!(
            keys.activity(event(0)),
            Some([None, Some((_, KeyActivity::Press(_)))])
        ));
    }
}
