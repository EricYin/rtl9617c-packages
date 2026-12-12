#!/bin/sh
# Deprecated: LuCI feed patching is no longer required.
# Add optional feed https://github.com/crysister/rtl9617c-toys and select
# "LuCI -> Applications -> luci-app-rtl9617c-status-temp" instead.
cat <<'MSG'
Note: apply-luci-patches.sh is deprecated and no longer needed.
LuCI Status Overview SoC temperature is now provided by the optional package:
  LuCI -> Applications -> luci-app-rtl9617c-status-temp
in the dedicated community add-ons feed:
  https://github.com/crysister/rtl9617c-toys
It works on both OpenWrt and ImmortalWrt without patching feeds/luci.
MSG
exit 0
