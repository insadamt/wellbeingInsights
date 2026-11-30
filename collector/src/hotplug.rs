// Signals device-node and udev-property changes without polling the keyboard inventory.

use std::{
    ffi::CString,
    io,
    os::fd::{AsRawFd, FromRawFd, OwnedFd},
};
use tokio::io::unix::AsyncFd;

pub struct Watch(AsyncFd<OwnedFd>);

impl Watch {
    pub fn open() -> io::Result<Self> {
        let fd = unsafe { libc::inotify_init1(libc::IN_NONBLOCK | libc::IN_CLOEXEC) };
        if fd < 0 {
            return Err(io::Error::last_os_error());
        }
        let owned = unsafe { OwnedFd::from_raw_fd(fd) };
        for path in ["/dev/input", "/run/udev/data"] {
            let path = CString::new(path).expect("static path");
            unsafe {
                libc::inotify_add_watch(
                    fd,
                    path.as_ptr(),
                    libc::IN_CREATE
                        | libc::IN_DELETE
                        | libc::IN_MOVED_TO
                        | libc::IN_MOVED_FROM
                        | libc::IN_ATTRIB
                        | libc::IN_CLOSE_WRITE,
                )
            };
        }
        Ok(Self(AsyncFd::new(owned)?))
    }

    pub async fn changed(&self) -> io::Result<()> {
        loop {
            let mut ready = self.0.readable().await?;
            let mut bytes = [0u8; 4096];
            if let Ok(result) = ready.try_io(|fd| {
                let size = unsafe {
                    libc::read(
                        fd.get_ref().as_raw_fd(),
                        bytes.as_mut_ptr().cast(),
                        bytes.len(),
                    )
                };
                if size < 0 {
                    Err(io::Error::last_os_error())
                } else {
                    Ok(())
                }
            }) {
                return result;
            }
        }
    }
}
