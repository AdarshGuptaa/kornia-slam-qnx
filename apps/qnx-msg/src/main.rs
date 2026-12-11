//! QNX message-passing round-trip microbenchmark.
//!
//! Usage: qnx-msg [iterations]
//!
//! Creates a channel, attaches a connection, and measures `MsgSend` /
//! `MsgReceive` / `MsgReply` round trips for a 64-byte request. This is a
//! same-process IPC microbenchmark; a cross-process sensor handoff with shared
//! memory is future work.

#[cfg(target_os = "qnx")]
use std::time::Instant;

#[cfg(target_os = "qnx")]
mod imp {
    use super::Instant;

    #[repr(C)]
    struct MsgInfo {
        _opaque: [u8; 0],
    }

    unsafe extern "C" {
        fn ChannelCreate(flags: u32) -> i32;
        fn ChannelDestroy(chid: i32) -> i32;
        fn ConnectAttach(nd: u32, pid: i32, chid: i32, index: u32, flags: i32) -> i32;
        fn ConnectDetach(coid: i32) -> i32;
        fn MsgSend(coid: i32, smsg: *const u8, sbytes: usize, rmsg: *mut u8, rbytes: usize) -> i64;
        fn MsgReceive(chid: i32, msg: *mut u8, bytes: usize, info: *mut MsgInfo) -> i64;
        fn MsgReply(rcvid: i64, status: i64, msg: *const u8, bytes: usize) -> i32;
    }

    pub fn run(iters: usize) {
        if iters == 0 {
            eprintln!("qnx-msg: iterations must be greater than zero");
            std::process::exit(2);
        }
        let chid = unsafe { ChannelCreate(0) };
        assert!(chid >= 0, "ChannelCreate failed");
        let coid = unsafe { ConnectAttach(0, std::process::id() as i32, chid, 0, 0) };
        assert!(coid >= 0, "ConnectAttach failed");

        let server = std::thread::spawn(move || {
            let mut request = [0u8; 64];
            let reply = [0u8; 64];
            for _ in 0..iters {
                let rcvid = unsafe {
                    MsgReceive(
                        chid,
                        request.as_mut_ptr(),
                        request.len(),
                        std::ptr::null_mut(),
                    )
                };
                if rcvid < 0 {
                    break;
                }
                let rc = unsafe { MsgReply(rcvid, 0, reply.as_ptr(), reply.len()) };
                if rc != 0 {
                    // Unblock a client waiting on the dead channel.
                    unsafe { ChannelDestroy(chid) };
                    break;
                }
            }
        });

        std::thread::sleep(std::time::Duration::from_millis(10));
        let request = [0u8; 64];
        let mut reply = [0u8; 64];
        let mut samples = Vec::with_capacity(iters);
        let mut client_failed = false;
        for _ in 0..iters {
            let start = Instant::now();
            let rc = unsafe {
                MsgSend(
                    coid,
                    request.as_ptr(),
                    request.len(),
                    reply.as_mut_ptr(),
                    reply.len(),
                )
            };
            if rc < 0 {
                eprintln!("qnx-msg: MsgSend failed: {}", std::io::Error::last_os_error());
                // Unblock the server if it is still in MsgReceive.
                unsafe { ChannelDestroy(chid) };
                client_failed = true;
                break;
            }
            samples.push(start.elapsed().as_secs_f64() * 1e6);
        }
        let _ = server.join();
        if client_failed {
            std::process::exit(1);
        }
        if samples.is_empty() {
            eprintln!("qnx-msg: no samples");
            std::process::exit(1);
        }
        unsafe {
            ConnectDetach(coid);
            ChannelDestroy(chid);
        }
        samples.sort_by(|a, b| a.partial_cmp(b).unwrap());
        let p = |q: f64| samples[((samples.len() - 1) as f64 * q).round() as usize];
        println!(
            "msgsend_roundtrip iters={} p50={:.2}us p95={:.2}us p99={:.2}us max={:.2}us",
            iters,
            p(0.50),
            p(0.95),
            p(0.99),
            samples.last().copied().unwrap_or(0.0)
        );
    }
}

#[cfg(target_os = "qnx")]
fn main() {
    let iters = std::env::args()
        .nth(1)
        .and_then(|value| value.parse().ok())
        .unwrap_or(10_000);
    imp::run(iters);
}

#[cfg(not(target_os = "qnx"))]
fn main() {
    eprintln!("qnx-msg: this microbenchmark only runs on QNX");
}
