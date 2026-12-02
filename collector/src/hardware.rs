// Supplies port-independent USB/Bluetooth fingerprints from Linux input and hardware-parent metadata.

use std::{fs, path::Path};

#[derive(Clone, Debug, Default, Eq, PartialEq)]
pub enum Hardware {
    Usb(String),
    Bluetooth(String),
    #[default]
    Unknown,
}

impl Hardware {
    pub fn fingerprint(&self) -> Option<&str> {
        match self {
            Self::Usb(value) | Self::Bluetooth(value) => Some(value),
            Self::Unknown => None,
        }
    }

    pub fn transport(&self) -> &'static str {
        match self {
            Self::Usb(_) => "usb",
            Self::Bluetooth(_) => "bluetooth",
            Self::Unknown => "unknown",
        }
    }
}

fn model(bus: &str, vendor: &str, product: &str) -> Option<String> {
    let parse = |value: &str| {
        (value.len() == 4)
            .then(|| u16::from_str_radix(value, 16).ok())
            .flatten()
    };
    let vendor = parse(vendor).filter(|id| !matches!(*id, 0 | u16::MAX))?;
    let product = parse(product).filter(|id| bus == "0003" || !matches!(*id, 0 | u16::MAX))?;
    Some(format!("{bus}:{vendor:04x}:{product:04x}"))
}

pub fn bluetooth_address(value: &str) -> bool {
    value.len() == 17
        && value
            .split(':')
            .all(|part| part.len() == 2 && part.bytes().all(|byte| byte.is_ascii_hexdigit()))
        && !value.eq_ignore_ascii_case("ff:ff:ff:ff:ff:ff")
        && value != "00:00:00:00:00:00"
}

fn bluetooth_model(vendor: &str, product: &str, address: &str) -> Option<String> {
    model("0005", vendor, product).or_else(|| {
        bluetooth_address(address).then(|| format!("0005:address:{}", address.to_ascii_lowercase()))
    })
}

pub fn from_input(input: &Path, usb_parent: Option<&Path>, address: &str) -> Hardware {
    let read =
        |directory: &Path, file: &str| fs::read_to_string(directory.join(file)).unwrap_or_default();
    if read(input, "id/bustype").trim() == "0005" {
        let vendor = read(input, "id/vendor");
        let product = read(input, "id/product");
        return bluetooth_model(vendor.trim(), product.trim(), address)
            .map_or(Hardware::Unknown, Hardware::Bluetooth);
    }
    if let Some(parent) = usb_parent {
        let vendor = read(parent, "idVendor");
        let product = read(parent, "idProduct");
        return model("0003", vendor.trim(), product.trim())
            .map_or(Hardware::Unknown, Hardware::Usb);
    }
    Hardware::Unknown
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bus_is_part_of_the_model_and_invalid_bluetooth_ids_use_a_normalized_address() {
        assert_ne!(
            model("0003", "046D", "B123"),
            bluetooth_model("046d", "b123", "")
        );
        assert_eq!(
            bluetooth_model("046d", "b123", "01:23:45:67:89:AB"),
            Some("0005:046d:b123".into())
        );
        assert_eq!(
            bluetooth_model("ffff", "0000", "01:23:45:67:89:AB"),
            Some("0005:address:01:23:45:67:89:ab".into())
        );
        assert_eq!(bluetooth_model("0000", "0000", "00:00:00:00:00:00"), None);
    }
}
