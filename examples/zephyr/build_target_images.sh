#!/usr/bin/env bash
# Build Zephyr hello_world plus the MCUboot Zephyr port (sysbuild) for the
# Espressif boards used by the esp-self-reflasher examples, then install:
#   boot_swap_download_example/example_bin_dir/mcuboot-<target>.bin
#   boot_swap_download_example/example_bin_dir/zephyr-hello-<target>.signed.bin
#   boot_swap_embedded_example/example_bin_dir/zephyr_hello_<target>.merged.bin
#
# The merged image is what the embedded example copies to the bootloader
# offset: MCUboot at the start, 0xFF padding through the primary slot, then
# the signed hello_world image.
set -eu

ZEPHYR_PROJECT="${ZEPHYR_PROJECT:-${HOME}/zephyrproject}"
ZEPHYR_BASE="${ZEPHYR_BASE:-${ZEPHYR_PROJECT}/zephyr}"
ZEPHYR_SDK_INSTALL_DIR="${ZEPHYR_SDK_INSTALL_DIR:-${HOME}/zephyr-sdk-1.0.1}"
BUILD_ROOT="${BUILD_ROOT:-/tmp/zephyr-hello}"
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
EXAMPLES=$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)

export ZEPHYR_SDK_INSTALL_DIR
export PATH="${ZEPHYR_PROJECT}/.venv/bin:${PATH}"

if [[ ! -x "${ZEPHYR_PROJECT}/.venv/bin/west" ]]; then
    echo "west not found at ${ZEPHYR_PROJECT}/.venv/bin/west" >&2
    exit 1
fi

pack_one() {
    local target=$1
    local board=$2
    local boot_addr=$3
    local slot0_addr=$4
    local boot_max=$5
    local build_dir="${BUILD_ROOT}/${target}"
    local mcuboot_bin="${build_dir}/mcuboot/zephyr/zephyr.bin"
    local signed_bin="${build_dir}/hello_world/zephyr/zephyr.signed.bin"

    echo "=== ${target}: west build -b ${board} --sysbuild ==="
    west build -b "${board}" "${ZEPHYR_BASE}/samples/hello_world" \
        --sysbuild -d "${build_dir}" -p always

    local boot_size signed_size
    boot_size=$(stat -c%s "${mcuboot_bin}")
    signed_size=$(stat -c%s "${signed_bin}")
    if (( boot_size > boot_max )); then
        echo "${target}: MCUboot image is ${boot_size} bytes, boot partition is ${boot_max}" >&2
        exit 1
    fi

    local download_dir="${EXAMPLES}/boot_swap_download_example/example_bin_dir"
    local embedded_dir="${EXAMPLES}/boot_swap_embedded_example/example_bin_dir"
    mkdir -p "${download_dir}" "${embedded_dir}"
    cp "${mcuboot_bin}" "${download_dir}/mcuboot-${target}.bin"
    cp "${signed_bin}" "${download_dir}/zephyr-hello-${target}.signed.bin"

    python3 - "${mcuboot_bin}" "${signed_bin}" "${boot_addr}" "${slot0_addr}" \
        "${embedded_dir}/zephyr_hello_${target}.merged.bin" <<'PY'
import pathlib, sys
boot_path, app_path, boot_addr_s, slot0_s, out_path = sys.argv[1:]
boot_addr = int(boot_addr_s, 0)
slot0 = int(slot0_s, 0)
boot = pathlib.Path(boot_path).read_bytes()
app = pathlib.Path(app_path).read_bytes()
gap = slot0 - boot_addr
if len(boot) > gap:
    raise SystemExit(f"MCUboot ({len(boot)}) does not fit before slot0 gap {gap}")
blob = boot + bytes([0xFF]) * (gap - len(boot)) + app
pathlib.Path(out_path).write_bytes(blob)
print(f"merged {out_path} ({len(blob)} bytes), app at file offset 0x{gap:x}")
PY
}

# target board boot_addr slot0 boot_partition_size
pack_one esp32   esp32_devkitc/esp32/procpu           0x1000 0x20000 0xF000
pack_one esp32s2 esp32s2_devkitc                      0x1000 0x20000 0xF000
pack_one esp32s3 esp32s3_devkitc/esp32s3/procpu       0x0    0x20000 0x10000
pack_one esp32c3 esp32c3_devkitm                      0x0    0x20000 0x10000
pack_one esp32c6 esp32c6_devkitc/esp32c6/hpcore       0x0    0x20000 0x10000
pack_one esp32h2 esp32h2_devkitm                      0x0    0x20000 0x10000

echo "Installed Zephyr hello_world + MCUboot images under ${EXAMPLES}"
