# sb — sing-box 代理管理器

> 像 nvm 管理 Node 一样管理 sing-box 代理
> 面向无屏设备，也适用于 ARM 和 x86 架构的 Linux 主机。

## 🚀 一键安装

在使用 systemd 的 Debian、Ubuntu 或 Kali Linux 上，复制下面一行即可安装。需要 `curl`、Bash、`sha256sum` 和 `tar`，无需克隆仓库或登录 GitHub。**已是 root 用户时，去掉命令中的 `sudo`。**

```bash
(script=$(curl -fsSL https://raw.githubusercontent.com/banls/sing-box-manager/master/install.sh) && sudo bash -c "$script")
```

命令会先完整下载[安装脚本](./install.sh)，下载成功后才以 root 权限执行。脚本会安装 `sb`，保留已有的 sing-box，并在首次创建 systemd 服务时启用开机自启。

首次安装会从[本仓库的 v1.14.11 发行版](https://github.com/banls/sing-box-manager/releases/tag/v1.14.11)下载对应的 Linux 内核包。支持 ARMv5、ARMv6、ARMv7、ARM64、x86（386）和 x86_64（AMD64）。`install.sh` 和 `sb install` 都会先核对内置的 SHA-256，下载或校验失败时停止安装。

安装完成后，运行 `sb help` 查看命令。以下示例均使用同一账号管理节点，root 用户可省略 `sudo`。

### 添加 VLESS 节点

运行下面的命令，按提示粘贴完整的 `vless://` 分享链接，再按回车。输入时终端不会显示链接，也不会把它写进 shell 命令历史。

```bash
sudo sb add vless
```

第一条代理会自动选中。已有其他节点时，用 `sudo sb list` 查看名称和协议，再用 `sudo sb use` 切换。确认当前节点后，运行 `sudo sb apply` 生成配置、校验并重启服务。此操作会启用 TUN，可能影响当前 SSH 连接。

<details>
<summary>VLESS 链接格式与参数</summary>

以下使用示例域名和虚构 UUID，仅展示格式。

```text
vless://123e4567-e89b-42d3-a456-426614174000@example.com:443?encryption=none&security=tls&sni=tls.example.com&fp=chrome&type=ws&host=ws.example.com&path=%2Fsocket#demo
```

- 链接末尾的 `#demo` 是节点名称，支持 URL 编码。省略时根据服务器和端口命名。重名时保留原节点，请修改链接末尾的名称后重新添加。
- 支持 `type=tcp` 和 `type=ws`，支持 `security=none` 或 `security=tls`。VLESS 加密参数仅支持 `encryption=none`。TCP + TLS 可用 `flow=xtls-rprx-vision`。
- WebSocket 的 `host` 和 `path` 分别设置请求头和路径。TLS 使用 `sni`、`alpn` 和可选的 `fp`。使用 `fp` 需要 sing-box 编译时包含 `with_utls`。
- 也可使用 `sb add 'vless://…'` 或 `sb import 'vless://…'`。命令行传参可能留下历史记录，真实链接建议通过 `sb add vless` 输入。

</details>

### 添加 VMess 节点

```bash
sudo sb add      # 添加代理
sudo sb use      # 选择代理
sudo sb apply    # 应用配置并重启服务
```

<details>
<summary>手动安装与下载来源</summary>

如需先检查脚本，可克隆仓库，在本地查看 `install.sh` 和 `sb` 后再安装。

```bash
git clone --depth 1 https://github.com/banls/sing-box-manager.git
cd sing-box-manager
sudo bash install.sh
```

两个版本各备份了 15 个 Linux 压缩包。脚本自动选择标准包。需要 glibc、musl 或 386 softfloat 构建时，可在 [v1.14.11](https://github.com/banls/sing-box-manager/releases/tag/v1.14.11) 或 [v1.13.12](https://github.com/banls/sing-box-manager/releases/tag/v1.13.12) 中手动选择。每个发行版都附带 `SHA256SUMS`。

如果机器尚未安装 sing-box，想使用旧版本，可在克隆的仓库中运行以下命令。它不会替换已安装的版本。

```bash
sudo env SB_SING_BOX_VERSION=1.13.12 bash install.sh
```

旧版 ARM64 的历史附件带有 `legacy` 后缀，不参与自动安装。两个安装入口只使用与上游校验值一致的标准包。默认的中国 IP 和域名规则从[本仓库的规则快照](./rules/)加载。

</details>

## ✨ 特性

- **交互式管理** — 添加/删除/切换代理，无需手写 JSON
- **多代理管理** — 支持 VMess 和 VLESS 节点混合管理、切换和导入
- **域名路由** — 指定域名绕过代理直连
- **预设规则** — `sb route preset` 将腾讯元宝、GitHub 等域名加入直连白名单
- **自动配置** — 自动生成 sing-box config.json，DNS/路由/TUN 全配置
- **China 直连** — 内置 geoip-cn / geosite-cn 规则集 + 自定义直连白名单
- **配置验证** — 应用前自动验证 JSON + sing-box check
- **一键停用** — `sb disable` 完全关闭代理（停止服务 + 关闭自启）
- **开机自启** — systemd 服务，重启自动恢复
- **TUN 自愈** — auto_route 规则监控 + 自动重建，开机不再丢路由
- **诊断模式** — `sb doctor` 一键检查 TUN/路由/连通性
- **strict_route** — 强制 TUN 路由优先级，防止被其他服务覆盖

## 📖 命令参考

### 代理管理

```bash
sb add                    # 输入 VMess 名称或粘贴 VLESS 链接
sb add vless              # 隐藏输入 VLESS 分享链接
sb list                   # 列出所有代理
sb use [name]             # 切换活动代理（不带参数交互选择）
sb delete [name]          # 删除代理
sb import                 # 导入现有配置中的 VMess / VLESS 节点，跳过重名项
```

### 服务控制

```bash
sb apply                  # 生成配置并重启 sing-box
sb start                  # 启动 sing-box
sb stop                   # 停止 sing-box
sb enable                 # 开启开机自启
sb disable                # 关闭自启 + 停止 sing-box（完全停用代理）
sb doctor                # 诊断模式（TUN/路由/连通性检查）
sb status                 # 查看状态
```

### 路由规则

```bash
sb route list             # 查看路由规则
sb route add github.com   # 将 GitHub 加入直连白名单
sb route delete github.com  # 移除 GitHub 直连规则
sb route preset           # 加载常用直连域名
```

### 其他

```bash
sb backup                 # 备份所有配置
sb install                # 一键安装 sing-box + sb 管理器
```

## 🔧 典型工作流

### 切换代理

```bash
sb list                   # 查看所有代理
sb use jp-tokyo           # 切换到日本节点
sb apply                  # 生效
```

### 完全停用代理

```bash
sb disable                # 停止 sing-box + 关闭开机自启
# 代理配置保留，随时可恢复：
sb enable && sb start     # 恢复
```

### 删除代理后

```bash
sb delete old-proxy       # 删除代理
# 如果删的是当前代理：
#   - 有其他代理 → 自动切换
#   - 无其他代理 → 自动停止 sing-box
sb apply                  # 生效（或 sb disable 完全停用）
```

## 📂 数据目录

```
~/.sb/
├── proxies/              # 代理配置 (每个一个 JSON)
│   ├── jp-tokyo.json
│   └── us-la.json
├── current               # 当前活动代理 (符号链接)
├── domains.conf          # 域名路由规则
└── backup/               # 自动备份
```

## ⚙️ 默认配置

| 项目 | 默认值 | 说明 |
|------|--------|------|
| 本地端口 | 127.0.0.1:2080 | HTTP/SOCKS5 混合 |
| TUN 地址 | 172.19.0.1/30 | 透明代理 |
| 远程 DNS | 8.8.8.8:53 | 通过代理 |
| 直连 DNS | 223.5.5.5:53 | 直连 |
| 中国规则 | geoip-cn + geosite-cn | 自动直连 |

## 📄 License

MIT

## 相关仓库

以下是同名项目的预留地址，目前在 GitHub 上无法访问。

- **vnc-deploy** — VNC 远程桌面 + 裸板优化，`https://github.com/banls/vnc-deploy`
- **nethunterpro** — WiFi 热点 + 无屏配网，`https://github.com/banls/nethunterpro`

## 📋 更新日志

### v1.3

- 支持 VLESS 分享链接、WebSocket 和 TLS，节点列表显示协议。
- 从 sing-box 配置导入时保留 TLS、传输层等嵌套字段。新增节点文件的权限为 `0600`。
- 链接解析使用 Python 3 标准库。Linux 下可用 `python3 -B -m unittest discover -s tests -v` 运行离线回归测试。

### v1.2.1

- 🎯 **preset 预设聚焦元宝 channel** — 分析 openclaw-plugin-yuanbao 源码，提取腾讯元宝必需域名
- 🔄 **路由规则从 domain → domain_suffix** — 支持子域名覆盖，不用逐条添加
- 📋 **预设域名更新**: yuanbao.tencent.com / bot.yuanbao.tencent.com / bot-wss.yuanbao.tencent.com / myqcloud.com 等 12 条
- 🧹 **清除旧黑名单残留** — preset 不再包含 google/twitter 等被墙域名

### v1.2

- 🔄 **路由模式翻转: 黑名单代理 → 白名单直连** — TUN 全局代理下，`sb route` 语义改为"绕过代理直连"
- 📝 **domains.conf 格式简化** — 从 `domain proxy` 变为纯 `domain`，自动迁移旧格式
- 🇨🇳 **预设域名更新** — 从 20 个被墙域名 → 20 个常用国内直连域名（阿里云、B 站等）
- 🐛 **修复 `((i++))` + `set -e` 陷阱** — 修复 preset/doctor 中计数器为 0 时脚本意外退出
- 📦 **import 导入逻辑同步更新** — 从旧配置导入 direct 出站的域名到白名单

### v1.1

- 🔧 **修复 TUN auto_route 开机失效** — systemd 服务改为 `After=network-online.target`，确保网络就绪后再启动
- 🛡️ **新增 `strict_route: true`** — 防止 TUN 路由规则被其他网络服务覆盖
- 🩺 **新增 `sb doctor` 诊断命令** — 一键检查 8 项健康指标
- 🔄 **新增 TUN 路由自愈** — `sb apply`/`sb start` 后自动检测路由规则，缺失则自动重试重建
- ⚡ `RestartSec` 从 10s 缩短到 5s，加快故障恢复

### v1.0

- 🎉 初始版本
