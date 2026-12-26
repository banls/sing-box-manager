#!/bin/bash
#===============================================================================
# sb 一键安装脚本
# 在线安装  (script=$(curl -fsSL https://raw.githubusercontent.com/banls/sing-box-manager/master/install.sh) && sudo bash -c "$script")
# 本地安装  sudo bash install.sh
#===============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'
BOLD='\033[1m'; NC='\033[0m'

ok()   { echo -e "  ${GREEN}✓${NC} $*"; }
info() { echo -e "  ${CYAN}ℹ${NC} $*"; }
err()  { echo -e "  ${RED}✗${NC} $*" >&2; }

echo -e "${BOLD}${CYAN}"
echo "  ╔═══════════════════════════════════════╗"
echo "  ║   sb — sing-box 代理管理器 安装程序  ║"
echo "  ╚═══════════════════════════════════════╝"
echo -e "${NC}"

[ "${EUID:-$(id -u)}" -eq 0 ] || { err "需要 root 权限"; exit 1; }
# 通过 bash -c 在线安装时，不能把当前目录中的同名文件当作仓库文件。
SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
    SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
fi
WORK_DIR="$(mktemp -d)"
trap 'rm -rf -- "$WORK_DIR"' EXIT

# 两个入口均可独立运行。更新版本时同步此段，测试会检查两份实现是否一致。
# BEGIN SING_BOX_DOWNLOAD
download_sing_box() (
    local version="${SB_SING_BOX_VERSION:-1.14.11}" machine arch expected work_dir package url
    machine=$(uname -m) || exit 1
    case "$machine" in
        x86_64|amd64|x64)    arch=amd64 ;;
        i[3-6]86|386|x86)    arch=386 ;;
        aarch64|arm64)       arch=arm64 ;;
        armv7l|armv8l|armv7) arch=armv7 ;;
        armv6l|armv6)        arch=armv6 ;;
        armv5l|armv5tel|armv5tejl|armv5) arch=armv5 ;;
        *) err "不支持的处理器架构 $machine"; exit 1 ;;
    esac

    # 固定上游发布时的 SHA-256，只接受已备份并校验过的版本。
    case "$version/$arch" in
        1.14.11/386)      expected=fd8cd6b78cfd2b6cfd6a126da609adda03a7ced5de812e98b026abdaf4f04a8b ;;
        1.14.11/amd64)    expected=4ee312005becc6cdb9315508f42238d2908eac62cde895d2000aa278ec7feeec ;;
        1.14.11/arm64)    expected=ec4d676f4f92b6f75065eb9b8e5ea9a3f4181d0624ba1517b5bebd4409bf4182 ;;
        1.14.11/armv5)    expected=413366d9cfb471265751401edfc4928a97d46d17e90976bf1731a8db39bf4c7d ;;
        1.14.11/armv6)    expected=dca5b7cf3e2f74b0962655ea9eb5009272aaa339562d46ef333d85bb17333102 ;;
        1.14.11/armv7)    expected=a5ab2c914082f3f3c20fbb3608ffcc7fc13ca134889a0925dd46e0b64216e137 ;;
        1.13.12/386)      expected=a89e392080d592ffcf9475b2fe7002ea4ac365435497ab8aab46c460b2ed7bd0 ;;
        1.13.12/amd64)    expected=1540533adb3df24f5ad5f14b5c7ca3dbc2401b10a1c1eb278fcadcada47ec6c4 ;;
        1.13.12/arm64)    expected=1ffa3b48ad6fa98f9fd810482e39bdd5b6157782ef11ce37d67bdcfd9338547a ;;
        1.13.12/armv5)    expected=218c58eb9e0c48ecfa22ab603ce3179b6dee0bb42ad89d243d370b2382e63171 ;;
        1.13.12/armv6)    expected=ef5350e4238f11953d8d68dcb4f49ca3b4ce9f49d6fce4626dd12c7999844850 ;;
        1.13.12/armv7)    expected=d504e66610e1162860645ec3e3cfb3b4f7fe52127f279699d5101487a185816e ;;
        *) err "未收录该版本和架构 $version/$arch"; exit 1 ;;
    esac

    package="sing-box-${version}-linux-${arch}"
    url="https://github.com/banls/sing-box-manager/releases/download/v${version}/${package}.tar.gz"
    work_dir=$(mktemp -d) || exit 1
    trap 'rm -rf -- "$work_dir"' EXIT
    cd "$work_dir" || exit 1
    info "从 banls/sing-box-manager 下载 sing-box v$version ($arch)..."
    if ! curl -fsSL --proto '=https' --retry 3 --connect-timeout 15 --max-time 300 \
        -o sing-box.tar.gz "$url"; then
        err "下载失败，请检查网络或稍后重试 $url"
        exit 1
    fi
    if ! printf '%s  sing-box.tar.gz\n' "$expected" | sha256sum -c -; then
        err "安装包 SHA-256 校验失败，已停止安装"
        exit 1
    fi
    tar -xzf sing-box.tar.gz "$package/sing-box" || exit 1
    install -m 0755 "$package/sing-box" /usr/bin/sing-box
)
# END SING_BOX_DOWNLOAD

# VLESS 链接解析和出站导入依赖 Python 标准库
if ! command -v python3 &>/dev/null; then
    info "安装 Python 3..."
    apt-get update -qq
    apt-get install -y python3
fi

# 安装 jq
if ! command -v jq &>/dev/null; then
    info "安装 jq..."
    apt-get update -qq 2>/dev/null
    apt-get install -y jq 2>/dev/null || true
fi

# 已安装的版本保持不变
if ! command -v sing-box &>/dev/null; then
    download_sing_box
fi
ok "sing-box 已安装: $(sing-box version 2>/dev/null | head -1)"

# 安装 systemd 服务
if [ ! -f /usr/lib/systemd/system/sing-box.service ]; then
    info "创建 systemd 服务..."
    cat > /usr/lib/systemd/system/sing-box.service << 'UNIT'
[Unit]
Description=sing-box service
Documentation=https://sing-box.sagernet.org
After=network-online.target nss-lookup.target
Wants=network-online.target

[Service]
ExecStart=/usr/bin/sing-box -D /var/lib/sing-box -C /etc/sing-box run
Restart=on-failure
RestartSec=5
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
UNIT
    mkdir -p /var/lib/sing-box /etc/sing-box
    systemctl daemon-reload
    systemctl enable sing-box
    ok "systemd 服务已创建"
else
    ok "systemd 服务已存在"
fi

# 安装 sb 管理器
info "安装 sb 管理器..."
if [[ -n "$SCRIPT_DIR" && -f "$SCRIPT_DIR/sb" ]]; then
    cp "$SCRIPT_DIR/sb" /usr/bin/sb
else
    if ! curl -fsSL --retry 2 --max-time 60 "https://raw.githubusercontent.com/banls/sing-box-manager/master/sb" -o "$WORK_DIR/sb" \
        || ! grep -Fxq '#!/bin/bash' "$WORK_DIR/sb" || ! bash -n "$WORK_DIR/sb"; then
        err "无法从 GitHub 下载有效的 sb 脚本，请检查网络或克隆仓库后本地安装"
        exit 1
    fi
    cp "$WORK_DIR/sb" /usr/bin/sb
fi
chmod +x /usr/bin/sb
ok "sb 已安装到 /usr/bin/sb"

# 初始化 ~/.sb
mkdir -p /root/.sb/{proxies,backup}
touch /root/.sb/domains.conf

# 如果有现有配置，导入
if [ -f /etc/sing-box/config.json ]; then
    info "检测到现有配置，导入代理..."
    sb import 2>/dev/null || true
fi

echo
echo -e "  ${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "  ${GREEN}  安装完成! 🎉${NC}"
echo -e "  ${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo
echo "  快速开始:"
echo "    sb add vless          # 粘贴 VLESS 链接（不回显）"
echo "    sb add                # 添加 VMess 代理或粘贴 VLESS 链接"
echo "    sb use <名称>          # 切换到该代理"
echo "    sb route preset         # 加载常用直连域名"
echo "    sb apply              # 应用配置"
echo
echo "  常用命令:"
echo "    sb list               # 查看代理列表"
echo "    sb use <名称>          # 切换代理"
echo "    sb status             # 查看状态"
echo "    sb help               # 帮助"
echo
