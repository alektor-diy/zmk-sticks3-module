#!/usr/bin/env bash
set -euo pipefail
module=$(cd "$(dirname "$0")" && pwd)
ws=${WEST_WORKSPACE:?Set WEST_WORKSPACE to the Stage 1 west workspace}
role=${1:?Specify central, xiao-plus, or peripheral}
config="$role"
extra_conf=()
layout_args=()
case "$role" in
    central) board=nrf52840dk/nrf52840 ;;
    xiao-plus)
        board=xiao_nrf52840_plus/nrf52840
        config=central
        extra_conf+=("$module/config/xiao-plus.conf")
        ;;
    peripheral) board=sticks3_k150/esp32s3/procpu ;;
    *) exit 2 ;;
esac
if [[ "$role" != peripheral ]]; then
    layout_args=(-DKEYMAP_FILE="$module/config/stage1.keymap"
                 -DDTC_OVERLAY_FILE="$module/config/$config.overlay")
fi
cd "$ws"
export Zephyr_DIR="$ws/zephyr/share/zephyr-package/cmake"
west build -p always -s zmk/app -b "$board" -d "build-$role" -- \
    -DZMK_EXTRA_MODULES="$module;$ws/modules/lib/lvgl" "${layout_args[@]}" \
    -DEXTRA_CONF_FILE="$module/config/$config.conf${extra_conf[0]:+;${extra_conf[0]}}" \
    -DUSER_CACHE_DIR="$ws/.cache"
