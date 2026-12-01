// Classifies evdev input and estimates repeats for held modifiers without native repeats.

use evdev::{EventType, InputEvent, KeyCode};
use std::{
    collections::{BTreeMap, BTreeSet},
    sync::LazyLock,
    time::{Duration, SystemTime},
};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum KeyActivity {
    Press(u16),
    Repeat(u16, u64),
}

static KEY_CODES: LazyLock<[bool; 768]> = LazyLock::new(|| {
    std::array::from_fn(|code| format!("{:?}", KeyCode(code as u16)).starts_with("KEY_"))
});

const REPEAT_DELAY: Duration = Duration::from_millis(500);
const REPEAT_INTERVAL_MS: u128 = 33;

fn estimates_modifier_repeats(key: KeyCode) -> bool {
    matches!(
        key,
        KeyCode::KEY_LEFTCTRL
            | KeyCode::KEY_RIGHTCTRL
            | KeyCode::KEY_LEFTSHIFT
            | KeyCode::KEY_RIGHTSHIFT
            | KeyCode::KEY_LEFTALT
            | KeyCode::KEY_RIGHTALT
            | KeyCode::KEY_MENU
            | KeyCode::KEY_COMPOSE
    )
}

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
                // Decide on release so a late native repeat never gets counted twice.
                let elapsed = at.duration_since(began).ok()?.checked_sub(REPEAT_DELAY)?;
                let repeats = 1 + elapsed.as_millis() / REPEAT_INTERVAL_MS;
                Some(KeyActivity::Repeat(
                    code,
                    repeats.min(u128::from(u64::MAX)) as u64,
                ))
            }
            1 if self.down.insert(key) => {
                if estimates_modifier_repeats(key) {
                    self.pressed_at.insert(key, at);
                }
                Some(KeyActivity::Press(code))
            }
            2 => {
                self.pressed_at.remove(&key);
                Some(KeyActivity::Repeat(code, 1))
            }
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
                    KeyActivity::Repeat(key.0, 1),
                    KeyActivity::Repeat(key.0, 1),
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
    fn modifier_repeats_follow_duration_and_skip_taps_native_repeats_and_resync() {
        let mut keys = KeyState::default();
        let start = SystemTime::UNIX_EPOCH;
        for key in [
            KeyCode::KEY_LEFTCTRL,
            KeyCode::KEY_RIGHTCTRL,
            KeyCode::KEY_LEFTALT,
            KeyCode::KEY_RIGHTALT,
            KeyCode::KEY_LEFTSHIFT,
            KeyCode::KEY_RIGHTSHIFT,
            KeyCode::KEY_MENU,
            KeyCode::KEY_COMPOSE,
        ] {
            let down = InputEvent::new(EventType::KEY.0, key.0, 1);
            let up = InputEvent::new(EventType::KEY.0, key.0, 0);
            assert_eq!(keys.activity(down, start), Some(KeyActivity::Press(key.0)));
            assert_eq!(keys.activity(down, start + REPEAT_DELAY), None);
            assert_eq!(
                keys.activity(up, start + REPEAT_DELAY),
                Some(KeyActivity::Repeat(key.0, 1)),
            );
            assert_eq!(keys.activity(up, start + REPEAT_DELAY), None);
            assert_eq!(keys.activity(down, start), Some(KeyActivity::Press(key.0)));
            assert_eq!(keys.activity(up, start + Duration::from_millis(499)), None);
            keys.activity(down, start);
            assert_eq!(
                keys.activity(up, start + Duration::from_millis(566)),
                Some(KeyActivity::Repeat(key.0, 3))
            );
            keys.activity(down, start);
            let native_repeat = InputEvent::new(EventType::KEY.0, key.0, 2);
            assert_eq!(
                keys.activity(native_repeat, start + Duration::from_secs(1)),
                Some(KeyActivity::Repeat(key.0, 1))
            );
            assert_eq!(keys.activity(up, start + Duration::from_secs(2)), None);
            keys.activity(down, start);
            keys.recover(BTreeSet::from([key]));
            assert_eq!(keys.activity(up, start + REPEAT_DELAY), None);
        }
    }
}
