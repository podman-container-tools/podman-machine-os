#!/bin/bash
# Download koji RPMs needed when PODMAN_PR_NUM is set.
# Expects FEDORA_VERSION (e.g. f45) and a ./rpms directory (created if missing).
# Soft-fails on missing builds (same behavior as the former inline loops).

fetch_pr_rpms() {
    mkdir -p ./rpms
    if [[ -z "${PODMAN_PR_NUM}" ]]; then
        return 0
    fi
    if [[ -z "${FEDORA_VERSION}" ]]; then
        echo "fetch_pr_rpms: FEDORA_VERSION must be set" >&2
        return 1
    fi

    # Don't fail if koji download-build can't find any rpms
    set +e
    pushd ./rpms >/dev/null
    for pkg in container-selinux crun; do
        for tag in \
            "${FEDORA_VERSION}"-updates-candidate \
            "${FEDORA_VERSION}"-updates-testing \
            "${FEDORA_VERSION}"-updates-testing-pending
        do
            koji download-build --latestfrom="$tag" -a "$(arch)" -a noarch "$pkg"
            if [[ $? -eq 1 ]]; then
                echo "Continuing..."
                continue
            fi
        done
    done
    for pkg in aardvark-dns containers-common netavark; do
        for tag in $(koji list-sidetags --user=packit | grep "${FEDORA_VERSION}"); do
            koji download-build --latestfrom="$tag" -a "$(arch)" -a noarch "$pkg"
            if [[ $? -eq 1 ]]; then
                echo "Continuing..."
                continue
            fi
        done
    done
    rm -f crun-krun*.rpm crun-wasm*.rpm
    popd >/dev/null
    set -e
}
