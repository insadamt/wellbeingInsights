// Verifies device discovery, reader approval, and stable source IDs.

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
fn composite_bluetooth_keyboard_keeps_saved_id_and_uses_both_approved_readers() {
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
    let pointer_sources = &detected.connections[0].pointing_sources;
    assert_eq!(pointer_sources.len(), 1);
    assert!(detected.pointers.is_empty());
    let active = inventory(
        &inputs,
        std::slice::from_ref(&keyboard),
        "seat0",
        b"key",
        &detected.connections[0].sources,
        pointer_sources,
    );
    assert_eq!(active.readers.len(), 1);
    assert_eq!(active.readers[0].node, keyboard.node);
    assert_eq!(active.pointers.len(), 1);
    assert_eq!(active.pointers[0].0.node, inputs[0].node);
}

#[test]
fn suggests_mouse_for_r1_style_hid_even_with_a_full_typing_endpoint() {
    let keyboard = Interface {
        typing_keyboard: true,
        name: "R1mouse2 Keyboard".into(),
        ..input(
            "radio",
            "event18",
            Hardware::Bluetooth("0005:045e:0040".into()),
        )
    };
    let mouse = Interface {
        node: "event19".into(),
        anchor: false,
        typing_keyboard: false,
        keys: false,
        pointer: true,
        pointing_kind: Some(PointingKind::Mouse),
        name: "R1mouse2 Mouse".into(),
        ..keyboard.clone()
    };
    let expected_id = device_id(b"key", "hardware:0005:045e:0040");
    let detected = inventory(
        &[keyboard.clone(), mouse],
        std::slice::from_ref(&keyboard),
        "seat0",
        b"key",
        &BTreeSet::new(),
        &BTreeSet::new(),
    );
    let connection = &detected.connections[0];
    assert_eq!(connection.id, expected_id);
    assert_eq!(connection.kind, Kind::Mouse);
    assert_eq!(connection.name, "R1mouse2 Mouse");
    assert_eq!(connection.pointing_sources.len(), 1);
    let alternate = connection.alternate_keyboard.as_ref().unwrap();
    assert_eq!(alternate.sources, BTreeSet::from([expected_id]));
}

#[test]
fn tracks_independent_pointing_interfaces_without_mirroring_touchpad_motion() {
    let mouse = Interface {
        anchor: false,
        keys: false,
        pointer: true,
        pointing_kind: Some(PointingKind::Mouse),
        ..input("receiver", "event1", Hardware::Usb("0003:046d:b123".into()))
    };
    let touchpad = Interface {
        node: "event2".into(),
        owner: mouse.parent.join("touchpad"),
        pointer: false,
        pointing_kind: Some(PointingKind::Touchpad),
        ..mouse.clone()
    };
    let compatibility_mouse = Interface {
        node: "event3".into(),
        owner: touchpad.owner.clone(),
        ..mouse.clone()
    };
    let inputs = [compatibility_mouse, touchpad.clone(), mouse.clone()];
    let discovered = inventory(
        &inputs,
        &[],
        "seat0",
        b"key",
        &BTreeSet::new(),
        &BTreeSet::new(),
    );
    let sources = &discovered.connections[0].pointing_sources;
    assert_eq!(sources.len(), 2);
    let active = inventory(&inputs, &[], "seat0", b"key", &BTreeSet::new(), sources);
    assert_eq!(active.pointers.len(), 2);
    assert_eq!(active.pointers[0].0.node, mouse.node);
    assert_eq!(active.pointers[1].0.node, touchpad.node);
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
