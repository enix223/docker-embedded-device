#!/usr/bin/env bash
#
# Run the ChipIntelli CI13XX build image with an SDK checkout mounted at /sdk.
#
#   ./run.sh                                         # interactive shell in /sdk
#   ./run.sh bash -lc 'cd projects/offline_asr_llm_aiot_uart_sample/project_file && make'
#   SDK_ROOT=/path/to/CI13XX_SDK_LLM_AIOT_V3.1.12 ./run.sh
#   MOUNTS="-v $PWD/out:/out" ./run.sh               # extra docker mounts
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"

# Default to the layout used on the development host, where the SDK checkout
# sits next to this repository:
#   <source>/docker-embedded-device/chipintelli/CI13XX/   <- this script
#   <source>/chipintelli/CI13XX_SDK_LLM_AIOT_V3.1.12/
SDK_ROOT="${SDK_ROOT:-$(cd "${here}/../../.." && pwd)/chipintelli/CI13XX_SDK_LLM_AIOT_V3.1.12}"
IMAGE="${IMAGE:-enix223/chipintelli-ci13xx-build:1.0.0}"

if [ ! -d "${SDK_ROOT}" ]; then
    echo "run: SDK_ROOT is not a directory: ${SDK_ROOT}" >&2
    echo "run: set SDK_ROOT to a CI13XX SDK checkout, e.g." >&2
    echo "run:   SDK_ROOT=/path/to/CI13XX_SDK_LLM_AIOT_V3.1.12 $0" >&2
    exit 1
fi

cache_dir="${XDG_CACHE_HOME:-${HOME}/.cache}/chipintelli-docker"
mkdir -p "${cache_dir}"
extra_mounts=()

# overlay <path relative to the SDK> <file in the cache dir>
# Bind-mounts the cached file over its counterpart in the checkout. The SDK is
# mounted read-write; overlays keep it unmodified for git.
overlay() {
    extra_mounts+=(-v "${cache_dir}/$2:/sdk/$1:ro")
}

# The SDK ships tools/lame (used by the voice target to convert wav prompts to
# mp3) without the executable bit, and the Makefile invokes it by absolute
# path.
if [ -f "${SDK_ROOT}/tools/lame" ] && [ ! -x "${SDK_ROOT}/tools/lame" ]; then
    cp -f "${SDK_ROOT}/tools/lame" "${cache_dir}/lame"
    chmod +x "${cache_dir}/lame"
    overlay tools/lame lame
fi

# The SDK archive is distributed as a Windows ZIP, so its shell scripts have
# CRLF line endings and dash refuses to parse them. Overlay LF copies instead
# of converting the checkout in place.
for rel in utils/firmware_pack.sh utils/firmware_pack_ota.sh; do
    if [ -f "${SDK_ROOT}/${rel}" ] && grep -q $'\r' "${SDK_ROOT}/${rel}"; then
        name="$(basename "${rel}")"
        tr -d '\r' < "${SDK_ROOT}/${rel}" > "${cache_dir}/${name}"
        overlay "${rel}" "${name}"
    fi
done

# MOUNTS is intentionally word-split so it can carry several -v arguments.
# shellcheck disable=SC2086
exec docker run --rm -it \
    --platform linux/amd64 \
    ${MOUNTS:-} \
    -v "${SDK_ROOT}:/sdk" \
    "${extra_mounts[@]}" \
    -w /sdk \
    -e HOME=/home/dev \
    "${IMAGE}" \
    "$@"
