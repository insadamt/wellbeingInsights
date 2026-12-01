// Classifies evdev input into separate press, repeat, and completed-hold events.

use evdev::{EventType, InputEvent, KeyCode};
use std::{
    collections::{BTreeMap, BTreeSet},
    sync::LazyLock,
    time::{Duration, SystemTime},
};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum KeyActivity {
    Press(u16),
    Repeat(u16),
    Hold(u16),
}

static KEY_CODES: LazyLock<[bool; 768]> = LazyLock::new(|| {
    std::array::from_fn(|code| format!("{:?}", KeyCode(code as u16)).starts_with("KEY_"))
});

const HOLD_THRESHOLD: Duration = Duration::from_millis(500);

#[derive(Default)]
pub(super) struct KeyState {
    down: BTreeSet<KeyCode>,
    pressed_at: BTreeMap<KeyCode, SystemTime>,
}

impl KeyState {
    pub(super) fn activity(&mut self, event: InputEvent, at: SystemTime) -> Option<KeyActivity> {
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
                self.down.remove(&key);
                let began = self.pressed_at.remove(&key)?;
                (at.duration_since(began).ok()? >= HOLD_THRESHOLD)
                    .then_some(KeyActivity::Hold(code))
            }
            1 if self.down.insert(key) => {
                self.pressed_at.insert(key, at);
                Some(KeyActivity::Press(code))
            }
            2 => Some(KeyActivity::Repeat(code)),
            _ => None,
        }
    }

    pub(super) fn recover(&mut self, down: BTreeSet<KeyCode>) {
        // A key already down after opening or resync has no observed start.
        self.down = down;
        self.pressed_at.clear();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn held_keys_and_repeat_events_are_counted_separately() {
        let mut keys = KeyState::default();
        for key in [
            KeyCode::KEY_LEFTSHIFT,
            KeyCode::KEY_A,
            KeyCode::KEY_F12,
            KeyCode::KEY_PLAYPAUSE,
        ] {
            let counts: Vec<_> = [1, 2, 1, 2, 0, 1, 0]
                .into_iter()
                .filter_map(|value| {
                    keys.activity(
                        InputEvent::new(EventType::KEY.0, key.0, value),
                        SystemTime::UNIX_EPOCH,
                    )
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
            keys.activity(
                InputEvent::new(EventType::KEY.0, KeyCode::BTN_LEFT.0, 1),
                SystemTime::UNIX_EPOCH,
            ),
            None
        );
    }

    #[test]
    fn modifier_holds_count_once_on_release_without_native_repeats() {
        let mut keys = KeyState::default();
        let start = SystemTime::UNIX_EPOCH;
        for key in [
            KeyCode::KEY_LEFTCTRL,
            KeyCode::KEY_RIGHTALT,
            KeyCode::KEY_LEFTSHIFT,
        ] {
            let down = InputEvent::new(EventType::KEY.0, key.0, 1);
            let up = InputEvent::new(EventType::KEY.0, key.0, 0);
            assert_eq!(keys.activity(down, start), Some(KeyActivity::Press(key.0)));
            assert_eq!(keys.activity(down, start + HOLD_THRESHOLD), None);
            assert_eq!(
                keys.activity(up, start + HOLD_THRESHOLD),
                Some(KeyActivity::Hold(key.0)),
            );
            assert_eq!(keys.activity(up, start + HOLD_THRESHOLD), None);
            assert_eq!(keys.activity(down, start), Some(KeyActivity::Press(key.0)));
            assert_eq!(keys.activity(up, start + Duration::from_millis(499)), None);
            keys.activity(down, start);
            keys.recover(BTreeSet::from([key]));
            assert_eq!(keys.activity(up, start + HOLD_THRESHOLD), None);
        }
    }
}
