<div align="center">

# 📺 SMT 直播服务

**在浏览器里管理 TID，在播放器里订阅频道。**

![version](https://img.shields.io/badge/SMT-v0.1.2-2563eb?style=flat-square)
![Linux](https://img.shields.io/badge/Linux-amd64%20%7C%20arm64%20%7C%20armv7-0f766e?style=flat-square)
![service](https://img.shields.io/badge/service-systemd%20%7C%20OpenRC%20%7C%20procd-475569?style=flat-square)

[一键安装](#一键安装) · [管理菜单](#管理菜单) · [界面预览](#界面预览) · [常见问题](#常见问题) · [English](#english)

[**@judy-gotv**](https://github.com/judy-gotv)　/　[**Rust · SMT**](https://github.com/judy-gotv/Rust/tree/main/SMT)

</div>

SMT 是用 Rust 编写的 Linux 直播代理。它根据你选择的 TID 获取可用频道，生成一条 M3U 订阅地址。电视、手机和电脑可以在同一局域网内使用这条地址。切换 TID 后，播放器重新载入订阅即可更新频道。

- **管理多个 TID**　网页支持添加、切换和删除，绿色标记显示当前生效项。切换后自动刷新频道。
- **保留频道缓存**　重启时读取与当前 TID 和上游匹配的本地缓存。刷新同一份列表时，旧列表仍可使用。
- **减少重复下载**　多个播放器同时请求同一切片时，可以共用一次下载。
- **管理服务**　自动选择 Linux 程序，校验 SHA-256，配置开机自启。更新后若启动检查失败，脚本会尝试恢复旧程序和服务配置。

## 一键安装

在 Linux 服务器的 **Bash** 终端执行。首次运行自动安装，已有服务时打开菜单，选择 **1** 更新。

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/judy-gotv/Rust/main/SMT/smt.sh)
```

需要 root 或 sudo 权限、curl 和 sha256sum。脚本支持 systemd、OpenRC 和 OpenWrt procd，安装到 `/opt/smt`，使用独立账号 `smt-live` 运行。`install.sh` 与 `smt.sh` 是相同的安装入口。

### 第一次使用

1. 运行 `sudo cat /opt/smt/data/admin_password.txt` 查看随机密码。root 用户可省略 `sudo`。
2. 打开 `http://服务器IP:11989/tid`，用账号 `admin` 和上一步的密码登录。
3. 添加自己有权使用的 TID。第一条自动生效，稍后刷新页面查看频道数。
4. 打开播放器的网络播放列表，填入 `http://服务器IP:11989/smt.m3u`。如果刚切换了 TID，请重新加载订阅。

> [!IMPORTANT]
> 把“服务器IP”换成设备能访问的内网地址。网页使用 HTTP Basic 登录，服务默认监听 `0.0.0.0:11989`，播放接口无需登录。只允许可信设备访问 TCP 11989。远程管理请使用私有隧道或配置 HTTPS 的反向代理，并限制直连。脚本不会修改防火墙。

## 管理菜单

安装后输入 `smt.sh` 即可打开。选 **5** 看地址，选 **6** 看日志，选 **7** 看使用介绍。

<div align="center">
  <img src="./assets/menu.png" width="660" alt="SMT 彩色终端菜单，显示服务状态、访问地址和管理选项">
</div>

| 菜单 | 命令 | 操作 |
| :--: | :-- | :-- |
| 1 | `smt.sh update` | 从本项目更新脚本和对应架构的程序，保留数据 |
| 2 | `smt.sh start` | 启动服务 |
| 3 | `smt.sh stop` | 停止服务 |
| 4 | `smt.sh restart` | 重启服务 |
| 5 | `smt.sh status` | 查看运行状态、管理地址和播放地址 |
| 6 | `smt.sh logs` | 查看最近 80 行日志 |
| 7 | `smt.sh info` | 查看使用介绍、项目地址和密码文件位置 |
| 8 | `smt.sh uninstall` | 卸载程序、快捷命令和服务，保留数据与服务账号 |
| 0 | — | 退出菜单 |

运行 `smt.sh help` 查看完整命令表。交互菜单会在卸载前要求确认。直接执行 `smt.sh uninstall` 会立即卸载。若全局命令与已有程序同名，可使用 `sudo sh /opt/smt/smt.sh`。设置 `NO_COLOR=1` 可关闭终端配色。

## 界面预览

| 页面 | 地址 | 用途 |
| :-- | :-- | :-- |
| 首页 | `http://服务器IP:11989/` | 查看服务状态、当前 TID、端口与频道数 |
| TID 管理 | `http://服务器IP:11989/tid` | 添加、切换、删除 TID，手动刷新频道 |
| 播放列表 | `http://服务器IP:11989/smt.m3u` | 在播放器中订阅 |
| 单频道 | `http://服务器IP:11989/smt/<频道ID>` | 从播放列表中复制对应地址 |

<div align="center">
  <img src="./assets/tid.png" width="680" alt="浏览器中的 TID 管理页，两个示例 TID 及 judy-gotv 页脚">
  <br>
  <sub>截图使用演示数据，程序不内置 TID。可用频道由你的权限和上游状态决定。</sub>
</div>

<details>
<summary>查看首页和手机上的 TID 管理页</summary>

<div align="center">
  <img src="./assets/home.png" width="680" alt="SMT 直播服务首页">
  <br><br>
  <img src="./assets/tid-mobile.png" width="350" alt="手机浏览器中的管理页">
</div>

</details>

## 离线安装与升级

将 `SMT` 目录复制到服务器，在该目录运行。已有 0.1.1 脚本安装的服务也可直接用这组命令更新。

```sh
sh ./smt.sh check
sudo sh ./smt.sh install
```

`check` 会验证当前设备对应的二进制。离线使用时，脚本与该文件必须放在一起。若缺少本地程序，脚本会尝试从本项目下载。完整目录可用 `sha256sum -c SHA256SUMS` 校验。

| `uname -m` | 程序 | 常见设备 |
| :-- | :-- | :-- |
| `x86_64` / `amd64` | `smt-linux-amd64` | x86 服务器、软路由、NAS |
| `aarch64` / `arm64` | `smt-linux-arm64` | 64 位 ARM 服务器和开发板 |
| `armv7l` / `armhf` | `smt-linux-armv7` | 32 位 ARM 硬浮点设备 |

三个版本均为静态链接的 Linux 程序。没有服务管理器时，可在普通用户可写的独立目录内前台运行，例如 `chmod +x ./smt-linux-amd64 && ./smt-linux-amd64`。此时密码、TID 和缓存存放在当前工作目录。

### 数据与迁移

脚本安装的数据目录为 `/opt/smt/data`。升级前请妥善备份其中的 `tid_store.json`、`admin_password.txt` 和 `channels_cache.json`。请勿上传这些文件。

手动运行转为服务时，先停止旧进程并备份。将旧数据放在本地安装脚本和对应二进制所在目录，执行上面的离线安装命令。首次安装只导入目标目录中缺失的文件。存在其他同名服务时，先确认其来源再处理。

## 常见问题

**频道数量一直是 0 怎么办？**

打开 `/tid`，确认有生效的 TID，单击“刷新频道列表”，稍后重新加载页面。仍为空时，用 `smt.sh logs` 查看上游连接和请求情况。生效标记只表示当前选择。

**其他设备打不开管理页怎么办？**

在服务器执行 `smt.sh status` 查看地址。`127.0.0.1` 只可在本机使用。多网卡设备请选用播放器所在局域网可达的地址，并检查端口和防火墙规则。

**安装时提示校验失败怎么办？**

确认脚本和二进制来自同一版本。发布期间文件可能尚未同步，稍后重新下载完整目录再试。请保留校验步骤。

---

## English

**SMT** is a Rust live-stream proxy for Linux. Manage authorized TIDs in a browser and subscribe to a single M3U URL from media players on your trusted network. The active TID determines which channels are available.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/judy-gotv/Rust/main/SMT/smt.sh)
```

The installer selects amd64, arm64 or armv7 hard-float, verifies the binary and sets up systemd, OpenRC or procd. For offline installation, copy the `SMT` directory and run `sudo sh ./smt.sh install` from it.

1. Read the generated password with `sudo cat /opt/smt/data/admin_password.txt`.
2. Open `http://SERVER_IP:11989/tid`, sign in as `admin` and add your TID.
3. Subscribe to `http://SERVER_IP:11989/smt.m3u` in your media player.
4. Run `smt.sh` for the menu, `smt.sh status` for addresses or `smt.sh update` to upgrade. Uninstalling retains `/opt/smt/data`.

The management UI uses HTTP Basic authentication. Playback routes are open to anyone who can reach the server. Restrict access to trusted devices and use HTTPS or a private tunnel for remote administration.

<div align="center">

[**judy-gotv · GitHub**](https://github.com/judy-gotv)　·　[**SMT 项目**](https://github.com/judy-gotv/Rust/tree/main/SMT)

</div>
