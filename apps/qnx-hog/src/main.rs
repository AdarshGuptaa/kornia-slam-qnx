//! A small CPU hog for QNX scheduling experiments.
//!
//! Usage: qnx-hog [threads] [seconds]
//!
//! It runs at the default priority. Start the SLAM process with
//! `--sched-fifo --priority 20` and the tracker should preempt this load.

use std::time::Duration;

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

    eprintln!("qnx-hog: threads={threads} seconds={seconds}");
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
