include $(TOPDIR)/rules.mk

PKG_NAME:=prplmesh-stock
PKG_VERSION:=6.3.2
PKG_RELEASE:=1

# Keep the upstream archive and shared library version independent of the package.
UPSTREAM_VERSION:=6.3.0
PKG_SOURCE:=prplMesh-$(UPSTREAM_VERSION).tar.gz
PKG_SOURCE_URL:=https://gitlab.com/prpl-foundation/prplmesh/prplMesh/-/archive/$(UPSTREAM_VERSION)/
PKG_HASH:=40503800c34b0836e290922bcf74530093c7e997e59e4f1792c1acbd523d7d54
PKG_BUILD_DIR:=$(BUILD_DIR)/prplMesh-$(UPSTREAM_VERSION)

HOSTAPD_SOURCE_DATE:=2025.08.26
HOSTAPD_SOURCE_VERSION:=ca266cc24d8705eb1a2a0857ad326e48b1408b20
HOSTAPD_SOURCE:=hostapd-$(HOSTAPD_SOURCE_DATE)~$(call version_abbrev,$(HOSTAPD_SOURCE_VERSION)).tar.zst
HOSTAPD_SOURCE_URL:=https://w1.fi/hostap.git
HOSTAPD_SOURCE_PROTO:=git
HOSTAPD_MIRROR_HASH:=59ac677093f524ff98588abd9f33805a336a6e929d6814222f0d784c854f2343
HOSTAPD_BUILD_ROOT:=$(BUILD_DIR)/$(PKG_NAME)-hostapd-source
HOSTAPD_BUILD_DIR:=$(HOSTAPD_BUILD_ROOT)/hostapd-$(HOSTAPD_SOURCE_DATE)~$(call version_abbrev,$(HOSTAPD_SOURCE_VERSION))
HOSTAPD_OPENWRT_CTRL_PATCH:=$(CURDIR)/files/610-hostapd_cli_ujail_permission.patch
HOSTAPD_WPA_CTRL_HASHER:=$(STAGING_DIR_HOST)/bin/mkhash
HOSTAPD_WPA_CTRL_RAW_SHA256:=482839d354b9c53e19e6a766ff5be054980607dd94e53efee9762dbda40f0f26
HOSTAPD_WPA_CTRL_PATCHED_SHA256:=ad925b710901b3f2f2188afdab5a7f181913e48b159a824c30e0c19d2acd53fa

PKG_LICENSE:=BSD-2-Clause-Patent BSD-3-Clause ISC MIT
PKG_LICENSE_FILES:=LICENSE LICENSES/BSD-3-Clause.txt LICENSES/ISC.txt LICENSES/MIT.txt LICENSES/hostapd-COPYING
PKG_MAINTAINER:=krotname

PKG_BUILD_PARALLEL:=1
PKG_INSTALL:=1
CMAKE_BINARY_SUBDIR:=build-openwrt-stock

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk

define Download/hostapd
  FILE:=$(HOSTAPD_SOURCE)
  URL:=$(HOSTAPD_SOURCE_URL)
  PROTO:=$(HOSTAPD_SOURCE_PROTO)
  SOURCE_VERSION:=$(HOSTAPD_SOURCE_VERSION)
  SUBDIR:=hostapd-$(HOSTAPD_SOURCE_DATE)~$(call version_abbrev,$(HOSTAPD_SOURCE_VERSION))
  MIRROR_HASH:=$(HOSTAPD_MIRROR_HASH)
endef
$(eval $(call Download,hostapd))

define Package/prplmesh-stock
  SECTION:=net
  CATEGORY:=Network
  TITLE:=prplMesh $(UPSTREAM_VERSION) for stock OpenWrt UCI and nl80211
  URL:=https://github.com/krotname/openwrt-prplmesh-easymesh
  DEPENDS:=+libstdcpp +libpthread +librt +libjson-c +libopenssl +libnl-core +libnl-genl +libnl-route +libuci +libubus +libubox
endef

define Package/prplmesh-stock/description
  prplMesh controller and agent build for stock OpenWrt. It uses the existing
  hostapd control sockets and never replaces the installed wpad.
endef

define Package/prplmesh-stock/conffiles
/etc/config/prplmesh
/etc/prplmesh/beerocks_agent.conf
/etc/prplmesh/beerocks_controller.conf
/etc/prplmesh/framework_logging.conf
endef

# APK protects modified files under /etc. Migrate legacy /opt configuration
# before unpacking replaces those regular files with links to /etc/prplmesh.
define Package/prplmesh-stock/preinst
#!/bin/sh
set -eu
umask 077
root="$${IPKG_INSTROOT:-}"
case "$$root" in ''|/*) ;; *) exit 1 ;; esac
[ ! -L "$$root/etc/prplmesh" ] || exit 1
mkdir -p "$$root/etc/prplmesh"
for name in beerocks_agent.conf beerocks_controller.conf framework_logging.conf; do
	old="$$root/opt/prplmesh/config/$$name"
	target="$$root/etc/prplmesh/$$name"
	[ ! -L "$$target" ] || exit 1
	if [ -e "$$target" ]; then
		[ -f "$$target" ] || exit 1
		continue
	fi
	if [ -f "$$old" ] && [ ! -L "$$old" ]; then
		cp "$$old" "$$target"
		chmod 600 "$$target"
	fi
done
exit 0
endef

CMAKE_OPTIONS += \
	-DTARGET_PLATFORM=openwrt \
	-DTARGET_PLATFORM_TYPE=stock \
	-DBWL_TYPE=NL80211 \
	-DENABLE_NBAPI=OFF \
	-DUSE_PRPLMESH_WHM=OFF \
	-DPRPLMESH_STOCK_OPENWRT_UCI=ON \
	-DBUILD_AGENT=ON \
	-DBUILD_CONTROLLER=ON \
	-DBUILD_TESTS=OFF \
	-DPRPLMESH_VERSION=$(UPSTREAM_VERSION) \
	-DPRPLMESH_REVISION=stock-openwrt-$(PKG_VERSION)-r$(PKG_RELEASE) \
	-DBUILD_DATE=$(SOURCE_DATE_EPOCH) \
	-DCMAKE_INSTALL_PREFIX=/opt/prplmesh \
	-DPLATFORM_BUILD_DIR=$(BUILD_DIR) \
	-DPLATFORM_STAGING_DIR=$(STAGING_DIR) \
	-DPLATFORM_INCLUDE_DIR=$(STAGING_DIR)/usr/include \
	-DPython3_EXECUTABLE=$(STAGING_DIR_HOST)/bin/python3 \
	-DHOSTAPD_INCLUDE_DIR=$(HOSTAPD_BUILD_DIR) \
	-DCMAKE_CXX_FLAGS="-Wno-error=deprecated-declarations"

define Build/Prepare
	$(call Build/Prepare/Default)
	test "$(HOSTAPD_BUILD_ROOT)" = "$(BUILD_DIR)/$(PKG_NAME)-hostapd-source"
	rm -rf -- "$(HOSTAPD_BUILD_ROOT)"
	mkdir -p "$(HOSTAPD_BUILD_ROOT)"
	$(STAGING_DIR_HOST)/bin/zstdcat $(DL_DIR)/$(HOSTAPD_SOURCE) | \
		$(TAR) -C "$(HOSTAPD_BUILD_ROOT)" -xf -
	test -f "$(HOSTAPD_BUILD_DIR)/src/common/wpa_ctrl.h"
	test -f "$(HOSTAPD_OPENWRT_CTRL_PATCH)"
	test -x "$(HOSTAPD_WPA_CTRL_HASHER)"
	$(HOSTAPD_WPA_CTRL_HASHER) sha256 "$(HOSTAPD_BUILD_DIR)/src/common/wpa_ctrl.c" | \
		grep -qxF "$(HOSTAPD_WPA_CTRL_RAW_SHA256)"
	$(PATCH) -d "$(HOSTAPD_BUILD_DIR)" -p1 --forward < "$(HOSTAPD_OPENWRT_CTRL_PATCH)"
	$(HOSTAPD_WPA_CTRL_HASHER) sha256 "$(HOSTAPD_BUILD_DIR)/src/common/wpa_ctrl.c" | \
		grep -qxF "$(HOSTAPD_WPA_CTRL_PATCHED_SHA256)"
	test -f "$(HOSTAPD_BUILD_DIR)/COPYING"
	$(INSTALL_DATA) "$(HOSTAPD_BUILD_DIR)/COPYING" "$(PKG_BUILD_DIR)/LICENSES/hostapd-COPYING"
	test -f "$(PKG_BUILD_DIR)/LICENSES/hostapd-COPYING"
endef

define Build/Clean
	test "$(HOSTAPD_BUILD_ROOT)" = "$(BUILD_DIR)/$(PKG_NAME)-hostapd-source"
	rm -rf -- "$(HOSTAPD_BUILD_ROOT)"
endef

define Package/prplmesh-stock/install
	$(INSTALL_DIR) $(1)/opt/prplmesh $(1)/usr/lib $(1)/etc/init.d $(1)/etc/config
	$(CP) $(PKG_INSTALL_DIR)/opt/prplmesh/bin $(1)/opt/prplmesh/
	$(CP) $(PKG_INSTALL_DIR)/opt/prplmesh/scripts $(1)/opt/prplmesh/
	$(CP) $(PKG_INSTALL_DIR)/opt/prplmesh/share $(1)/opt/prplmesh/
	$(INSTALL_DIR) $(1)/opt/prplmesh/config $(1)/etc/prplmesh
	$(INSTALL_DATA) $(PKG_INSTALL_DIR)/opt/prplmesh/config/version $(1)/opt/prplmesh/config/version
	$(INSTALL_CONF) $(PKG_INSTALL_DIR)/opt/prplmesh/config/*.conf $(1)/etc/prplmesh/
	$(LN) /etc/prplmesh/beerocks_agent.conf $(1)/opt/prplmesh/config/beerocks_agent.conf
	$(LN) /etc/prplmesh/beerocks_controller.conf $(1)/opt/prplmesh/config/beerocks_controller.conf
	$(LN) /etc/prplmesh/framework_logging.conf $(1)/opt/prplmesh/config/framework_logging.conf
	$(CP) $(PKG_INSTALL_DIR)/opt/prplmesh/lib/*.so* $(1)/usr/lib/
	$(INSTALL_BIN) ./files/prplmesh.init $(1)/etc/init.d/prplmesh
	$(INSTALL_CONF) ./files/prplmesh.config $(1)/etc/config/prplmesh
endef

$(eval $(call BuildPackage,prplmesh-stock))
