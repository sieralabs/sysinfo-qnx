// Take a look at the license at the top of the repository in the LICENSE file.

use std::hint::spin_loop;
use std::time::{Duration, Instant};

fn main() {
    let runtime_limit = match std::env::args().nth(1) {
        Some(value) => match value.parse::<u64>() {
            Ok(seconds) => Duration::from_secs(seconds),
            Err(_) => {
                eprintln!("usage: qnx-demo-busy [seconds]");
                std::process::exit(2);
            }
        },
        None => Duration::from_secs(600),
    };
    if !set_fifo_priority() {
        eprintln!("qnx-demo-busy: failed to enable SCHED_FIFO priority 20");
        std::process::exit(1);
    }
    let run_started = Instant::now();
    while run_started.elapsed() < runtime_limit {
        let started = Instant::now();
        while started.elapsed() < Duration::from_millis(9) {
            spin_loop();
        }
        std::thread::sleep(Duration::from_millis(1));
    }
}

#[cfg(target_os = "qnx")]
fn set_fifo_priority() -> bool {
    unsafe {
        let mut param = std::mem::zeroed::<libc::sched_param>();
        param.sched_priority = 20;
        libc::sched_setscheduler(0, libc::SCHED_FIFO, &param) != -1
    }
}

#[cfg(not(target_os = "qnx"))]
fn set_fifo_priority() -> bool {
    // The helper is only intended for the QNX demo target. Let host builds
    // compile without pretending that the scheduler transition succeeded.
    false
}
