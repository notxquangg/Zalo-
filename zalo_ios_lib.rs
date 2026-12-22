//! C ABI over `zalo_server::embedded::EmbeddedCore` for the iOS app.
//! This is the iOS counterpart of the `zalo-android` JNI bridge: the Zalo core runs inside the
//! app, so there is no server to host. Header: `zalo_core.h`.

use std::ffi::{c_char, c_void, CStr, CString};
use std::sync::Arc;
use std::time::Duration;

use zalo_server::embedded::{Bytes, EmbeddedConfig, EmbeddedCore, EventPoll};

type ResponseCb = extern "C" fn(ctx: *mut c_void, status: i32, body: *const u8, len: usize);
type EventCb = extern "C" fn(ctx: *mut c_void, json: *const c_char);

struct Handle {
    rt: tokio::runtime::Runtime,
    core: Arc<EmbeddedCore>,
}

/// A caller-owned pointer handed back to the callbacks untouched.
struct Ctx(*mut c_void);
unsafe impl Send for Ctx {}
impl Ctx {
    fn get(&self) -> *mut c_void {
        self.0
    }
}

fn text(p: *const c_char) -> String {
    if p.is_null() {
        String::new()
    } else {
        unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned()
    }
}

/// Starts the core (resuming a saved Zalo session in `data_dir`). `read_receipts` false reads without sending "seen".
/// Returns an opaque handle.
#[no_mangle]
pub extern "C" fn zc_start(data_dir: *const c_char, read_receipts: bool) -> *mut c_void {
    let dir = text(data_dir);
    let rt = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(2)
        .enable_all()
        .build()
        .expect("tokio runtime");
    let core = rt.block_on(async {
        Arc::new(EmbeddedCore::start(EmbeddedConfig {
            data_dir: dir.into(),
            read_receipts,
        }))
    });
    Box::into_raw(Box::new(Handle { rt, core })) as *mut c_void
}

/// Runs one `/api/...` request in-process. `cb` is called once, from a background thread,
/// with the HTTP status and the response body (valid only during the call).
#[no_mangle]
pub extern "C" fn zc_request(
    handle: *mut c_void,
    method: *const c_char,
    path_and_query: *const c_char,
    content_type: *const c_char,
    body: *const u8,
    len: usize,
    cb: ResponseCb,
    ctx: *mut c_void,
) {
    let h = unsafe { &*(handle as *mut Handle) };
    let (method, path, ctype) = (text(method), text(path_and_query), text(content_type));
    let data = if body.is_null() || len == 0 {
        Bytes::new()
    } else {
        Bytes::copy_from_slice(unsafe { std::slice::from_raw_parts(body, len) })
    };
    let core = h.core.clone();
    let ctx = Ctx(ctx);
    h.rt.spawn(async move {
        match core.request(&method, &path, Some(&ctype), data).await {
            Ok(r) => cb(ctx.get(), r.status as i32, r.body.as_ptr(), r.body.len()),
            Err(e) => {
                let b = serde_json::json!({ "error": e }).to_string();
                cb(ctx.get(), 400, b.as_ptr(), b.len());
            }
        }
    });
}

/// Streams the same JSON events `/ws` would send (first a `status` event) to `cb`.
#[no_mangle]
pub extern "C" fn zc_subscribe(handle: *mut c_void, cb: EventCb, ctx: *mut c_void) {
    let h = unsafe { &*(handle as *mut Handle) };
    let events = h.core.events();
    let ctx = Ctx(ctx);
    h.rt.spawn(async move {
        loop {
            match events.next(Duration::from_secs(30)).await {
                EventPoll::Event(t) => {
                    if let Ok(c) = CString::new(t) {
                        cb(ctx.get(), c.as_ptr());
                    }
                }
                EventPoll::Timeout => {}
                EventPoll::Closed => break,
            }
        }
    });
}

/// Stops the session and frees the handle.
#[no_mangle]
pub extern "C" fn zc_shutdown(handle: *mut c_void) {
    if handle.is_null() {
        return;
    }
    let h = unsafe { Box::from_raw(handle as *mut Handle) };
    h.core.shutdown();
    h.rt.shutdown_background();
}
