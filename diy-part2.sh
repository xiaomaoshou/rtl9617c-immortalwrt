#!/bin/bash
#
# 基于 P3TERX/Actions-OpenWrt 模板改造
# File name: diy-part2.sh
# Description: RTL9617C OpenWrt DIY script part 2（在 .config 加载之后运行，cwd = openwrt 根目录）
#
#   1) 时区 Asia/Shanghai (CST-8)
#   2) 校验 files/www/iptv.m3u8 是否被带入（只校验，不生成）
#
# 本仓库原则：**除下面这两项，其余全部保持 ponwrt 上游默认**。
#   - 不改默认 LAN 地址（上游 192.168.1.1）
#   - 不改主机名（上游 OpenWrt）
#   - 不改主题（ponwrt 用 ImmortalWrt 的 luci feeds，默认已是 argon）
#   - 不加固件版本后缀（保持上游 DISTRIB_DESCRIPTION 原样）
#
# 想改其中任何一项时，在对应位置显式加回改写逻辑即可。

set -euo pipefail

echo "=========================================="
echo "默认值定制：时区 (diy-part2.sh)"
echo "=========================================="

# ---------------------------------------------------------
# 1. 修改 config_generate 的默认值（首次开机生成的 /etc/config/system）
#   只动时区，LAN / 主机名等保持上游。
# ---------------------------------------------------------
CFG="package/base-files/files/bin/config_generate"

if [ -f "$CFG" ]; then
  sed -i "s/option timezone.*/option timezone 'CST-8'/" "$CFG"
  sed -i "s/option zonename.*/option zonename 'Asia\/Shanghai'/" "$CFG"
  echo "✅ config_generate 默认时区 -> CST-8 / Asia/Shanghai"
else
  echo "::warning::未找到 $CFG，跳过默认值修改"
fi

# ---------------------------------------------------------
# 2. 校验 IPTV 列表已随 files/ 带入
#    workflow 在上一步已执行 `mv files openwrt/files`，OpenWrt 构建系统会把
#    files/ 的内容原样覆盖进 rootfs。这里只做存在性与内容校验，出问题早报错。
#    → 最终固件里的路径：/www/iptv.m3u8
#    → 访问地址：http://192.168.1.1/iptv.m3u8
# ---------------------------------------------------------
IPTV="files/www/iptv.m3u8"

if [ -f "$IPTV" ]; then
  if head -n 1 "$IPTV" | grep -q '^#EXTM3U'; then
    echo "✅ IPTV 列表已带入: /www/iptv.m3u8 ($(grep -c '^#EXTINF' "$IPTV") 个频道, $(wc -c < "$IPTV") 字节)"
  else
    echo "::error::$IPTV 首行不是 #EXTM3U，文件可能损坏"
    exit 1
  fi
else
  echo "::warning::files/www/iptv.m3u8 不存在，固件将不含 IPTV 列表"
fi



# ---------------------------------------------------------
# 4. Test branch: follow LazuliKao upstream FTTR backend/frontend
#    pinned commits; re-apply TYFZA1 TARGET_taurus compatibility
#    because this tree's target symbol is TARGET_taurus, not the
#    upstream's TARGET_rtl9617c.
# ---------------------------------------------------------
sync_fttr_lazulikao() {
  local backend="feeds/rtl9617c/openwrt-fttr"
  local frontend="feeds/rtl9617c/luci-app-fttr"
  local bsha="e5c52fbe13e06a6da3dfe3b0d2ecbb529f0551be"
  # fsha: luci-app-fttr main 4123236 本地按上游 package:generate 生成（上游 package 分支 CI 尚未发布该提交）
  local fsha="3fc84f69b429bce2c2d74b2bee61efb9dc1222db"

  if [ -d "$backend/.git" ] || [ -f "$backend/.git" ]; then
    git -C "$backend" fetch https://github.com/LazuliKao/openwrt-fttr.git "$bsha" || \
      git -C "$backend" fetch https://github.com/LazuliKao/openwrt-fttr.git main
    git -C "$backend" checkout -f "$bsha"
    [ "$(git -C "$backend" rev-parse HEAD)" = "$bsha" ] || {
      echo "ERROR: LazuliKao openwrt-fttr pin mismatch"
      exit 1
    }
    sed -i 's/TARGET_rtl9617c/TARGET_taurus || TARGET_rtl9617c/g' "$backend/fttr/Makefile"
    sed -i 's/@TARGET_rtl9617c/@(TARGET_taurus||TARGET_rtl9617c)/g' "$backend/tyfza1-cane-fpga/Makefile"
    echo "✅ FTTR backend -> LazuliKao $bsha (TARGET_taurus compatible)"
  fi

  if [ -d "$frontend/.git" ] || [ -f "$frontend/.git" ]; then
    git -C "$frontend" fetch https://github.com/xiaomaoshou/rtl9617c-immortalwrt.git refs/tags/fttr-ui-package-4123236 || \
      git -C "$frontend" fetch https://github.com/LazuliKao/luci-app-fttr.git "$fsha"
    git -C "$frontend" checkout -f "$fsha"
    git -C "$frontend" clean -ffdx
    [ "$(git -C "$frontend" rev-parse HEAD)" = "$fsha" ] || {
      echo "ERROR: LazuliKao luci-app-fttr pin mismatch"
      exit 1
    }
    echo "✅ FTTR LuCI -> LazuliKao $fsha"
  fi
}
sync_fttr_lazulikao

# ---------------------------------------------------------
# 3. FTTR Rust package compatibility with the tree's Rust toolchain
#    openwrt-fttr (feed) still uses the legacy feed rust helper, whose
#    RUST_ARCH_DEPENDS contains "@!USE_RUST_TOOLCHAIN". With the official
#    workflow's CONFIG_USE_RUST_TOOLCHAIN=y this hides openwrt-fttr and
#    luci-app-fttr from Kconfig, so they are never built although the
#    TYFZA1 DEVICE_PACKAGES require them.  Adapt the package to the root
#    rust-package.mk (same Rust version, official toolchain).
# ---------------------------------------------------------
patch_fttr_rust_toolchain() {
  local mf
  for mf in \
    feeds/rtl9617c/openwrt-fttr/fttr/Makefile \
    fttr_core-feed/fttr/Makefile \
    feeds/fttr_core/fttr/Makefile; do
    [ -f "$mf" ] || continue
    if grep -q 'feeds/packages/lang/rust/rust-package.mk' "$mf" && \
       ! grep -q 'include $(INCLUDE_DIR)/rust-package.mk' "$mf"; then
      sed -i 's#include $(TOPDIR)/feeds/packages/lang/rust/rust-package.mk#include $(INCLUDE_DIR)/rust-package.mk#' "$mf"
      sed -i 's#PKG_BUILD_DEPENDS:=rust/host#PKG_BUILD_DEPENDS:=#g' "$mf"
      sed -i 's#DEPENDS:=$(RUST_ARCH_DEPENDS) #DEPENDS:=$(RUST_PKG_DEPENDS) #' "$mf"
      echo "✅ adapted openwrt-fttr Rust helper: $mf"
    fi
  done
}
patch_fttr_rust_toolchain

echo "=========================================="
echo "diy-part2.sh 完成"
echo "=========================================="
