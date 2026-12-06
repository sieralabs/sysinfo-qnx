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

#define CONST_HEX(name, value) const unsigned long v_##name = (unsigned long)(uint32_t)(value)
#define CONST_SIZE(name, type) const unsigned long v_##name = (unsigned long)sizeof(type)
#define CONST_OFF(name, type, field) const unsigned long v_##name = (unsigned long)offsetof(type, field)

CONST_HEX(PROC_SUBCMD_PROCFS, __PROC_SUBCMD_PROCFS);
CONST_HEX(DCMD_PROC_INFO, DCMD_PROC_INFO);
CONST_HEX(DCMD_PROC_TIDSTATUS, DCMD_PROC_TIDSTATUS);
CONST_SIZE(PROCFS_INFO_SIZE, procfs_info);
CONST_SIZE(PROCFS_STATUS_SIZE, procfs_status);
CONST_SIZE(STATVFS_SIZE, struct statvfs);
CONST_SIZE(IFADDRS_SIZE, struct ifaddrs);
CONST_SIZE(IF_DATA_SIZE, struct if_data);
CONST_SIZE(ASINFO_ENTRY_SIZE, struct asinfo_entry);
CONST_SIZE(CPUINFO_ENTRY_SIZE, struct cpuinfo_entry);
CONST_SIZE(SIGSET_T_SIZE, sigset_t);
CONST_SIZE(SIGINFO_T_SIZE, siginfo_t);
CONST_SIZE(PID_T_SIZE, pid_t);
CONST_SIZE(UID_T_SIZE, uid_t);
CONST_SIZE(PTHREAD_T_SIZE, pthread_t);
CONST_OFF(OFF_INFO_PID, procfs_info, pid);
CONST_OFF(OFF_INFO_PARENT, procfs_info, parent);
CONST_OFF(OFF_INFO_UID, procfs_info, uid);
CONST_OFF(OFF_INFO_NUM_THREADS, procfs_info, num_threads);
CONST_OFF(OFF_INFO_START_TIME, procfs_info, start_time);
CONST_OFF(OFF_INFO_UTIME, procfs_info, utime);
CONST_OFF(OFF_INFO_STIME, procfs_info, stime);
CONST_OFF(OFF_INFO_PRIORITY, procfs_info, priority);
CONST_OFF(OFF_STATUS_TID, procfs_status, tid);
CONST_OFF(OFF_STATUS_STATE, procfs_status, state);
CONST_OFF(OFF_STATUS_PRIORITY, procfs_status, priority);
CONST_OFF(OFF_STATUS_POLICY, procfs_status, policy);
CONST_OFF(OFF_STATUS_LAST_CPU, procfs_status, last_cpu);
CONST_OFF(OFF_STATUS_START_TIME, procfs_status, start_time);
CONST_OFF(OFF_STATUS_SUTIME, procfs_status, sutime);
CONST_OFF(OFF_IFI_IBYTES, struct if_data, ifi_ibytes);
CONST_OFF(OFF_IFI_OBYTES, struct if_data, ifi_obytes);
CONST_OFF(OFF_IFI_IPACKETS, struct if_data, ifi_ipackets);
CONST_OFF(OFF_IFI_OPACKETS, struct if_data, ifi_opackets);
CONST_OFF(OFF_IFI_IERRORS, struct if_data, ifi_ierrors);
CONST_OFF(OFF_IFI_OERRORS, struct if_data, ifi_oerrors);
CONST_OFF(OFF_IFI_MTU, struct if_data, ifi_mtu);
CONST_OFF(OFF_IFI_BAUDRATE, struct if_data, ifi_baudrate);
CONST_OFF(OFF_IFI_LINK_STATE, struct if_data, ifi_link_state);
CONST_OFF(OFF_ASINFO_START, struct asinfo_entry, start);
CONST_OFF(OFF_ASINFO_END, struct asinfo_entry, end);
CONST_OFF(OFF_ASINFO_NAME, struct asinfo_entry, name);
CONST_OFF(OFF_CPUINFO_SPEED, struct cpuinfo_entry, speed);
CONST_OFF(OFF_CPUINFO_SMP_HWCOREID, struct cpuinfo_entry, smp_hwcoreid);
CONST_OFF(OFF_CPUINFO_NAME, struct cpuinfo_entry, name);
CONST_HEX(STATE_RUNNING, STATE_RUNNING);
CONST_HEX(STATE_READY, STATE_READY);
CONST_HEX(STATE_STOPPED, STATE_STOPPED);
CONST_HEX(STATE_SEND, STATE_SEND);
CONST_HEX(STATE_RECEIVE, STATE_RECEIVE);
CONST_HEX(STATE_REPLY, STATE_REPLY);
CONST_HEX(STATE_WAITPAGE, STATE_WAITPAGE);
CONST_HEX(STATE_SIGWAITINFO, STATE_SIGWAITINFO);
CONST_HEX(STATE_NANOSLEEP, STATE_NANOSLEEP);
CONST_HEX(STATE_MUTEX, STATE_MUTEX);
CONST_HEX(STATE_CONDVAR, STATE_CONDVAR);
CONST_HEX(STATE_JOIN, STATE_JOIN);
CONST_HEX(STATE_SEM, STATE_SEM);
CONST_HEX(STATE_DEAD, STATE_DEAD);
