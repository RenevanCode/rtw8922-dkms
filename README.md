# rtw8922-dkms

Realtek RTL8922AE（Wi-Fi 7）及 rtw89 系列无线网卡在 Ubuntu / Debian 上的 DKMS 安装包。

## 来源与版权声明

本仓库**不包含原创驱动代码**，仅提供 Debian/Ubuntu 下的 DKMS 打包方式。

| 项目 | 说明 |
| --- | --- |
| 驱动源码（上游） | https://github.com/morrownr/rtw89 |
| 本包使用的分支 | https://github.com/a5a5aa555oo/rtw89 |
| 源码版权 | Copyright (c) 2019-2020 Realtek Corporation |
| 源码许可证 | `SPDX-License-Identifier: GPL-2.0 OR BSD-3-Clause` |
| 本仓库许可证 | GPL-2.0（见 [LICENSE](LICENSE)） |

`rtw89/` 目录为上游源码原样引入，未修改驱动逻辑。

## 支持的芯片

- **USB**：RTL8851BU、RTL8852BU
- **PCIe**：RTL8851BE、RTL8852AE、RTL8852BE、RTL8852CE、RTL8922AE

## 环境要求

- Ubuntu 22.04 / Debian 12 或更新版本
- 内核 6.6 及以上
- `dkms`、`build-essential`、`linux-headers-$(uname -r)`

## 安装

### 方式一：安装预编译 deb（推荐）

从 [Releases](../../releases) 下载对应架构的 deb 后执行：

```bash
sudo apt install ./rtw8922-dkms_6.16-0ubuntu1_amd64.deb
```

### 方式二：本地构建后安装

```bash
chmod +x build_rtw89_deb.sh
./build_rtw89_deb.sh
sudo apt install ./rtw8922-dkms_6.16-0ubuntu1_amd64.deb
```

安装包会自动完成以下操作：

1. DKMS 注册并针对当前内核编译
2. 安装固件到 `/lib/firmware/rtw89/`
3. 安装 `/etc/modprobe.d/rtw89.conf`
4. `depmod` 刷新模块依赖并加载驱动

内核升级后 DKMS 会自动重新编译，无需手动干预。

## 验证

```bash
dkms status | grep rtw89          # 应为 installed
lsmod | grep rtw89                # 应能看到 rtw89_* 模块
iw dev                            # 应能看到无线接口
```

## 卸载

```bash
sudo apt remove --purge rtw8922-dkms
```

## Secure Boot

若系统开启了 Secure Boot，需要对 DKMS 模块签名并注册 MOK：

```bash
sudo mokutil --import /var/lib/shim-signed/mok/MOK.der
```

重启后在 MOK 管理界面完成注册，否则模块无法加载。

## 目录结构

```
rtw8922-dkms/
├── LICENSE                  GPL-2.0 全文
├── README.md
├── build_rtw89_deb.sh       打包脚本
├── dist/                    本地构建产物（不纳入 git）
└── rtw89/rtw89-main/        驱动源码（上游原样引入）
```

## 更新驱动版本

1. 用上游最新代码替换 `rtw89/` 目录
2. 修改 `build_rtw89_deb.sh` 中的 `VERSION`
3. 重新执行脚本构建，发布新的 Release

---

## English

DKMS packaging for the Realtek rtw89 wireless driver (RTL8922AE and related
chips) on Ubuntu / Debian.

The driver source is **not** original work. It comes from
[morrownr/rtw89](https://github.com/morrownr/rtw89); this package uses
[a5a5aa555oo/rtw89](https://github.com/a5a5aa555oo/rtw89). Copyright (c)
2019-2020 Realtek Corporation, licensed under `GPL-2.0 OR BSD-3-Clause`.

This repository only adds Debian packaging (`build_rtw89_deb.sh`) on top of
the upstream source.

```bash
sudo apt install ./rtw8922-dkms_6.16-0ubuntu1_amd64.deb
```
