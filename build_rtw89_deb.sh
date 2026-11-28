#!/bin/bash
# ============================================================
# 把 rtw89-main 源码打包成 DKMS .deb 安装包
# 产物: rtw8922-dkms_<版本>_<架构>.deb
# 客户机器安装: sudo apt install ./rtw8922-dkms*.deb
# 内核升级后 dkms 自动重新编译, 不会掉驱动
# ============================================================
set -e

SRC_DIR="$(cd "$(dirname "$0")" && pwd)/rtw89/rtw89-main"
ARCH="amd64"
VERSION="6.16"
PKGNAME="rtw8922-dkms"
DEB_REV="0ubuntu2"
DEB_NAME="${PKGNAME}_${VERSION}-${DEB_REV}_${ARCH}.deb"

if [ ! -f "$SRC_DIR/dkms.conf" ]; then
    echo "错误: 找不到 $SRC_DIR/dkms.conf, 请确认 rtw89-main 目录完整"
    exit 1
fi

BUILD_DIR="$(mktemp -d /tmp/rtw89-deb-build.XXXXXX)"
trap "rm -rf $BUILD_DIR" EXIT

echo ">>> 复制源码到 $BUILD_DIR/usr/src/rtw89-${VERSION}/"
mkdir -p "$BUILD_DIR/usr/src/rtw89-${VERSION}"
cp -r "$SRC_DIR"/* "$BUILD_DIR/usr/src/rtw89-${VERSION}/"
# dkms.conf 必须在源码根目录
cp "$SRC_DIR/dkms.conf" "$BUILD_DIR/usr/src/rtw89-${VERSION}/dkms.conf"

echo ">>> 创建 DEBIAN 控制目录"
mkdir -p "$BUILD_DIR/DEBIAN"

# ---- control ----
cat > "$BUILD_DIR/DEBIAN/control" <<EOF
Package: ${PKGNAME}
Version: ${VERSION}-${DEB_REV}
Section: kernel
Priority: optional
Architecture: ${ARCH}
Depends: dkms, build-essential, linux-firmware
Recommends: iw
Description: Realtek rtw89 wireless drivers (DKMS)
 This package provides the out-of-tree Realtek rtw89 drivers via DKMS,
 covering: RTL8851B, RTL8852A/B/C, RTL8852BT, RTL8922A and related USB/PCIe
 variants. Installed modules are rebuilt automatically on kernel upgrades.
Maintainer: RenevanCode <1534565383@qq.com>
EOF

# ---- preinst: 清理旧版本残留 ----
cat > "$BUILD_DIR/DEBIAN/preinst" <<'EOF'
#!/bin/bash
set -e
DKMS_VER="__DKMS_VER__"
# 如果旧版本 rtw89 已在 DKMS 注册, 先移除
if dkms status 2>/dev/null | grep -q "^rtw89"; then
    dkms remove -m rtw89 -v "$DKMS_VER" --all 2>/dev/null || true
fi
# 卸载所有 rtw89_* 模块, 避免编译时被占用
for mod in $(lsmod | awk '/^rtw89/{print $1}'); do
    rmmod "$mod" 2>/dev/null || true
done
exit 0
EOF
chmod 755 "$BUILD_DIR/DEBIAN/preinst"

# ---- postinst: DKMS 编译 + 固件安装 + 加载 ----
cat > "$BUILD_DIR/DEBIAN/postinst" <<'EOF'
#!/bin/bash
set -e

DKMS_VER="__DKMS_VER__"

# 0. 动态检查当前运行内核的头文件, 缺了才装 (避免拉 5.15 GA 头文件)
KVER="$(uname -r)"
if [ ! -d "/lib/modules/${KVER}/build" ] && [ ! -d "/usr/src/linux-headers-${KVER}" ]; then
    echo "当前内核 ${KVER} 缺少头文件, 正在安装 linux-headers-${KVER}..."
    apt-get update -qq || true
    apt-get install -y "linux-headers-${KVER}" || \
        apt-get install -y "linux-headers-generic" || true
fi

# 1. DKMS add + build + install
if dkms status -m rtw89 -v "$DKMS_VER" 2>/dev/null | grep -q "installed"; then
    dkms remove -m rtw89 -v "$DKMS_VER" --all >/dev/null 2>&1 || true
fi
dkms add -m rtw89 -v "$DKMS_VER" -k "$KVER"
dkms build -m rtw89 -v "$DKMS_VER" -k "$KVER"
dkms install -m rtw89 -v "$DKMS_VER" -k "$KVER"

# 2. 安装固件到 /lib/firmware/rtw89/ (驱动加载必需)
install -d /lib/firmware/rtw89
install -m 644 /usr/src/rtw89-${DKMS_VER}/firmware/*.bin /lib/firmware/rtw89/
# 固件许可证必须随固件一起分发
install -m 644 /usr/src/rtw89-${DKMS_VER}/firmware/LICENCE.rtlwifi_firmware.txt /lib/firmware/rtw89/

# 3. 安装 modprobe 配置
install -D -m 644 /usr/src/rtw89-${DKMS_VER}/rtw89.conf /etc/modprobe.d/rtw89.conf

# 4. 刷新模块依赖并加载
depmod -a
# 只加载核心模块, 其余按需自动加载
modprobe rtw89_core_git 2>/dev/null || true

echo ""
echo "rtw89 DKMS 驱动安装完成:"
echo "  源码位置: /usr/src/rtw89-${DKMS_VER}/"
echo "  固件位置: /lib/firmware/rtw89/"
echo "  下次内核升级时 DKMS 会自动重新编译, 无需手动操作"
echo "  查看: dkms status | grep rtw89"
EOF
chmod 755 "$BUILD_DIR/DEBIAN/postinst"

# ---- prerm: 卸载前移除 DKMS ----
cat > "$BUILD_DIR/DEBIAN/prerm" <<'EOF'
#!/bin/bash
set -e
DKMS_VER="__DKMS_VER__"
# 卸载所有 rtw89_* 模块
for mod in $(lsmod | awk '/^rtw89/{print $1}'); do
    rmmod "$mod" 2>/dev/null || true
done
dkms remove -m rtw89 -v "$DKMS_VER" --all 2>/dev/null || true
exit 0
EOF
chmod 755 "$BUILD_DIR/DEBIAN/prerm"

# ---- postrm: 清理固件和 modprobe 配置 ----
cat > "$BUILD_DIR/DEBIAN/postrm" <<'EOF'
#!/bin/bash
set -e
# 只有彻底卸载 (purge) 时才删固件
if [ "$1" = "purge" ]; then
    rm -rf /lib/firmware/rtw89
    rm -f /etc/modprobe.d/rtw89.conf
fi
exit 0
EOF
chmod 755 "$BUILD_DIR/DEBIAN/postrm"

# 统一注入 DKMS 版本号, 避免 preinst/postinst/prerm 多处硬编码
for f in preinst postinst prerm; do
    sed -i "s/__DKMS_VER__/${VERSION}/g" "$BUILD_DIR/DEBIAN/$f"
done

echo ">>> 计算目录大小并修正"
SIZE=$(du -sk "$BUILD_DIR/usr" | cut -f1)
echo "Installed-Size: $SIZE" >> "$BUILD_DIR/DEBIAN/control"

echo ">>> 打包: $DEB_NAME"
dpkg-deb --build --root-owner-group "$BUILD_DIR" "$(pwd)/$DEB_NAME"

echo ""
echo "✓ 完成: $(pwd)/$DEB_NAME"
echo ""
echo "客户机器安装:"
echo "  sudo apt install ./${DEB_NAME}"
echo ""
echo "验证:"
echo "  dkms status | grep rtw89"
echo "  lsmod | grep rtw89"
echo "  iw dev"
