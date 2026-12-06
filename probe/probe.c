#include <devctl.h>
#include <sys/procfs.h>
#include <sys/debug.h>
#include <sys/statvfs.h>
#include <sys/syspage.h>
#include <sys/states.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <pthread.h>
#include <signal.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

#define PRINT_HEX(name, value) printf("%s=0x%lx\n", #name, (unsigned long)(uint32_t)(value))
#define PRINT_SIZE(name, type) printf("%s=%lu\n", #name, (unsigned long)sizeof(type))
#define PRINT_OFF(name, type, field) printf("%s=%lu\n", #name, (unsigned long)offsetof(type, field))

int main(void) {
    PRINT_HEX(PROC_SUBCMD_PROCFS, __PROC_SUBCMD_PROCFS);
    PRINT_HEX(DCMD_PROC_INFO, DCMD_PROC_INFO);
    PRINT_HEX(DCMD_PROC_TIDSTATUS, DCMD_PROC_TIDSTATUS);

    PRINT_SIZE(PROCFS_INFO_SIZE, procfs_info);
    PRINT_SIZE(PROCFS_STATUS_SIZE, procfs_status);
    PRINT_SIZE(STATVFS_SIZE, struct statvfs);
    PRINT_SIZE(IFADDRS_SIZE, struct ifaddrs);
    PRINT_SIZE(IF_DATA_SIZE, struct if_data);
    PRINT_SIZE(ASINFO_ENTRY_SIZE, struct asinfo_entry);
    PRINT_SIZE(CPUINFO_ENTRY_SIZE, struct cpuinfo_entry);
    PRINT_SIZE(SIGSET_T_SIZE, sigset_t);
    PRINT_SIZE(SIGINFO_T_SIZE, siginfo_t);
    PRINT_SIZE(PID_T_SIZE, pid_t);
    PRINT_SIZE(UID_T_SIZE, uid_t);
    PRINT_SIZE(PTHREAD_T_SIZE, pthread_t);

    PRINT_OFF(OFF_INFO_PID, procfs_info, pid);
    PRINT_OFF(OFF_INFO_PARENT, procfs_info, parent);
    PRINT_OFF(OFF_INFO_UID, procfs_info, uid);
    PRINT_OFF(OFF_INFO_NUM_THREADS, procfs_info, num_threads);
    PRINT_OFF(OFF_INFO_START_TIME, procfs_info, start_time);
    PRINT_OFF(OFF_INFO_UTIME, procfs_info, utime);
    PRINT_OFF(OFF_INFO_STIME, procfs_info, stime);
    PRINT_OFF(OFF_INFO_PRIORITY, procfs_info, priority);

    PRINT_OFF(OFF_STATUS_TID, procfs_status, tid);
    PRINT_OFF(OFF_STATUS_STATE, procfs_status, state);
    PRINT_OFF(OFF_STATUS_PRIORITY, procfs_status, priority);
    PRINT_OFF(OFF_STATUS_POLICY, procfs_status, policy);
    PRINT_OFF(OFF_STATUS_LAST_CPU, procfs_status, last_cpu);
    PRINT_OFF(OFF_STATUS_START_TIME, procfs_status, start_time);
    PRINT_OFF(OFF_STATUS_SUTIME, procfs_status, sutime);

    PRINT_OFF(OFF_IFI_IBYTES, struct if_data, ifi_ibytes);
    PRINT_OFF(OFF_IFI_OBYTES, struct if_data, ifi_obytes);
    PRINT_OFF(OFF_IFI_IPACKETS, struct if_data, ifi_ipackets);
    PRINT_OFF(OFF_IFI_OPACKETS, struct if_data, ifi_opackets);
    PRINT_OFF(OFF_IFI_IERRORS, struct if_data, ifi_ierrors);
    PRINT_OFF(OFF_IFI_OERRORS, struct if_data, ifi_oerrors);
    PRINT_OFF(OFF_IFI_MTU, struct if_data, ifi_mtu);
    PRINT_OFF(OFF_IFI_BAUDRATE, struct if_data, ifi_baudrate);
    PRINT_OFF(OFF_IFI_LINK_STATE, struct if_data, ifi_link_state);

    PRINT_OFF(OFF_ASINFO_START, struct asinfo_entry, start);
    PRINT_OFF(OFF_ASINFO_END, struct asinfo_entry, end);
    PRINT_OFF(OFF_ASINFO_NAME, struct asinfo_entry, name);
    PRINT_OFF(OFF_CPUINFO_SPEED, struct cpuinfo_entry, speed);
    PRINT_OFF(OFF_CPUINFO_SMP_HWCOREID, struct cpuinfo_entry, smp_hwcoreid);
    PRINT_OFF(OFF_CPUINFO_NAME, struct cpuinfo_entry, name);

    PRINT_HEX(STATE_RUNNING, STATE_RUNNING);
    PRINT_HEX(STATE_READY, STATE_READY);
    PRINT_HEX(STATE_STOPPED, STATE_STOPPED);
    PRINT_HEX(STATE_SEND, STATE_SEND);
    PRINT_HEX(STATE_RECEIVE, STATE_RECEIVE);
    PRINT_HEX(STATE_REPLY, STATE_REPLY);
    PRINT_HEX(STATE_WAITPAGE, STATE_WAITPAGE);
    PRINT_HEX(STATE_SIGWAITINFO, STATE_SIGWAITINFO);
    PRINT_HEX(STATE_NANOSLEEP, STATE_NANOSLEEP);
    PRINT_HEX(STATE_MUTEX, STATE_MUTEX);
    PRINT_HEX(STATE_CONDVAR, STATE_CONDVAR);
    PRINT_HEX(STATE_JOIN, STATE_JOIN);
    PRINT_HEX(STATE_SEM, STATE_SEM);
    PRINT_HEX(STATE_DEAD, STATE_DEAD);
    return 0;
}
