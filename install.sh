#!/bin/bash
#===============================================================================
# sb 一键安装脚本
# 用法: git clone --depth 1 https://github.com/banls/sing-box-manager.git
#       sudo bash sing-box-manager/install.sh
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
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf -- "$WORK_DIR"' EXIT

# 检测架构
UNAME_M=$(uname -m)
case "$UNAME_M" in
    aarch64|arm64) ARCH="arm64" ;;
    x86_64|amd64)  ARCH="amd64" ;;
    *) err "不支持的架构: $UNAME_M"; exit 1 ;;
esac
info "检测到架构: $UNAME_M → $ARCH"

# 安装 jq
if ! command -v jq &>/dev/null; then
    info "安装 jq..."
    apt-get update -qq 2>/dev/null
    apt-get install -y jq 2>/dev/null || true
fi

# 安装 sing-box
if ! command -v sing-box &>/dev/null; then
    SING_VER="1.13.12"
    ASSET="sing-box-${SING_VER}-linux-${ARCH}.tar.gz"
    MIRROR_URL="https://github.com/banls/sing-box-manager/releases/download/v${SING_VER}/${ASSET}"
    UPSTREAM_URL="https://github.com/SagerNet/sing-box/releases/download/v${SING_VER}/${ASSET}"

    fetch_package() {
        if [[ "$1" == "$MIRROR_URL" ]] && command -v gh &>/dev/null; then
            gh release download "v$SING_VER" --repo github.com/banls/sing-box-manager \
                --pattern "$ASSET" --output - > sing-box.tar.gz && return 0
        fi
        curl -fsSL --max-time "$2" --retry 2 -o sing-box.tar.gz "$1"
    }

    download_singbox() {
        local url="$1" label="$2" timeout="$3"
        rm -f sing-box.tar.gz
        info "从 ${label} 下载..."
        if fetch_package "$url" "$timeout" \
            && [ -s sing-box.tar.gz ] \
            && gzip -t sing-box.tar.gz 2>/dev/null; then
            ok "${label} 下载成功"
            return 0
        fi
        rm -f sing-box.tar.gz
        return 1
    }

    info "下载 sing-box v${SING_VER} (${ARCH})..."
    cd "$WORK_DIR"
    if ! download_singbox "$UPSTREAM_URL" "GitHub 官方发布" 180 \
        && ! download_singbox "$MIRROR_URL" "GitHub 仓库镜像" 120; then
        err "下载失败，请手动下载:"
        err "  官方发布  $UPSTREAM_URL"
        err "  仓库镜像  $MIRROR_URL"
        exit 1
    fi
    tar xzf sing-box.tar.gz
    cp sing-box-*/sing-box /usr/bin/
    chmod +x /usr/bin/sing-box
    ok "sing-box 已安装: $(sing-box version 2>/dev/null | head -1)"
else
    ok "sing-box 已安装: $(sing-box version 2>/dev/null | head -1)"
fi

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
if [ -f "$SCRIPT_DIR/sb" ]; then
    cp "$SCRIPT_DIR/sb" /usr/bin/sb
else
    fetch_manager() {
        if command -v gh &>/dev/null; then
            gh api --hostname github.com -H 'Accept: application/vnd.github.raw+json' \
                'repos/banls/sing-box-manager/contents/sb?ref=master' > "$WORK_DIR/sb" && return 0
        fi
        curl -fsSL "https://raw.githubusercontent.com/banls/sing-box-manager/master/sb" -o "$WORK_DIR/sb"
    }
    if ! fetch_manager || [ ! -s "$WORK_DIR/sb" ]; then
        err "下载 sb 失败。私有仓库请先用有权限的账号克隆，再运行 sudo bash sing-box-manager/install.sh"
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
echo "    sb add                # 添加 VMess 代理"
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
