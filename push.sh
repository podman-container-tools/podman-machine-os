#!/bin/bash
# Publish local outdir/ artifacts to the registry (manifest + disk zsts).
#
# Usage (CoreOS):
#   REPO=quay.io/<you> ./build.sh
#   REPO=quay.io/<you> ./push.sh
#
# Usage (bootc):
#   REPO=quay.io/<you> ./build_bootc.sh
#   REPO=quay.io/<you> ./push.sh
#   (build_bootc writes outdir/.bootc-build; BUILD_BOOTC=1 also works)
#
# Requires: podman login to $REPO (or QUAY_USER / QUAY_PASSWORD).
# Only loads artifacts that exist in OUTDIR (single-arch local builds OK).

set -exo pipefail

source ./util.sh

if [[ -n "${QUAY_USER}" && -n "${QUAY_PASSWORD}" ]]; then
  podman login -u "$QUAY_USER" --password-stdin quay.io <<<"$QUAY_PASSWORD"
fi

buildah manifest rm "${FULL_IMAGE_NAME}" 2>/dev/null || true
buildah manifest create "${FULL_IMAGE_NAME}"

found_oci=0
for name in $(get_oci_artifact_names); do
  [[ -f "${OUTDIR}/${name}" ]] || continue
  output=$(podman load -i "${OUTDIR}/${name}")
  arch="${ARCH_TO_IMAGE_ARCH[$(get_arch_from_name "${name}")]}"
  id="${output#Loaded image: }"
  image_name="${FULL_IMAGE_NAME}-${arch}"
  podman tag "${id}" "${image_name}"
  buildah manifest add --arch "${arch}" "${FULL_IMAGE_NAME}" "${image_name}"
  found_oci=1
done
if [[ "${found_oci}" -ne 1 ]]; then
  echo "no OCI archives in ${OUTDIR} (expected podman-machine.<arch>.tar)" >&2
  exit 1
fi

for name in $(get_disk_artifact_names); do
  [[ -f "${OUTDIR}/${name}" ]] || continue
  disk_type="$(get_disk_type_from_name "${name}")"
  arch="$(get_arch_from_name "${name}")"
  # Disk artifacts use uname arch (aarch64/x86_64); OCI entries use go arch (arm64/amd64).
  buildah manifest add --artifact --artifact-type="" \
    --os=linux --arch="${arch}" \
    --annotation "disktype=${disk_type}" \
    "${FULL_IMAGE_NAME}" "${OUTDIR}/${name}"
done

echo "Pushing ${FULL_IMAGE_NAME}"
podman manifest push --all "${FULL_IMAGE_NAME}"
