#!/bin/bash

source ./podman-rpm-info-vars.sh

CPU_ARCH=$(uname -m)
export DISK_IMAGE_NAME="podman-machine"

declare -A ARCH_TO_IMAGE_ARCH=(
    ["x86_64"]="amd64"
    ["aarch64"]="arm64"
)

# Map architectures to their supported disk image platforms
# Note: WSL is built separately (not via custom-coreos-disk-images)
# applehv is only supported on Apple Silicon Macs (aarch64)
declare -A ARCH_TO_PLATFORMS=(
    ["x86_64"]="hyperv qemu wsl"
    ["aarch64"]="applehv hyperv qemu wsl"
)

# Platforms that are built via custom-coreos-disk-images (excludes WSL)
declare -A ARCH_TO_COREOS_PLATFORMS=(
    ["x86_64"]="hyperv qemu"
    ["aarch64"]="applehv hyperv qemu"
)

declare -A PLATFORM_TO_DISKTYPE=(
    ["applehv"]="raw"
    ["hyperv"]="vhdx"
    ["qemu"]="qcow2"
    ["wsl"]="tar"
)

get_disk_artifact_names() {
  for arch in "${!ARCH_TO_PLATFORMS[@]}"; do
    for platform in ${ARCH_TO_PLATFORMS[$arch]}; do
      echo "$DISK_IMAGE_NAME.$arch.$platform.${PLATFORM_TO_DISKTYPE[$platform]}.zst"
    done
  done
}

get_oci_artifact_names() {
  for arch in "${!ARCH_TO_PLATFORMS[@]}"; do
    echo "$DISK_IMAGE_NAME.$arch.tar"
  done
}

get_all_artifact_names() {
  get_disk_artifact_names
  get_oci_artifact_names
}

_get_part_from_name() {
  local array
  IFS='.' read -r -a array <<< "$1"
  echo "${array[$2]}"
}

get_arch_from_name() {
  _get_part_from_name "$1" 1
}

get_disk_type_from_name() {
  _get_part_from_name "$1" 2
}

# OUTDIR needs to be run in TMT test as a non-root user after initial root
# login
export SRCDIR="${TMT_TREE:-${GITHUB_WORKSPACE:-..}}"
export OUTDIR="${OUTDIR:-${TMT_TEST_DATA:-$(git rev-parse --show-toplevel)/outdir}}"

REPO="${REPO:-quay.io/podman}"
# build_bootc.sh sets BUILD_BOOTC=1 and writes outdir/.bootc-build.
# ./push.sh can omit BUILD_BOOTC when that stamp is present.
BUILD_BOOTC="${BUILD_BOOTC:-0}"
if [[ "$BUILD_BOOTC" != "1" && -f "${OUTDIR}/.bootc-build" ]]; then
  BUILD_BOOTC=1
fi
if [[ "$BUILD_BOOTC" == "1" ]]; then
  OCI_NAME="machine-os-bootc"
else
  OCI_NAME="machine-os"
fi
# Image version is only x.y so we trim of the .z part here
OCI_VERSION="${PODMAN_VERSION%.*}"
FULL_IMAGE_NAME="${REPO}/${OCI_NAME}:${OCI_VERSION}"

export FULL_IMAGE_NAME_ARCH="$FULL_IMAGE_NAME-${ARCH_TO_IMAGE_ARCH[$CPU_ARCH]}"
export BUILD_BOOTC

# For released images we want the stable stream but for early testing in CI let's use the next stream.
FCOS_STREAM="${FCOS_STREAM:-stable}"
if [[ "$GITHUB_REF_NAME" == "main" || "$GITHUB_BASE_REF" == "main" ]]; then
  FCOS_STREAM="next"
fi

FCOS_BASE_IMAGE="quay.io/fedora/fedora-coreos:$FCOS_STREAM"
export FCOS_BASE_IMAGE

# Used by build_bootc.sh (pin major; override with BOOTC_FEDORA=N).
BOOTC_FEDORA="${BOOTC_FEDORA:-45}"
BOOTC_BASE_IMAGE="${BOOTC_BASE_IMAGE:-quay.io/fedora/fedora-bootc:${BOOTC_FEDORA}}"
export BOOTC_BASE_IMAGE

BOOTC_IMAGE_BUILDER="${BOOTC_IMAGE_BUILDER:-quay.io/centos-bootc/bootc-image-builder:latest}"
export BOOTC_IMAGE_BUILDER

# Map machine platform → bib --type (hyperv: bib emits vhd, we convert to vhdx).
declare -A PLATFORM_TO_BIB_TYPE=(
    ["applehv"]="raw"
    ["hyperv"]="vhd"
    ["qemu"]="qcow2"
)
