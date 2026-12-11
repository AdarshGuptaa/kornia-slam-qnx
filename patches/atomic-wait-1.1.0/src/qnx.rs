use core::sync::atomic::{AtomicU32, Ordering};

/// QNX 8 has no futex. `atomic-wait` is used only for the short critical
/// section around random-state reseeding, so a bounded spin is acceptable
/// here. `shortcut: spin instead of a QNX SyncWait object; replace if this
/// ever guards a long critical section.`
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
