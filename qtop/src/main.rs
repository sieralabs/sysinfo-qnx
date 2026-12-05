// Take a look at the license at the top of the repository in the LICENSE file.

mod qnx_threads;

use std::cmp::Ordering;
use std::env;
use std::ffi::OsStr;
use std::io::{self, Write};
use std::thread::sleep;
use std::time::{Duration, Instant};

use sysinfo::{Disks, Networks, System};

const REFRESH_INTERVAL: Duration = Duration::from_secs(1);
const WIDTH: usize = 100;

fn main() {
    let once = env::args().any(|arg| arg == "--once" || arg == "-1");
    if env::args().any(|arg| arg == "--help" || arg == "-h") {
        println!("qtop - QNX system monitor demo built on sysinfo");
        println!("usage: qtop [--once]");
        return;
    }

    let Ok(mut system) = System::new_all() else {
        eprintln!("qtop: sysinfo initialization failed");
        std::process::exit(1);
    };
    let Ok(mut disks) = Disks::new_with_refreshed_list() else {
        eprintln!("qtop: disk initialization failed");
        std::process::exit(1);
    };
    let Ok(mut networks) = Networks::new_with_refreshed_list() else {
        eprintln!("qtop: network initialization failed");
        std::process::exit(1);
    };

    if once {
        sleep(sysinfo::MINIMUM_CPU_UPDATE_INTERVAL);
        system.refresh_all();
        disks.refresh(true);
        networks.refresh(true);
        print!("{}", render(&system, &disks, &networks));
        return;
    }

    print!("\x1b[?25l");
    loop {
        let started = Instant::now();
        system.refresh_all();
        disks.refresh(true);
        networks.refresh(true);
        print!("\x1b[2J\x1b[H{}", render(&system, &disks, &networks));
        let _ = io::stdout().flush();
        let elapsed = started.elapsed();
        sleep(REFRESH_INTERVAL.saturating_sub(elapsed));
    }
}

fn render(system: &System, disks: &Disks, networks: &Networks) -> String {
    let mut out = String::new();
    let name = System::name().unwrap_or_else(|_| "unknown".into());
    let os_version = System::os_version().unwrap_or_else(|_| "unknown".into());
    let kernel = System::kernel_version().unwrap_or_else(|_| "unknown".into());
    let host = System::host_name().unwrap_or_else(|_| "unknown".into());
    let uptime = System::uptime().unwrap_or(0);

    out.push_str(&fit(
        &format!(
            "qtop | {name} {os_version} | kernel {kernel} | host {host} | arch {} | up {}",
            System::cpu_arch(),
            format_duration(uptime)
        ),
        WIDTH,
    ));
    out.push('\n');
    out.push_str(&"=".repeat(WIDTH));
    out.push('\n');

    let total = system.total_memory();
    let used = system.used_memory();
    out.push_str(&format!(
        "CPU global {:>5.1}% {}\n",
        system.global_cpu_usage(),
        bar(system.global_cpu_usage(), 30)
    ));
    out.push_str(&format!(
        "RAM        {:>5.1}% {}  {} / {}\n",
        percent(used, total),
        bar(percent(used, total), 30),
        human_bytes(used),
        human_bytes(total)
    ));
    out.push('\n');

    out.push_str("CPU cores\n");
    for (index, cpu) in system.cpus().iter().enumerate() {
        out.push_str(&format!(
            "  cpu{index:<2} {:>5.1}% {} {:>5} MHz {}\n",
            cpu.usage(),
            bar(cpu.usage(), 24),
            cpu.frequency(),
            cpu.brand()
        ));
    }
    out.push('\n');

    out.push_str("Processes by CPU\n");
    out.push_str("  PID       CPU%      RAM  THR STATE     NAME\n");
    let mut processes = system.processes().values().collect::<Vec<_>>();
    processes.sort_by(|a, b| {
        b.cpu_usage()
            .partial_cmp(&a.cpu_usage())
            .unwrap_or(Ordering::Equal)
    });
    for process in processes.into_iter().take(8) {
        let threads = process.tasks().map_or(1, |tasks| tasks.len() + 1);
        out.push_str(&format!(
            "  {:<8} {:>5.1} {:>9} {:>3} {:<9} {}\n",
            process.pid().as_u32(),
            process.cpu_usage(),
            human_bytes(process.memory()),
            threads,
            format!("{:?}", process.status()),
            os_str(process.name())
        ));
    }
    out.push('\n');

    out.push_str("Disks\n");
    out.push_str("  MOUNT                 USED/TOTAL          USE%\n");
    for disk in disks.iter().take(5) {
        let total = disk.total_space();
        let available = disk.available_space();
        let used = total.saturating_sub(available);
        out.push_str(&format!(
            "  {:<21} {:>9}/{:<9} {:>5.1}\n",
            disk.mount_point().display(),
            human_bytes(used),
            human_bytes(total),
            percent(used, total)
        ));
    }
    out.push('\n');

    out.push_str("Networks\n");
    out.push_str("  IFACE        RX/s        TX/s        TOTAL RX/TX\n");
    for (interface, data) in networks.iter().take(5) {
        out.push_str(&format!(
            "  {:<12} {:>9}/s {:>9}/s  {}/{}\n",
            os_str(interface),
            human_bytes(data.received()),
            human_bytes(data.transmitted()),
            human_bytes(data.total_received()),
            human_bytes(data.total_transmitted())
        ));
    }
    out.push('\n');

    out.push_str("QNX threads by priority\n");
    out.push_str("  PID   TID  PRI POLICY  STATE       CPU NAME\n");
    let threads = qnx_threads::top_threads(6);
    if threads.is_empty() {
        out.push_str("  (available on QNX targets)\n");
    } else {
        for thread in threads {
            out.push_str(&format!(
                "  {:<5} {:<4} {:>3} {:<7} {:<11} {:>3} {}\n",
                thread.pid,
                thread.tid,
                thread.priority,
                thread.policy,
                thread.state,
                thread.cpu,
                thread.name
            ));
        }
    }
    out
}

fn percent(part: u64, total: u64) -> f32 {
    if total == 0 {
        0.0
    } else {
        part as f32 / total as f32 * 100.0
    }
}

fn bar(value: f32, width: usize) -> String {
    let filled = ((value.clamp(0.0, 100.0) / 100.0) * width as f32).round() as usize;
    format!("[{}{}]", "#".repeat(filled), "-".repeat(width - filled))
}

fn human_bytes(value: u64) -> String {
    const UNITS: [&str; 5] = ["B", "KiB", "MiB", "GiB", "TiB"];
    let mut value = value as f64;
    let mut unit = 0;
    while value >= 1024.0 && unit + 1 < UNITS.len() {
        value /= 1024.0;
        unit += 1;
    }
    if unit == 0 {
        format!("{} {}", value as u64, UNITS[unit])
    } else {
        format!("{value:.1} {}", UNITS[unit])
    }
}

fn format_duration(seconds: u64) -> String {
    let days = seconds / 86_400;
    let hours = seconds % 86_400 / 3_600;
    let minutes = seconds % 3_600 / 60;
    if days != 0 {
        format!("{days}d{hours:02}h")
    } else if hours != 0 {
        format!("{hours}h{minutes:02}m")
    } else {
        format!("{minutes}m{}s", seconds % 60)
    }
}

fn fit(value: &str, width: usize) -> String {
    if value.chars().count() <= width {
        value.to_owned()
    } else {
        value.chars().take(width.saturating_sub(1)).collect()
    }
}

fn os_str(value: &OsStr) -> String {
    value.to_string_lossy().into_owned()
}
