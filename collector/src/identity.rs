// Derives stable opaque device IDs using the collector host key and discovery fingerprints.

use hmac::{Hmac, Mac};
use sha2::Sha256;
use std::{fs::File, io};

pub fn device_id(salt: &[u8], fingerprint: &str) -> String {
    let mut hash = Hmac::<Sha256>::new_from_slice(salt).expect("valid HMAC key");
    hash.update(fingerprint.as_bytes());
    hash.finalize()
        .into_bytes()
        .iter()
        .map(|byte| format!("{byte:02x}"))
        .collect()
}

pub fn host_salt() -> io::Result<Vec<u8>> {
    use std::io::Read;
    let mut salt = Vec::new();
    File::open("/var/lib/digital-activity-collector/identity-key")?
        .take(33)
        .read_to_end(&mut salt)?;
    if salt.len() != 32 {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "Invalid identity key",
        ));
    }
    Ok(salt)
}
