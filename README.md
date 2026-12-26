<div align="center">

# 🚀 rtl9617c-packages

**Realtek Taurus 家族（RTL9617C / RTL9615C / RTL9607DM）开源硬件全栈软件包源（OpenWrt / ImmortalWrt 通用 Feed）**

*GPON / EPON / 10G PON（10G EPON / XG-PON）· 双核 800 MHz PE 裸机卸载 · 开源 Wi-Fi WFO 硬件加速 · 首包七层 DPI 0% CPU 硬件流控 · FTTR 全光组网 · 原生 ARM64 电话口 & 56k 复古拨号*

**简体中文** | [English](README_EN.md)

[![License: GPL-2.0](https://img.shields.io/badge/License-GPL--2.0-blue.svg)](LICENSE)
[![Target: RTL9617C](https://img.shields.io/badge/Target-Realtek%20RTL9617C%20(Taurus)-brightgreen.svg)](#兼容机型与主仓库生态)
[![OpenWrt & ImmortalWrt](https://img.shields.io/badge/OpenWrt%20%2F%20ImmortalWrt-Linux%206.18-orange.svg)](#快速接入与编译)
[![Submodules: 10](https://img.shields.io/badge/Modules-10%20Decoupled%20Submodules-blueviolet.svg)](#模块全家桶与核心卖点)

</div>

---

## 🌟 为什么选择 `rtl9617c-packages`？

Realtek **Taurus 家族（RTL9617C / RTL9615C / RTL9607DM 等）**是一系列规格强悍的光猫路由 SoC：内建双核/四核 ARM64 Cortex-A55 CPU、GPON / EPON / 10G PON MAC、**L2/L3 硬件转发引擎（FE）**、**L2/L3 流量工程（TE / POL1 / POL2 / WRED / 8-VoQ）**、**片上密码引擎**、**两颗 800 MHz Taroko MIPS 协处理器（PE0 / PE1）** 以及 **ZSI / PCM / ISI 语音总线**。

本软件源以**彻底开源、零主树侵入、OpenWrt 与 ImmortalWrt 双平台共用**为设计原则，将芯片里每一寸被原厂闭源系统封存的硬件能力全部解放，并提供统一、现代、高颜值的中英双语 LuCI 控制界面：

- **🔓 100% 开源原生，彻底告别闭源黑盒**：原生 C11 + Rust PON 协议栈（OAM / OMCI）、源码实时编译的 Taroko MIPS 无线 WFO 固件（`pe-radio-{rx,tx}.bin`）与 <32 KiB IMEM 有线 PE 固件（`pe-offload.bin`）、零闭源 `dsp.img` 的原生 ARM64 FXS 电话口驱动。
- **⚡ 稳态 0% CPU 满速硬件流水线**：从 10G PON / 2.5G LAN 有线转发、首包七层 DPI 智能流控、单设备/应用/域名芯片令牌桶限速、芯片级行为审计，到 **开源多 SSID Wi-Fi WFO 硬件卸载**，稳态大流量几乎不占 ARM 主核。
- **💎 彻底唤醒双核 800 MHz PE0 / PE1 协处理器**：无无线机型用 PE 跑 **FQ-CoDel / IPSec ESP / SRv6 / IPTV 组播 / L3QM 直通收包**，闲时自动关钟省电；带无线机型一键切入 **WFO 模式**压榨无线极限；且 FXS 电话口走原生 ARM64，**完全不抢占 PE 算力**。
- **🛡️ 解耦共存，按平台隔离**：所有 Realtek Taurus 专用软件包均带 `@(TARGET_taurus||TARGET_rtl9617c)` 双目标作用域（同时兼容 ImmortalWrt `taurus` 目标与 OpenWrt `rtl9617c` 目标，通用 FTTR 模块支持多平台独立启用），绝不污染其他平台编译；可选内核扩展均在运行期自动探测优雅降级；无电话口机型（如 PT1500-H01）自动屏蔽 FXS 驱动并隐藏 LuCI 菜单。

---

## 🖼️ 实机界面与性能画廊

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/pon-status.png" alt="ONU 光链路状态与 DDMI 遥测" width="100%" />
      <p align="center"><b>📡 10G PON 光链路 & A2h 光模块 DDMI 遥测</b><br /><sub>10G EPON（非对称）/ XG-PON 实时状态、收发光功率与硬件熵源</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/pe-dashboard.png" alt="双核 800MHz PE 协处理器看板" width="100%" />
      <p align="center"><b>⚡ 双核 800 MHz Taroko PE0/PE1 协处理器看板</b><br /><sub>FQ-CoDel / IPSec / SRv6 / 组播非独占共享、核自检与一键省电关钟</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/qos-v2-cockpit.png" alt="智能硬件流控 v2 驾驶舱" width="100%" />
      <p align="center"><b>🚀 智能硬件流控 v2 驾驶舱（首包 DPI + 0% CPU）</b><br /><sub>TLS/QUIC SNI + OpenAppFilter 首包识别、8-VoQ 硬件队列权重热调</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/qos-v2-audit.png" alt="芯片级 POL2 硬件行为审计" width="100%" />
      <p align="center"><b>📊 L3TE POL2 芯片级硬件行为审计中心</b><br /><sub>64 槽位 0% CPU 硬件流量计数、实时环形图、桑基流向与 SNI 审计</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/fxs-hardware.png" alt="原生 ARM64 FXS 电话口管理" width="100%" />
      <p align="center"><b>☎️ 原生 ARM64 FXS 电话口与 ALSA 声卡（PE 零占用）</b><br /><sub>直驱 Le9641/Le9643、ALSA hw:0,0、600Ω/国标阻抗与 ZSI 环回自检</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/fxs-v90d.png" alt="可选 56k 复古拨号入网与 Web Audio 实时监听台" width="100%" />
      <p align="center"><b>📞 可选 56k V.92/V.90 复古拨号入网 + 实时音频监听</b><br /><sub>实测 V.90 48000/31200 bps (42.1 dB SNR)、网页实时听拨号握手音</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/fttr-cockpit.png" alt="天邑 TYFZA1 FTTR 光网络驾驶舱与 BOSA 四联精密仪表盘" width="100%" />
      <p align="center"><b>🔆 FTTR 光网络驾驶舱 & BOSA 四联精密仪表盘（TYFZA1）</b><br /><sub>16 路光功率预算矩阵、GN25L99 精密圆弧仪表盘与双轴脉冲频谱</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/pe-wfo.png" alt="天邑 TYFZA1 开源 Wi-Fi WFO 双核运行看板" width="100%" />
      <p align="center"><b>📶 开源 Wi-Fi WFO 双核硬件卸载看板（TYFZA1）</b><br /><sub>源码构建 <code>pe-radio-{rx,tx}.bin</code> · phy0/phy1 双频激活、PE0 上行 / PE1 下行分工</sub></p>
    </td>
  </tr>
</table>

---

## 🏗️ 全景技术架构

```mermaid
flowchart TB
    subgraph UI["🖥️ 统一中文 / 英文 LuCI 控制面 (Argon / Vantage / Bootstrap)"]
        U_PON["luci-app-rtl9617c-pon<br/>ONU 光链路 · DDMI · CPU 调频"]
        U_PE["luci-app-rtl9617c-pe<br/>PE0/PE1 看板 · 模式切换"]
        U_QOS["luci-app-rtl9617c-qos-v2 / v1<br/>硬件流控 · 应用限速 · 审计 · VPN"]
        U_FTTR["luci-app-fttr<br/>FTTR 五维驾驶舱 · SVG 拓扑"]
        U_FXS["luci-app-rtl9617c-fxs<br/>FXS 诊断 · H.248 语音 · 56k 监听"]
    end

    subgraph CORE["⚙️ 用户态控制面 & 树外内核引擎"]
        C_PON["rtl9617c-pon-control<br/>pon-oamd / Rust pon-omcid"]
        C_PE["rtl9617c-pe-offload<br/>kmod-rtl9617c-pe + Taroko 裸机固件"]
        C_WFO["rtl9617c-wfo<br/>kmod-rtl9617c-wfo + 源码编译 pe-radio-{rx,tx}.bin"]
        C_DPI["kmod-rtl9617c-dpi<br/>首包七层 DPI / 反 BT / 审计"]
        C_FTTR["openwrt-fttr<br/>Rust fttrd + kmod-tyfza1-cane-fpga"]
        C_FXS["rtl9617c-fxs<br/>kmod-rtl9617c-fxs + 可选 fxs-h248d / fxs-v90d"]
    end

    subgraph HW["💎 Realtek Taurus (RTL9617C / 9615C / 9607DM) 片上硬件引擎"]
        H_PON["GPON / EPON / 10G PON MAC + BOSA"]
        H_FE["L2FE / L3FE / L3TE (POL1/POL2/WRED/8-VoQ) + Crypto"]
        H_PE["双核 800 MHz Taroko PE0 / PE1"]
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

## 📦 模块全家桶与核心卖点

所有功能模块均以独立 Git Submodule 维护，点击子仓库链接可查看各模块详细文档、架构图与实机截图：

### 📡 光接入与系统控制
| 模块目录 | 独立子仓库 | 核心卖点与说明 | 协议 |
| :--- | :--- | :--- | :---: |
| `rtl9617c-pon-control` | [crysister/rtl9617c-pon-control](https://github.com/crysister/rtl9617c-pon-control) | 原生 C11 + Rust PON 控制套件（`pon-oamd` / `pon-omcid` / `pon-identity` / `pon-status` / `pon-leds`），支持 GPON / EPON / 10G EPON（非对称）/ XG-PON 认证与业务下发（实际可用协议取决于 SoC 与板载激光头硬件） | GPL-2.0 |
| `luci-app-rtl9617c-pon` | [crysister/luci-app-rtl9617c-pon](https://github.com/crysister/luci-app-rtl9617c-pon) | ONU 全栈 Web 管理界面：A2h 光功率 DDMI 遥测、LOID/SN 认证、L2/L3 FE 硬件转发透视、TRNG 熵源及 **SoC CPU 6–8 档 OPP 动态调频** | GPL-2.0 |

### ⚡ 双核 PE 协处理器与 Wi-Fi 硬件卸载
| 模块目录 | 独立子仓库 | 核心卖点与说明 | 协议 |
| :--- | :--- | :--- | :---: |
| `rtl9617c-pe-offload` | [crysister/rtl9617c-pe-offload](https://github.com/crysister/rtl9617c-pe-offload) | 零主树补丁树外驱动 `kmod-rtl9617c-pe` + **全源码构建** Taroko MIPS-I 裸机固件（`pe-offload.bin`，<32 KiB IMEM）：唤醒双核 800 MHz 算力承载 FQ-CoDel / IPSec / SRv6 / IPTV 组播 / L3QM 直通，空闲自动关钟省电 | GPL-2.0 |
| `luci-app-rtl9617c-pe` | [crysister/luci-app-rtl9617c-pe](https://github.com/crysister/luci-app-rtl9617c-pe) | PE0 / PE1 实时监控看板：频率与利用率进度条、三态角色一键切换、在线核自检与密码引擎自检、特性占用表与一键关钟省电 | GPL-2.0 |
| `rtl9617c-wfo` | [crysister/rtl9617c-wfo](https://github.com/crysister/rtl9617c-wfo) | 树外 `kmod-rtl9617c-wfo` + **全源码构建** `pe-radio-{rx,tx}.bin`：挂接开源 `rtw89` 实现多 SSID AP+STA 全双工无线硬件加速，支持 `rmmod` 安全卸载 | GPL-2.0 |

### 🚀 硬件 QoS 流控、首包 DPI 审计与底层芯片加速
| 模块目录 | 独立子仓库 | 核心卖点与说明 | 协议 |
| :--- | :--- | :--- | :---: |
| `luci-app-rtl9617c-qos-v2` | [crysister/luci-app-rtl9617c-qos-v2](https://github.com/crysister/luci-app-rtl9617c-qos-v2) | **（推荐主力版，支持纯硬件无 DPI 模式）** 可选树外 `kmod-rtl9617c-dpi` 首包七层 DPI（关闭 `WITH_DPI` 即零额外内核模块纯硬件流控）+ 8-VoQ 权重热调 + HW TBF/ETS 级联 + **POL2 应用/域名硬件限速与拉黑** + **POL2 芯片级行为审计可视化、内存自适应扩展 RAM 缓冲、低功耗 WebDAV NAS 定时压缩归档与 UDP Syslog 外发** + 硬件加速/VPN 加密调频/DoS/镜像（与 v1 互斥） | GPL-2.0 |
| `luci-app-rtl9617c-qos` | [crysister/luci-app-rtl9617c-qos](https://github.com/crysister/luci-app-rtl9617c-qos) | **（经典 v1 · 已进入维护态）** 已由 `qos-v2` 关闭 `WITH_DPI` 的纯硬件模式替代，仅保留给存量旧配置兼容（与 v2 互斥） | GPL-2.0 |

### 🔆 FTTR 全光组网（天邑 TYFZA1）
| 模块目录 | 独立子仓库 | 核心卖点与说明 | 协议 |
| :--- | :--- | :--- | :---: |
| `openwrt-fttr` | [LazuliKao/openwrt-fttr](https://github.com/LazuliKao/openwrt-fttr) (`main`) | 纯 Rust FTTR OLT 控制器（`fttrd`/`fttrctl`）+ 树外 `kmod-tyfza1-cane-fpga`（`/dev/fpga_mdio` 安全传输、零 `/dev/mem`、零劫持 `pon0`），在 RTL9617C 下自动启用 `tianyi-tyfza1` 后端（支持 FPGA 与 UMM1001M ASIC） | Apache-2.0 / GPL-2.0 |
| `luci-app-fttr` | [crysister/luci-app-rtl9617c-fttr](https://github.com/crysister/luci-app-rtl9617c-fttr) (`package`) | 零 Node.js 构建的 v3.4 五维一体 FTTR 控制中心：多分支光功率预算矩阵、原生 SVG 交互式全光拓扑工作室、TR-069/OpenWrt OMCI 同步、光校准工作台与子系统总开关 | Apache-2.0 |

### 📺 IPTV v2 融合控制中心与 0-CPU 硬件组播转单播
| 模块目录 | 独立子仓库 | 核心卖点与说明 | 协议 |
| :--- | :--- | :--- | :---: |
| `luci-app-rtl9617c-iptv-v2` | [crysister/luci-app-rtl9617c-iptv-v2](https://github.com/crysister/luci-app-rtl9617c-iptv-v2)（[配置教程](https://github.com/crysister/luci-app-rtl9617c-iptv-v2/blob/main/docs/SETUP_GUIDE.md)） | 融合 L2/L3 硬件组播路由（`omcproxy` + L3FE MCE）+ 电信/联通 DHCP Option 60/61/121 认证隔离、全量内置 HTTP/TCP 单播代理引擎（零依赖 C11 `rtl9617c-iptv-msd` + `rtp2httpd` + `msd_lite` + `udpxy`），以及 Taroko PE0/PE1 **0% ARM CPU 硬件 1-to-N M2U 卸载**（`rtl9617c-iptv-m2u-joiner`） | GPL-2.0-or-later |

### 🔀 多宽带业务总控、端口/VLAN 绑定与硬件加速分流
| 模块目录 | 独立子仓库 | 核心卖点与说明 | 协议 |
| :--- | :--- | :--- | :---: |
| `luci-app-rtl9617c-multiwan` | [crysister/luci-app-rtl9617c-multiwan](https://github.com/crysister/luci-app-rtl9617c-multiwan)（[配置教程](https://github.com/crysister/luci-app-rtl9617c-multiwan/blob/main/docs/SETUP_GUIDE.md)） | 统一光口（`pon0`）/电口（`eth*`）多拨、桥接与混合接入总控（`网络 → 多宽带与业务总控`）：提供消费级「场景模式」与 NOC「专业版」双界面、可缩放/全屏实时分流拓扑画布、**交互式 1D-TCN 因果空洞卷积路径图**、同 VLAN `macvlan` 多拨硬件加速与 FE 配额审计、Auto-Pilot 智能试跑、加权负载均衡/主备容灾与策略分流 | GPL-2.0-or-later |

### ☎️ 原生 ARM64 电话口、H.248 语音网关与可选 56k 复古拨号
| 模块目录 | 独立子仓库 | 核心卖点与说明 | 协议 |
| :--- | :--- | :--- | :---: |
| `rtl9617c-fxs` | [crysister/rtl9617c-fxs](https://github.com/crysister/rtl9617c-fxs) | 原生 ARM64 `Le9641`/`Le9643` ZSI、`PEF31001` PCM 与 `Si32192-FM1` ISI 驱动（`/dev/fxs0` + ALSA `hw:0,0`，**PE0/PE1 零占用**，PT1500-H01 自动屏蔽）、`fxs-bridge` 诊断工具、LuCI 管理面板，以及**可选纯 C11 零 Python H.248/MEGACO 与 SIP 固话语音网关（`rtl9617c-fxs-h248` / `rtl9617c-fxs-sip`）**及**默认不勾选的复古 56k V.92/V.90 拨号 PPP 服务器（`rtl9617c-fxs-v90d`）** | GPL-2.0 |

---

## 🖥️ 兼容机型与主仓库生态

> 核心 SoC 内核驱动、DTS、内核补丁及主机单元测试位于各自 OpenWrt / ImmortalWrt 主仓库，本 Feed 与两者完全通用：

| 关联主仓库 | 定位 | 已验证代表机型 |
| :--- | :--- | :--- |
| [**crysister/rtl9617c-immortalwrt**](https://github.com/crysister/rtl9617c-immortalwrt) | ImmortalWrt Taurus 家族维护主树（Linux 6.18，`feeds.conf.default` 已内置本 Feed） | **友华 PT1500-H10 / H01 2.5G（RTL9617C）**、**PT1570-H10-CU / R10-4GE**、**天邑 TYFZA1 2.5G / 4GE（FPGA & UMM1001M）**、**天邑 TYFCA1 2.5G（RTL9607DM）**、**X67S（RTL9615C 双核）** |
| [**lyq1996/rtl9617c-openwrt**](https://github.com/lyq1996/rtl9617c-openwrt) | OpenWrt 上游重构主树（Linux 6.18，`feeds.conf.default` 已内置本 Feed） | 同上 Realtek Taurus（RTL9617C / 9615C / 9607DM）家族机型 |

---

## 🚀 快速接入与编译

> [!IMPORTANT]
> **源码主仓库选择（必读）**：官方原版 `openwrt/openwrt` 与 `immortalwrt/immortalwrt` 主线尚未包含 `rtl9617c` 目标平台驱动，请务必基于以下专用主仓库进行编译：
> - **编译 OpenWrt**：请使用 [**lyq1996/rtl9617c-openwrt**](https://github.com/lyq1996/rtl9617c-openwrt)（`refactor` 分支，已内置本软件源）
> - **编译 ImmortalWrt**：请使用 [**crysister/rtl9617c-immortalwrt**](https://github.com/crysister/rtl9617c-immortalwrt)（`master` 分支，已内置本软件源）

### 1. 拉取主仓库源码

```sh
# 方式 A：编译 OpenWrt（必须使用 lyq1996/rtl9617c-openwrt）
git clone -b refactor https://github.com/lyq1996/rtl9617c-openwrt.git
cd rtl9617c-openwrt

# 方式 B：编译 ImmortalWrt（使用 crysister/rtl9617c-immortalwrt）
# git clone https://github.com/crysister/rtl9617c-immortalwrt.git
# cd rtl9617c-immortalwrt
```

### 2. 确认软件源配置
以上两个主仓库的 `feeds.conf.default` 均已默认包含本软件源；如手动接入，请确认包含以下行：

```text
src-git rtl9617c https://github.com/crysister/rtl9617c-packages.git
```

### 3. 更新并安装（自动拉取全部 Submodule）

```sh
./scripts/feeds update -a
./scripts/feeds install -a
```

或仅单独更新本软件源：

```sh
./scripts/feeds update rtl9617c
./scripts/feeds install -a -p rtl9617c
```

> **提示**：如果你的主树已经自带了 `package/rtl9617c/{rtl9617c-pon-control,luci-app-rtl9617c-pon}`，上述命令会自动安装其余所有扩展包；如需用本 Feed 中的最新版本一并覆盖主树内建 PON 包，附加 `-f` 参数即可：`./scripts/feeds install -a -f -p rtl9617c`。

### 4. 可选：社区轻量挂件源（首页温度等小增强，无需打补丁）

首页 SoC 实时温度（`luci-app-rtl9617c-status-temp`）及更多轻量概览增强挂件已独立托管至 [**crysister/rtl9617c-toys**](https://github.com/crysister/rtl9617c-toys)，按需在 `feeds.conf.default` 添加该源后于 `make menuconfig` 勾选即可：

- 运行期无侵入扩展 LuCI 视图，**零 `feeds/luci` 补丁、零文件冲突**，OpenWrt 与 ImmortalWrt 通用；
- 卸载即自动恢复原生显示（旧版 `apply-luci-patches.sh` 已废弃，不再需要手动执行）。

### 5. 编译环境说明
- **PON OMCI (`rtl9617c-pon-control`) / FTTR (`openwrt-fttr`)**：需要宿主机具备 Rust `cargo` 及 `aarch64-unknown-linux-musl` target（或使用 OpenWrt `staging_dir` 提供的 Rust 工具链）。
- **PE 裸机固件 (`rtl9617c-pe-offload` & `rtl9617c-wfo-firmware`)**：每次构建均从源码实时编译 `pe-offload.bin` / `pe-radio-{rx,tx}.bin`，需要宿主机具备支持 MIPS 目标的 `clang`、`ld.lld`、`llvm-objcopy`、`llvm-objdump` 及 `python3`。
- **目标隔离**：所有 Realtek Taurus 专用软件包均限定 `@(TARGET_taurus||TARGET_rtl9617c)`，同时兼容 ImmortalWrt `taurus` 与 OpenWrt `rtl9617c` 目标，不会对其他架构/目标产生依赖污染（通用 FTTR 软件包 `openwrt-fttr` / `luci-app-fttr` 支持多平台独立构建）。

---

## 📄 开源协议与致谢

- 本聚合软件源及所有 `crysister/rtl9617c-*`、`crysister/luci-app-rtl9617c-*` 原创模块均采用 **GNU General Public License v2.0（GPL-2.0）** 开源授权，详见 [LICENSE](LICENSE)。
- 聚合引用的第三方与上游衍生 FTTR 模块保留其原有开源协议：[`LazuliKao/openwrt-fttr`](https://github.com/LazuliKao/openwrt-fttr)（Rust 用户态 `Apache-2.0` / 内核驱动 `GPL-2.0-only`）与 [`luci-app-rtl9617c-fttr`](https://github.com/crysister/luci-app-rtl9617c-fttr)（基于 `LazuliKao/luci-app-fttr`，遵循 `Apache-2.0`）。
- 致谢 [lyq1996/rtl9617c-openwrt](https://github.com/lyq1996/rtl9617c-openwrt)、[LazuliKao/openwrt-fttr](https://github.com/LazuliKao/openwrt-fttr)、[georgica/libv90modem](https://github.com/georgica/libv90modem) 以及 OpenWrt / ImmortalWrt 开源社区。
