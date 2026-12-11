include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-rtl9617c-iptv-v2
PKG_VERSION:=2.1.0
PKG_RELEASE:=2
PKG_LICENSE:=GPL-2.0-or-later
PKG_BUILD_DEPENDS:=luci-base/host
PKG_CONFIG_DEPENDS:= \
	CONFIG_PACKAGE_luci-app-rtl9617c-iptv-v2_WITH_RTP2HTTPD \
	CONFIG_PACKAGE_luci-app-rtl9617c-iptv-v2_WITH_OMCPROXY

include $(INCLUDE_DIR)/package.mk

define Package/rtl9617c-iptv-m2u-joiner
  SECTION:=net
  CATEGORY:=Network
  TITLE:=RTL9617C IPTV PE 0-CPU M2U IGMP membership keeper
  DEPENDS:=@TARGET_rtl9617c
endef

define Package/rtl9617c-iptv-m2u-joiner/description
  Lightweight zero-CPU IGMPv2/v3 group membership keeper for RTL9617C PE
  hardware multicast-to-unicast (M2U) offload. Keeps upstream OLT multicast
  groups subscribed while L3FE CLS TCAM redirects UDP/RTP payloads straight
  to Taroko PE0/PE1 without touching the ARM CPU.
endef

define Package/rtl9617c-iptv-msd
  SECTION:=net
  CATEGORY:=Network
  TITLE:=RTL9617C ultra-lightweight Multicast/FCC/RTSP to HTTP Unicast Hub
  DEPENDS:=@TARGET_rtl9617c
endef

define Package/rtl9617c-iptv-msd/description
  Zero-dependency C11 IPTV multicast-to-unicast HTTP hub combining a shared
  power-of-2 ring buffer (188-byte MPEG-TS sync precache + slow-client guard)
  with Telecom/Unicom/Huawei/ZTE FCC fast channel switching (RTCP FMT 2/3/4/5)
  and RTSP TCP-interleaved replay.
endef

define Package/luci-app-rtl9617c-iptv-v2
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=RTL9617C IPTV v2 Fusion (Opt60/121 + MSD/FCC + rtp2httpd + PE 0-CPU M2U)
  PKGARCH:=all
  DEPENDS:=@TARGET_rtl9617c \
    +luci-base +rpcd-mod-ucode +ucode-mod-fs +ucode-mod-uci +ucode-mod-ubus \
    +rtl9617c-iptv-m2u-joiner +rtl9617c-iptv-msd \
    +PACKAGE_luci-app-rtl9617c-iptv-v2_WITH_RTP2HTTPD:rtp2httpd \
    +PACKAGE_luci-app-rtl9617c-iptv-v2_WITH_OMCPROXY:omcproxy
endef

define Package/luci-app-rtl9617c-iptv-v2/config
  config PACKAGE_luci-app-rtl9617c-iptv-v2_WITH_RTP2HTTPD
    bool "Include rtp2httpd HTTP/TCP unicast proxy (Web /player + M3U rewrite)"
    depends on PACKAGE_luci-app-rtl9617c-iptv-v2
    default y
    help
      Pulls in rtp2httpd alongside the built-in zero-dependency rtl9617c-iptv-msd
      hub. Disable if you only need rtl9617c-iptv-msd (FCC + RTSP) and PE 0-CPU M2U.

  config PACKAGE_luci-app-rtl9617c-iptv-v2_WITH_OMCPROXY
    bool "Include omcproxy for L3 hardware multicast routing (L3FE MCE)"
    depends on PACKAGE_luci-app-rtl9617c-iptv-v2
    default y
    help
      Pulls in omcproxy for IGMPv3/MLDv2 L3 multicast proxying accelerated
      by RTL9617C L3FE MCE hardware replication.
endef

define Package/luci-app-rtl9617c-iptv-v2/description
  Next-generation RTL9617C IPTV v2 LuCI cockpit uniting all IPTV v1 L2/L3
  hardware multicast topologies with Telecom/Unicom DHCP Option 60/61/121
  auth & isolated routing, built-in lightweight rtl9617c-iptv-msd (FCC fast
  channel switching + RTSP + ring-buffer precache), rtp2httpd, and Taroko
  PE0/PE1 0% ARM CPU hardware 1-to-N UDP/RTP M2U offload.
endef

define Package/luci-app-rtl9617c-iptv-v2/conffiles
/etc/config/rtl9617c_iptv_v2
endef

define Package/luci-i18n-rtl9617c-iptv-v2-zh-cn
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=Translation for luci-app-rtl9617c-iptv-v2 - 中文 (Chinese)
  PKGARCH:=all
  DEPENDS:=+luci-app-rtl9617c-iptv-v2
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)/src
	$(CP) ./src/. $(PKG_BUILD_DIR)/src/
endef

define Build/Compile
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) \
		-std=gnu11 -O2 -Wall -Wextra -Werror \
		-o $(PKG_BUILD_DIR)/rtl9617c-iptv-m2u-joiner \
		$(PKG_BUILD_DIR)/src/m2u-joiner.c
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) \
		-std=gnu11 -O2 -Wall -Wextra -Werror \
		-o $(PKG_BUILD_DIR)/rtl9617c-iptv-msd \
		$(PKG_BUILD_DIR)/src/iptv-msd.c
endef

define Package/rtl9617c-iptv-m2u-joiner/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/rtl9617c-iptv-m2u-joiner $(1)/usr/sbin/rtl9617c-iptv-m2u-joiner
endef

define Package/rtl9617c-iptv-msd/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/rtl9617c-iptv-msd $(1)/usr/sbin/rtl9617c-iptv-msd
endef

define Package/luci-app-rtl9617c-iptv-v2/install
	$(INSTALL_DIR) $(1)/etc/config $(1)/etc/init.d $(1)/etc/uci-defaults
	$(INSTALL_CONF) ./root/etc/config/rtl9617c_iptv_v2 $(1)/etc/config/rtl9617c_iptv_v2
	$(INSTALL_BIN) ./root/etc/init.d/rtl9617c-iptv-v2 $(1)/etc/init.d/rtl9617c-iptv-v2
	$(INSTALL_BIN) ./root/etc/uci-defaults/99-rtl9617c-iptv-v2 $(1)/etc/uci-defaults/99-rtl9617c-iptv-v2

	$(INSTALL_DIR) $(1)/etc/udhcpc.user.d $(1)/etc/hotplug.d/iface
	$(INSTALL_BIN) ./root/etc/udhcpc.user.d/50-rtl9617c-iptv-v2 $(1)/etc/udhcpc.user.d/50-rtl9617c-iptv-v2
	$(INSTALL_BIN) ./root/etc/hotplug.d/iface/96-rtl9617c-iptv-v2 $(1)/etc/hotplug.d/iface/96-rtl9617c-iptv-v2

	$(INSTALL_DIR) $(1)/usr/libexec $(1)/usr/share/ucode/rtl9617c
	$(INSTALL_BIN) ./root/usr/libexec/rtl9617c-iptv-v2-apply $(1)/usr/libexec/rtl9617c-iptv-v2-apply
	$(INSTALL_DATA) ./root/usr/share/ucode/rtl9617c/iptv_v2.uc $(1)/usr/share/ucode/rtl9617c/iptv_v2.uc

	$(INSTALL_DIR) $(1)/usr/share/rpcd/ucode $(1)/usr/share/rpcd/acl.d
	$(INSTALL_BIN) ./root/usr/share/rpcd/ucode/luci.rtl9617c-iptv-v2 $(1)/usr/share/rpcd/ucode/luci.rtl9617c-iptv-v2
	$(INSTALL_DATA) ./root/usr/share/rpcd/acl.d/luci-app-rtl9617c-iptv-v2.json $(1)/usr/share/rpcd/acl.d/luci-app-rtl9617c-iptv-v2.json

	$(INSTALL_DIR) $(1)/usr/share/luci/menu.d
	$(INSTALL_DATA) ./root/usr/share/luci/menu.d/luci-app-rtl9617c-iptv-v2.json $(1)/usr/share/luci/menu.d/luci-app-rtl9617c-iptv-v2.json

	$(INSTALL_DIR) $(1)/www/luci-static/resources/rtl9617c-iptv-v2
	$(INSTALL_DATA) ./htdocs/luci-static/resources/rtl9617c-iptv-v2/iptv-v2.css $(1)/www/luci-static/resources/rtl9617c-iptv-v2/iptv-v2.css
	$(INSTALL_DATA) ./htdocs/luci-static/resources/rtl9617c-iptv-v2/common.js $(1)/www/luci-static/resources/rtl9617c-iptv-v2/common.js

	$(INSTALL_DIR) $(1)/www/luci-static/resources/view/rtl9617c-iptv-v2
	$(INSTALL_DATA) ./htdocs/luci-static/resources/view/rtl9617c-iptv-v2/overview.js $(1)/www/luci-static/resources/view/rtl9617c-iptv-v2/overview.js
	$(INSTALL_DATA) ./htdocs/luci-static/resources/view/rtl9617c-iptv-v2/proxy.js $(1)/www/luci-static/resources/view/rtl9617c-iptv-v2/proxy.js
	$(INSTALL_DATA) ./htdocs/luci-static/resources/view/rtl9617c-iptv-v2/m2u.js $(1)/www/luci-static/resources/view/rtl9617c-iptv-v2/m2u.js
endef

define Package/luci-i18n-rtl9617c-iptv-v2-zh-cn/install
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/i18n
	$(STAGING_DIR_HOSTPKG)/bin/po2lmo ./po/zh_Hans/rtl9617c-iptv-v2.po \
		$(1)/usr/lib/lua/luci/i18n/rtl9617c-iptv-v2.zh-cn.lmo
endef

$(eval $(call BuildPackage,rtl9617c-iptv-m2u-joiner))
$(eval $(call BuildPackage,rtl9617c-iptv-msd))
$(eval $(call BuildPackage,luci-app-rtl9617c-iptv-v2))
$(eval $(call BuildPackage,luci-i18n-rtl9617c-iptv-v2-zh-cn))
