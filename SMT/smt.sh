#!/bin/sh
# SMT Linux manager | judy-gotv/Rust/SMT
# https://github.com/judy-gotv/Rust/tree/main/SMT
set -eu
umask 077
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
unset CDPATH
version=0.1.2
remote=https://raw.githubusercontent.com/judy-gotv/Rust/main/SMT
project=https://github.com/judy-gotv/Rust/tree/main/SMT
base=/opt/smt
data=$base/data
exe=$base/smt
ctl=$base/smt.sh
account=smt-live
mark='# Managed by SMT Linux offline installer'
mode=${1:-auto}
tmp=''
lock=''
rollback=no
had_unit=no
had_bin=no
was_running=no
was_enabled=no
unit_tmp=''
reset='' blue='' cyan='' dim='' bold='' green='' amber='' red='' badge=''
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-}" != dumb ]; then
    esc=$(printf '\033')
    reset="${esc}[0m"; blue="${esc}[1;94m"; cyan="${esc}[1;96m"
    dim="${esc}[90m"; bold="${esc}[1m"; green="${esc}[1;92m"
    amber="${esc}[1;93m"; red="${esc}[1;91m"; badge="${esc}[0;30;106m"
fi
log() { printf '  %s›%s %s\n' "$cyan" "$reset" "$*"; }
fail() { printf '  %s错误%s  %s\n' "$red" "$reset" "$*" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }
need() { has "$1" || fail "缺少命令 $1，请先安装对应工具。"; }
line() { printf '  %s────────────────────────────────────────────────────────────%s\n' "$dim" "$reset"; }
heading() {
    printf '\n  %s SMT %s  %s直播服务管理%s   %sv%s%s                      %s@judy-gotv%s\n' "$badge" "$reset" "$bold" "$reset" "$cyan" "$version" "$reset" "$blue" "$reset"
    printf '  在网页管理 TID 与频道，把 M3U 地址导入播放器即可收看。\n'
    line
}
help_text() {
    heading
    cat <<'TXT'
  smt.sh             首次运行直接安装，之后打开菜单
  smt.sh menu        打开交互菜单
  smt.sh install     安装当前版本，优先使用同目录的二进制
  smt.sh update      从 GitHub 更新程序与管理脚本
  smt.sh check       检查架构与 SHA-256，不修改服务
  smt.sh start       启动服务
  smt.sh stop        停止服务
  smt.sh restart     重启服务
  smt.sh status      查看状态和访问地址
  smt.sh logs        输出最近 80 行服务日志
  smt.sh info        查看使用介绍和项目地址
  smt.sh uninstall   卸载服务和程序，保留数据与服务账号
TXT
    printf '\n  %s\n\n' "$project"
}
intro() {
    heading
    printf '  %s01%s  打开 /tid，用 admin 和本机生成的密码登录。\n' "$cyan" "$reset"
    printf '  %s02%s  添加有权使用的 TID，选择生效项并刷新频道。\n' "$cyan" "$reset"
    printf '  %s03%s  将 /smt.m3u 的完整地址添加到播放器。\n\n' "$cyan" "$reset"
    printf '  主页  https://github.com/judy-gotv\n  项目  %s\n' "$project"
    printf '  数据  %s\n  密码  sudo cat %s/admin_password.txt\n' "$data" "$data"
    printf '\n  %s提醒%s  HTTP 播放接口免登录，请只向可信设备开放端口。\n' "$amber" "$reset"
}
download() {
    if has curl; then
        curl -q -fsSL --proto '=https' --connect-timeout 12 --retry 2 --max-time 180 -o "$2" "$remote/$1" || fail "下载失败，请检查 $remote/$1"
    elif has wget; then
        wget -O "$2" "$remote/$1" || fail "下载失败，请检查 $remote/$1"
    else
        fail '在线下载需要 curl 或支持 HTTPS 的 wget。也可使用完整离线包。'
    fi
    [ -s "$2" ] || fail "$1 下载结果为空。"
}
get_manager() {
    need sha256sum
    download smt.sh "$tmp/smt.sh"
    download smt.sh.sha256 "$tmp/smt.sh.sha256"
    expected=$(awk 'NR==1 && $2=="smt.sh" {print $1}' "$tmp/smt.sh.sha256")
    actual=$(sha256sum "$tmp/smt.sh")
    [ "${actual%% *}" = "$expected" ] || fail '脚本校验失败，可能正在发布新版，请稍后再试。'
    grep -Fqx '# SMT Linux manager | judy-gotv/Rust/SMT' "$tmp/smt.sh" || fail "脚本来源标记异常。"
    sh -n "$tmp/smt.sh" || fail '脚本格式异常。'
}
# 通过进程替换或管道运行时，不信任当前目录的脚本和二进制。
case "$0" in
    /dev/fd/*|/proc/*/fd/*|/dev/stdin|sh|bash|dash|ash|-*|*/sh|*/bash|*/ash|*/dash) self='' ;;
    *) self=$(cd -P "$(dirname "$0")" && pwd)/$(basename "$0") ;;
esac
case $mode in
    -h|--help|help) help_text; exit 0 ;;
    info) intro; exit 0 ;;
    auto|menu|check|install|update|start|stop|status|logs|restart|uninstall) ;;
    *) help_text; exit 2 ;;
esac
[ "$#" -le 1 ] || fail '一次只能指定一个操作。'
[ "$(uname -s)" = Linux ] || fail '仅支持 Linux。'
if [ -z "$self" ] || [ ! -f "$self" ]; then
    tmp=$(mktemp -d /tmp/smt-online.XXXXXX)
    trap 'rm -rf "$tmp"' EXIT
    trap 'exit 1' HUP INT TERM
    get_manager
    if [ "$mode" = update ]; then mode=install; fi
    if [ "$mode" = auto ] && [ -x "$exe" ] && [ ! -t 0 ]; then
        [ -c /dev/tty ] || fail '请在终端执行 smt.sh 打开菜单。'
        sh "$tmp/smt.sh" "$mode" </dev/tty
    else
        sh "$tmp/smt.sh" "$mode"
    fi
    exit 0
fi
src=${self%/*}
if [ "$mode" = auto ]; then
    if [ -x "$exe" ]; then mode=menu; else mode=install; fi
fi
if [ "$mode" != check ] && [ "$(id -u)" != 0 ]; then
    has sudo || fail '需要管理员权限，请使用 root 执行脚本。'
    exec sudo sh "$self" "$mode"
fi
detect_arch() {
    machine=$(uname -m)
    case "$machine" in
        x86_64|amd64) arch=amd64; digest=0e0c700337f506f40b2fbc426b483be30bfc0d8131ab7f7be5b528016a0edc1f ;;
        aarch64|arm64) arch=arm64; digest=42a4b5689721569ad0c31e2910f191a702c2defc276cbfec25720fe4f3de0c1e ;;
        armv7*|armv8l|armhf) arch=armv7; digest=3efb5f5badbf8879d4a2664a30dc505439d03157fd84738d6f366dc9a3acf8e2 ;;
        *) fail "不支持的架构 $machine。支持 amd64、arm64、armv7 硬浮点。" ;;
    esac
    name=smt-linux-$arch
    log "SMT $version · Linux $machine · $name"
}
stage_binary() {
    need sha256sum
    if [ -f "$src/$name" ] && [ "$self" != "$ctl" ] && [ "$self" != /usr/local/bin/smt.sh ]; then
        log "读取本地文件 $name"
        cat "$src/$name" > "$tmp/new" || fail '无法读取本地程序。'
    else
        log "从 judy-gotv/Rust 下载 $name"
        download "$name" "$tmp/new"
    fi
    got=$(sha256sum "$tmp/new")
    [ "${got%% *}" = "$digest" ] || fail "SHA-256 不匹配，已拒绝安装 $name。请使用同一版脚本和程序。"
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
host_ip() {
    host=''
    if has hostname; then
        host=$(hostname -I 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i ~ /^[0-9.]+$/ && $i !~ /^127\./) { print $i; exit }}')
    fi
    if [ -z "$host" ] && has ip; then
        host=$(ip -4 addr show 2>/dev/null | awk '$1=="inet" && $2 !~ /^127\./ {split($2,a,"/"); print a[1];exit}')
    fi
    url="http://${host:-127.0.0.1}:11989"
}
show_status() {
    host_ip
    if [ "$had_unit" != yes ]; then color=$amber; state='未安装'
    elif running; then color=$green; state='运行中'
    else color=$red; state='已停止'; fi
    printf '  %s● %s%s    %sLinux %s%s    %s    TCP 11989\n' "$color" "$state" "$reset" "$bold" "$(uname -m)" "$reset" "$manager"
    if [ "$had_unit" = yes ]; then
        printf '\n  %s管理页%s    %s/tid\n  %s播放源%s    %s/smt.m3u\n' "$cyan" "$reset" "$url" "$cyan" "$reset" "$url"
    fi
}
details() {
    show_status
    if [ "$had_unit" = yes ]; then
        printf '  %s首页%s      %s/\n' "$cyan" "$reset" "$url"
        printf '\n  登录账号  admin\n  查看密码  sudo cat %s/admin_password.txt\n' "$data"
        printf '  管理菜单  smt.sh\n'
        if [ -z "$host" ]; then printf '  其他设备请将 127.0.0.1 换成服务器的内网 IP。\n'; fi
    fi
}
show_logs() {
    case $manager in
        systemd) need journalctl; journalctl -u smt.service -n 80 --no-pager ;;
        openrc) [ -f /var/log/smt.log ] || fail '未找到日志，请先更新或启动服务。'; tail -n 80 /var/log/smt.log ;;
        procd) need logread; logread | grep -i 'smt' | tail -n 80 ;;
    esac
}
menu() {
    while :; do
        heading
        show_status
        line
        printf '  %s服务管理%s                      %s工具与帮助%s\n\n' "$blue" "$reset" "$blue" "$reset"
        printf '  %s1%s   安装 / 更新               %s5%s   状态与地址\n' "$cyan" "$reset" "$cyan" "$reset"
        printf '  %s2%s   启动服务                  %s6%s   最近日志\n' "$cyan" "$reset" "$cyan" "$reset"
        printf '  %s3%s   停止服务                  %s7%s   使用介绍\n' "$cyan" "$reset" "$cyan" "$reset"
        printf '  %s4%s   重启服务                  %s8%s   %s卸载服务%s\n' "$cyan" "$reset" "$red" "$reset" "$red" "$reset"
        printf '\n  %s0%s   退出菜单\n' "$dim" "$reset"
        line
        printf '  %s%s%s\n\n' "$dim" "$project" "$reset"
        printf '  %s›%s  请选择操作 %s[0-8]%s  ' "$cyan" "$reset" "$bold" "$reset"
        IFS= read -r choice || return 0
        case "$choice" in
            0|q|Q) return 0 ;;
            1)
                if [ "$self" = "$ctl" ] || [ "$self" = /usr/local/bin/smt.sh ]; then action=update
                else action=install; fi ;;
            2) action=start ;;
            3) action=stop ;;
            4) action=restart ;;
            5) action=status ;;
            6) action=logs ;;
            7) action=info ;;
            8)
                printf '  %s确定卸载并保留数据？%s [y/N]  ' "$red" "$reset"
                IFS= read -r answer || return 0
                case $answer in y|Y|yes|YES) action=uninstall ;; *) continue ;; esac ;;
            *) log '请输入 0 到 8 之间的数字。'; continue ;;
        esac
        if sh "$self" "$action"; then
            case "$action" in
                uninstall) return 0 ;;
                install|update) exec sh "$ctl" menu ;;
            esac
        else
            log '操作未完成，请检查上方提示。'
        fi
        printf '\n  按回车返回菜单  '
        IFS= read -r _ || return 0
    done
}
link_ctl() {
    target=$1
    shortcut=/usr/local/bin/${target##*/}
    if [ -L "$shortcut" ] && [ "$(readlink "$shortcut")" = "$target" ]; then return 0; fi
    if [ -L "$shortcut" ] || [ -e "$shortcut" ]; then
        log "保留其他程序的 $shortcut。可直接使用 $target"
    elif ! ln -s "$target" "$shortcut"; then
        log "快捷命令创建失败。可直接使用 $target"
    fi
}
remove_link() {
    shortcut=/usr/local/bin/${1##*/}
    if [ -L "$shortcut" ] && [ "$(readlink "$shortcut")" = "$1" ]; then rm -f "$shortcut"; fi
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
if [ "$mode" = update ]; then
    tmp=$(mktemp -d /tmp/smt-update.XXXXXX)
    log '正在获取 judy-gotv/Rust 的最新安装脚本…'
    get_manager
    sh "$tmp/smt.sh" install
    exit 0
fi
detect_init
for item in "$base" "$data" "$exe" "$unit" "$ctl"; do
    [ ! -L "$item" ] || fail "发现符号链接 $item，未改动现有安装。"
done
if [ -e "$unit" ]; then
    if [ ! -f "$unit" ] || ! grep -Fqx "$mark" "$unit"; then
        fail "已有其他服务配置 $unit，请先确认并备份，脚本不会覆盖。"
    fi
    had_unit=yes
fi
if [ "$mode" = menu ]; then menu; exit 0; fi
if [ "$mode" != install ] && [ "$had_unit" != yes ]; then fail '未找到本脚本安装的 SMT 服务。'; fi
case $mode in
    start|stop|restart) service_action "$mode"; log "服务操作 $mode 已执行。"; exit 0 ;;
    status) heading; details; exit 0 ;;
    logs) show_logs; exit 0 ;;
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
if [ -e "$ctl" ] && { [ ! -f "$ctl" ] || ! grep -Fqx '# SMT Linux manager | judy-gotv/Rust/SMT' "$ctl"; }; then
    fail "$ctl 存在同名文件，请先备份。"
fi
if [ "$mode" = uninstall ]; then
    if [ "$was_running" = yes ]; then service_action stop; fi
    if [ "$was_enabled" = yes ]; then autostart disable; fi
    remove_link "$ctl"
    remove_link "$exe"
    rm -f "$unit" "$exe" "$ctl"
    reload_units
    log "已卸载程序和服务。保留数据 $data 和专用账号 $account。"
    exit 0
fi
heading
detect_arch
tmp=$(mktemp -d "$base/.stage.XXXXXX")
stage_binary
cat "$self" > "$tmp/manager"
sh -n "$tmp/manager"
chmod 755 "$tmp/new" "$tmp/manager"
for dir in /usr/local /usr/local/bin; do
    if [ ! -d "$dir" ]; then mkdir -m 755 "$dir"; fi
done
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
            if [ "$old" = "$src/$file" ] && [ ! -f "$src/$name" ]; then continue; fi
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
output_log=/var/log/smt.log
error_log=/var/log/smt.log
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
mv -f "$tmp/manager" "$ctl"
rollback=no
had_unit=yes
link_ctl "$ctl"
link_ctl "$exe"
printf '\n  %s✓ 安装完成%s  已设置开机自启。\n' "$green" "$reset"
line
details
line
log '打开管理页添加 TID 并刷新频道，再把播放源地址导入播放器。'
log '播放接口免登录。请仅向可信设备开放 11989，脚本不会更改防火墙。'
exit 0
