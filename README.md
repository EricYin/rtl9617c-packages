# rtl9617c-packages

OpenWrt / ImmortalWrt package feed aggregating the decoupled Realtek RTL9617C (Taurus) packages (including out-of-tree PE kernel drivers, bare-metal firmware, and LuCI apps). All packages are included as Git submodules pointing to their standalone source repositories:

| Package | Upstream Repository | Notes |
| --- | --- | --- |
| `rtl9617c-pon-control` | https://github.com/crysister/rtl9617c-pon-control | PON control daemon & CLI |
| `luci-app-rtl9617c-pon` | https://github.com/crysister/luci-app-rtl9617c-pon | LuCI PON management UI |
| `luci-app-rtl9617c-qos` | https://github.com/crysister/luci-app-rtl9617c-qos | LuCI QoS / Offload / DoS / Mirror UI (v1; mutually exclusive with `qos-v2`) |
| `luci-app-rtl9617c-qos-v2` | https://github.com/crysister/luci-app-rtl9617c-qos-v2 | Smart Hardware SQM v2 Cockpit + out-of-tree `kmod-rtl9617c-dpi` first-packet L7 DPI & RTT Autorate (mutually exclusive with v1) |
| `rtl9617c-pe-offload` | https://github.com/crysister/rtl9617c-pe-offload | Out-of-tree `kmod-rtl9617c-pe` + Taroko MIPS-I PE bare-metal firmware & `ubus` backend |
| `luci-app-rtl9617c-pe` | https://github.com/crysister/luci-app-rtl9617c-pe | LuCI PE0/PE1 dashboard & one-click controls |
| `rtl9617c-wfo` | https://github.com/crysister/rtl9617c-wfo | Out-of-tree `kmod-rtl9617c-wfo` + source-built `rtl9617c-wfo-firmware` (`pe-radio.bin`) for multi-SSID `rtw89` Wi-Fi hardware offload |
| `openwrt-fttr` | https://github.com/LazuliKao/openwrt-fttr (`feat/tianyi-tyfza1`) | Pure-Rust FTTR OLT controller (`openwrt-fttr`: `fttrd`/`fttrctl`) + out-of-tree `kmod-tyfza1-cane-fpga` (`/dev/fpga_mdio`) for Tianyi TYFZA1 Cane 2.5G FPGA |
| `luci-app-fttr` | https://github.com/crysister/luci-app-rtl9617c-fttr (`package`) | Zero-Node prebuilt LuCI FTTR management UI styled to match the RTL9617C Vantage/Argon/Bootstrap design system |
| `rtl9617c-fxs` | https://github.com/crysister/rtl9617c-fxs | Native ARM64 ZSI FXS/POTS driver (`kmod-rtl9617c-fxs`, `/dev/fxs0` + ALSA `hw:0,0`, PE0/PE1 free), CLI/ubus (`rtl9617c-fxs-tools`), LuCI dashboard (`luci-app-rtl9617c-fxs`), and optional retro 56k V.92/V.90 dial-up PPP server (`rtl9617c-fxs-v90d`, unselected by default) |

> Core SoC kernel drivers, DTS, patches, and driver host unit tests stay in the OpenWrt / ImmortalWrt target tree (`target/linux/rtl9617c/`). Every package in this feed is decoupled so it builds cleanly on both `https://github.com/lyq1996/rtl9617c-openwrt` and `https://github.com/crysister/rtl9617c-immortalwrt` without requiring main-tree kernel patches, extra `config-6.18` selections, or third-party feeds.

## Main-Tree Decoupling & Compatibility

- **Zero third-party feed lock-in**: `luci-app-rtl9617c-pon` no longer hard-depends on `luci-theme-argon` / `luci-i18n-argon-config-zh-cn` (auto-applies Argon only if installed).
- **Out-of-tree PE driver (`kmod-rtl9617c-pe`)**: `rtl9617c-pe-offload` builds `rtl9617c-pe.ko` completely out-of-tree against stock RTL9617C kernels/DTBs (no DTS edits, no main-tree patches) and installs the prebuilt `firmware/pe-offload.bin` by default (pass `RTL9617C_PE_REBUILD_FW=1` to rebuild firmware with MIPS-capable `clang`/`lld`).
- **Out-of-tree Wi-Fi Hardware Offload (`kmod-rtl9617c-wfo` & `rtl9617c-wfo-firmware`)**: `rtl9617c-wfo` builds `rtl9617c-wfo.ko` out-of-tree and attaches dynamically to `rtw89` through the pure Linux kernel registration ABI (`<linux/rtl9617c-wfo.h>`, without leaking `mac80211`/backports structs), supporting full multi-SSID uplink and downlink offload across AP and STA VIFs as well as clean runtime attach/detach (`rmmod rtl9617c-wfo`). `pe-radio.bin` is **always compiled from source** during package build using MIPS32-capable `clang`, `ld.lld`, `llvm-objcopy` (17/18/19 or unversioned), and `python3` (for Taroko ISA validation via `check_pe_isa.py`).
- **Tianyi TYFZA1 FTTR (`openwrt-fttr`, `kmod-tyfza1-cane-fpga`, `luci-app-fttr`)**: `kmod-tyfza1-cane-fpga` (`@TARGET_rtl9617c`) provides a thin fail-closed `/dev/fpga_mdio` driver for Cane 2.5G FPGA MDIO Clause-22 transport, GPIO reset/status, NVMEM calibration readback, and DW-SPI0 bitstream streaming (zero closed blobs, zero `/dev/mem`, zero legacy sysfs GPIO, zero uplink `pon0` hijacking). On `TARGET_rtl9617c`, `openwrt-fttr` automatically selects the `tianyi-tyfza1` backend and disables Airoha-only NPU/FMCS options. `luci-app-fttr` tracks the zero-Node prebuilt `package` branch (`PKG_NAME:=luci-app-fttr`).
- **Native ARM64 FXS Telephony & Optional 56k Dial-Up (`rtl9617c-fxs`)**: `kmod-rtl9617c-fxs` drives Cortina `SSP0` + `DMA_SSP` + `PER_SPI` ZSI directly from ARM64 Linux for Microsemi `Le9641`/`Le9643` ONTs (such as Youhua PT1500-H10) without using MIPS `dsp.img`, keeping PE0/PE1 100% free for network offload and WFO. Works with both DT binding (respecting `status = "disabled"` on PT1500-H01) and stock RTL9617C DTBs (gracefully returning `-ENODEV` on non-FXS hardware). The retro 56k dial-up PPP server (`rtl9617c-fxs-v90d`) is decoupled as a separate optional package (unselected by default in `menuconfig`, disabled in UCI by default) so the RJ11 port stays dedicated to real-world VoIP/telephony unless opted in.
- **Auto-selected QoS kernel modules**: `luci-app-rtl9617c-qos` pulls standard OpenWrt `+tc +kmod-sched-flower +kmod-sched-act-police +kmod-sched-mqprio`, so upstream trees that did not enable those `CONFIG_NET_SCH_*`/`CLS_*`/`ACT_*` options in `config-6.18` build them automatically as modules (and built-in trees like `rtl9617c-immortalwrt` satisfy them via `modules.builtin`). Optional NI/FE/crypto/ETS kernel extensions are probed at runtime and degrade gracefully when absent.
- **Target scoping**: All packages carry `@TARGET_rtl9617c`, so adding this feed will never break non-`rtl9617c` targets or emit Kconfig unmet-dependency warnings. `luci-app-rtl9617c-qos` (v1) and `luci-app-rtl9617c-qos-v2` (v2) declare `CONFLICTS` so only one is installed at a time.

## Usage

Add the feed to your `feeds.conf.default`:

```
src-git rtl9617c https://github.com/crysister/rtl9617c-packages.git
```

Update and install (OpenWrt `scripts/feeds` automatically initializes Git submodules):

```sh
./scripts/feeds update rtl9617c
./scripts/feeds install -a -p rtl9617c
```

> If your main tree already bundles `package/rtl9617c/{rtl9617c-pon-control,luci-app-rtl9617c-pon}` (for example `lyq1996/rtl9617c-openwrt`), the command above installs the additional packages (`luci-app-rtl9617c-qos`, `rtl9617c-pe-offload`, `luci-app-rtl9617c-pe`, `rtl9617c-wfo`) alongside them. Pass `-f` (`./scripts/feeds install -a -f -p rtl9617c`) if you also want to override the bundled PON packages with this feed's versions.

Optional LuCI Overview status patch (adds SoC temperature & TRNG status):

```sh
./feeds/rtl9617c/apply-luci-patches.sh
```
