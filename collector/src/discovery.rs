// Finds physical Linux input interfaces and supplies stable hardware evidence to the keyboard module.

use std::{
    collections::BTreeMap,
    fs, io,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
};

#[derive(Clone, Debug)]
pub struct Interface {
    pub node: PathBuf,
    pub dev: u64,
    pub seat: String,
    pub anchor: bool,
    pub parent: PathBuf,
    pub fingerprint: String,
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

fn bluetooth_address(value: &str) -> bool {
    value.split(':').count() == 6
        && value
            .split(':')
            .all(|part| part.len() == 2 && part.bytes().all(|byte| byte.is_ascii_hexdigit()))
}

fn identity(input: &Path) -> Option<(PathBuf, String)> {
    let bus = text(input.join("id/bustype"));
    let path = input.to_str()?;
    let mut uniq = text(input.join("uniq"));
    if bus == "0005" && uniq.is_empty() {
        uniq = input
            .ancestors()
            .take(6)
            .find_map(|ancestor| {
                text(ancestor.join("uevent")).lines().find_map(|line| {
                    line.strip_prefix("HID_UNIQ=")
                        .filter(|value| bluetooth_address(value))
                        .map(str::to_owned)
                })
            })
            .unwrap_or_default();
    }
    if path.starts_with("/sys/devices/virtual/")
        && !(path.starts_with("/sys/devices/virtual/misc/uhid/")
            && bus == "0005"
            && bluetooth_address(&uniq))
    {
        return None;
    }
    let vendor = text(input.join("id/vendor"));
    let product = text(input.join("id/product"));
    let owner = input_parent(input)?;
    if bus == "0005" && bluetooth_address(&uniq) {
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

fn numeric_keypad(input: &Path) -> bool {
    let key_mask = text(input.join("capabilities/key"));
    let words: Vec<_> = key_mask.split_whitespace().rev().collect();
    // Linux exports an array of native-word hex masks. 0x47–0x53 contains KP0–KP9.
    [71, 72, 73, 75, 76, 77, 79, 80, 81, 82]
        .iter()
        .filter(|&&code| {
            let width = usize::BITS as usize;
            words
                .get(code / width)
                .and_then(|part| usize::from_str_radix(part, 16).ok())
                .is_some_and(|word| word & (1 << (code % width)) != 0)
        })
        .count()
        >= 6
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
    let (parent, fingerprint) = identity(&input)?;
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
    let anchor = values.get("ID_INPUT_KEYBOARD") == Some(&"1")
        || (values.get("ID_INPUT_KEY") == Some(&"1")
            && matches!(values.get("ID_BUS"), Some(&"usb" | &"bluetooth"))
            && numeric_keypad(&input));
    if !anchor && values.get("ID_INPUT_KEY") != Some(&"1") {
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
        parent,
        fingerprint,
        name: if name.is_empty() {
            "Keyboard".into()
        } else {
            name
        },
    })
}

fn eligible_from(candidates: Vec<Interface>) -> Vec<Interface> {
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

pub fn interfaces() -> io::Result<Vec<Interface>> {
    let mut candidates = fs::read_dir("/sys/class/input")?
        .filter_map(Result::ok)
        .filter_map(inspect)
        .collect::<Vec<_>>();
    candidates.sort_by_key(|item| (!item.anchor, item.node.clone()));
    Ok(eligible_from(candidates))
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
            parent: "/physical/usb1".into(),
            fingerprint: "device".into(),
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
}
