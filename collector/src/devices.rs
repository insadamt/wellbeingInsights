// Groups input by physical parent, then publishes opaque hardware identities and approved reader IDs.

use crate::{
    discovery::{Interface, PointingKind},
    identity::device_id,
    pointing::Specification,
};
use serde::Serialize;
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Copy, Debug, Eq, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(rename_all = "snake_case")]
enum Kind {
    Keyboard,
    Mouse,
    Touchpad,
}

impl Kind {
    fn namespace(self) -> &'static str {
        match self {
            Self::Keyboard => "keyboard",
            Self::Mouse => "mouse",
            Self::Touchpad => "touchpad",
        }
    }
}

#[derive(Debug, Serialize)]
pub struct Connection {
    id: String,
    name: String,
    transport: &'static str,
    kind: Kind,
    sources: BTreeSet<String>,
    previous: BTreeSet<String>,
    // Keep the protocol-4 default fields for existing clients.
    #[serde(skip_serializing_if = "Option::is_none")]
    alternate_keyboard: Option<KeyboardEvidence>,
    #[serde(skip_serializing_if = "BTreeSet::is_empty")]
    pointing_previous: BTreeSet<String>,
    #[serde(skip_serializing_if = "BTreeSet::is_empty")]
    pointing_sources: BTreeSet<String>,
}

#[derive(Debug, Serialize)]
struct KeyboardEvidence {
    sources: BTreeSet<String>,
    previous: BTreeSet<String>,
}

#[derive(Default)]
pub struct Inventory {
    pub connections: Vec<Connection>,
    pub readers: Vec<Interface>,
    pub pointers: Vec<Specification>,
}

fn previous_reader(item: &Interface) -> String {
    let interface = item
        .owner
        .ancestors()
        .find_map(|path| std::fs::read_to_string(path.join("bInterfaceNumber")).ok())
        .unwrap_or_default();
    format!(
        "keyboard-source:connection:{}:{}",
        item.fingerprint,
        interface.trim()
    )
}

fn pointing_kind(item: &Interface) -> Option<Kind> {
    match item.pointing_kind? {
        PointingKind::Mouse => Some(Kind::Mouse),
        PointingKind::Touchpad => Some(Kind::Touchpad),
    }
}

pub fn inventory(
    inputs: &[Interface],
    legacy_keyboards: &[Interface],
    seat: &str,
    salt: &[u8],
    approved: &BTreeSet<String>,
    approved_pointers: &BTreeSet<String>,
) -> Inventory {
    let mut result = Inventory::default();
    let mut connections = BTreeMap::new();
    let legacy = legacy_keyboards
        .iter()
        .filter(|item| item.seat == seat)
        .map(|item| (&item.node, item))
        .collect::<BTreeMap<_, _>>();
    let mut parents: BTreeMap<_, Vec<_>> = BTreeMap::new();
    for item in inputs.iter().filter(|item| item.seat == seat) {
        parents.entry(&item.parent).or_default().push(item);
    }
    let mut models = BTreeMap::<_, (_, Vec<_>)>::new();
    for siblings in parents.into_values() {
        let model = siblings
            .iter()
            .filter_map(|item| Some((item.hardware.fingerprint()?, item.hardware.transport())))
            .min_by_key(|(fingerprint, _)| (fingerprint.contains(":address:"), *fingerprint));
        if let Some((fingerprint, transport)) = model {
            models
                .entry(fingerprint)
                .or_insert_with(|| (transport, Vec::new()))
                .1
                .extend(siblings);
            continue;
        }
        // Built-in input keeps its existing physical evidence and reader IDs.
        for kind in [Kind::Keyboard, Kind::Mouse, Kind::Touchpad] {
            let matching = siblings
                .iter()
                .filter_map(|item| {
                    if kind == Kind::Keyboard {
                        legacy.get(&item.node).copied()
                    } else {
                        let compatibility_mouse = kind == Kind::Mouse
                            && siblings.iter().any(|sibling| {
                                sibling.owner == item.owner
                                    && pointing_kind(sibling) == Some(Kind::Touchpad)
                            });
                        (pointing_kind(item) == Some(kind) && !compatibility_mouse).then_some(*item)
                    }
                })
                .collect::<Vec<_>>();
            let Some(first) = matching.first() else {
                continue;
            };
            let fingerprint = format!("hardware:{}:{}", first.fingerprint, kind.namespace());
            let connection = add_connection(
                &mut connections,
                &matching,
                kind,
                "unknown",
                &fingerprint,
                salt,
            );
            if kind == Kind::Keyboard {
                for item in matching {
                    connection
                        .previous
                        .insert(device_id(salt, &item.fingerprint));
                    add_reader(
                        &mut result,
                        connection,
                        item,
                        &previous_reader(item),
                        salt,
                        approved,
                    );
                }
            } else {
                add_previous_pointers(connection, &matching, kind, salt);
                add_pointers(
                    &mut result,
                    connection,
                    &matching,
                    kind,
                    salt,
                    approved_pointers,
                );
            }
        }
    }
    for (model, (transport, siblings)) in models {
        // Typed alphanumeric input distinguishes a composite keyboard from
        // a mouse that exposes a separate shortcut-key endpoint.
        let kind = if siblings.iter().any(|item| item.typing_keyboard) {
            Some(Kind::Keyboard)
        } else {
            siblings
                .iter()
                .filter_map(|item| pointing_kind(item))
                .max()
                .or_else(|| {
                    siblings
                        .iter()
                        .any(|item| item.anchor)
                        .then_some(Kind::Keyboard)
                })
        };
        let Some(kind) = kind else { continue };
        let fingerprint = format!("hardware:{model}");
        let connection = add_connection(
            &mut connections,
            &siblings,
            kind,
            transport,
            &fingerprint,
            salt,
        );
        let mut previous_keys = BTreeSet::new();
        for item in siblings.iter().filter(|item| {
            item.typing_keyboard
                || (!item.pointer && item.pointing_kind.is_none() && (item.keys || item.anchor))
        }) {
            if let Some(old) = legacy.get(&item.node) {
                previous_keys.insert(device_id(salt, &previous_reader(old)));
                previous_keys.insert(device_id(salt, &old.fingerprint));
            }
            add_reader(&mut result, connection, item, &fingerprint, salt, approved);
        }

        let previous_pointers = siblings
            .iter()
            .filter(|item| pointing_kind(item).is_some())
            .map(|item| device_id(salt, &item.pointing_fingerprint))
            .collect();
        if kind == Kind::Keyboard {
            connection.previous = previous_keys;
            connection.pointing_previous = previous_pointers;
        } else {
            add_pointers(
                &mut result,
                connection,
                &siblings,
                kind,
                salt,
                approved_pointers,
            );
            connection.previous = previous_pointers;
            if !connection.sources.is_empty() {
                connection.alternate_keyboard = Some(KeyboardEvidence {
                    sources: std::mem::take(&mut connection.sources),
                    previous: previous_keys,
                });
            }
        }
    }
    result.connections = connections.into_values().collect();
    result
}

fn add_pointers(
    inventory: &mut Inventory,
    connection: &mut Connection,
    interfaces: &[&Interface],
    kind: Kind,
    salt: &[u8],
    approved: &BTreeSet<String>,
) {
    let id = device_id(
        salt,
        &format!("pointing-source:{}:{}", connection.id, kind.namespace()),
    );
    let mut parents = BTreeSet::new();
    for interface in interfaces
        .iter()
        .filter(|item| pointing_kind(item) == Some(kind))
    {
        if parents.insert(&interface.parent) {
            connection.pointing_sources.insert(id.clone());
            if approved.contains(&id) {
                inventory.pointers.push(((*interface).clone(), id.clone()));
            }
        }
    }
}

fn add_connection<'a>(
    connections: &'a mut BTreeMap<String, Connection>,
    siblings: &[&Interface],
    kind: Kind,
    transport: &'static str,
    fingerprint: &str,
    salt: &[u8],
) -> &'a mut Connection {
    let id = device_id(salt, fingerprint);
    connections.entry(id.clone()).or_insert_with(|| {
        let main = siblings
            .iter()
            .find(|item| kind == Kind::Keyboard && item.typing_keyboard)
            .or_else(|| {
                siblings.iter().find(|item| {
                    if kind == Kind::Keyboard {
                        item.anchor
                    } else {
                        pointing_kind(item) == Some(kind)
                    }
                })
            })
            .unwrap_or(&siblings[0]);
        Connection {
            id,
            kind,
            transport,
            name: main.name.clone(),
            sources: BTreeSet::new(),
            previous: BTreeSet::new(),
            alternate_keyboard: None,
            pointing_previous: BTreeSet::new(),
            pointing_sources: BTreeSet::new(),
        }
    })
}

fn add_reader(
    result: &mut Inventory,
    connection: &mut Connection,
    item: &Interface,
    fingerprint: &str,
    salt: &[u8],
    approved: &BTreeSet<String>,
) {
    let id = device_id(salt, fingerprint);
    if approved.contains(&id) {
        let mut reader = item.clone();
        reader.fingerprint = fingerprint.into();
        reader.name.clone_from(&connection.name);
        result.readers.push(reader);
    }
    connection.sources.insert(id);
}

fn add_previous_pointers(
    connection: &mut Connection,
    siblings: &[&Interface],
    kind: Kind,
    salt: &[u8],
) {
    connection.previous.extend(
        siblings
            .iter()
            .filter(|item| pointing_kind(item) == Some(kind))
            .map(|item| device_id(salt, &item.pointing_fingerprint)),
    );
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::hardware::Hardware;
    use std::path::PathBuf;

    fn input(parent: &str, node: &str, hardware: Hardware) -> Interface {
        let parent = PathBuf::from(parent);
        Interface {
            node: node.into(),
            dev: 0,
            seat: "seat0".into(),
            anchor: true,
            typing_keyboard: false,
            keys: true,
            pointer: false,
            pointing_kind: None,
            pointing_fingerprint: String::new(),
            owner: parent.join(node),
            fingerprint: format!("usb-path:046d:b123:{}", parent.display()),
            parent,
            hardware,
            name: "Composite input".into(),
        }
    }

    #[test]
    fn groups_matching_usb_models_across_ports_and_keeps_bluetooth_independent() {
        let usb = Hardware::Usb("0003:046d:b123".into());
        let first = input("port-a", "event1", usb.clone());
        let second = input("port-b", "event2", usb);
        let bluetooth = input(
            "radio",
            "event3",
            Hardware::Bluetooth("0005:046d:b123".into()),
        );
        let inputs = [first.clone(), second.clone(), bluetooth];
        let devices = inventory(
            &inputs,
            &inputs,
            "seat0",
            b"host",
            &BTreeSet::new(),
            &BTreeSet::new(),
        );
        assert_eq!(devices.connections.len(), 2);
        assert!(devices.readers.is_empty());
        let usb = devices
            .connections
            .iter()
            .find(|item| item.transport == "usb")
            .unwrap();
        assert_eq!(usb.sources, BTreeSet::from([usb.id.clone()]));
        for item in [first, second] {
            let one = std::slice::from_ref(&item);
            let moved = inventory(one, one, "seat0", b"host", &usb.sources, &BTreeSet::new());
            assert_eq!(moved.connections[0].id, usb.id);
            assert_eq!(moved.readers.len(), 1);
        }
    }

    #[test]
    fn classifies_composite_mouse_before_approving_keyboard_endpoints() {
        let keys = input("receiver", "event1", Hardware::Usb("0003:046d:b123".into()));
        let pointer = Interface {
            node: "event2".into(),
            anchor: false,
            typing_keyboard: false,
            keys: false,
            pointer: true,
            pointing_kind: Some(PointingKind::Mouse),
            pointing_fingerprint: "old-mouse".into(),
            ..keys.clone()
        };
        let discovered = inventory(
            &[keys.clone(), pointer.clone()],
            std::slice::from_ref(&keys),
            "seat0",
            b"key",
            &BTreeSet::new(),
            &BTreeSet::new(),
        );
        assert_eq!(discovered.connections.len(), 1);
        assert_eq!(discovered.connections[0].kind, Kind::Mouse);
        assert_eq!(discovered.connections[0].transport, "usb");
        assert!(discovered.connections[0].sources.is_empty());
        let alternate = discovered.connections[0]
            .alternate_keyboard
            .as_ref()
            .unwrap();
        assert_eq!(
            alternate.sources,
            BTreeSet::from([discovered.connections[0].id.clone()])
        );
        assert!(discovered.readers.is_empty());
        let approved = inventory(
            &[keys.clone(), pointer],
            std::slice::from_ref(&keys),
            "seat0",
            b"key",
            &alternate.sources,
            &BTreeSet::new(),
        );
        assert_eq!(approved.readers.len(), 1);
        assert_eq!(approved.readers[0].node, keys.node);
    }

    #[test]
    fn composite_bluetooth_keyboard_keeps_saved_id_and_never_reads_mouse_endpoint() {
        let mut keyboard = input(
            "radio",
            "event18",
            Hardware::Bluetooth("0005:3554:fa08".into()),
        );
        keyboard.typing_keyboard = true;
        keyboard.name = "Typing keyboard".into();
        let mouse = Interface {
            node: "event20".into(),
            anchor: false,
            typing_keyboard: false,
            pointer: true,
            pointing_kind: Some(PointingKind::Mouse),
            name: "Mouse endpoint".into(),
            ..keyboard.clone()
        };
        let saved = device_id(b"key", "hardware:0005:3554:fa08");
        let inputs = [mouse, keyboard.clone()];
        let detected = inventory(
            &inputs,
            std::slice::from_ref(&keyboard),
            "seat0",
            b"key",
            &BTreeSet::new(),
            &BTreeSet::new(),
        );
        assert!(detected.readers.is_empty());
        assert_eq!(detected.connections.len(), 1);
        assert_eq!(detected.connections[0].id, saved);
        assert_eq!(detected.connections[0].kind, Kind::Keyboard);
        assert_eq!(detected.connections[0].name, "Typing keyboard");
        assert_eq!(detected.connections[0].sources, BTreeSet::from([saved]));
        let active = inventory(
            &inputs,
            std::slice::from_ref(&keyboard),
            "seat0",
            b"key",
            &detected.connections[0].sources,
            &BTreeSet::new(),
        );
        assert_eq!(active.readers.len(), 1);
        assert_eq!(active.readers[0].node, keyboard.node);
    }

    #[test]
    fn preserves_built_in_reader_identity_and_seat() {
        let internal = input("platform", "event1", Hardware::Unknown);
        let expected = device_id(b"key", &previous_reader(&internal));
        let inputs = [internal];
        let approved = BTreeSet::from([expected.clone()]);
        let built_in = inventory(
            &inputs,
            &inputs,
            "seat0",
            b"key",
            &approved,
            &BTreeSet::new(),
        );
        assert_eq!(built_in.connections[0].sources, approved);
        assert_eq!(
            device_id(b"key", &built_in.readers[0].fingerprint),
            expected
        );
        assert!(
            inventory(
                &inputs,
                &inputs,
                "seat1",
                b"key",
                &approved,
                &BTreeSet::new()
            )
            .connections
            .is_empty()
        );
    }
}
