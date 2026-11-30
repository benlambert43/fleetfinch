#ifndef FLEETFINCH_LAUNCHD_H
#define FLEETFINCH_LAUNCHD_H

#include <mach/mach.h>
#include <sys/types.h>

#define BOOTSTRAP_SUCCESS 0
#define BOOTSTRAP_NOT_PRIVILEGED 1100
#define VPROCMGR_SESSION_BACKGROUND "Background"

typedef void *vproc_err_t;
typedef unsigned int vproc_flags_t;

kern_return_t bootstrap_parent(mach_port_t bp, mach_port_t *parent_port);
kern_return_t bootstrap_look_up_per_user(mach_port_t bp, const char *service_name, uid_t target_user,
                                         mach_port_t *sp);
vproc_err_t _vprocmgr_switch_to_session(const char *target_session, vproc_flags_t flags);

#endif
