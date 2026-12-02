// Finds physical input interfaces and stable hardware evidence using Linux sysfs and udev.

use crate::hardware::{self, Hardware};
use serde::Serialize;
use std::{
    collections::{BTreeMap, BTreeSet},
    fs, io,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
};

#[derive(Clone, Copy, Debug, Eq, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum PointingKind {
    Mouse,
    Touchpad,
}

impl PointingKind {
    fn fallback_name(self) -> &'static str {
        match self {
            Self::Mouse => "Mouse",
            Self::Touchpad => "Touchpad",
        }
    }
}

#[derive(Clone, Debug)]
pub struct Interface {
    pub node: PathBuf,
    pub dev: u64,
    pub seat: String,
    pub anchor: bool,
    pub typing_keyboard: bool,
    pub keys: bool,
    pub pointer: bool,
    pub pointing_kind: Option<PointingKind>,
    pub pointing_fingerprint: String,
    pub owner: PathBuf,
    pub parent: PathBuf,
    pub fingerprint: String,
    pub hardware: Hardware,
    pub name: String,
}

fn text(path: impl AsRef<Path>) -> String {
    fs::read_to_string(path)
        .unwrap_or_default()
        .trim()
        .to_owned()
}

fn usb_device(path: &Path) -> Option<&Path> {
    path.ancestors()
        .find(|parent| parent.join("idVendor").is_file() && parent.join("idProduct").is_file())
}

fn input_parent(path: &Path) -> Option<&Path> {
    let owner = path.parent()?;
    if owner.file_name()? == "input" {
        owner.parent()
    } else {
        Some(owner)
    }
}

fn input_unique(input: &Path, bus: &str) -> String {
    let uniq = text(input.join("uniq"));
    if bus != "0005" || hardware::bluetooth_address(&uniq) {
        return uniq;
    }
    input
        .ancestors()
        .take(6)
        .find_map(|ancestor| {
            text(ancestor.join("uevent")).lines().find_map(|line| {
                line.strip_prefix("HID_UNIQ=")
                    .filter(|value| hardware::bluetooth_address(value))
                    .map(str::to_owned)
            })
        })
        .unwrap_or(uniq)
}

fn identity(input: &Path, bus: &str, uniq: &str, hardware: &Hardware) -> Option<(PathBuf, String)> {
    let path = input.to_str()?;
    if path.starts_with("/sys/devices/virtual/")
        && !(path.starts_with("/sys/devices/virtual/misc/uhid/")
            && bus == "0005"
            && matches!(hardware, Hardware::Bluetooth(_)))
    {
        return None;
    }
    let vendor = text(input.join("id/vendor"));
    let product = text(input.join("id/product"));
    let owner = input_parent(input)?;
    if bus == "0005" && hardware::bluetooth_address(uniq) {
        return Some((
            PathBuf::from(format!("bluetooth:{}", uniq.to_lowercase())),
            format!("bluetooth:{vendor}:{product}:{}", uniq.to_lowercase()),
        ));
    }
    if let Some(usb) = usb_device(owner) {
        let serial = text(usb.join("serial"));
        let vendor = text(usb.join("idVendor"));
        let product = text(usb.join("idProduct"));
        let fingerprint = if serial.is_empty() {
            format!("usb-path:{vendor}:{product}:{}", usb.display())
        } else {
            format!("usb-serial:{vendor}:{product}:{serial}")
        };
        return Some((usb.to_path_buf(), fingerprint));
    }
    Some((
        owner.to_path_buf(),
        format!("physical:{bus}:{vendor}:{product}:{}", owner.display()),
    ))
}

// Linux exports native-word hexadecimal key capability masks, most significant word first.
fn key_in_mask(mask: &str, code: usize) -> bool {
    let width = usize::BITS as usize;
    mask.split_whitespace()
        .rev()
        .nth(code / width)
        .and_then(|word| usize::from_str_radix(word, 16).ok())
        .is_some_and(|word| word & (1 << (code % width)) != 0)
}

fn typing_keys(mask: &str) -> bool {
    // All three alphabet rows, not just udev's generic keyboard tag (which
    // also matches some mice that expose keyboard shortcuts).
    (16..=25)
        .chain(30..=38)
        .chain(44..=50)
        .all(|code| key_in_mask(mask, code))
}

fn numeric_keypad(mask: &str) -> bool {
    // Linux key codes for KP0–KP9.
    [71, 72, 73, 75, 76, 77, 79, 80, 81, 82]
        .into_iter()
        .filter(|&code| key_in_mask(mask, code))
        .count()
        >= 6
}

fn pointing_kind(values: &BTreeMap<&str, &str>) -> Option<PointingKind> {
    let tagged = |key| values.get(key) == Some(&"1");
    if tagged("ID_INPUT_TOUCHPAD") {
        Some(PointingKind::Touchpad)
    } else if tagged("ID_INPUT_MOUSE")
        && ![
            "ID_INPUT_POINTINGSTICK",
            "ID_INPUT_TOUCHSCREEN",
            "ID_INPUT_TABLET",
            "ID_INPUT_JOYSTICK",
        ]
        .into_iter()
        .any(tagged)
    {
        Some(PointingKind::Mouse)
    } else {
        None
    }
}

fn pointing_fingerprint(input: &Path, fingerprint: &str, kind: PointingKind) -> String {
    let vendor = text(input.join("id/vendor"));
    let product = text(input.join("id/product"));
    let unique = if fingerprint.starts_with("bluetooth:") {
        // The base fingerprint already normalizes both sources of the Bluetooth address.
        String::new()
    } else {
        text(input.join("uniq"))
    };
    // HID receiver children can supply their own product and unique ID, independent of the receiver.
    let namespace = match kind {
        PointingKind::Mouse => "mouse",
        PointingKind::Touchpad => "touchpad",
    };
    format!("pointing:{namespace}:{fingerprint}:{vendor}:{product}:{unique}")
}

fn inspect(entry: fs::DirEntry) -> Option<Interface> {
    let filename = entry.file_name();
    let number = filename
        .to_str()?
        .strip_prefix("event")?
        .parse::<u32>()
        .ok()?;
    let node = PathBuf::from("/dev/input").join(filename);
    let input = entry.path().join("device").canonicalize().ok()?;
    let owner = input_parent(&input)?.to_path_buf();
    let bus = text(input.join("id/bustype"));
    let uniq = input_unique(&input, &bus);
    let hardware = hardware::from_input(&input, usb_device(&owner), &uniq);
    let (parent, fingerprint) = identity(&input, &bus, &uniq, &hardware)?;
    let dev = text(entry.path().join("dev"));
    let (major, minor) = dev.split_once(':')?;
    let number_id = libc::makedev(major.parse().ok()?, minor.parse().ok()?);
    if dev.is_empty() || fs::metadata(&node).ok()?.rdev() != number_id || number > 1024 * 1024 {
        return None;
    }
    let properties = text(format!("/run/udev/data/c{dev}"));
    let values: BTreeMap<_, _> = properties
        .lines()
        .filter_map(|line| line.strip_prefix("E:")?.split_once('='))
        .collect();
    let key_mask = text(input.join("capabilities/key"));
    let anchor = values.get("ID_INPUT_KEYBOARD") == Some(&"1")
        || (values.get("ID_INPUT_KEY") == Some(&"1")
            && matches!(values.get("ID_BUS"), Some(&"usb" | &"bluetooth"))
            && numeric_keypad(&key_mask));
    let keys = values.get("ID_INPUT_KEY") == Some(&"1");
    let pointer = values.get("ID_INPUT_MOUSE") == Some(&"1");
    let pointing_kind = pointing_kind(&values);
    if !anchor && !keys && !pointer && pointing_kind.is_none() {
        return None;
    }
    let name: String = text(input.join("name"))
        .chars()
        .filter(|char| !char.is_control())
        .take(120)
        .collect();
    Some(Interface {
        node,
        dev: number_id,
        seat: values.get("ID_SEAT").unwrap_or(&"seat0").to_string(),
        anchor,
        typing_keyboard: anchor && typing_keys(&key_mask),
        keys,
        pointer,
        pointing_kind,
        pointing_fingerprint: pointing_kind.map_or_else(String::new, |kind| {
            pointing_fingerprint(&input, &fingerprint, kind)
        }),
        owner,
        parent,
        fingerprint,
        hardware,
        name: if name.is_empty() {
            pointing_kind
                .map_or("Keyboard", PointingKind::fallback_name)
                .into()
        } else if values.get("ID_BUS") == Some(&"i8042")
            && name.eq_ignore_ascii_case("AT Translated Set 2 keyboard")
        {
            "Built-in Keyboard".into()
        } else {
            name
        },
    })
}

fn eligible_from(candidates: Vec<Interface>) -> Vec<Interface> {
    let candidates: Vec<_> = candidates
        .into_iter()
        .filter(|item| item.keys || item.anchor)
        .collect();
    let mut keyboards = BTreeMap::new();
    for item in &candidates {
        if item.anchor {
            keyboards
                .entry((item.seat.clone(), item.parent.clone()))
                .or_insert_with(|| item.clone());
        }
    }
    let mut devices = BTreeMap::<_, Vec<_>>::new();
    for ((seat, parent), anchor) in &keyboards {
        devices
            .entry((seat, &anchor.fingerprint))
            .or_default()
            .push(parent);
    }
    candidates
        .into_iter()
        .filter_map(|mut item| {
            let anchor = keyboards.get(&(item.seat.clone(), item.parent.clone()))?;
            item.name.clone_from(&anchor.name);
            item.fingerprint.clone_from(&anchor.fingerprint);
            if devices[&(&item.seat, &anchor.fingerprint)].len() > 1 {
                item.fingerprint
                    .push_str(&format!(":port:{}", item.parent.display()));
            }
            Some(item)
        })
        .collect()
}

fn keyboard_inventory(candidates: Vec<Interface>) -> (Vec<Interface>, Vec<Interface>) {
    // Separate HID functions of a shared receiver can belong to different devices.
    let pointers: BTreeSet<_> = candidates
        .iter()
        .filter(|item| item.pointer)
        .map(|item| (item.seat.clone(), item.owner.clone()))
        .collect();
    let previous = eligible_from(candidates.clone());
    let keyboards = eligible_from(
        candidates
            .into_iter()
            .filter(|item| {
                item.pointing_kind != Some(PointingKind::Touchpad)
                    && !pointers.contains(&(item.seat.clone(), item.owner.clone()))
            })
            .collect(),
    );
    let excluded = previous
        .into_iter()
        .filter(|item| {
            (item.pointing_kind == Some(PointingKind::Touchpad)
                || pointers.contains(&(item.seat.clone(), item.owner.clone())))
                && !keyboards.iter().any(|keyboard| {
                    keyboard.seat == item.seat && keyboard.fingerprint == item.fingerprint
                })
        })
        .collect();
    (keyboards, excluded)
}

#[derive(Default)]
pub struct Inventory {
    pub keyboards: Vec<Interface>,
    pub sources: Vec<Interface>,
    pub excluded: Vec<Interface>,
    pub pointing: Vec<Interface>,
}

fn pointing_inventory(candidates: &[Interface]) -> Vec<Interface> {
    let touchpads: BTreeSet<_> = candidates
        .iter()
        .filter(|item| item.pointing_kind == Some(PointingKind::Touchpad))
        .map(|item| (&item.seat, &item.owner))
        .collect();
    candidates
        .iter()
        .filter(|item| match item.pointing_kind {
            Some(PointingKind::Touchpad) => true,
            // A touchpad can expose a compatibility mouse interface on the same HID owner.
            Some(PointingKind::Mouse) => !touchpads.contains(&(&item.seat, &item.owner)),
            None => false,
        })
        .cloned()
        .collect()
}

pub fn interfaces() -> io::Result<Inventory> {
    let mut candidates = fs::read_dir("/sys/class/input")?
        .filter_map(Result::ok)
        .filter_map(inspect)
        .collect::<Vec<_>>();
    candidates.sort_by_key(|item| (!item.anchor, item.node.clone()));
    let pointing = pointing_inventory(&candidates);
    let (keyboards, excluded) = keyboard_inventory(candidates.clone());
    let _ = keyboards;
    let keyboards = eligible_from(candidates.clone());
    Ok(Inventory {
        keyboards,
        sources: candidates,
        excluded,
        pointing,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn attaches_media_to_anchor_and_seat_only() {
        let base = Interface {
            node: "event0".into(),
            dev: 0,
            seat: "seat0".into(),
            anchor: true,
            typing_keyboard: false,
            keys: true,
            pointer: false,
            pointing_kind: None,
            pointing_fingerprint: String::new(),
            owner: "/physical/usb1/keyboard".into(),
            parent: "/physical/usb1".into(),
            fingerprint: "device".into(),
            hardware: Hardware::Unknown,
            name: "Main".into(),
        };
        let media = Interface {
            node: "event1".into(),
            anchor: false,
            name: "Media".into(),
            ..base.clone()
        };
        let unrelated = Interface {
            seat: "seat1".into(),
            ..media.clone()
        };
        let combined = eligible_from(vec![base, media, unrelated]);
        assert_eq!(combined.len(), 2);
        assert_eq!(combined[1].name, "Main");
        assert_eq!(combined[0].fingerprint, combined[1].fingerprint);
    }
    #[test]
    fn distinguishes_typing_keys_from_shortcut_or_mouse_capabilities() {
        let width = usize::BITS as usize;
        let mut words = vec![0usize; 51usize.div_ceil(width)];
        for code in (16..=25).chain(30..=38).chain(44..=50) {
            words[code / width] |= 1 << (code % width);
        }
        let encode = |words: &[usize]| {
            words
                .iter()
                .rev()
                .map(|word| format!("{word:x}"))
                .collect::<Vec<_>>()
                .join(" ")
        };
        assert!(typing_keys(&encode(&words)));
        words[30 / width] &= !(1 << (30 % width));
        assert!(!typing_keys(&encode(&words)));
        assert!(!typing_keys("1f0000 0 0 0 0"));
    }

    #[test]
    fn classifies_pointing_tags_and_ignores_unrelated_input_types() {
        let mut tags = BTreeMap::from([("ID_INPUT_MOUSE", "1")]);
        assert_eq!(pointing_kind(&tags), Some(PointingKind::Mouse));
        tags.insert("ID_INPUT_TOUCHPAD", "1");
        assert_eq!(pointing_kind(&tags), Some(PointingKind::Touchpad));
        tags.remove("ID_INPUT_TOUCHPAD");
        tags.insert("ID_INPUT_POINTINGSTICK", "1");
        assert_eq!(pointing_kind(&tags), None);
        assert_eq!(
            pointing_kind(&BTreeMap::from([("ID_INPUT_TOUCHSCREEN", "1")])),
            None
        );
    }

    #[test]
    fn rejects_mouse_keyboard_on_same_hid_owner() {
        let receiver: PathBuf = "/physical/receiver".into();
        let keyboard = Interface {
            node: "event0".into(),
            dev: 0,
            seat: "seat0".into(),
            anchor: true,
            typing_keyboard: false,
            keys: true,
            pointer: false,
            pointing_kind: None,
            pointing_fingerprint: String::new(),
            owner: receiver.join("keyboard"),
            parent: receiver.clone(),
            fingerprint: "receiver".into(),
            hardware: Hardware::Unknown,
            name: "Keyboard".into(),
        };
        let mouse_keys = Interface {
            node: "event1".into(),
            owner: receiver.join("mouse"),
            parent: "/physical/mouse".into(),
            fingerprint: "mouse".into(),
            name: "Mouse Keyboard".into(),
            ..keyboard.clone()
        };
        let pointer = Interface {
            node: "event2".into(),
            anchor: false,
            keys: false,
            pointer: true,
            ..mouse_keys.clone()
        };
        let (found, excluded) =
            keyboard_inventory(vec![keyboard.clone(), mouse_keys.clone(), pointer.clone()]);
        assert_eq!(
            found.iter().map(|item| &item.node).collect::<Vec<_>>(),
            [&keyboard.node]
        );
        assert_eq!(
            excluded
                .iter()
                .map(|item| &item.fingerprint)
                .collect::<Vec<_>>(),
            [&mouse_keys.fingerprint]
        );

        let (shared, _) = keyboard_inventory(vec![
            keyboard,
            Interface {
                parent: receiver,
                ..pointer
            },
        ]);
        assert_eq!(shared.len(), 1);
    }
}
