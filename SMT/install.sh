#!/bin/sh
# SMT 0.1.1 for Linux. 仅安装本地、校验通过的程序，不下载或执行远程脚本。
set -eu
umask 077
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
unset CDPATH
version=0.1.1
base=/opt/smt
data=$base/data
exe=$base/smt
account=smt-live
mark='# Managed by SMT Linux offline installer'
self=$(cd -P "$(dirname "$0")" && pwd)/$(basename "$0")
src=${self%/*}
embedded=no
mode=${1:-install}
tmp=''
lock=''
rollback=no
had_unit=no
had_bin=no
was_running=no
was_enabled=no
unit_tmp=''
log() { printf '%s\n' "$*"; }
fail() { printf '错误：%s\n' "$*" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }
need() { has "$1" || fail "缺少命令 $1，请先安装对应工具。"; }
help_text() {
    cat <<'TXT'
SMT 0.1.1 离线安装
  sh install.sh check       识别 CPU、检查本地程序和校验值，不安装
  sudo sh install.sh        安装或更新服务，保留已有数据
  sudo sh install.sh status 查看服务状态
  sudo sh install.sh start  启动服务
  sudo sh install.sh stop   停止服务
  sudo sh install.sh restart 重启服务
  sudo sh install.sh uninstall 卸载程序和自启服务，保留数据和服务账号
root 用户可省略 sudo。数据目录为 /opt/smt/data，管理页使用 TCP 11989。
TXT
}
case $mode in
    -h|--help|help) help_text; exit 0 ;;
    check|install|start|stop|status|restart|uninstall) ;;
    *) help_text; exit 2 ;;
esac
[ "$#" -le 1 ] || fail '一次只能指定一个操作。'
[ "$(uname -s)" = Linux ] || fail '仅支持 Linux。'
detect_arch() {
    machine=$(uname -m)
    case "$machine" in
        x86_64|amd64) arch=amd64; digest=e38c1032f3fd2cee50ce8ff6f1a6cfd20373fb4c206b2223da7cf9e330f91ae5 ;;
        aarch64|arm64) arch=arm64; digest=c66def1b5e66041691a4fb040b8506d0e64de68edc342ea6e01fb76fec62742d ;;
        armv7*|armv8l|armhf) arch=armv7; digest=9d540b31e61f74049877a96626624b4d8dd5d5e83defbcb4d979705467434fb6 ;;
        *) fail "不支持的架构 $machine。支持 amd64、arm64、armv7 硬浮点。" ;;
    esac
    name=smt-linux-$arch
    log "SMT $version · Linux $machine · $name"
}
stage_binary() {
    need sha256sum
    if [ "$embedded" = yes ]; then
        need base64; need gzip; need awk
        awk -v cpu="$arch" '$0=="__SMT_" cpu "__" {copying=1;next} copying && /^__SMT_/ {exit} copying {print}' "$self" |
            base64 -d | gzip -dc > "$tmp/new" || fail '内嵌程序损坏，请重新下载。'
    elif [ -f "$src/$name" ]; then
        cat "$src/$name" > "$tmp/new" || fail '无法读取本地程序。'
    else
        archive=$src/smt-linux-$version.zip
        [ -f "$archive" ] || archive=$src/smt-linux-$version-install.zip
        [ -f "$archive" ] || fail "请把 $name 或 smt-linux-$version.zip 放在脚本同一目录。"
        need unzip
        unzip -p "$archive" "$name" > "$tmp/new" || fail '无法从原 ZIP 提取程序，建议解压后运行。'
    fi
    got=$(sha256sum "$tmp/new")
    [ "${got%% *}" = "$digest" ] || fail "SHA-256 不匹配，已拒绝安装 $name。请使用 0.1.1 原文件。"
    log 'SHA-256 校验通过。'
}
detect_init() {
    if [ -d /run/systemd/system ] && has systemctl; then
        manager=systemd; unit=/etc/systemd/system/smt.service
    elif [ -x /sbin/procd ] && [ -f /etc/rc.common ]; then
        manager=procd; unit=/etc/init.d/smt
    elif [ -x /sbin/openrc-run ] && has rc-service && has rc-update; then
        manager=openrc; unit=/etc/init.d/smt
    else
        fail '当前环境没有运行 systemd、OpenRC 或 OpenWrt procd。容器中请使用原包内的程序直接运行。'
    fi
}
service_action() {
    case $manager in
        systemd) systemctl "$1" smt.service ;;
        openrc) rc-service smt "$1" ;;
        procd) "$unit" "$1" ;;
    esac
}
reload_units() {
    if [ "$manager" = systemd ]; then systemctl daemon-reload; fi
}
autostart() {
    case "$manager:$1" in
        systemd:*) systemctl "$1" smt.service ;;
        openrc:enable) rc-update add smt default ;;
        openrc:disable) rc-update del smt default ;;
        procd:*) "$unit" "$1" ;;
    esac
}
enabled() {
    case $manager in
        systemd) systemctl is-enabled --quiet smt.service ;;
        openrc) [ -L /etc/runlevels/default/smt ] ;;
        procd) "$unit" enabled ;;
    esac
}
running() {
    case $manager in
        systemd) systemctl is-active --quiet smt.service ;;
        openrc|procd) service_action status >/dev/null 2>&1 ;;
    esac
}
listening() {
    for table in /proc/net/tcp /proc/net/tcp6; do
        [ -r "$table" ] || continue
        if awk '$2 ~ /:2ED5$/ && $4=="0A" {seen=1} END {exit !seen}' "$table"; then return 0; fi
    done
    return 1
}
ready() {
    running || return 1
    if has curl; then
        curl -q -fsS --noproxy '*' --max-time 2 http://127.0.0.1:11989/smt.m3u 2>/dev/null | grep -q '^#EXTM3U'
    else
        listening
    fi
}
# shellcheck disable=SC2317
cleanup() {
    rc=$?
    trap - EXIT HUP INT TERM
    set +e
    if [ "$rollback" = yes ]; then
        log '安装没有完成，正在恢复之前的程序和服务配置。' >&2
        if [ -f "$unit" ]; then
            service_action stop >/dev/null 2>&1
            if [ "$was_enabled" = no ]; then autostart disable >/dev/null 2>&1; fi
        fi
        restore_ok=yes
        if [ "$had_bin" = yes ]; then mv -f "$tmp/old" "$exe" || restore_ok=no
        else rm -f "$exe"; fi
        if [ "$had_unit" = yes ]; then
            cp -p "$tmp/unit.old" "$unit" || restore_ok=no
        else rm -f "$unit"; fi
        reload_units || restore_ok=no
        if [ "$was_enabled" = yes ]; then autostart enable || restore_ok=no; fi
        if [ "$was_running" = yes ]; then service_action start || restore_ok=no; fi
        if [ "$restore_ok" = no ]; then
            log "自动恢复未完整完成，请检查 $tmp 和服务状态。" >&2
            tmp=''
        fi
    fi
    if [ -n "$unit_tmp" ]; then rm -f "$unit_tmp"; fi
    if [ -n "$tmp" ]; then rm -rf "$tmp"; fi
    if [ -n "$lock" ]; then rmdir "$lock" 2>/dev/null || :; fi
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
if [ "$mode" = check ]; then
    detect_arch
    tmp=$(mktemp -d /tmp/smt-check.XXXXXX)
    stage_binary
    log '仅完成检查，未写入安装目录或更改服务。'
    exit 0
fi
[ "$(id -u)" = 0 ] || fail "需要 root 权限。请执行 sudo sh \"$self\" $mode"
detect_init
for item in "$base" "$data" "$exe" "$unit"; do
    [ ! -L "$item" ] || fail "发现符号链接 $item，未改动现有安装。"
done
if [ -e "$unit" ]; then
    if [ ! -f "$unit" ] || ! grep -Fqx "$mark" "$unit"; then
        fail "已有其他服务配置 $unit，请先确认并备份，脚本不会覆盖。"
    fi
    had_unit=yes
fi
if [ "$mode" != install ] && [ "$had_unit" != yes ]; then fail '未找到本脚本安装的 SMT 服务。'; fi
case $mode in
    start|stop|restart|status) service_action "$mode"; exit 0 ;;
esac
if [ -e "$base" ]; then
    if [ ! -d "$base" ] || [ "$(stat -c %u "$base")" != 0 ]; then
        fail "$base 不是 root 所有的目录，已停止。"
    fi
    case $(stat -c %a "$base") in
        *[2367]?|*[2367]) fail "$base 允许非 root 写入，已停止。" ;;
    esac
fi
if [ "$had_unit" = no ] && { [ -e "$exe" ] || [ -e /usr/lib/systemd/system/smt.service ] || [ -e /lib/systemd/system/smt.service ]; }; then
    fail '存在其他同名程序或服务。为保留原安装，已停止。'
fi
if [ ! -d "$base" ]; then
    if [ ! -d /opt ]; then mkdir -m 755 /opt; fi
    mkdir -m 755 "$base"
fi
mkdir "$base/.install-lock" 2>/dev/null || fail '另一个操作正在执行，或安装目录不可写。'
lock=$base/.install-lock
if [ "$had_unit" = yes ]; then
    if running; then was_running=yes; fi
    if enabled; then was_enabled=yes; fi
fi
if [ "$mode" = uninstall ]; then
    if [ "$was_running" = yes ]; then service_action stop; fi
    if [ "$was_enabled" = yes ]; then autostart disable; fi
    rm -f "$unit" "$exe"
    reload_units
    log "已卸载程序和服务。保留数据 $data 和专用账号 $account。"
    exit 0
fi
detect_arch
tmp=$(mktemp -d "$base/.stage.XXXXXX")
stage_binary
chmod 755 "$tmp/new"
if [ "$was_running" = no ] && listening; then
    fail 'TCP 11989 已被占用。请先停止旧进程后重试，脚本不会强制结束其他进程。'
fi
if ! id "$account" >/dev/null 2>&1; then
    if has useradd; then
        useradd -r -M -d "$data" -s /bin/false "$account"
    elif has adduser; then
        adduser -S -D -H -h "$data" -s /bin/false "$account"
    else
        fail "系统没有 useradd 或 adduser，请先创建无登录权限的非 root 账号 $account。"
    fi
fi
[ "$(id -u "$account")" != 0 ] || fail '不能使用 root 作为服务账号。'
if [ ! -d "$data" ]; then
    mkdir -m 700 "$data"
    chown "$account" "$data"
elif [ "$(stat -c %u "$data")" != "$(id -u "$account")" ]; then
    fail "$data 已存在且不属于服务账号，已停止以保留原数据。"
fi
chmod 700 "$data"
# 只在目标文件不存在时导入手动运行版的配置。原文件原地保留。
for file in tid_store.json admin_password.txt channels_cache.json; do
    dst=$data/$file
    [ ! -L "$dst" ] || fail "数据文件 $dst 是符号链接，请先检查。"
    if [ ! -e "$dst" ]; then
        [ "$had_unit" = no ] || continue
        for old in "$base/$file" "$src/$file"; do
            if [ -f "$old" ] && [ ! -L "$old" ]; then
                cat "$old" > "$tmp/import"
                chmod 600 "$tmp/import"
                chown "$account" "$tmp/import"
                mv -f "$tmp/import" "$dst"
                log "已导入 $file，源文件保留。"
                break
            fi
        done
    elif [ -f "$dst" ]; then
        [ "$(stat -c %h "$dst")" = 1 ] || fail "请先检查硬链接 $dst。"
        if [ "$(stat -c %u "$dst")" != "$(id -u "$account")" ]; then
            fail "$dst 的属主不是 $account，请先备份并确认目录归属。"
        fi
    else
        fail "$dst 不是普通文件。"
    fi
done
unit_tmp=$(mktemp "$unit.tmp.XXXXXX")
case $manager in
systemd)
    cat > "$unit_tmp" <<'UNIT'
# Managed by SMT Linux offline installer
[Unit]
Description=SMT live stream service
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=smt-live
WorkingDirectory=/opt/smt/data
ExecStart=/opt/smt/smt
Restart=on-failure
RestartSec=5s
UMask=0077
NoNewPrivileges=yes
PrivateTmp=yes
ProtectHome=yes
ProtectSystem=strict
ReadWritePaths=/opt/smt/data

[Install]
WantedBy=multi-user.target
UNIT
    chmod 644 "$unit_tmp"
    ;;
openrc)
    cat > "$unit_tmp" <<'UNIT'
#!/sbin/openrc-run
# Managed by SMT Linux offline installer
description="SMT live stream service"
command=/opt/smt/smt
command_user=smt-live
directory=/opt/smt/data
command_background=true
pidfile=/run/smt.pid
depend() {
    need net
}
UNIT
    chmod 755 "$unit_tmp"
    ;;
procd)
    cat > "$unit_tmp" <<'UNIT'
#!/bin/sh /etc/rc.common
# Managed by SMT Linux offline installer
START=95
STOP=10
USE_PROCD=1
start_service() {
    procd_open_instance
    procd_set_param command /bin/sh -c 'cd /opt/smt/data && exec /opt/smt/smt'
    procd_set_param user smt-live
    procd_set_param respawn 3600 5 5
    procd_set_param stdout 1
    procd_set_param stderr 1
    procd_close_instance
}
UNIT
    chmod 755 "$unit_tmp"
    ;;
esac
if [ "$had_unit" = yes ]; then cp -p "$unit" "$tmp/unit.old"; fi
if [ -f "$exe" ]; then cp -p "$exe" "$tmp/old"; had_bin=yes; fi
if [ "$was_running" = yes ]; then service_action stop; fi
rollback=yes
mv -f "$tmp/new" "$exe"
mv -f "$unit_tmp" "$unit"
unit_tmp=''
reload_units
if [ "$was_enabled" = no ]; then autostart enable; fi
service_action start
n=0
while ! ready; do
    n=$((n+1))
    [ "$n" -lt 20 ] || fail '服务未通过启动检查，请检查 11989 端口、数据权限和服务日志。'
    sleep 1
done
enabled || fail '开机自启状态异常。'
rollback=no
log "SMT $version 已启动。服务管理器为 $manager，已设置开机自启。"
log '管理地址  http://服务器IP:11989/tid'
log '播放列表  http://服务器IP:11989/smt.m3u'
log '管理账号  admin'
log "查看密码  sudo cat $data/admin_password.txt"
log '播放器接口无需登录。仅允许可信设备访问 11989，脚本不会修改防火墙。'
exit 0
