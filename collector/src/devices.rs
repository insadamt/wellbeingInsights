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

fn is_compatibility_mouse(item: &Interface, siblings: &[&Interface]) -> bool {
    // Some touchpads mirror motion on a mouse endpoint under the same HID owner.
    pointing_kind(item) == Some(Kind::Mouse)
        && siblings.iter().any(|sibling| {
            sibling.owner == item.owner && pointing_kind(sibling) == Some(Kind::Touchpad)
        })
}

fn suggested_kind(siblings: &[&Interface]) -> Option<Kind> {
    let pointer = siblings.iter().filter_map(|item| pointing_kind(item)).max();
    let mut typing = siblings
        .iter()
        .filter(|item| item.typing_keyboard)
        .peekable();
    if typing.peek().is_some() {
        // A mouse can advertise a full key map. Matching mouse-branded endpoint names
        // distinguish that case from a keyboard with an auxiliary pointer.
        let mouse = pointer == Some(Kind::Mouse)
            && typing.all(|keyboard| {
                let name = keyboard.name.to_ascii_lowercase();
                name.strip_suffix(" keyboard").is_some_and(|model| {
                    model.contains("mouse")
                        && siblings.iter().any(|item| {
                            pointing_kind(item) == Some(Kind::Mouse)
                                && item.name.eq_ignore_ascii_case(&format!("{model} mouse"))
                        })
                })
            });
        return Some(if mouse { Kind::Mouse } else { Kind::Keyboard });
    }
    pointer.or_else(|| {
        siblings
            .iter()
            .any(|item| item.anchor)
            .then_some(Kind::Keyboard)
    })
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
                        (pointing_kind(item) == Some(kind)
                            && !is_compatibility_mouse(item, &siblings))
                        .then_some(*item)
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
        let Some(kind) = suggested_kind(&siblings) else {
            continue;
        };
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
        // The suggested type controls the default report. Approval covers each eligible input.
        for pointer_kind in [Kind::Mouse, Kind::Touchpad] {
            add_pointers(
                &mut result,
                connection,
                &siblings,
                pointer_kind,
                salt,
                approved_pointers,
            );
        }
        if kind == Kind::Keyboard {
            connection.previous = previous_keys;
            connection.pointing_previous = previous_pointers;
        } else {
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
    let mut owners = BTreeSet::new();
    for interface in interfaces
        .iter()
        .filter(|item| pointing_kind(item) == Some(kind))
    {
        if !is_compatibility_mouse(interface, interfaces) && owners.insert(&interface.owner) {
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
mod tests;
