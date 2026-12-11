//! A small CPU hog for QNX scheduling experiments.
//!
//! Usage: qnx-hog [threads] [seconds]
//!
//! It runs at `SCHED_RR` priority 10. Start the SLAM process with
//! `--sched-fifo --priority 20` and the tracker should preempt this load.

use std::time::Duration;

#[cfg(unix)]
fn set_rr_priority(priority: i32) -> bool {
    unsafe {
        let mut param: libc::sched_param = std::mem::zeroed();
        param.sched_priority = priority;
        if libc::sched_setscheduler(0, libc::SCHED_RR, &param) != 0 {
            eprintln!(
                "qnx-hog: SCHED_RR failed: {}",
                std::io::Error::last_os_error()
            );
            return false;
        }
    }
    true
}

#[cfg(not(unix))]
fn set_rr_priority(_priority: i32) -> bool {
    true
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let threads: usize = args
        .first()
        .and_then(|value| value.parse().ok())
        .unwrap_or(4);
    let seconds: u64 = args
        .get(1)
        .and_then(|value| value.parse().ok())
        .unwrap_or(0);

    if !set_rr_priority(10) {
        std::process::exit(1);
    }
    eprintln!("qnx-hog: threads={threads} seconds={seconds} policy=SCHED_RR");
    for _ in 0..threads {
        std::thread::spawn(|| {
            loop {
                std::hint::spin_loop();
            }
        });
    }

    if seconds == 0 {
        loop {
            std::thread::sleep(Duration::from_secs(3600));
        }
    }
    std::thread::sleep(Duration::from_secs(seconds));
}
