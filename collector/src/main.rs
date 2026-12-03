// Runs a socket-activated collector lease. Device reads, authorization, and transport have separate owners.

mod devices;
mod discovery;
mod hardware;
mod hotplug;
mod identity;
mod keyboard;
mod pointing;
mod session;
mod transport;

use crate::{
    hotplug::Watch,
    keyboard::{Aggregates, Keyboards},
    session::Session,
    transport::{Delivery, Request, receive, send},
};
use futures_util::StreamExt;
use serde_json::{Value, json};
use std::{
    error::Error,
    fs::File,
    io::{self, Read},
    os::fd::FromRawFd,
    os::unix::fs::FileTypeExt,
    os::unix::net::UnixStream as StdStream,
    process::Command,
    time::Duration,
};
use tokio::{
    io::{AsyncBufReadExt, AsyncReadExt, BufReader},
    net::{UnixStream, unix::OwnedWriteHalf},
    time,
};
use zbus::Connection;

type Result<T> = std::result::Result<T, Box<dyn Error>>;
const PROTOCOL: u32 = 4;
const TIMEOUT: Duration = Duration::from_secs(2);
const BATCH_INTERVAL: Duration = Duration::from_secs(60);

fn nonce() -> io::Result<String> {
    let mut bytes = [0; 16];
    File::open("/dev/urandom")?.read_exact(&mut bytes)?;
    Ok(bytes.iter().map(|byte| format!("{byte:02x}")).collect())
}

async fn report(
    output: &mut OwnedWriteHalf,
    keyboards: &Keyboards,
    allowed: bool,
    pointing: Option<Vec<pointing::PointingDevice<'_>>>,
    connections: Option<Vec<devices::Connection>>,
    pointing_readers: std::collections::BTreeSet<&str>,
    last: &mut Value,
) -> Result<()> {
    let (state, connected) = keyboards.status();
    let next = json!({"type": "status", "state": if allowed { state } else { "suspended" }, "connected": connected, "excluded": keyboards.excluded, "pointing": pointing, "pointing_readers": pointing_readers, "connections": connections, "observed_at": chrono::Utc::now().to_rfc3339()});
    if next != *last {
        send(output, &next).await?;
        *last = next;
    }
    Ok(())
}

async fn authorize(
    uid: u32,
    pid: u32,
    hint: &str,
) -> Result<(
    Session,
    impl futures_util::Stream<Item = zbus::Result<zbus::Message>> + use<>,
)> {
    let connection = Connection::system().await?;
    let changes = Session::watch(&connection).await?;
    let session = Session::select(connection, uid, pid, hint).await?;
    Ok((session, changes))
}

async fn collect(
    mut changes: impl futures_util::Stream<Item = zbus::Result<zbus::Message>> + Unpin,
    mut session: Session,
    mut input: BufReader<tokio::net::unix::OwnedReadHalf>,
    mut output: OwnedWriteHalf,
) -> Result<()> {
    let salt = identity::host_salt()?;
    let watch = Watch::open()?;
    let mut batch_clock = time::interval_at(time::Instant::now() + BATCH_INTERVAL, BATCH_INTERVAL);
    batch_clock.set_missed_tick_behavior(time::MissedTickBehavior::Skip);
    let mut health_clock = time::interval(Duration::from_secs(15));
    health_clock.set_missed_tick_behavior(time::MissedTickBehavior::Skip);
    let mut totals = Aggregates::default();
    let mut keyboards = Keyboards::default();
    let mut delivery = Delivery::default();
    let mut pointers = pointing::Readers::default();
    let mut pointer_totals = pointing::Aggregates::default();
    let mut approved_pointers = std::collections::BTreeSet::<String>::new();
    let mut status = Value::Null;
    let mut approved = std::collections::BTreeSet::<String>::new();
    let mut authorized = false;
    let mut suspended = false;
    let mut barrier = false;
    let mut refresh = true;
    let mut command_buffer = Vec::new();

    loop {
        if refresh {
            authorized = time::timeout(TIMEOUT, session.active()).await?? && !suspended;
            let mut devices = None;
            let mut connections = None;
            if authorized {
                let inventory = discovery::interfaces().ok();
                if let Some(inventory) = inventory {
                    let detected = devices::inventory(
                        &inventory.sources,
                        &inventory.keyboards,
                        &session.seat,
                        &salt,
                        &approved,
                        &approved_pointers,
                    );
                    pointers.refresh(detected.pointers, &mut pointer_totals);
                    connections = Some(detected.connections);
                    devices = Some(inventory.pointing);
                    keyboards.refresh(
                        detected.readers,
                        &inventory.excluded,
                        &session.seat,
                        &salt,
                        &mut totals,
                    );
                } else {
                    keyboards.close(&mut totals);
                    pointers.close(&mut pointer_totals);
                }
                keyboards.observe(&mut totals);
                pointers.observe(&mut pointer_totals);
            } else {
                keyboards.close(&mut totals);
                pointers.close(&mut pointer_totals);
            }
            let pointing = devices
                .as_ref()
                .map(|interfaces| pointing::inventory(interfaces, &session.seat, &salt));
            report(
                &mut output,
                &keyboards,
                authorized,
                pointing,
                connections,
                pointers.ids(),
                &mut status,
            )
            .await?;
            refresh = false;
        }
        let mut control = (&mut input).take(32768 - command_buffer.len() as u64);
        tokio::select! { biased;
            update = changes.next() => {
                let update = update.ok_or("Session service disappeared")??;
                if session.signal(&update)? {
                    // Close before checking a changed session so unread events cannot cross a lock boundary.
                    keyboards.close(&mut totals);
                    pointers.close(&mut pointer_totals);
                    refresh = true;
                }
            }
            read = control.read_until(b'\n', &mut command_buffer) => {
                if read? == 0 { return Ok(()); }
                if command_buffer.last() != Some(&b'\n') { return Err("Invalid collector command".into()); }
                let request = serde_json::from_slice(&command_buffer)?;
                command_buffer.clear();
                match request {
                    Request::Ack { sequence } => delivery.ack(sequence),
                    Request::Configure { sources, pointer_sources } => {
                        if sources.len() > 256 || pointer_sources.len() > 256 || sources.iter().chain(&pointer_sources).any(|source| source.len() != 64 ||
                            !source.bytes().all(|byte| byte.is_ascii_hexdigit())) {
                            return Err("Invalid device approval".into());
                        }
                        // The next refresh drops removed readers before polling input again.
                        approved = sources.into_iter().collect();
                        approved_pointers = pointer_sources.into_iter().collect();
                        refresh = true;
                    }
                    Request::SetInterval { seconds } => {
                        if !(1..=3600).contains(&seconds) { return Err("Invalid interval".into()); }
                        batch_clock = time::interval_at(time::Instant::now() + Duration::from_secs(seconds), Duration::from_secs(seconds));
                        batch_clock.set_missed_tick_behavior(time::MissedTickBehavior::Skip);
                    },
                    Request::Suspend | Request::Barrier => {
                        keyboards.close(&mut totals);
                        pointers.close(&mut pointer_totals);
                        suspended = true;
                        barrier |= matches!(request, Request::Barrier);
                        refresh = true;
                    }
                    Request::Resume => { suspended = false; refresh = true; }
                    Request::Hello { .. } => return Err("Collector session already started".into()),
                }
            }
            _ = health_clock.tick() => refresh = true,
            result = watch.changed(), if authorized => { result?; refresh = true; }
            _ = batch_clock.tick() => {
                keyboards.observe(&mut totals);
                pointers.observe(&mut pointer_totals);
                if let Some(message) = delivery.stage_combined(|| (totals.take(), pointer_totals.take())) { send(&mut output, message).await?; }
            }
            index = keyboards.ready(), if authorized => {
                if !keyboards.consume(index, &mut totals) { refresh = true; }
            }
            index = pointers.ready(), if authorized => {
                if !pointers.consume(index, &mut pointer_totals) { refresh = true; }
            }
        }
        // Archive actions may pause readers, but cannot force a shorter export interval.
        if barrier && delivery.is_empty() && totals.is_empty() && pointer_totals.is_empty() {
            send(&mut output, &json!({"type": "barrier"})).await?;
            barrier = false;
        }
    }
}

async fn lease() -> Result<()> {
    // Accept=yes hands the already connected peer to the instance on standard input.
    let fd = unsafe { libc::fcntl(libc::STDIN_FILENO, libc::F_DUPFD_CLOEXEC, 3) };
    if fd < 0 {
        return Err(io::Error::last_os_error().into());
    }
    let raw = unsafe { StdStream::from_raw_fd(fd) };
    raw.set_nonblocking(true)?;
    let socket = UnixStream::from_std(raw)?;
    let peer = socket.peer_cred()?;
    let pid = peer.pid().ok_or("Unknown peer")?.try_into()?;
    let (read, mut output) = socket.into_split();
    let mut input = BufReader::new(read);
    let Some(Request::Hello {
        version,
        session: hint,
    }) = time::timeout(TIMEOUT, receive(&mut input)).await??
    else {
        return Err("Missing collector handshake".into());
    };
    if version != PROTOCOL {
        return send(
            &mut output,
            &json!({"type":"status","state":"incompatible"}),
        )
        .await;
    }
    let Ok(Ok((session, changes))) =
        time::timeout(TIMEOUT, authorize(peer.uid(), pid, &hint)).await
    else {
        return send(
            &mut output,
            &json!({"type":"status","state":"session_unavailable"}),
        )
        .await;
    };
    send(
        &mut output,
        &json!({"type": "hello", "version": PROTOCOL, "session": nonce()?, "pointing_metrics": true}),
    )
    .await?;
    collect(changes, session, input, output).await
}

fn acl(grant: bool) -> Result<()> {
    if unsafe { libc::geteuid() } != 0 {
        return Err("Device ACL management needs an administrator".into());
    }
    let discovered = discovery::interfaces()?;
    let candidates = discovered
        .keyboards
        .into_iter()
        .chain(discovered.pointing)
        .collect::<Vec<_>>();
    for item in std::fs::read_dir("/dev/input")?.filter_map(std::result::Result::ok) {
        let node = item.path();
        let filename = item.file_name();
        if !filename.to_str().is_some_and(|name| {
            name.strip_prefix("event")
                .is_some_and(|n| n.parse::<u32>().is_ok())
        }) {
            continue;
        }
        if !item.file_type()?.is_char_device() {
            continue;
        }
        let eligible = grant && candidates.iter().any(|device| device.node == node);
        let current = Command::new("/usr/bin/getfacl")
            .args(["-cp", "--"])
            .arg(&node)
            .output()?;
        if !current.status.success() {
            if !node.exists() {
                continue;
            }
            return Err("Could not read device access rules".into());
        }
        let entries = String::from_utf8_lossy(&current.stdout);
        let existing = entries
            .lines()
            .find_map(|line| line.strip_prefix("user:digital-activity-collector:"));
        if (!eligible && existing.is_none()) || (eligible && existing == Some("r--")) {
            continue;
        }
        let options = if eligible {
            &["-m", "u:digital-activity-collector:r--"][..]
        } else {
            &["-n", "-x", "u:digital-activity-collector"][..]
        };
        if !Command::new("/usr/bin/setfacl")
            .args(options)
            .arg("--")
            .arg(node)
            .status()?
            .success()
        {
            return Err("Could not apply device access rules".into());
        }
    }
    Ok(())
}

#[tokio::main(flavor = "current_thread")]
async fn main() {
    let result = match std::env::args().nth(1).as_deref() {
        Some("serve") => lease().await,
        Some("grant") => acl(true),
        Some("revoke") => acl(false),
        _ => Err("Expected serve, grant or revoke".into()),
    };
    if result.is_err() {
        // Diagnostics deliberately exclude key data, raw device identifiers, and peer-supplied strings.
        eprintln!("Digital Activity collector closed with an error");
        std::process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::SystemTime;

    #[test]
    fn replays_immutable_batches_until_matching_acknowledgment() {
        let mut delivery = Delivery::default();
        let mut counts = Aggregates::default();
        let now = SystemTime::now();
        assert!(counts.observe(
            "first",
            "Keyboard",
            now,
            Some(keyboard::KeyActivity::Press(30))
        ));
        let first = delivery.stage(|| counts.take()).unwrap().clone();
        assert!(counts.observe(
            "first",
            "Keyboard",
            now,
            Some(keyboard::KeyActivity::Press(30))
        ));
        delivery.ack(0);
        assert_eq!(delivery.stage(|| counts.take()), Some(&first));
        delivery.ack(1);
        assert_eq!(delivery.stage(|| counts.take()).unwrap()["sequence"], 2);
        delivery.ack(2);
        assert!(delivery.stage(|| counts.take()).is_none());
    }
}
