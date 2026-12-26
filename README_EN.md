<div align="center">

# 🚀 rtl9617c-packages

**Full-Stack Open-Source Silicon Package Feed for Realtek Taurus (RTL9617C / RTL9615C / RTL9607DM) — Shared Across OpenWrt & ImmortalWrt**

[简体中文](README.md) | **English**

*GPON / EPON / 10G PON (10G EPON / XG-PON) · Dual 800 MHz PE Bare-Metal Offload · Open-Source Wi-Fi WFO · First-Packet L7 DPI 0% CPU Hardware SQM · FTTR Optical Control · Native ARM64 FXS Telephony & Retro 56k Dial-Up*

[![License: GPL-2.0](https://img.shields.io/badge/License-GPL--2.0-blue.svg)](LICENSE)
[![Target: RTL9617C](https://img.shields.io/badge/Target-Realtek%20RTL9617C%20(Taurus)-brightgreen.svg)](#supported-devices--main-trees)
[![OpenWrt & ImmortalWrt](https://img.shields.io/badge/OpenWrt%20%2F%20ImmortalWrt-Linux%206.18-orange.svg)](#quick-start--build-guide)
[![Submodules: 10](https://img.shields.io/badge/Modules-10%20Decoupled%20Submodules-blueviolet.svg)](#module-catalog--highlights)

</div>

---

## 🌟 Why `rtl9617c-packages`?

Realtek's **Taurus SoC family (RTL9617C / RTL9615C / RTL9607DM)** packs an extraordinary set of hardware engines onto one die: dual/quad-core ARM64 Cortex-A55 CPUs, GPON / EPON / 10G PON MAC, **L2/L3 Hardware Forwarding Engines (FE)**, **L2/L3 Traffic Engineering (TE / POL1 / POL2 / WRED / 8-VoQ)**, an **on-die Crypto Engine**, **two 800 MHz Taroko MIPS Packet Engines (PE0 / PE1)**, and a **ZSI / PCM / ISI voice bus**.

This feed unlocks every piece of that hardware in **100% open-source, cleanly decoupled packages** shared seamlessly between OpenWrt and ImmortalWrt, paired with a unified modern bilingual (English / Simplified Chinese) LuCI experience:

- **🔓 100% Open-Source Native Stack (Zero Vendor Black Boxes)**: Native C11 + Rust PON control plane (OAM / OMCI), source-built Taroko MIPS wireless WFO firmware (`pe-radio-{rx,tx}.bin`) and <32 KiB IMEM wired PE firmware (`pe-offload.bin`), and native ARM64 FXS telephony without closed-source MIPS `dsp.img`.
- **⚡ 0% Steady-State CPU Hardware Pipelines**: Line-rate 10G PON / 2.5G LAN forwarding, first-packet L7 DPI with Delay Gate hardware handoff, per-device & per-app/domain ASIC token buckets, silicon-level 64-slot POL2 behavior audit, and open-source multi-SSID Wi-Fi WFO offload.
- **💎 Unlocks Both 800 MHz PE0 / PE1 Coprocessors**: On wired ONTs, PE0/PE1 run non-exclusive **FQ-CoDel / IPSec ESP / SRv6 / IPTV Multicast / L3QM Direct-RX** with automatic idle clock power-gating (`PD_OFFLOAD`); on wireless ONTs, switch straight into **WFO mode**; and FXS runs natively on ARM64 with **0% PE usage**.
- **🛡️ Cleanly Scoped & Modular**: All Realtek Taurus packages declare `@(TARGET_taurus||TARGET_rtl9617c)` (supporting both ImmortalWrt's `taurus` target and OpenWrt's `rtl9617c` target, while generic FTTR modules support multi-platform builds); optional kernel features probe cleanly at runtime; and non-FXS boards (such as Youhua PT1500-H01) automatically disable the FXS driver and hide its LuCI menu.

---

## 🖼️ Live Hardware Gallery (Youhua PT1500-H10 & Tianyi TYFZA1)

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/en/pon-status.png" alt="ONU Live Optical Link & DDMI Telemetry" width="100%" />
      <p align="center"><b>📡 10G PON Optical Link & A2h BOSA DDMI Telemetry</b><br /><sub>Live 10G EPON (Asymmetric) / XG-PON status, optical power & TRNG entropy</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/pe-dashboard.png" alt="Dual 800 MHz PE0/PE1 Coprocessor Dashboard" width="100%" />
      <p align="center"><b>⚡ Dual 800 MHz Taroko PE0/PE1 Dashboard</b><br /><sub>Non-exclusive FQ-CoDel / IPSec / SRv6 / Multicast, self-test & idle clock gating</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/en/qos-v2-cockpit.png" alt="Smart Hardware SQM v2 Live Cockpit" width="100%" />
      <p align="center"><b>🚀 Smart Hardware SQM v2 Cockpit (DPI + 0% CPU)</b><br /><sub>First-packet TLS/QUIC SNI & OpenAppFilter + hot 8-VoQ weight tuning</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/qos-v2-audit.png" alt="L3TE POL2 Hardware Behavior Audit" width="100%" />
      <p align="center"><b>📊 L3TE POL2 Silicon-Level Behavior Audit</b><br /><sub>64-slot 0% CPU hardware accounting, donut chart, Sankey & SNI log</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/fxs-hardware.png" alt="Native ARM64 FXS Telephony Dashboard" width="100%" />
      <p align="center"><b>☎️ Native ARM64 FXS & ALSA Sound Card (0% PE)</b><br /><sub>Direct Le9641/Le9643 ZSI driver, ALSA hw:0,0, impedance & loopback self-test</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/fxs-v90d.png" alt="Optional Retro 56k Dial-Up & Web Audio Monitor" width="100%" />
      <p align="center"><b>📞 Optional 56k V.92/V.90 Dial-Up + Live Audio Monitor</b><br /><sub>Verified V.90 48000/31200 bps (42.1 dB SNR) with live Web Audio oscilloscope</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/en/fttr-cockpit.png" alt="Tianyi TYFZA1 FTTR Optical Cockpit & Quad BOSA Gauges" width="100%" />
      <p align="center"><b>🔆 FTTR Optical Cockpit & Quad BOSA Gauges (TYFZA1)</b><br /><sub>16-slot optical power budget matrix, GN25L99 quad gauges & pulse spectrum</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/pe-wfo.png" alt="Tianyi TYFZA1 Open-Source Wi-Fi WFO Dual-PE Dashboard" width="100%" />
      <p align="center"><b>📶 Open-Source Wi-Fi WFO Dual-PE Dashboard (TYFZA1)</b><br /><sub>Source-built <code>pe-radio-{rx,tx}.bin</code> across phy0/phy1 — PE0 RX Uplink / PE1 TX Downlink</sub></p>
    </td>
  </tr>
</table>

---

## 🏗️ Full-Stack Architecture

```mermaid
flowchart TB
    subgraph UI["🖥️ Unified Bilingual LuCI Control Plane (Argon / Vantage / Bootstrap)"]
        U_PON["luci-app-rtl9617c-pon<br/>ONU Optical · DDMI · CPUFreq"]
        U_PE["luci-app-rtl9617c-pe<br/>PE0/PE1 Dashboard · Mode Switch"]
        U_QOS["luci-app-rtl9617c-qos-v2 / v1<br/>Hardware SQM · AppLimit · Audit · VPN"]
        U_FTTR["luci-app-fttr<br/>5-Pillar FTTR Cockpit · SVG Topology"]
        U_FXS["luci-app-rtl9617c-fxs<br/>FXS Diagnostics · H.248 · 56k Audio"]
    end

    subgraph CORE["⚙️ Userspace Daemons & Out-of-Tree Kernel Modules"]
        C_PON["rtl9617c-pon-control<br/>pon-oamd / Rust pon-omcid"]
        C_PE["rtl9617c-pe-offload<br/>kmod-rtl9617c-pe + Taroko Bare-Metal FW"]
        C_WFO["rtl9617c-wfo<br/>kmod-rtl9617c-wfo + Source-Built pe-radio-{rx,tx}.bin"]
        C_DPI["kmod-rtl9617c-dpi<br/>First-Packet L7 DPI / Anti-BT / Audit"]
        C_FTTR["openwrt-fttr<br/>Rust fttrd + kmod-tyfza1-cane-fpga"]
        C_FXS["rtl9617c-fxs<br/>kmod-rtl9617c-fxs + Optional fxs-h248d / fxs-v90d"]
    end

    subgraph HW["💎 Realtek Taurus (RTL9617C / 9615C / 9607DM) Silicon Engines"]
        H_PON["GPON / EPON / 10G PON MAC + BOSA"]
        H_FE["L2FE / L3FE / L3TE (POL1/POL2/WRED/8-VoQ) + Crypto"]
        H_PE["Dual 800 MHz Taroko PE0 / PE1"]
        H_WIFI["rtw89 (RTL8852CE / RTL8192XBE)"]
        H_FPGA["Cane 2.5G FTTR FPGA"]
        H_SLIC["SSP0 + DMA_SSP (Le964x / PEF31001 / Si32192)"]
    end

    U_PON --> C_PON --> H_PON
    U_PE --> C_PE --> H_PE
    C_WFO --> H_PE
    C_WFO --> H_WIFI
    U_QOS --> C_DPI --> H_FE
    U_FTTR --> C_FTTR --> H_FPGA
    U_FXS --> C_FXS --> H_SLIC
```

---

## 📦 Module Catalog & Highlights

All modules are maintained in dedicated standalone repositories linked here as Git submodules:

### 📡 Optical Access & System Control
| Submodule | Standalone Repository | Key Selling Points | License |
| :--- | :--- | :--- | :---: |
| `rtl9617c-pon-control` | [crysister/rtl9617c-pon-control](https://github.com/crysister/rtl9617c-pon-control/blob/main/README_EN.md) | Native C11 + Rust PON control suite (`pon-oamd` / `pon-omcid` / `pon-identity` / `pon-status` / `pon-leds`) for GPON / EPON / 10G EPON (Asymmetric) / XG-PON registration & provisioning (actual modes depend on SoC & onboard laser hardware) | GPL-2.0 |
| `luci-app-rtl9617c-pon` | [crysister/luci-app-rtl9617c-pon](https://github.com/crysister/luci-app-rtl9617c-pon/blob/main/README_EN.md) | Full-stack ONU Web UI: A2h optical DDMI telemetry, LOID/SN auth, L2/L3 FE offload visibility, TRNG entropy, and **SoC 6–8 step OPP CPU frequency scaling** | GPL-2.0 |

### ⚡ Dual PE Coprocessors & Wi-Fi Hardware Offload
| Submodule | Standalone Repository | Key Selling Points | License |
| :--- | :--- | :--- | :---: |
| `rtl9617c-pe-offload` | [crysister/rtl9617c-pe-offload](https://github.com/crysister/rtl9617c-pe-offload/blob/main/README_EN.md) | Zero-patch out-of-tree `kmod-rtl9617c-pe` + **100% source-built** Taroko MIPS-I bare-metal firmware (`pe-offload.bin`, <32 KiB IMEM) for FQ-CoDel / IPSec / SRv6 / IPTV Multicast / L3QM Direct-RX with automatic idle clock gating | GPL-2.0 |
| `luci-app-rtl9617c-pe` | [crysister/luci-app-rtl9617c-pe](https://github.com/crysister/luci-app-rtl9617c-pe/blob/main/README_EN.md) | Live dual 800 MHz PE0/PE1 dashboard: utilization bars, 3-mode switcher (Off / Wired Offload / Wi-Fi WFO), online core & crypto self-tests, and one-click power-down | GPL-2.0 |
| `rtl9617c-wfo` | [crysister/rtl9617c-wfo](https://github.com/crysister/rtl9617c-wfo/blob/main/README_EN.md) | Out-of-tree `kmod-rtl9617c-wfo` + **100% source-built `pe-radio-{rx,tx}.bin`**: full multi-SSID AP+STA hardware Wi-Fi offload for `rtw89` with safe dynamic `rmmod` | GPL-2.0 |

### 🚀 Hardware SQM, First-Packet DPI Audit & Silicon Acceleration
| Submodule | Standalone Repository | Key Selling Points | License |
| :--- | :--- | :--- | :---: |
| `luci-app-rtl9617c-qos-v2` | [crysister/luci-app-rtl9617c-qos-v2](https://github.com/crysister/luci-app-rtl9617c-qos-v2/blob/main/README_EN.md) | **(Recommended Flagship, Optional DPI)** Optional `kmod-rtl9617c-dpi` first-packet L7 DPI (disable `WITH_DPI` for zero-DPI pure hardware mode) + 8-VoQ hot tuning + HW TBF/ETS cascade + **POL2 App/Domain hardware limiting & blocking** + **64-slot POL2 Behavior Audit, memory-adaptive RAM buffer, disk-sleep-friendly scheduled WebDAV NAS archival & UDP Syslog export** + Offload / VPN Crypto / DoS / Mirror (`CONFLICTS` with v1) | GPL-2.0 |
| `luci-app-rtl9617c-qos` | [crysister/luci-app-rtl9617c-qos](https://github.com/crysister/luci-app-rtl9617c-qos/blob/main/README_EN.md) | **(Legacy Classic v1 · Deprecated / Maintenance-Only)** Superseded by `qos-v2` with `WITH_DPI=n`; kept only for legacy `.config` compatibility (`CONFLICTS` with v2) | GPL-2.0 |

### 🔆 FTTR Optical Networking (Tianyi TYFZA1)
| Submodule | Standalone Repository | Key Selling Points | License |
| :--- | :--- | :--- | :---: |
| `openwrt-fttr` | [LazuliKao/openwrt-fttr](https://github.com/LazuliKao/openwrt-fttr) (`main`) | Pure-Rust FTTR OLT controller (`fttrd`/`fttrctl`) + fail-closed `kmod-tyfza1-cane-fpga` (`/dev/fpga_mdio`, zero `/dev/mem`, zero `pon0` hijacking); auto-selects `tianyi-tyfza1` on RTL9617C (FPGA & UMM1001M ASIC) | Apache-2.0 / GPL-2.0 |
| `luci-app-fttr` | [crysister/luci-app-rtl9617c-fttr](https://github.com/crysister/luci-app-rtl9617c-fttr/blob/package/README_EN.md) (`package`) | Zero-Node v3.4 5-pillar FTTR control center: 16-slot optical power budget matrix, quad BOSA precision gauges, native SVG topology studio, TR-069/OpenWrt OMCI sync & master subsystem switch | Apache-2.0 |

### 📺 IPTV v2 Fusion Control Center & 0-CPU PE Hardware M2U
| Submodule | Standalone Repository | Key Selling Points | License |
| :--- | :--- | :--- | :---: |
| `luci-app-rtl9617c-iptv-v2` | [crysister/luci-app-rtl9617c-iptv-v2](https://github.com/crysister/luci-app-rtl9617c-iptv-v2/blob/main/README_EN.md) ([Guide](https://github.com/crysister/luci-app-rtl9617c-iptv-v2/blob/main/docs/SETUP_GUIDE.md)) | Unifies L2/L3 hardware multicast (`omcproxy` + L3FE MCE) with Telecom/Unicom DHCP Option 60/61/121 auth & isolated routing, bundles all HTTP/TCP unicast proxy engines (`rtl9617c-iptv-msd` + `rtp2httpd` + `msd_lite` + `udpxy`), and Taroko PE0/PE1 **0% ARM CPU 1-to-N M2U hardware offload** (`rtl9617c-iptv-m2u-joiner`) | GPL-2.0-or-later |

### 🔀 Unified Multi-WAN, Port/VLAN Binding & Policy Steering
| Submodule | Standalone Repository | Key Selling Points | License |
| :--- | :--- | :--- | :---: |
| `luci-app-rtl9617c-multiwan` | [crysister/luci-app-rtl9617c-multiwan](https://github.com/crysister/luci-app-rtl9617c-multiwan/blob/main/README_EN.md) ([Guide](https://github.com/crysister/luci-app-rtl9617c-multiwan/blob/main/docs/SETUP_GUIDE.md)) | Unified PON (`pon0`) & Ethernet (`eth*`) multi-dial, bridge, and hybrid service controller (`Network → Multi-WAN & Service Orchestrator`): dual Consumer Scene Mode & Pro Mode NOC Workbench, zoomable/fullscreen live traffic topology canvas, **interactive 1D-TCN dilated causal convolution path graph**, same-VLAN `macvlan` hardware offload & FE budget telemetry, Auto-Pilot probing, failover & policy steering | GPL-2.0-or-later |

### ☎️ Native ARM64 FXS Telephony, H.248 Voice Gateway & Optional Retro 56k Dial-Up
| Submodule | Standalone Repository | Key Selling Points | License |
| :--- | :--- | :--- | :---: |
| `rtl9617c-fxs` | [crysister/rtl9617c-fxs](https://github.com/crysister/rtl9617c-fxs/blob/main/README_EN.md) | Native ARM64 `Le9641`/`Le9643` ZSI, `PEF31001` PCM & `Si32192-FM1` ISI driver (`/dev/fxs0` + ALSA `hw:0,0`, **0% PE0/PE1 usage**, auto-disabled on PT1500-H01), `fxs-bridge` tools, LuCI dashboard, plus **optional pure-C11 zero-Python H.248/MEGACO & SIP voice gateways (`rtl9617c-fxs-h248` / `rtl9617c-fxs-sip`)** and **unselected-by-default retro 56k V.92/V.90 dial-up PPP server (`rtl9617c-fxs-v90d`)** | GPL-2.0 |

---

## 🖥️ Supported Devices & Main Trees

> Core SoC kernel drivers, DTS, patches, and host unit tests live in the OpenWrt / ImmortalWrt main trees below; this feed works seamlessly with both:

| Main Tree Repository | Role | Verified Hardware |
| :--- | :--- | :--- |
| [**lyq1996/rtl9617c-openwrt**](https://github.com/lyq1996/rtl9617c-openwrt) | **OpenWrt main tree** (`refactor` branch, Linux 6.18; pre-configures this feed in `feeds.conf.default`) | **Youhua PT1500-H10 / H01 2.5G (RTL9617C)**, **PT1570-H10-CU / R10-4GE**, **Tianyi TYFZA1 2.5G / 4GE (FPGA & UMM1001M)**, **Tianyi TYFCA1 2.5G (RTL9607DM)** |
| [**crysister/rtl9617c-immortalwrt**](https://github.com/crysister/rtl9617c-immortalwrt) | **ImmortalWrt main tree** (`master` branch; pre-integrated with full QoS/PE/FXS/FTTR support) | Same Realtek Taurus (RTL9617C / 9615C / 9607DM) family including **Generic X67S (RTL9615C dual-core)** |

---

## 🚀 Quick Start & Build Guide

> [!IMPORTANT]
> **Required Main Tree (Read First)**: Vanilla upstream `openwrt/openwrt` and `immortalwrt/immortalwrt` do not yet include the `rtl9617c` target platform drivers. Always clone one of the dedicated main trees below:
> - **For OpenWrt builds**: You **must** use [**lyq1996/rtl9617c-openwrt**](https://github.com/lyq1996/rtl9617c-openwrt) (`refactor` branch — already includes this feed)
> - **For ImmortalWrt builds**: Use [**crysister/rtl9617c-immortalwrt**](https://github.com/crysister/rtl9617c-immortalwrt) (`master` branch — already includes this feed)

### 1. Clone the Main Tree

```sh
# Option A: Build OpenWrt (MUST use lyq1996/rtl9617c-openwrt)
git clone -b refactor https://github.com/lyq1996/rtl9617c-openwrt.git
cd rtl9617c-openwrt

# Option B: Build ImmortalWrt (use crysister/rtl9617c-immortalwrt)
# git clone https://github.com/crysister/rtl9617c-immortalwrt.git
# cd rtl9617c-immortalwrt
```

### 2. Verify Feed Entry
Both main trees already include this line in `feeds.conf.default`:

```text
src-git rtl9617c https://github.com/crysister/rtl9617c-packages.git
```

### 3. Update & Install Feeds (Automatically Initializes All Submodules)

```sh
./scripts/feeds update -a
./scripts/feeds install -a
```

Or update only this feed:

```sh
./scripts/feeds update rtl9617c
./scripts/feeds install -a -p rtl9617c
```

> **Tip**: If your tree also bundles `package/rtl9617c/{rtl9617c-pon-control,luci-app-rtl9617c-pon}`, the command above installs all additional packages alongside them. Pass `-f` (`./scripts/feeds install -a -f -p rtl9617c`) to override the bundled PON packages with this feed's versions.

### 4. Optional: Community Lightweight Add-ons Feed (Overview Temperature & More, Zero Patching)

Overview SoC temperature (`luci-app-rtl9617c-status-temp`) and other lightweight LuCI add-ons now live in the dedicated optional feed [**crysister/rtl9617c-toys**](https://github.com/crysister/rtl9617c-toys):

- Wraps LuCI views at runtime with **zero `feeds/luci` patches and zero file conflicts**, working identically on both OpenWrt and ImmortalWrt;
- Removing the package restores the stock LuCI display (`apply-luci-patches.sh` is deprecated and no longer needed).

### 5. Host Toolchain Notes
- **PON OMCI (`rtl9617c-pon-control`) & FTTR (`openwrt-fttr`)**: Requires Rust `cargo` + `aarch64-unknown-linux-musl` target on the build host (or OpenWrt `staging_dir` Rust).
- **PE Bare-Metal Firmware (`rtl9617c-pe-offload` & `rtl9617c-wfo-firmware`)**: Always compiled from source during package build (`pe-offload.bin` / `pe-radio-{rx,tx}.bin`); requires MIPS-capable `clang`, `ld.lld`, `llvm-objcopy`, `llvm-objdump`, and `python3`.
- **Target Isolation**: All Realtek Taurus packages declare `@(TARGET_taurus||TARGET_rtl9617c)` for dual compatibility with ImmortalWrt (`taurus`) and OpenWrt (`rtl9617c`), preventing dependency pollution on unrelated targets (generic FTTR packages `openwrt-fttr` and `luci-app-fttr` remain multi-platform).

---

## 📄 License & Acknowledgements

- This package feed and all original `crysister/rtl9617c-*` and `crysister/luci-app-rtl9617c-*` modules are licensed under the **GNU General Public License v2.0 (GPL-2.0)** — see [LICENSE](LICENSE).
- Aggregated third-party and upstream-derived FTTR modules retain their original licenses: [`LazuliKao/openwrt-fttr`](https://github.com/LazuliKao/openwrt-fttr) (Rust userspace `Apache-2.0` / kernel driver `GPL-2.0-only`) and [`luci-app-rtl9617c-fttr`](https://github.com/crysister/luci-app-rtl9617c-fttr) (derived from `LazuliKao/luci-app-fttr`, `Apache-2.0`).
- Special thanks to [lyq1996/rtl9617c-openwrt](https://github.com/lyq1996/rtl9617c-openwrt), [LazuliKao/openwrt-fttr](https://github.com/LazuliKao/openwrt-fttr), [georgica/libv90modem](https://github.com/georgica/libv90modem), and the OpenWrt / ImmortalWrt open-source communities.
