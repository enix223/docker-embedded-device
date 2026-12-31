# docker-embedded-device

Reproducible Docker build environments for embedded device SDKs, so the vendor
toolchain never has to be installed on the host.

The repository currently contains:

- JieLi (Jieli Tech) SDK images under [`jieli/`](jieli/)
- a ChipIntelli CI13XX build environment (CI1302 and the other CI13XX chips)
  under [`chipintelli/`](chipintelli/)

| Image | Contents | Disk usage |
| --- | --- | --- |
| `enix223/jieli-build:1.0.0` | Ubuntu 22.04 + JieLi Linux toolchain (pi32v2 clang) + Linux post-build tools | ~0.9 GB |
| `enix223/jieli-ac63-sdk:1.0.0` | `jieli-build` + AC63 BT SDK, patched for Linux builds | ~4.5 GB |
| `enix223/jieli-ac791-sdk:1.0.0` | `jieli-build` + AC79 AIoT SDK, upstream unpatched | ~4.3 GB |
| `enix223/jieli-ac792-sdk:1.0.0` | `jieli-build` + AC792N SDK, upstream unpatched | ~4.8 GB |
| `enix223/chipintelli-ci13xx-build:1.0.0` | Ubuntu 22.04 + Nuclei RISC-V GCC 9.2.0 (`riscv-nuclei-elf-`) + build tools + CI13XX serial burner (`ci_serial_tool_cli_linux`); no SDK | ~0.6 GB |

All images are `linux/amd64` only: the toolchain binaries are x86-64 Linux ELF
executables. Docker can emulate them on ARM hosts, but builds will be slow.

## Layout

```
.
├── deploy.sh               # build and push the images to GHCR
├── chipintelli/
│   └── CI13XX/
│       ├── Dockerfile          # toolchain + build tools + burner; SDK mounted at run time
│       ├── build.sh            # builds the image
│       ├── run.sh              # runs it with an SDK mounted at /sdk
│       ├── scripts/entrypoint.sh
│       └── tools/ci_serial_tool_cli_linux  # vendor UART burner
└── jieli/
    ├── Dockerfile              # base image: toolchain + post-build tools
    ├── Dockerfile.ac63         # AC63 SDK image
    ├── Dockerfile.ac791        # AC791 SDK image
    ├── Dockerfile.ac792        # AC792 SDK image
    ├── build.sh                # builds the base image
    ├── build-ac63.sh           # builds the AC63 image
    ├── build-ac791.sh          # builds the AC791 image
    ├── build-ac792.sh          # builds the AC792 image
    ├── run.sh                  # base image with a host SDK mounted at /sdk
    ├── run-ac63.sh             # AC63 image shell
    ├── run-ac791.sh            # AC791 image shell
    ├── run-ac792.sh            # AC792 image shell
    ├── patches/ac63-linux-build/   # Linux build fixes applied to the AC63 SDK
    └── scripts/                # entrypoint + stand-ins for Jieli IDE helpers
```

## Requirements

- Docker Engine with BuildKit enabled (the JieLi Dockerfiles use the
  `docker/dockerfile:1` syntax; all builds use `--platform linux/amd64`)
- About 20 GB of free disk space for the images and build cache
- Network access to:
  - `pkgman.jieliapp.com` — JieLi Linux toolchain and post-build tools
  - `gitee.com` — JieLi SDK sources (cloned during the image build)
  - `github.com` / `objects.githubusercontent.com` — Nuclei RISC-V toolchain
    for the ChipIntelli image

## Build

### JieLi

Build the base image first; all JieLi SDK images use it as their `FROM`:

```bash
cd jieli
./build.sh          # enix223/jieli-build:1.0.0

./build-ac63.sh     # enix223/jieli-ac63-sdk:1.0.0
./build-ac791.sh    # enix223/jieli-ac791-sdk:1.0.0
./build-ac792.sh    # enix223/jieli-ac792-sdk:1.0.0
```

Each SDK image shallow-clones the SDK from Gitee at build time, so rebuilding
the image is how you update the SDK. The build scripts accept environment
variables:

| Variable | Used by | Default |
| --- | --- | --- |
| `IMAGE` | all build scripts | tag shown in the table above |
| `BASE_IMAGE` | `build-ac63.sh`, `build-ac791.sh`, `build-ac792.sh` | `enix223/jieli-build:1.0.0` |
| `SDK_REPO` | SDK build scripts | the corresponding Gitee HTTPS URL |
| `SDK_BRANCH` | SDK build scripts | `master` (AC63), `release/AC79NN_SDK_V1.2.0` (AC791), `release/AC792N_SDK_V3` (AC792) |
| `TOOLCHAIN_URL`, `POSTBUILD_URL` | `build.sh` | JieLi package server URLs |

Examples:

```bash
# Build a specific SDK release
SDK_BRANCH=release/AC79NN_SDK_V1.1.0 ./build-ac791.sh
SDK_BRANCH=release/AC792N_SDK_V2   ./build-ac792.sh

# Build with a custom tag
IMAGE=myuser/jieli-ac791-sdk:dev ./build-ac791.sh
```

Extra arguments are passed through to `docker build`, e.g.
`./build-ac791.sh --no-cache`.

### ChipIntelli CI13XX

The CI13XX image is standalone (no base image) and contains the build
environment plus the vendor serial burner
(`/usr/local/bin/ci_serial_tool_cli_linux`); the SDK is mounted at run time.

```bash
cd chipintelli/CI13XX
./build.sh          # enix223/chipintelli-ci13xx-build:1.0.0
```

| Variable | Default |
| --- | --- |
| `IMAGE` | `enix223/chipintelli-ci13xx-build:1.0.0` |
| `TOOLCHAIN_URL` | Nuclei RISC-V GCC 9.2.0 Linux release (`rv_linux_bare_RC_9.2.0.tar.bz2`) |

Extra arguments are passed through to `docker build`. Proxy variables from
the environment are forwarded automatically (the uppercase forms are also
passed in lowercase, which is what `apt` reads):

```bash
HTTPS_PROXY=http://proxy:3128 ./build.sh
# If apt also needs the proxy:
HTTP_PROXY=http://proxy:3128 HTTPS_PROXY=http://proxy:3128 ./build.sh
```

### SDK build notes

- **AC63** — the image applies the patches in
  `patches/ac63-linux-build/`, which rework the post-build download flow and
  make the SDK build on Linux without Jieli's IDE.
- **AC791 / AC792** — the images are based on the unpatched upstream SDK. The
  upstream Linux Makefile flow compiles and links `sdk.elf`, but its generated
  post-build script expects to run inside `cpu/<chip>/tools` (and AC792 also
  needs a `ROOT` variable the Makefile never defines). The images supply a
  small `/opt/utils/jl-post-build` shim, wired up through `MAKEFLAGS`, that
  handles this without modifying the SDK sources. `make` therefore succeeds,
  but produces `sdk.elf` and report files, not a flashable image
  (`app.bin` / `jl_isd.fw`). For flashing, use the SDK's `download_linux.c`
  flow or Jieli's IDE.
- **ChipIntelli CI13XX** — the image ships the Nuclei RISC-V GCC 9.2.0
  toolchain whose binary prefix (`riscv-nuclei-elf-`) is the one
  `utils/common_head.mk` expects, and whose GCC version matches the SDK's
  prebuilt `libs/linux/*.a`. Running `make` in a project's `project_file/`
  directory compiles, links and produces the ELF plus `[0]code.bin`;
  `make firmware CHIP_NAME=CI1302` additionally packs
  `firmware/Firmware_2.0.0.bin`. Two Windows-archive quirks are handled by
  `run.sh` through read-only overlays, without touching the checkout: the
  bundled `tools/lame` lacks its executable bit, and the `utils/*.sh` helpers
  have CRLF line endings that `dash` cannot parse.

## Run

The SDK images have the SDK baked in: `/opt/ac63-sdk` for AC63,
`/opt/ac791-sdk` for AC791, and `/opt/ac792-sdk/sdk` for AC792 (that repository
keeps the buildable tree in its `sdk/` subdirectory). The run scripts start in
the correct directory:

```bash
cd jieli

./run-ac63.sh                                  # interactive shell
./run-ac63.sh make ac632n_spp_and_le

./run-ac791.sh
./run-ac791.sh make ac791n_demo_demo_hello
./run-ac791.sh make ac791n_wifi_camera -j$(nproc)

./run-ac792.sh
./run-ac792.sh make ac792n_demo_demo_hello
```

The run scripts accept `MOUNTS` for extra bind mounts:

```bash
MOUNTS="-v $PWD/out:/out" ./run-ac791.sh
```

The base image has no SDK baked in; mount one at `/sdk`:

```bash
SDK_ROOT=$HOME/source ./run.sh                       # ~/source mounted at /sdk
SDK_ROOT=$HOME/source ./run.sh make -C /sdk/ac791-sdk ac791n_demo_demo_hello
```

### ChipIntelli CI13XX

The CI13XX image also has no SDK baked in. `run.sh` mounts a checkout at
`/sdk`; it defaults to the SDK next to this repository, and `SDK_ROOT`
overrides that path:

```bash
cd chipintelli/CI13XX

./run.sh                                    # interactive shell in /sdk
./run.sh bash -lc 'cd projects/offline_asr_llm_aiot_uart_sample/project_file && make -j$(nproc)'

SDK_ROOT=/path/to/CI13XX_SDK_LLM_AIOT_V3.1.12 ./run.sh
```

`CHIP_NAME` defaults to `CI1302` in the image; `make firmware` packs the
flash image into the project's `firmware/` directory:

```bash
./run.sh bash -lc 'cd projects/offline_asr_llm_aiot_uart_sample/project_file && make firmware'
```

The vendor burner is on `PATH` in the image (`ci_serial_tool_cli_linux`). Pass
the serial device into the container with `MOUNTS` to flash over UART0:

```bash
MOUNTS="--device /dev/ttyUSB0" ./run.sh \
    ci_serial_tool_cli_linux -n /dev/ttyUSB0 -c CI1302 -b 921600 -w \
    -f /sdk/projects/offline_asr_llm_aiot_uart_sample/firmware/Firmware_2.0.0.bin
```

The tool talks to the CI1302 ROM bootloader, so power-cycle the target board
while it waits. If the device node is not world-writable, add the device's
group to `MOUNTS` as well (e.g. `--group-add 20` for `dialout`).

## Pushing the images to GHCR

The images can be published to the GitHub Container Registry as
`ghcr.io/enix223/<name>:<tag>`.

The root-level [`deploy.sh`](deploy.sh) automates the build-and-push flow:

```bash
./deploy.sh                 # build and push everything, base first
./deploy.sh ac791           # one target only
./deploy.sh ci13xx          # the ChipIntelli image only
./deploy.sh --push-only     # push existing local images, no rebuild
TAG=2.0.0 ./deploy.sh       # custom tag
./deploy.sh --help
```

When you add a new SDK, add one line to the `IMAGES` table at the top of
`deploy.sh` (plus its build script, e.g. `jieli/build-ac793.sh` or
`chipintelli/<series>/build.sh`). The table's fourth field names the base
image, or is empty for standalone images. The steps below are the manual
equivalent.

### 1. Authenticate

Create a GitHub personal access token (classic) with `write:packages`
(and `read:packages` if you also want to pull private images; add
`delete:packages` if you need to delete versions). A fine-grained token works
too if it grants Packages read/write. Then log in — GitHub passwords do not
work for the registry:

```bash
export CR_PAT=ghp_xxxxxxxxxxxxxxxxxxxx
echo "$CR_PAT" | docker login ghcr.io -u enix223 --password-stdin
```

### 2. Build directly for GHCR (recommended)

Tagging the images at build time avoids maintaining two sets of local tags.
Push the base image first; the SDK images reference it through `BASE_IMAGE`.

```bash
cd jieli
GHCR=ghcr.io/enix223

IMAGE=${GHCR}/jieli-build:1.0.0 ./build.sh
docker push ${GHCR}/jieli-build:1.0.0

BASE_IMAGE=${GHCR}/jieli-build:1.0.0 \
IMAGE=${GHCR}/jieli-ac791-sdk:1.0.0 ./build-ac791.sh
docker push ${GHCR}/jieli-ac791-sdk:1.0.0

# Same pattern for AC63 and AC792:
BASE_IMAGE=${GHCR}/jieli-build:1.0.0 \
IMAGE=${GHCR}/jieli-ac63-sdk:1.0.0 ./build-ac63.sh
docker push ${GHCR}/jieli-ac63-sdk:1.0.0

BASE_IMAGE=${GHCR}/jieli-build:1.0.0 \
IMAGE=${GHCR}/jieli-ac792-sdk:1.0.0 ./build-ac792.sh
docker push ${GHCR}/jieli-ac792-sdk:1.0.0

# The ChipIntelli image is standalone:
cd ../chipintelli/CI13XX
IMAGE=${GHCR}/chipintelli-ci13xx-build:1.0.0 ./build.sh
docker push ${GHCR}/chipintelli-ci13xx-build:1.0.0
```

### 3. Or re-tag existing local images

If the images are already built with their default names:

```bash
GHCR=ghcr.io/enix223

for name in jieli-build jieli-ac63-sdk jieli-ac791-sdk jieli-ac792-sdk \
            chipintelli-ci13xx-build; do
    docker tag "enix223/${name}:1.0.0" "${GHCR}/${name}:1.0.0"
    docker push "${GHCR}/${name}:1.0.0"
done
```

Pushing an SDK image uploads all of its layers, including the base image's,
so consumers can `docker pull` it without pulling the base separately. The
base is pushed too so that other builds can use it as `FROM`.

The registry name must be lower-case. `enix223` already is; keep that in mind
if you change the namespace.

### 4. Package visibility

The first push creates a private package by default. To make it public, open
your GitHub profile → **Packages** → select the package → **Package settings**
→ **Change visibility** → **Public**. With the `gh` CLI:

```bash
gh api --method PATCH /user/packages/container/jieli-ac791-sdk \
    -f visibility=public
```

Optionally link each package to this repository so it appears under the repo's
Packages tab and inherits its permissions. Add the standard source label when
building (the build scripts pass extra arguments to `docker build`):

```bash
./build-ac791.sh \
    --label org.opencontainers.image.source=https://github.com/enix223/docker-embedded-device
```

### 5. Pull and use

```bash
docker pull ghcr.io/enix223/jieli-ac791-sdk:1.0.0

IMAGE=ghcr.io/enix223/jieli-ac791-sdk:1.0.0 \
    ./run-ac791.sh make ac791n_demo_demo_hello

docker pull ghcr.io/enix223/chipintelli-ci13xx-build:1.0.0

IMAGE=ghcr.io/enix223/chipintelli-ci13xx-build:1.0.0 \
    SDK_ROOT=/path/to/CI13XX_SDK_LLM_AIOT_V3.1.12 ./chipintelli/CI13XX/run.sh
```

On another machine, run `docker login ghcr.io` first if the package is
private.

### Automating in GitHub Actions

The workflow's built-in `GITHUB_TOKEN` can authenticate to GHCR if the job
requests package write permission:

```yaml
permissions:
  contents: read
  packages: write
```

Then log in with `docker/login-action@v3` (registry `ghcr.io`, username
`${{ github.actor }}`, password `${{ secrets.GITHUB_TOKEN }}`) and build/push
as above. The JieLi builds clone from Gitee and contact
`pkgman.jieliapp.com`; the ChipIntelli build downloads the toolchain from
GitHub releases, so the runner needs outbound network access to all three.
