# 路由规则快照

`sb apply` 生成的配置从本仓库的 `master/rules` 读取以下两个文件。它们是上游的二进制快照，上游后续变动不会自动同步。

| 文件 | 来源版本 | SHA-256 |
| --- | --- | --- |
| [geoip-cn.srs](./geoip-cn.srs) | [sing-geoip · c948ee4](https://github.com/SagerNet/sing-geoip/tree/c948ee42f8a031c96bda72b172dc97a9906083d5) | `d6e50145ad38551756968453daa4477a4b8446870db93d4720fe1a2e5a390592` |
| [geosite-cn.srs](./geosite-cn.srs) | [sing-geosite · e3b748b](https://github.com/SagerNet/sing-geosite/tree/e3b748b84f88df0a1b0fd793722aa91a12bf13bf) | `07cba5f516b41210f91704c60dbeb040d1634ec88bdab15dbc12744dec547ef0` |

更新时，从对应项目的 `rule-set` 分支复制同名文件，核对 Git 对象 ID 和 SHA-256，并更新上表。上游项目的许可声明见 [LICENSE](./LICENSE)。
