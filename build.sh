#!/bin/bash
# Build machine-os: Fedora bootc VM disks (BIB) + WSL in parallel.
# Linux host only (privileged: fuse + caps for bootc). Do not build on macOS/podman machine.
#
# No rpm-ostree rechunk: Konflux/buildah-compatible.

set -exo pipefail

source ./util.sh
source ./fetch-pr-rpms.sh

echo "Preparing to build ${FULL_IMAGE_NAME}"

# Validate PODMAN_PR_NUM var, see the Containerfile for the pull logic.
case "${PODMAN_PR_NUM}" in
  '') echo "Will install podman from the podman-next copr, the podman version is ignored" ;;
  [0-9]*) ;;
  *) echo 'PODMAN_PR_NUM must be empty or set to a valid PR number' 1>&2; exit 1;;
esac

# koji tags prepend "f" to the release (rpm --eval); WSL uses the numeric part.
FEDORA_VERSION="f"$(podman run --cgroups=disabled --rm "$BOOTC_BASE_IMAGE" rpm --eval '%{?fedora}')
export FEDORA_VERSION

fetch_pr_rpms

ZSTD_CMD="zstd --rm -T0 -14"
WSL_LOG=$(mktemp)
mkdir -p "$OUTDIR"
rm -f "${OUTDIR}/.bootc-build"

# WSL in parallel (Fedora container rootfs, not bootc).
(
    tarfile="${OUTDIR}/$DISK_IMAGE_NAME.$CPU_ARCH.wsl.tar"
    podman build --output type=tar,dest="$tarfile" \
    -f podman-image-wsl/Containerfile "${PWD}"/podman-image-wsl \
    --build-arg PODMAN_PR_NUM="${PODMAN_PR_NUM}" \
    --build-arg NETAVARK_PR_NUM="${NETAVARK_PR_NUM}" \
    --build-arg AARDVARK_DNS_PR_NUM="${AARDVARK_DNS_PR_NUM}" \
    --build-arg FEDORA_VERSION="${FEDORA_VERSION:1}"

    $ZSTD_CMD $tarfile
) &>$WSL_LOG &

trap "kill %1 || true; echo; echo 'WSL build log:'; cat $WSL_LOG" EXIT

BOOTC_CTX="${PWD}/podman-image-bootc"

echo "Building Fedora bootc minimal FROM-scratch"
podman build \
    --cap-add=all \
    --security-opt=label=type:container_runtime_t \
    --device /dev/fuse \
    -t "${FULL_IMAGE_NAME_ARCH}" -v "$PWD"/rpms:/var/tmp/rpms \
    -f "${BOOTC_CTX}/Containerfile" "${BOOTC_CTX}" \
    --build-arg BOOTC_BASE_IMAGE="${BOOTC_BASE_IMAGE}" \
    --build-arg PODMAN_PR_NUM="${PODMAN_PR_NUM}" \
    --build-arg NETAVARK_PR_NUM="${NETAVARK_PR_NUM}" \
    --build-arg AARDVARK_DNS_PR_NUM="${AARDVARK_DNS_PR_NUM}"

OCI_TAR="${OUTDIR}/${DISK_IMAGE_NAME}.${CPU_ARCH}.tar"
rm -f "${OCI_TAR}"
skopeo copy "containers-storage:${FULL_IMAGE_NAME_ARCH}" "oci-archive:${OCI_TAR}"

echo "Transforming OCI image into disk images via bootc-image-builder"
# Absolute paths required: relative -v foo/bar is treated as a named volume.
BIB_OUT="$(mkdir -p "${OUTDIR}/bib" && cd "${OUTDIR}/bib" && pwd)"
CONTAINERS_STORAGE="${CONTAINERS_STORAGE:-/var/lib/containers/storage}"

for hypervisor in ${ARCH_TO_VM_PLATFORMS[$CPU_ARCH]}; do
    bib_type="${PLATFORM_TO_BIB_TYPE[$hypervisor]}"
    config="${BOOTC_CTX}/bib/${hypervisor}.toml"
    echo "Building ${hypervisor} (${bib_type}) with ${config}"
    rm -rf "${BIB_OUT:?}/${bib_type}" "${BIB_OUT}/vpc"
    podman run --rm --privileged --pull=newer \
        --security-opt label=type:unconfined_t \
        -v "${CONTAINERS_STORAGE}:${CONTAINERS_STORAGE}" \
        -v "${config}:/config.toml:ro" \
        -v "${BIB_OUT}:/output" \
        -w /output \
        "${BOOTC_IMAGE_BUILDER}" \
        --type "${bib_type}" \
        --config /config.toml \
        --output /output \
        --rootfs xfs \
        --use-librepo=True \
        "${FULL_IMAGE_NAME_ARCH}"

    extension="${PLATFORM_TO_DISKTYPE[$hypervisor]}"
    newfilename="${OUTDIR}/${DISK_IMAGE_NAME}.${CPU_ARCH}.${hypervisor}.${extension}"
    case "$bib_type" in
        raw)
            src=$(find "${BIB_OUT}" -type f \( -name 'disk.raw' -o -name '*.raw' \) | head -n1)
            ;;
        qcow2)
            src=$(find "${BIB_OUT}" -type f \( -name 'disk.qcow2' -o -name '*.qcow2' \) | head -n1)
            ;;
        vhd)
            src=$(find "${BIB_OUT}" -type f \( -name 'disk.vhd' -o -name '*.vhd' \) | head -n1)
            ;;
        *)
            echo "Unknown bib type: $bib_type" >&2
            exit 1
            ;;
    esac
    if [[ -z "${src}" || ! -f "${src}" ]]; then
        echo "bootc-image-builder produced no ${bib_type} artifact under ${BIB_OUT}:" >&2
        find "${BIB_OUT}" -type f >&2 || true
        exit 1
    fi
    if [[ "$bib_type" == "vhd" ]]; then
        qemu-img convert -O vhdx "${src}" "$newfilename"
        rm -f "${src}"
    else
        mv "${src}" "$newfilename"
    fi
    $ZSTD_CMD "$newfilename"
done

wait -n
