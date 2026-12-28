//! JNI interface used by the Android app (`Native` in
//! android/app/src/main/kotlin/au/com/sharpblue/futz/core/Engine.kt): the two
//! calls of `ffi.rs`, with Java strings. Built only with the `jni` feature.

use crate::api::Core;
use crate::ffi::answer;
use jni::objects::{JClass, JString};
use jni::sys::{jlong, jstring};
use jni::JNIEnv;
use std::panic::catch_unwind;

fn text(env: &mut JNIEnv, s: &JString) -> String {
    env.get_string(s).map(Into::into).unwrap_or_default()
}

/// Opens the engine on a folder. Throws (and returns 0) if it can't. The
/// engine lives for the rest of the process.
#[no_mangle]
pub extern "system" fn Java_au_com_sharpblue_futz_core_Native_open(mut env: JNIEnv, _: JClass, data_dir: JString) -> jlong {
    let dir = text(&mut env, &data_dir);
    let why = match catch_unwind(|| Core::open(dir)) {
        Ok(Ok(core)) => return Box::into_raw(Box::new(core)) as jlong,
        Ok(Err(e)) => e.message,
        Err(_) => "the engine crashed while opening".into(),
    };
    let _ = env.throw_new("java/lang/IllegalStateException", why);
    0
}

/// Calls `method` with JSON `args`, as `fz_call` does. Safe from any thread.
///
/// # Safety
/// `core` must come from `open`.
#[no_mangle]
pub unsafe extern "system" fn Java_au_com_sharpblue_futz_core_Native_call(
    mut env: JNIEnv,
    _: JClass,
    core: jlong,
    method: JString,
    args: JString,
) -> jstring {
    let (method, args) = (text(&mut env, &method), text(&mut env, &args));
    let out = answer((core as *const Core).as_ref(), &method, &args);
    env.new_string(out).map_or(std::ptr::null_mut(), |s| s.into_raw())
}
