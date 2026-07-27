#!/bin/bash
#===============================================================================
# sb 一键安装脚本
# 用法: curl -fsSL <raw-url> -o /tmp/install-sing-box-manager.sh
#       sudo bash /tmp/install-sing-box-manager.sh
#       或: sudo bash install.sh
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
    GITEE_URL="https://gitee.com/banls/sing-box-manager/releases/download/v${SING_VER}/sing-box-${SING_VER}-linux-${ARCH}.tar.gz"
    GH_URL="https://github.com/SagerNet/sing-box/releases/download/v${SING_VER}/sing-box-${SING_VER}-linux-${ARCH}.tar.gz"

    download_singbox() {
        local url="$1" label="$2" timeout="$3"
        rm -f sing-box.tar.gz
        info "从 ${label} 下载..."
        if curl -L --max-time "${timeout}" --retry 2 -o sing-box.tar.gz "$url" 2>/dev/null \
            && [ -s sing-box.tar.gz ] \
            && gzip -t sing-box.tar.gz 2>/dev/null; then
            ok "${label} 下载成功"
            return 0
        fi
        rm -f sing-box.tar.gz
        return 1
    }

    info "下载 sing-box v${SING_VER} (${ARCH})..."
    cd /tmp
    if download_singbox "$GITEE_URL" "Gitee 镜像" 120; then
        :
    elif download_singbox "$GH_URL" "GitHub" 180; then
        :
    else
        err "下载失败，请手动下载:"
        err "  Gitee:  $GITEE_URL"
        err "  GitHub: $GH_URL"
        exit 1
    fi
    tar xzf sing-box.tar.gz
    cp sing-box-*/sing-box /usr/bin/
    chmod +x /usr/bin/sing-box
    rm -rf sing-box.tar.gz sing-box-*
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
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$SCRIPT_DIR/sb" ]; then
    cp "$SCRIPT_DIR/sb" /usr/bin/sb
else
    # 从网络安装
    curl -fsSL "https://gitee.com/banls/sing-box-manager/raw/master/sb" -o /usr/bin/sb 2>/dev/null || {
        err "下载 sb 失败，请检查网络"
        exit 1
    }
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
echo "    sb route preset         # 一键加载常用被墙域名"
echo "    sb apply              # 应用配置"
echo
echo "  常用命令:"
echo "    sb list               # 查看代理列表"
echo "    sb use <名称>          # 切换代理"
echo "    sb status             # 查看状态"
echo "    sb help               # 帮助"
echo
