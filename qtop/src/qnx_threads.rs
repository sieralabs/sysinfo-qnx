// Take a look at the license at the top of the repository in the LICENSE file.

#[cfg(target_os = "qnx")]
pub(crate) use qnx::top_threads;

#[cfg(not(target_os = "qnx"))]
pub(crate) fn top_threads(_limit: usize, _preferred_process: Option<&str>) -> Vec<ThreadInfo> {
    Vec::new()
}

#[derive(Debug)]
#[allow(dead_code)]
pub(crate) struct ThreadInfo {
    pub pid: i32,
    pub tid: i32,
    pub priority: u8,
    pub policy: &'static str,
    pub state: &'static str,
    pub cpu: u16,
    pub name: String,
}

#[cfg(target_os = "qnx")]
mod qnx {
    use super::ThreadInfo;
    use std::collections::HashSet;
    use std::ffi::CString;
    use std::fs;
    use std::os::unix::ffi::OsStrExt;

    use libc::{c_int, c_void, size_t};

    // QNX 8.0 64-bit debug_thread_t layout derived from the public ABI. Lane A
    // owns the canonical definitions; update these constants if its on-target
    // probe disagrees. The devctl command encodes the procfs_status size.
    const PROCFS_STATUS_SIZE: usize = 272;
    const OFF_TID: usize = 4;
    const OFF_PRIORITY: usize = 56;
    const OFF_POLICY: usize = 58;
    const OFF_STATE: usize = 59;
    const OFF_LAST_CPU: usize = 62;
    const POSIX_DEVDIR_TOFROM: u32 = 0xC000_0000;
    const DCMD_PROC_CLASS: u32 = 0x08;
    const DCMD_PROC_TIDSTATUS: c_int =
        (((PROCFS_STATUS_SIZE as u32) << 16) + (DCMD_PROC_CLASS << 8) + 7 + POSIX_DEVDIR_TOFROM)
            as c_int;
    const MAX_TID_PROBE: i32 = 1024;

    #[repr(C, align(8))]
    struct ProcfsStatus {
        raw: [u8; PROCFS_STATUS_SIZE],
    }

    impl ProcfsStatus {
        fn new(tid: i32) -> Self {
            let mut status = Self {
                raw: [0; PROCFS_STATUS_SIZE],
            };
            status.raw[OFF_TID..OFF_TID + 4].copy_from_slice(&tid.to_ne_bytes());
            status
        }

        fn tid(&self) -> i32 {
            i32::from_ne_bytes(self.raw[OFF_TID..OFF_TID + 4].try_into().unwrap())
        }

        fn priority(&self) -> u8 {
            self.raw[OFF_PRIORITY]
        }

        fn policy(&self) -> &'static str {
            match i32::from(self.raw[OFF_POLICY]) {
                libc::SCHED_FIFO => "FIFO",
                libc::SCHED_RR => "RR",
                libc::SCHED_OTHER => "OTHER",
                _ => "UNKNOWN",
            }
        }

        fn state(&self) -> &'static str {
            match i32::from(self.raw[OFF_STATE]) {
                libc::STATE_DEAD => "DEAD",
                libc::STATE_RUNNING => "RUNNING",
                libc::STATE_READY => "READY",
                libc::STATE_STOPPED => "STOPPED",
                libc::STATE_SEND => "SEND",
                libc::STATE_RECEIVE => "RECEIVE",
                libc::STATE_REPLY => "REPLY",
                libc::STATE_WAITPAGE => "WAITPAGE",
                libc::STATE_SIGSUSPEND => "SIGSUSPEND",
                libc::STATE_SIGWAITINFO => "SIGWAITINFO",
                libc::STATE_NANOSLEEP => "NANOSLEEP",
                libc::STATE_MUTEX => "MUTEX",
                libc::STATE_CONDVAR => "CONDVAR",
                libc::STATE_JOIN => "JOIN",
                libc::STATE_INTR => "INTR",
                libc::STATE_SEM => "SEM",
                libc::STATE_WAITCTX => "WAITCTX",
                _ => "UNKNOWN",
            }
        }

        fn cpu(&self) -> u16 {
            u16::from_ne_bytes(self.raw[OFF_LAST_CPU..OFF_LAST_CPU + 2].try_into().unwrap())
        }
    }

    unsafe extern "C" {
        fn devctl(
            fd: c_int,
            dcmd: c_int,
            dev_data_ptr: *mut c_void,
            nbytes: size_t,
            dev_info_ptr: *mut c_int,
        ) -> c_int;
    }

    pub(crate) fn top_threads(limit: usize, preferred_process: Option<&str>) -> Vec<ThreadInfo> {
        let mut seen = HashSet::new();
        let mut threads = Vec::new();
        let Ok(entries) = fs::read_dir("/proc") else {
            return threads;
        };

        for entry in entries.flatten() {
            let name = entry.file_name();
            let Ok(pid) = std::str::from_utf8(name.as_bytes())
                .unwrap_or("")
                .parse::<i32>()
            else {
                continue;
            };
            let path = format!("/proc/{pid}/ctl");
            let Ok(path) = CString::new(path) else {
                continue;
            };
            let fd = unsafe { libc::open(path.as_ptr(), libc::O_RDONLY) };
            if fd < 0 {
                continue;
            }
            let process_name = process_name(pid);
            let mut requested_tid = 1;
            for _ in 0..MAX_TID_PROBE {
                let mut status = ProcfsStatus::new(requested_tid);
                let result = unsafe {
                    devctl(
                        fd,
                        DCMD_PROC_TIDSTATUS,
                        (&mut status as *mut ProcfsStatus).cast::<c_void>(),
                        PROCFS_STATUS_SIZE,
                        std::ptr::null_mut(),
                    )
                };
                if result != 0 {
                    break;
                }
                let tid = status.tid();
                if tid < requested_tid {
                    break;
                }
                if seen.insert((pid, tid)) {
                    threads.push(ThreadInfo {
                        pid,
                        tid,
                        priority: status.priority(),
                        policy: status.policy(),
                        state: status.state(),
                        cpu: status.cpu(),
                        name: process_name.clone(),
                    });
                }
                let Some(next_tid) = tid.checked_add(1) else {
                    break;
                };
                requested_tid = next_tid;
            }
            unsafe {
                libc::close(fd);
            }
        }

        threads.sort_by(|a, b| {
            b.priority
                .cmp(&a.priority)
                .then(a.pid.cmp(&b.pid))
                .then(a.tid.cmp(&b.tid))
        });
        if limit == 0 {
            return Vec::new();
        }
        let preferred_index = preferred_process
            .and_then(|name| threads.iter().position(|thread| thread.name == name));
        if let Some(index) = preferred_index.filter(|index| *index >= limit) {
            let preferred = threads.remove(index);
            threads.truncate(limit - 1);
            threads.push(preferred);
        } else {
            threads.truncate(limit);
        }
        threads
    }

    fn process_name(pid: i32) -> String {
        let path = format!("/proc/{pid}/cmdline");
        let Ok(bytes) = fs::read(path) else {
            return String::new();
        };
        let first = bytes
            .split(|byte| *byte == 0)
            .find(|part| !part.is_empty())
            .unwrap_or(&[]);
        let command = String::from_utf8_lossy(first);
        command
            .rsplit('/')
            .next()
            .unwrap_or(&command)
            .chars()
            .take(18)
            .collect()
    }
}
