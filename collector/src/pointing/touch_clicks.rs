// Reads logical touchpad buttons from libinput for one already approved evdev node.

use super::{frames::is_button, readers::open_input_node};
use std::{
    ffi::{CStr, CString, c_char, c_int, c_uint, c_void},
    io,
    os::{
        fd::{AsRawFd, IntoRawFd, RawFd},
        unix::ffi::OsStrExt,
    },
    path::{Path, PathBuf},
    ptr::NonNull,
    time::{Duration, SystemTime},
};

const POINTER_BUTTON: c_int = 402;
const BUTTON_PRESSED: c_int = 1;
const TAP_ENABLED: c_int = 1;
const TAP_MAP_LEFT_RIGHT_MIDDLE: c_int = 0;
const SUCCESS: c_int = 0;

#[repr(C)]
struct Interface {
    open: extern "C" fn(*const c_char, c_int, *mut c_void) -> c_int,
    close: extern "C" fn(c_int, *mut c_void),
}

#[link(name = "input")]
unsafe extern "C" {
    fn libinput_path_create_context(interface: *const Interface, data: *mut c_void) -> *mut c_void;
    fn libinput_path_add_device(context: *mut c_void, path: *const c_char) -> *mut c_void;
    fn libinput_device_config_tap_set_enabled(device: *mut c_void, enabled: c_int) -> c_int;
    fn libinput_device_config_tap_set_button_map(device: *mut c_void, map: c_int) -> c_int;
    fn libinput_get_fd(context: *mut c_void) -> c_int;
    fn libinput_dispatch(context: *mut c_void) -> c_int;
    fn libinput_get_event(context: *mut c_void) -> *mut c_void;
    fn libinput_event_get_type(event: *mut c_void) -> c_int;
    fn libinput_event_get_pointer_event(event: *mut c_void) -> *mut c_void;
    fn libinput_event_pointer_get_button(event: *mut c_void) -> c_uint;
    fn libinput_event_pointer_get_button_state(event: *mut c_void) -> c_int;
    fn libinput_event_pointer_get_time_usec(event: *mut c_void) -> u64;
    fn libinput_event_destroy(event: *mut c_void);
    fn libinput_unref(context: *mut c_void) -> *mut c_void;
}

struct Source {
    node: PathBuf,
    dev: u64,
}

extern "C" fn open(path: *const c_char, _: c_int, data: *mut c_void) -> c_int {
    // libinput borrows the stable Source until the context is released.
    let source = unsafe { &*data.cast::<Source>() };
    if unsafe { CStr::from_ptr(path) }.to_bytes() != source.node.as_os_str().as_bytes() {
        return -libc::EACCES;
    }
    match open_input_node(&source.node, source.dev) {
        Ok(file) => file.into_raw_fd(),
        Err(error) => -error.raw_os_error().unwrap_or(libc::EACCES),
    }
}

extern "C" fn close(fd: c_int, _: *mut c_void) {
    unsafe { libc::close(fd) };
}

static INTERFACE: Interface = Interface { open, close };

pub(super) struct Clicks {
    context: NonNull<c_void>,
    _source: Box<Source>,
}

impl Clicks {
    pub(super) fn open(node: &Path, dev: u64) -> io::Result<Self> {
        let mut source = Box::new(Source {
            node: node.to_owned(),
            dev,
        });
        let path = CString::new(node.as_os_str().as_bytes())?;
        let context = unsafe {
            libinput_path_create_context(&INTERFACE, (&mut *source as *mut Source).cast())
        };
        let context = NonNull::new(context)
            .ok_or_else(|| io::Error::other("Could not initialize touchpad click reader"))?;
        let clicks = Self {
            context,
            _source: source,
        };
        let device = unsafe { libinput_path_add_device(clicks.context.as_ptr(), path.as_ptr()) };
        if device.is_null()
            || unsafe { libinput_device_config_tap_set_enabled(device, TAP_ENABLED) } != SUCCESS
        {
            return Err(io::Error::other("Touchpad tap-to-click is unavailable"));
        }
        unsafe { libinput_device_config_tap_set_button_map(device, TAP_MAP_LEFT_RIGHT_MIDDLE) };
        Ok(clicks)
    }

    pub(super) fn drain(&self, mut pressed: impl FnMut(u16, SystemTime)) -> io::Result<()> {
        let result = unsafe { libinput_dispatch(self.context.as_ptr()) };
        if result < 0 {
            return Err(io::Error::from_raw_os_error(-result));
        }
        let mut dispatched = false;
        while let Some(event) = NonNull::new(unsafe { libinput_get_event(self.context.as_ptr()) }) {
            let event = event.as_ptr();
            dispatched = true;
            if unsafe { libinput_event_get_type(event) } == POINTER_BUTTON {
                let pointer = unsafe { libinput_event_get_pointer_event(event) };
                let code = unsafe { libinput_event_pointer_get_button(pointer) };
                let state = unsafe { libinput_event_pointer_get_button_state(pointer) };
                if let Some(code) = pressed_code(code, state) {
                    let stamp = unsafe { libinput_event_pointer_get_time_usec(pointer) };
                    pressed(code, event_time(stamp));
                }
            }
            unsafe { libinput_event_destroy(event) };
        }
        if dispatched {
            Ok(())
        } else {
            Err(io::ErrorKind::WouldBlock.into())
        }
    }
}

impl AsRawFd for Clicks {
    fn as_raw_fd(&self) -> RawFd {
        unsafe { libinput_get_fd(self.context.as_ptr()) }
    }
}

impl Drop for Clicks {
    fn drop(&mut self) {
        unsafe { libinput_unref(self.context.as_ptr()) };
    }
}

fn pressed_code(code: u32, state: c_int) -> Option<u16> {
    let code = u16::try_from(code).ok()?;
    (state == BUTTON_PRESSED && is_button(code)).then_some(code)
}

fn event_time(stamp: u64) -> SystemTime {
    let now = SystemTime::now();
    let mut clock = libc::timespec {
        tv_sec: 0,
        tv_nsec: 0,
    };
    if unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut clock) } != 0 {
        return now;
    }
    let monotonic = clock.tv_sec as u64 * 1_000_000 + clock.tv_nsec as u64 / 1000;
    now.checked_sub(Duration::from_micros(monotonic.saturating_sub(stamp)))
        .unwrap_or(now)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_logical_left_and_right_presses_and_ignores_releases() {
        for code in [0x110, 0x111] {
            assert_eq!(pressed_code(code, BUTTON_PRESSED), Some(code as u16));
            assert_eq!(pressed_code(code, 0), None);
        }
        assert_eq!(pressed_code(30, BUTTON_PRESSED), None);
    }
}
