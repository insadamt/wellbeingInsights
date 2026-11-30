// Authorizes the Unix peer with logind and watches lock, seat, sleep, and service changes.

use futures_util::{Stream, stream};
use std::collections::HashMap;
use zbus::{
    Connection, MatchRule, Message, MessageStream,
    message::Type,
    zvariant::{OwnedObjectPath, OwnedValue},
};

const SERVICE: &str = "org.freedesktop.login1";
const MANAGER_PATH: &str = "/org/freedesktop/login1";
const MANAGER: &str = "org.freedesktop.login1.Manager";
const SESSION: &str = "org.freedesktop.login1.Session";
const PROPERTIES: &str = "org.freedesktop.DBus.Properties";

type LoginSessions = Vec<(String, u32, String, String, OwnedObjectPath)>;

pub struct Session {
    connection: Connection,
    path: OwnedObjectPath,
    pub seat: String,
    locked_signal: bool,
    sleeping_signal: bool,
    saw_locked_hint: bool,
}

async fn property(
    connection: &Connection,
    path: &str,
    interface: &str,
    member: &str,
) -> zbus::Result<OwnedValue> {
    connection
        .call_method(
            Some(SERVICE),
            path,
            Some(PROPERTIES),
            "Get",
            &(interface, member),
        )
        .await?
        .body()
        .deserialize()
}

impl Session {
    pub async fn select(
        connection: Connection,
        uid: u32,
        pid: u32,
        hint: &str,
    ) -> zbus::Result<Self> {
        let sessions: LoginSessions = connection
            .call_method(
                Some(SERVICE),
                MANAGER_PATH,
                Some(MANAGER),
                "ListSessions",
                &(),
            )
            .await?
            .body()
            .deserialize()?;
        let peer_path: Option<OwnedObjectPath> = match connection
            .call_method(
                Some(SERVICE),
                MANAGER_PATH,
                Some(MANAGER),
                "GetSessionByPID",
                &(pid,),
            )
            .await
        {
            Ok(reply) => Some(reply.body().deserialize()?),
            Err(zbus::Error::MethodError(name, _, _))
                if name.as_str() == "org.freedesktop.login1.NoSessionForPID" =>
            {
                None
            }
            Err(error) => return Err(error),
        };
        let denied = || zbus::Error::Failure("No authorized graphical session".into());
        let mut authorized = Vec::new();
        for (id, user, _, seat, path) in sessions {
            if user != uid
                || seat.is_empty()
                || (!hint.is_empty() && id != hint)
                || peer_path.as_ref().is_some_and(|peer| peer != &path)
            {
                continue;
            }
            let kind =
                String::try_from(property(&connection, path.as_str(), SESSION, "Type").await?)?;
            let remote =
                bool::try_from(property(&connection, path.as_str(), SESSION, "Remote").await?)?;
            if !matches!(kind.as_str(), "wayland" | "x11") || remote {
                continue;
            }
            if hint.is_empty()
                && peer_path.is_none()
                && !bool::try_from(property(&connection, path.as_str(), SESSION, "Active").await?)?
            {
                continue;
            }
            authorized.push((path, seat));
        }
        if authorized.len() != 1 {
            return Err(denied());
        }
        let (path, seat) = authorized.pop().ok_or_else(denied)?;
        Ok(Self {
            connection,
            path,
            seat,
            locked_signal: false,
            sleeping_signal: false,
            saw_locked_hint: false,
        })
    }

    pub async fn watch(
        connection: &Connection,
    ) -> zbus::Result<impl Stream<Item = zbus::Result<Message>> + use<>> {
        let signal_rule = MatchRule::builder()
            .msg_type(Type::Signal)
            .sender(SERVICE)?
            .build();
        let owner_rule = MatchRule::builder()
            .msg_type(Type::Signal)
            .sender("org.freedesktop.DBus")?
            .interface("org.freedesktop.DBus")?
            .member("NameOwnerChanged")?
            .arg(0, SERVICE)?
            .build();
        let signals = MessageStream::for_match_rule(signal_rule, connection, Some(128)).await?;
        let owner = MessageStream::for_match_rule(owner_rule, connection, Some(4)).await?;
        Ok(stream::select(signals, owner))
    }

    pub fn signal(&mut self, message: &Message) -> zbus::Result<bool> {
        let header = message.header();
        let member = header
            .member()
            .map(|value| value.as_str())
            .unwrap_or_default();
        let path = header
            .path()
            .map(|value| value.as_str())
            .unwrap_or_default();
        match (path, member) {
            ("/org/freedesktop/DBus", "NameOwnerChanged") => {
                Err(zbus::Error::Failure("Session service changed".into()))
            }
            (MANAGER_PATH, "PrepareForSleep") => {
                (self.sleeping_signal,) = message.body().deserialize()?;
                Ok(true)
            }
            (MANAGER_PATH, "SessionRemoved") => {
                let (_, removed): (String, OwnedObjectPath) = message.body().deserialize()?;
                if removed == self.path {
                    Err(zbus::Error::Failure("Session ended".into()))
                } else {
                    Ok(false)
                }
            }
            (session_path, "Lock" | "Unlock") if session_path == self.path.as_str() => {
                self.locked_signal = member == "Lock";
                Ok(true)
            }
            (session_path, "PropertiesChanged") if session_path == self.path.as_str() => {
                let (interface, changed, invalidated): (
                    String,
                    HashMap<String, OwnedValue>,
                    Vec<String>,
                ) = message.body().deserialize()?;
                let affects_access = ["LockedHint", "Active", "Seat", "State"];
                Ok(interface == SESSION
                    && affects_access.iter().any(|name| {
                        changed.contains_key(*name) || invalidated.iter().any(|key| key == name)
                    }))
            }
            _ => Ok(false),
        }
    }

    pub async fn active(&mut self) -> zbus::Result<bool> {
        let active = bool::try_from(
            property(&self.connection, self.path.as_str(), SESSION, "Active").await?,
        )?;
        let locked = bool::try_from(
            property(&self.connection, self.path.as_str(), SESSION, "LockedHint").await?,
        )?;
        let sleeping = bool::try_from(
            property(&self.connection, MANAGER_PATH, MANAGER, "PreparingForSleep").await?,
        )?;
        if self.saw_locked_hint && !locked {
            self.locked_signal = false;
        }
        self.saw_locked_hint = locked;
        Ok(may_collect(
            active,
            locked || self.locked_signal,
            sleeping || self.sleeping_signal,
        ))
    }
}

fn may_collect(active: bool, locked: bool, sleeping: bool) -> bool {
    active && !locked && !sleeping
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn inactive_locked_and_sleeping_each_block_collection() {
        for active in [true, false] {
            for locked in [true, false] {
                for sleeping in [true, false] {
                    assert_eq!(
                        may_collect(active, locked, sleeping),
                        (active, locked, sleeping) == (true, false, false)
                    );
                }
            }
        }
    }
}
