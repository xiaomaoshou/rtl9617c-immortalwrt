# luci-app-fttr — OpenWrt package

Generated from [4123236e0dda72b2eb0a85cbb7d0ac11dfb7102e](https://github.com/crysister/luci-app-rtl9617c-fttr/commit/4123236e0dda72b2eb0a85cbb7d0ac11dfb7102e).
Version: 2026.12.29.092039.

Copy this directory into an OpenWrt tree as `package/luci-app-fttr`.
Select `luci-app-fttr` and optionally `luci-i18n-fttr-zh-cn`, then compile
with `make package/luci-app-fttr/compile V=s`. The backend `openwrt-fttr`
comes from https://github.com/LazuliKao/openwrt-fttr.
Enable the `LUCI_APP_FTTR_TOP_LEVEL_MENU` package option in menuconfig to
install FTTR as a top-level LuCI menu instead of under Network; both layouts
use the same prebuilt JavaScript.

Develop on the source repository's `main` branch; this branch is generated from built assets.
