#!/bin/sh
# Deprecated: LuCI feed patching is no longer required.
# Select optional package "LuCI -> Applications -> luci-app-rtl9617c-status-temp"
# in make menuconfig (or install via apk/opkg) instead.
cat <<'MSG'
Note: apply-luci-patches.sh is deprecated and no longer needed.
LuCI Status Overview SoC temperature is now provided by the optional package:
  LuCI -> Applications -> luci-app-rtl9617c-status-temp
It works on both OpenWrt and ImmortalWrt without patching feeds/luci.
MSG
exit 0
