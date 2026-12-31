# Build environment for ChipIntelli CI13XX SDKs (CI1302 and the other CI13XX
# chips).
#
# The SDK itself is NOT baked into the image. Mount it at /sdk when running:
#
#   SDK_ROOT=/path/to/CI13XX_SDK_LLM_AIOT_V3.1.12 ./run.sh
#
# The image contains the Nuclei RISC-V GNU toolchain (GCC 9.2.0, binary prefix
# riscv-nuclei-elf-), which is the compiler family the CI13XX SDK expects:
# utils/common_head.mk sets CC_PREFIX := riscv-nuclei-elf-. The prebuilt
# libraries shipped with the SDK (libs/linux/*.a) were also built with GCC
# 9.2.0, so this is the matching toolchain version.
#
# The toolchain binaries are x86-64 Linux ELF executables, so the image (and
# the host running it) must be linux/amd64.
#
# The image also ships the vendor serial burner (ci_serial_tool_cli_linux) so
# UART flashing can run inside the container; pass the serial device through
# with `docker run --device /dev/ttyUSB0 ...`.
# syntax=docker/dockerfile:1

FROM ubuntu:22.04

ARG DEBIAN_FRONTEND=noninteractive
ARG TOOLCHAIN_URL=https://github.com/riscv-mcu/riscv-gnu-toolchain/releases/download/v9.2RC/rv_linux_bare_RC_9.2.0.tar.bz2
# Match the host user so files created in the mounted SDK stay host-owned.
ARG USER_ID=1000
ARG GROUP_ID=1000

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]

# make plus the shell utilities the SDK Makefiles call. libncurses5/libtinfo5
# are runtime dependencies of the SDK-bundled tools/lame binary, which the
# voice target uses to convert wav prompts to mp3; jammy still ships them in
# universe.
RUN apt-get update && apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        bzip2 \
        xz-utils \
        make \
        file \
        git \
        sed \
        gawk \
        findutils \
        coreutils \
        unzip \
        zip \
        less \
        vim-tiny \
        zlib1g \
        libncurses5 \
        libtinfo5 \
    && rm -rf /var/lib/apt/lists/*

# Nuclei RISC-V GNU toolchain (GCC 9.2.0, newlib bare-metal). The archive's
# top-level directory is versioned (rv_linux_bare_YYYYMMDDHHMM), so flatten it
# into /opt/nuclei. The toolchain is relocatable and resolves its sysroot
# relative to the bin directory, so the layout must be preserved.
RUN tmp="$(mktemp -d)" \
    && curl -fsSL "${TOOLCHAIN_URL}" -o "${tmp}/toolchain.tar.bz2" \
    && mkdir -p /opt/nuclei \
    && tar -xjf "${tmp}/toolchain.tar.bz2" -C /opt/nuclei --strip-components=1 \
    && rm -rf "${tmp}" \
    && test -x /opt/nuclei/bin/riscv-nuclei-elf-gcc \
    && /opt/nuclei/bin/riscv-nuclei-elf-gcc --version

COPY scripts/entrypoint.sh /usr/local/bin/entrypoint.sh
# ChipIntelli serial burner (CI13XX UART bootloader protocol). It talks to a
# serial device, so the host must pass it into the container at run time, e.g.
#   docker run --device /dev/ttyUSB0 ... ci_serial_tool_cli_linux -h
COPY tools/ci_serial_tool_cli_linux /usr/local/bin/ci_serial_tool_cli_linux
RUN chmod 755 /usr/local/bin/entrypoint.sh /usr/local/bin/ci_serial_tool_cli_linux

# Non-root user matching the host's UID/GID (passed by build.sh).
RUN groupadd --gid "${GROUP_ID}" dev \
    && useradd --uid "${USER_ID}" --gid "${GROUP_ID}" \
               --create-home --shell /bin/bash dev

# CHIP_NAME is only read by utils/firmware_pack.sh (the `make firmware`
# target); default it to the chip this image targets.
ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    NUCLEI_TOOLCHAIN=/opt/nuclei \
    CHIP_NAME=CI1302 \
    PATH="/opt/nuclei/bin:${PATH}"

USER dev
WORKDIR /sdk

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["bash"]
