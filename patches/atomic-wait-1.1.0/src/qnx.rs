use core::sync::atomic::{AtomicU32, Ordering};

/// QNX 8 has no futex. `atomic-wait` is used by `spindle` (faer's worker
/// pool) to park idle workers. This spin fallback is a demo shortcut: it can
/// burn CPU while workers are idle. `shortcut: spin instead of a blocking
/// wait; upgrade when faer worker parking dominates idle CPU or jitter.`
#[inline]
pub fn wait(a: &AtomicU32, expected: u32) {
    while a.load(Ordering::Acquire) == expected {
        core::hint::spin_loop();
    }
}

#[inline]
pub fn wake_one(_ptr: *const AtomicU32) {}

#[inline]
pub fn wake_all(_ptr: *const AtomicU32) {}
