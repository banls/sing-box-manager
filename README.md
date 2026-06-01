# sb — sing-box 代理管理器

> 像 nvm 管理 Node 一样管理 sing-box 代理  
> 交互式配置 VMess，零手动编辑 JSON

---

## 它解决了什么

原生 sing-box 配置需要手写 JSON，改个代理得：
1. 手动编辑 `/etc/sing-box/config.json`
2. 自己保证 JSON 格式正确
3. 手动重启服务
4. 出错了没备份，哭

`sb` 把这些都自动化了：**交互式添加代理 → 一键切换 → 自动生成配置 → 自动重启**

---

## 安装

```bash
# 一键安装 (需要 root)
curl -fsSL https://gitee.com/banls/sing-box-manager/raw/main/install.sh | sudo bash
```

或者克隆使用:

```bash
git clone https://gitee.com/banls/sing-box-manager.git
cd sing-box-manager
sudo bash install.sh
```

---

## 快速开始

```bash
# 1. 添加你的 VMess 代理 (只需填 ip, port, uuid)
sb add

# 2. 设置哪些网站走代理
sb route preset          # 一键加载常用被墙域名 (20个)
sb apply                  # 生效!

# 3. 生效!
sb apply
```

---

## 命令一览

| 命令 | 说明 |
|------|------|
| `sb add` | 交互式添加 VMess 代理 (IP/端口/UUID) |
| `sb list` | 列出所有代理，`●` 标记当前使用的 |
| `sb use [name]` | 切换代理 (像 `nvm use`) |
| `sb delete [name]` | 删除代理 |
| `sb route preset` | 一键加载常用被墙域名 (Google, YouTube, GitHub 等) |
| `sb route add <domain>` | 指定域名走代理 |
| `sb route list` | 查看所有域名路由 |
| `sb route delete <domain>` | 删除路由 |
| `sb apply` | 生成配置 → 验证 → 备份 → 重启 |
| `sb status` | 查看状态 + 连通性测试 |
| `sb backup` | 备份当前配置 |
| `sb import` | 从现有配置导入 |
| `sb install` | 一键安装/修复 |

---

## 使用场景

### 场景 1: 加一个新代理

```bash
$ sb add
  添加 VMess 代理
  ───────────────────────────
  ? 代理名称 (如 jp-tokyo): jp-tokyo
  ? 服务器地址 (IP 或域名): 1.2.3.4
  ? 端口: 443
  ? UUID: xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
  ? 选择加密 [1-4] (默认 1): 1
  ✓ 代理 'jp-tokyo' 已添加

$ sb apply   # 生效
```

### 场景 2: 在多个代理间切换

```bash
$ sb list

  ● 代理列表
  ─────────────────────────────────────────────
      名称           服务器              端口
  ─────────────────────────────────────────────
  ● [1] jp-tokyo       1.2.3.4            443
    [2] us-west        5.6.7.8            8080
    [3] hk-node        10.0.0.1           443

  ● = 当前激活    运行 'sb use <名称>' 切换

$ sb use us-west       # 切到美西
$ sb apply             # 生效
```

### 场景 3: 不同站点走不同代理

```bash
$ sb route preset                     # 一键加载常用域名
$ sb route add github.com jp-tokyo    # GitHub 走日本
$ sb route add google.com us-west     # Google 走美国
$ sb route add zhihu.com              # 不加代理名=走当前代理
$ sb route list
  域名路由规则
  ───────────────────────────────
  github.com                  → jp-tokyo
  google.com                  → us-west
  zhihu.com                   → jp-tokyo

$ sb apply
```

---

## 工作原理

```
sb add/use/route...
    │
    ▼
~/.sb/
  ├── proxies/        # 每个代理一个 JSON 文件
  │   ├── jp-tokyo.json
  │   └── us-west.json
  ├── current → proxies/jp-tokyo.json   # 当前激活的代理
  ├── domains.conf    # 域名路由规则
  └── backup/         # 自动备份
         │
         ▼
  sb apply
         │
         ▼
  生成 /etc/sing-box/config.json
         │
         ▼
  验证 JSON → 备份旧配置 → 重启服务
```

---

## 代理配置格式 (手动导入)

如果你想手动添加代理文件而非交互式输入:

```json
// ~/.sb/proxies/my-vps.json
{
  "type": "vmess",
  "tag": "my-vps",
  "server": "1.2.3.4",
  "server_port": 443,
  "uuid": "your-uuid-here",
  "security": "auto",
  "alter_id": 0
}
```

然后运行 `sb use my-vps && sb apply`

---

## 路由配置文件

`~/.sb/domains.conf` 格式:

```
# 一行一个，格式: 域名 代理名
github.com jp-tokyo
google.com jp-tokyo
twitter.com us-west
```

也可以直接编辑这个文件，然后 `sb apply`

---

## 系统要求

- Linux ARM64/x86_64
- sing-box >= 1.8 (脚本会自动检测)
- systemd (自动管理服务)
- root 权限 (`sb apply` / `sb install`)

---

## 许可证

MIT License
