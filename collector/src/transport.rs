// Frames collector control messages and retains immutable aggregate batches until acknowledgment.

use crate::{Result, TIMEOUT};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tokio::{
    io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader},
    net::unix::OwnedWriteHalf,
    time,
};

#[derive(Deserialize)]
#[serde(tag = "type", rename_all = "snake_case", deny_unknown_fields)]
pub enum Request {
    Hello {
        version: u32,
        session: String,
    },
    Ack {
        sequence: u64,
    },
    Configure {
        sources: Vec<String>,
        #[serde(default)]
        pointer_sources: Vec<String>,
    },
    SetInterval {
        seconds: u64,
    },
    Suspend,
    Resume,
    Barrier,
}

#[derive(Default)]
pub struct Delivery {
    sequence: u64,
    pending: Option<Value>,
}

impl Delivery {
    #[cfg(test)]
    pub fn stage<T: Serialize>(&mut self, take: impl FnOnce() -> Vec<T>) -> Option<&Value> {
        self.stage_combined(|| (take(), Vec::<()>::new()))
    }

    pub fn stage_combined<T: Serialize, P: Serialize>(
        &mut self,
        take: impl FnOnce() -> (Vec<T>, Vec<P>),
    ) -> Option<&Value> {
        if self.pending.is_none() {
            let (devices, pointing) = take();
            if !devices.is_empty() || !pointing.is_empty() {
                self.sequence += 1;
                self.pending = Some(
                    json!({"type": "batch", "sequence": self.sequence, "devices": devices, "pointing": pointing}),
                );
            }
        }
        self.pending.as_ref()
    }

    pub fn is_empty(&self) -> bool {
        self.pending.is_none()
    }

    pub fn ack(&mut self, sequence: u64) {
        if sequence == self.sequence {
            self.pending = None;
        }
    }
}

pub async fn send(output: &mut OwnedWriteHalf, message: &Value) -> Result<()> {
    let mut bytes = serde_json::to_vec(message)?;
    bytes.push(b'\n');
    time::timeout(TIMEOUT, output.write_all(&bytes)).await??;
    Ok(())
}

pub async fn receive(
    input: &mut BufReader<tokio::net::unix::OwnedReadHalf>,
) -> Result<Option<Request>> {
    let mut bytes = Vec::new();
    if input.take(4096).read_until(b'\n', &mut bytes).await? == 0 {
        return Ok(None);
    }
    if bytes.last() != Some(&b'\n') {
        return Err("Invalid collector message".into());
    }
    Ok(Some(serde_json::from_slice(&bytes)?))
}
