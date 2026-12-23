#!/usr/bin/env bash

# 1. PODMAN_VERSION is always used to derive the machine-os image tag (x.y) so this must be valid
# at any given time.
# 2. Both PODMAN_VERSION and PODMAN_PR_NUM will have to be updated manually on release
# PRs.
# 3. If PODMAN_PR_NUM is empty, rpms will be fetched from the `rhcontainerbot/podman-next` copr.
# 4. Optional: set NETAVARK_PR_NUM / AARDVARK_DNS_PR_NUM to sideload those packages from
#    packit PR COPRs (containers-netavark-N / containers-aardvark-dns-N).
export PODMAN_VERSION="6.3.0-dev"
export PODMAN_PR_NUM=""
export NETAVARK_PR_NUM="${NETAVARK_PR_NUM:-}"
export AARDVARK_DNS_PR_NUM="${AARDVARK_DNS_PR_NUM:-}"
