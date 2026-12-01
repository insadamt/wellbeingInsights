// Describes physical connections without opening input readers. Approval controls keyboard readers separately.

use crate::{
    discovery::{Interface, PointingKind},
    identity::device_id,
};
use serde::Serialize;
use std::collections::BTreeMap;

fn connection_fingerprint(item: &Interface) -> String {
    let interface = item
        .owner
        .ancestors()
        .find_map(|path| std::fs::read_to_string(path.join("bInterfaceNumber")).ok())
        .unwrap_or_default();
    // USB interface numbers and bus fingerprints survive HID instance and event-node recreation.
    format!("connection:{}:{}", item.fingerprint, interface.trim())
}

pub fn readers(candidates: Vec<Interface>) -> Vec<Interface> {
    candidates
        .into_iter()
        .map(|mut item| {
            item.fingerprint = format!("keyboard-source:{}", connection_fingerprint(&item));
            item
        })
        .collect()
}

pub fn approved_readers(
    candidates: Vec<Interface>,
    approved: &std::collections::BTreeSet<String>,
    salt: &[u8],
) -> Vec<Interface> {
    readers(candidates)
        .into_iter()
        .filter(|item| approved.contains(&device_id(salt, &item.fingerprint)))
        .collect()
}

#[derive(Serialize)]
pub struct Source {
    scope: &'static str,
    source: String,
    name: String,
    kind: &'static str,
    legacy_source: Option<String>,
}

#[derive(Serialize)]
pub struct Connection {
    id: String,
    parent: String,
    name: String,
    transport: &'static str,
    interfaces: Vec<Source>,
}

pub fn inventory(
    interfaces: &[Interface],
    keyboards: &[Interface],
    seat: &str,
    salt: &[u8],
) -> Vec<Connection> {
    let mut connections = BTreeMap::<String, Connection>::new();
    for item in interfaces.iter().filter(|item| item.seat == seat) {
        let parent = device_id(salt, &item.fingerprint);
        let connection_key = format!("connection:{}", item.fingerprint);
        let identifier = device_id(salt, &connection_key);
        let connection = connections
            .entry(identifier.clone())
            .or_insert_with(|| Connection {
                id: identifier,
                parent,
                name: item.name.clone(),
                transport: if item.fingerprint.starts_with("bluetooth:") {
                    "bluetooth"
                } else if item.fingerprint.starts_with("usb-") {
                    "usb"
                } else {
                    "internal"
                },
                interfaces: Vec::new(),
            });
        if let Some(keyboard) = keyboards.iter().find(|keyboard| keyboard.node == item.node) {
            add_source(
                connection,
                "keyboard",
                device_id(
                    salt,
                    &format!("keyboard-source:{}", connection_fingerprint(keyboard)),
                ),
                &item.name,
                "keyboard",
                Some(device_id(salt, &keyboard.fingerprint)),
            );
        }
        if let Some(kind) = item.pointing_kind {
            add_source(
                connection,
                "pointing",
                device_id(salt, &item.pointing_fingerprint),
                &item.name,
                match kind {
                    PointingKind::Mouse => "mouse",
                    PointingKind::Touchpad => "touchpad",
                },
                None,
            );
        }
    }
    connections
        .into_values()
        .filter(|connection| !connection.interfaces.is_empty())
        .collect()
}

fn add_source(
    connection: &mut Connection,
    scope: &'static str,
    source: String,
    name: &str,
    kind: &'static str,
    legacy_source: Option<String>,
) {
    if !connection
        .interfaces
        .iter()
        .any(|item| item.source == source && item.scope == scope)
    {
        connection.interfaces.push(Source {
            scope,
            source,
            name: name.into(),
            kind,
            legacy_source,
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn interface(owner: std::path::PathBuf, node: &str) -> Interface {
        Interface {
            node: node.into(),
            dev: 0,
            seat: "seat0".into(),
            anchor: true,
            keys: true,
            pointer: false,
            pointing_kind: None,
            pointing_fingerprint: String::new(),
            parent: owner.parent().unwrap().into(),
            owner,
            fingerprint: "usb-serial:receiver".into(),
            name: "Composite input".into(),
        }
    }

    #[test]
    #[ignore = "requires a live Linux input inventory"]
    fn live_inventory_metadata() {
        let discovered = crate::discovery::interfaces().unwrap();
        let connections = inventory(
            &discovered.sources,
            &discovered.keyboards,
            "seat0",
            b"validation-only-key",
        );
        assert!(!connections.is_empty());
        assert!(
            approved_readers(
                discovered.keyboards,
                &Default::default(),
                b"validation-only-key"
            )
            .is_empty()
        );
        println!("{}", serde_json::to_string(&connections).unwrap());
    }

    #[test]
    fn preserves_distinct_receiver_interfaces_and_stable_reconnects() {
        let directory =
            std::env::temp_dir().join(format!("digital-activity-input-{}", std::process::id()));
        let first = directory.join("interface0");
        let second = directory.join("interface1");
        std::fs::create_dir_all(&first).unwrap();
        std::fs::create_dir_all(&second).unwrap();
        std::fs::write(first.join("bInterfaceNumber"), "00").unwrap();
        std::fs::write(second.join("bInterfaceNumber"), "01").unwrap();
        let inputs = [interface(first, "event1"), interface(second, "event2")];
        let connections = inventory(&inputs, &inputs, "seat0", b"key");
        assert_eq!(connections.len(), 1);
        assert_eq!(connections[0].interfaces.len(), 2);

        assert_ne!(
            connections[0].interfaces[0].source,
            connections[0].interfaces[1].source
        );
        let before = connection_fingerprint(&inputs[0]);
        let reconnected = Interface {
            node: "event50".into(),
            ..inputs[0].clone()
        };
        assert_eq!(connection_fingerprint(&reconnected), before);
        assert!(approved_readers(inputs.to_vec(), &Default::default(), b"key").is_empty());
        let accepted =
            std::collections::BTreeSet::from([connections[0].interfaces[0].source.clone()]);
        let permitted = approved_readers(inputs.to_vec(), &accepted, b"key");
        assert_eq!(permitted.len(), 1);
        assert_eq!(
            device_id(b"key", &permitted[0].fingerprint),
            connections[0].interfaces[0].source
        );
        let readers = readers(inputs.to_vec());
        assert_eq!(
            connections
                .iter()
                .flat_map(|connection| connection.interfaces.iter().map(|source| &source.source))
                .collect::<std::collections::BTreeSet<_>>(),
            readers
                .iter()
                .map(|reader| device_id(b"key", &reader.fingerprint))
                .collect::<std::collections::BTreeSet<_>>()
                .iter()
                .collect()
        );
        assert!(inventory(&inputs, &inputs, "seat1", b"key").is_empty());
        std::fs::remove_dir_all(directory).unwrap();
    }
}
