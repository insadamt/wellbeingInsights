// Builds a seat-scoped inventory from udev metadata and shared opaque device IDs.

mod activity;
mod frames;
mod readers;
mod touch_clicks;

pub use activity::Aggregates;
pub use readers::{Readers, Specification};

use crate::{
    discovery::{Interface, PointingKind},
    identity::device_id,
};
use serde::Serialize;
use std::collections::BTreeMap;

#[derive(Serialize)]
pub struct PointingDevice<'a> {
    id: String,
    kind: PointingKind,
    name: &'a str,
}

pub fn inventory<'a>(
    interfaces: &'a [Interface],
    seat: &str,
    salt: &[u8],
) -> Vec<PointingDevice<'a>> {
    let mut devices = BTreeMap::new();
    for interface in interfaces.iter().filter(|item| item.seat == seat) {
        let Some(kind) = interface.pointing_kind else {
            continue;
        };
        // An event node can be recreated or duplicated without creating a new physical device.
        devices
            .entry(&interface.pointing_fingerprint)
            .or_insert_with(|| PointingDevice {
                id: device_id(salt, &interface.pointing_fingerprint),
                kind,
                name: &interface.name,
            });
    }
    devices.into_values().collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stable_id_survives_event_node_changes_and_deduplicates_a_seat() {
        let mouse = Interface {
            node: "/dev/input/event1".into(),
            dev: 1,
            seat: "seat0".into(),
            anchor: false,
            typing_keyboard: false,
            keys: false,
            pointer: true,
            pointing_kind: Some(PointingKind::Mouse),
            pointing_fingerprint: "pointing:mouse:usb-serial:mouse".into(),
            owner: "/physical/mouse".into(),
            parent: "/physical/mouse".into(),
            fingerprint: "usb-serial:mouse".into(),
            hardware: Default::default(),
            name: "USB Mouse".into(),
        };
        let first_id = inventory(std::slice::from_ref(&mouse), "seat0", b"host key")[0]
            .id
            .clone();
        let touchpad = Interface {
            pointing_kind: Some(PointingKind::Touchpad),
            pointing_fingerprint: "pointing:touchpad:physical:touchpad".into(),
            seat: "seat1".into(),
            ..mouse.clone()
        };
        let new_node = Interface {
            node: "/dev/input/event19".into(),
            dev: 19,
            ..mouse.clone()
        };
        let interfaces = [mouse, new_node, touchpad];
        let devices = inventory(&interfaces, "seat0", b"host key");
        assert_eq!(devices.len(), 1);
        assert_eq!(devices[0].id, first_id);
        let other_seat = inventory(&interfaces, "seat1", b"host key");
        assert_eq!(other_seat[0].kind, PointingKind::Touchpad);
        assert_ne!(other_seat[0].id, first_id);
    }
}
