#!/usr/bin/env bash
#
# Build the ChipIntelli CI13XX build image (Nuclei RISC-V GCC 9.2.0 toolchain
# and host build tools; no SDK). Passes the host UID/GID so the container user
# can write build artifacts into a bind-mounted SDK tree without root.
#
#   ./build.sh
#   IMAGE=myuser/chipintelli-ci13xx-build:dev ./build.sh
#   HTTPS_PROXY=http://proxy:3128 ./build.sh
#
# HTTP(S)_PROXY, NO_PROXY and ALL_PROXY from the environment are forwarded to
# the build. Extra arguments are forwarded to `docker build`.
set -euo pipefail

cd "$(dirname "$0")"

IMAGE="${IMAGE:-enix223/chipintelli-ci13xx-build:1.0.0}"
TOOLCHAIN_URL="${TOOLCHAIN_URL:-https://github.com/riscv-mcu/riscv-gnu-toolchain/releases/download/v9.2RC/rv_linux_bare_RC_9.2.0.tar.bz2}"

# Docker does not pass host environment variables to RUN steps on its own.
# These are Docker's predefined proxy build args; apt only reads the lowercase
# forms, so mirror the uppercase ones when the lowercase ones are unset.
proxy_args=()
for var in HTTP_PROXY http_proxy HTTPS_PROXY https_proxy NO_PROXY no_proxy ALL_PROXY all_proxy; do
    if [ -n "${!var:-}" ]; then
        proxy_args+=(--build-arg "${var}=${!var}")
    fi
done
for var in HTTP_PROXY HTTPS_PROXY NO_PROXY ALL_PROXY; do
    lc="$(printf '%s' "${var}" | tr '[:upper:]' '[:lower:]')"
    if [ -n "${!var:-}" ] && [ -z "${!lc:-}" ]; then
        proxy_args+=(--build-arg "${lc}=${!var}")
    fi
done

docker build \
    --platform linux/amd64 \
    --build-arg "USER_ID=$(id -u)" \
    --build-arg "GROUP_ID=$(id -g)" \
    --build-arg "TOOLCHAIN_URL=${TOOLCHAIN_URL}" \
    ${proxy_args[@]+"${proxy_args[@]}"} \
    -f Dockerfile \
    -t "${IMAGE}" \
    "$@" \
    .

echo
echo "Image built: ${IMAGE}"
echo "Start a shell with:  ./run.sh"
echo "Build the SDK with:  ./run.sh bash -lc 'cd projects/offline_asr_llm_aiot_uart_sample/project_file && make'"
