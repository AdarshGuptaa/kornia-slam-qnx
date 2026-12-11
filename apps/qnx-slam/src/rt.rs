//! POSIX real-time scheduling hook.
//!
//! QNX and Linux both implement `SCHED_FIFO`. The point of the port is not to
//! make the estimator faster; it is to run the estimator at a fixed cadence
//! with a bounded priority, then measure whether the deadline is met.

/// Ask the OS to run this process under `SCHED_FIFO` at `priority`.
///
/// Needs root (QNX) or `CAP_SYS_NICE` (Linux). On other platforms this is a
/// no-op so the same binary builds on Windows for benchmarking.
pub fn set_realtime_priority(priority: i32) -> std::io::Result<()> {
    #[cfg(unix)]
    unsafe {
        let mut param: libc::sched_param = std::mem::zeroed();
        param.sched_priority = priority;
        if libc::sched_setscheduler(0, libc::SCHED_FIFO, &param) != 0 {
            return Err(std::io::Error::last_os_error());
        }
    }

    let _ = priority;
    Ok(())
}
