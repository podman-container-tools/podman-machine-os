#!/bin/bash
set -e

# Mount the host Rosetta virtiofs tag at /var/rosetta (bootc has no /mnt).
mkdir -p /var/rosetta
# If the virtiofs tag does not exist, exit quietly (Rosetta not offered).
mount -t virtiofs -o context=system_u:object_r:nfs_t:s0 rosetta /var/rosetta || exit 0

# register rosetta handler
echo ':rosetta:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00:\xff\xff\xff\xff\xff\xfe\xfe\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/var/rosetta/rosetta:FPC' >/proc/sys/fs/binfmt_misc/register

# unregister qemu handler
echo -1 >/proc/sys/fs/binfmt_misc/qemu-x86_64
