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

/// Lock the current and future pages of this process into RAM.
///
/// A real-time loop must not take a page fault in the middle of a frame.
/// QNX and Linux both implement `mlockall`; the QNX process needs the memory
/// locking ability, which the root VM user has.
pub fn lock_memory() -> std::io::Result<()> {
    #[cfg(unix)]
    unsafe {
        if libc::mlockall(libc::MCL_CURRENT | libc::MCL_FUTURE) != 0 {
            return Err(std::io::Error::last_os_error());
        }
    }

    Ok(())
}

/// Peak resident set size in KiB, when the platform reports it.
pub fn max_rss_kb() -> Option<i64> {
    #[cfg(unix)]
    unsafe {
        let mut usage: libc::rusage = std::mem::zeroed();
        if libc::getrusage(libc::RUSAGE_SELF, &mut usage) == 0 && usage.ru_maxrss > 0 {
            return Some(usage.ru_maxrss as i64);
        }
    }

    None
}
