/* SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef TORTOS_NAME_H
#define TORTOS_NAME_H

/* What this system calls itself, on screen and in its releases' file names,
 * and whose repository those releases are in. A port under a name of its own
 * gives both at build time (mk/cross.mk): TortikOS, on the RG353VS and RG
 * ARC-D. The card's TortOS/ folder is TortOS/ whatever the name. */
#ifndef OS_NAME
#define OS_NAME "TortOS"
#endif
#ifndef UPDATE_REPO
#define UPDATE_REPO "ericreinsmidt/TortOS"
#endif

#endif
