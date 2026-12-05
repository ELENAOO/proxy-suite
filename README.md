# Proxy Suite（跨设备自建节点与分流配置方案）

一套覆盖 **自建新加坡 VPS + Windows / macOS（Clash Verge Rev）+ iPhone（Shadowrocket 小火箭）** 的极简、高性能代理与分流配置项目。

> **安全说明**：本仓库已完全脱敏，**不包含**真实服务器 IP、订阅 Token、UUID、密码或密钥。所有敏感凭据仅保存在 VPS 本机 `/etc/vps-proxy/env` 与各终端客户端中。

---

## 一键安装 / 无损升级（FinalShell 直接复制运行）

在 Debian / Ubuntu VPS 上以 `root` 身份执行这一行命令即可（**新机自动完成全部安装；已安装过的机器自动无损升级并保留原有端口、密钥与聚合订阅链接**）：

```bash
curl -fsSL https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/vps/vps.sh -o /usr/local/bin/sb && chmod +x /usr/local/bin/sb && sb --setup
```

安装完成后，以后随时在终端输入 **`sb`** 即可呼出纯数字中文管理面板（旧机器升级时会自动清理原 `/usr/local/bin/vps`）。

---

## 目录结构

```text
.
├── README.md                              # 项目说明与多端快速部署指南
├── docs/
│   └── AGENT_HANDOFF.md                   # 给其他电脑 / 接力 AI Agent 的完整交接上下文
├── vps/
│   └── vps.sh                             # 自建 VPS 极简管理脚本 v2.3（sing-box 4 协议 + BBR + 聚合订阅，快捷命令: sb）
├── scripts/
│   ├── best-node.ps1                      # Windows 一键实测当前网络各节点真实下载速度并选最优节点
│   └── best-node.sh                       # macOS / Linux 一键实测当前网络各节点真实下载速度并选最优节点
├── clash-verge/
│   ├── Script.js                          # Clash Verge Rev 全局扩展分流脚本（极简 4 分组 + 机场完整分组 + 8 规则集）
│   ├── Merge.yaml                         # 全局合并优化模板（tcp-concurrent + store-selected）
│   ├── dns_config.yaml                    # Fake-IP + 国内 DoH 加速 DNS 覆写模板
│   └── config.tun.example.yaml            # TUN (stack: mixed) 核心参数参考
└── shadowrocket/
    └── MyRule.conf                        # iPhone 小火箭配置（仅指定海外软件走代理，国内银行/炒股/微信 100% 直连）
```

---

## 整体架构

### 1. VPS 服务端（[`vps/vps.sh`](vps/vps.sh) — v2.3）
- **单内核零冗余**：基于官方最新 `SagerNet/sing-box`（优先通过无限流的 `releases.atom` 获取稳定版，支持 `amd64` / `arm64`）。
- **4 协议常开 + 全链路 0-RTT (TFO / reduce_rtt) + 双栈 IPv6 晚高峰专线**：
  | 节点名称 | 协议 | 传输层 | 适用场景 |
  | :--- | :--- | :--- | :--- |
  | `SG-Reality-日常稳定` | VLESS + Reality + Vision (`TFO`) | TCP (IPv4) | 日常主力：AI（GPT/Claude/Gemini）、X、Gmail、网页 |
  | `SG-Hy2-视频极速` | Hysteria2（**Brutal 50/200 Mbps** + 端口跳跃 + 可选 Salamander 混淆） | UDP / QUIC (IPv4) | 看视频主力：Telegram 大视频、YouTube 4K、晚高峰抗丢包与烂线路提速 |
  | `SG-TUIC-秒开备用` | TUIC v5（BBR + 0-RTT `reduce_rtt`） | UDP / QUIC (IPv4) | 低延迟交互与高速备胎 |
  | `SG-AnyTLS-抗封备用` | AnyTLS（常开 + `TFO`） | TCP (IPv4) | 第 4 道防线：轻量抗特征 TCP 备选，兼容新版 Clash Verge Rev 与小火箭 |
  | `SG-Reality-IPv6晚高峰` | VLESS + Reality + Vision (`TFO`) | TCP (IPv6) | 晚高峰专线：本地宽带有原生 IPv6 时避开拥堵 IPv4 出口 |
  | `SG-Hy2-IPv6极速` | Hysteria2（Brutal + IPv6 端口跳跃） | UDP / QUIC (IPv6) | 晚高峰双栈极限看视频通道 |
- **内存自适应 BDP 调优 + 防踩坑工程加固**：
  - `< 512MB` 廉价小鸡自动限 8MB 缓冲防 OOM；`>= 512MB` 按亚洲 16MB / 欧美 32MB 动态调优（绝不更换第三方魔改内核）；
  - 防火墙支持 `ufw` / `firewalld` 以及裸 `iptables`/`ip6tables` 自动插队放行到第一条 `REJECT`/`DROP` 之前；
  - 支持 `SIGHUP` 热重载（改带宽/端口跳跃/WARP 规则不中断现有连接）与 `readline` 方向键菜单编辑。
- **内置一键精准网络体检（菜单 `7` / `sb --check`）**：实时检测三网回程线路（电信/联通/移动）、延迟丢包、ChatGPT/Gemini/Claude/Netflix 原生解锁状态与单线程出口测速，并直接给出优化建议。
- **内置原生 WARP 分流解锁（菜单 `6`）**：基于 `sing-box` 原生 WireGuard Endpoint，支持**自定义追加分流域名**，未来购买廉价美国脏 IP VPS 时一键解锁 AI / Netflix / 任意站点。
- **GitHub 一键自更新（菜单 `8` / `sb --self-update`）**：直接从本仓库拉取最新脚本、自动语法校验并无损升级生效。
- **多设备一键聚合订阅**：内置轻量 Python3 私密 HTTP 订阅服务（32 位随机 Token），**1 个链接自动识别客户端**（Clash Verge Rev 下发 `clash.yaml` / 小火箭下发 Base64 + 扫码二维码）。
- **一键安装 / 无损升级（FinalShell）**：
  ```bash
  curl -fsSL https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/vps/vps.sh -o /usr/local/bin/sb && chmod +x /usr/local/bin/sb && sb --setup
  ```
  `--setup` 会**自动判断**：新机器执行全自动安装；已有旧部署的机器自动执行**无损升级**（保留原有端口、密钥与订阅 URL，升级完各设备直接点「更新订阅」即可生效）。
- **日常管理**：SSH 登录 VPS 后随时输入 `sb` 打开纯数字中文菜单（支持自定义地区前缀如 `SG` / `US`）。

### 2. 电脑端（Windows / macOS — Clash Verge Rev）
- **订阅导入**：直接粘贴 VPS 提供的通用聚合订阅链接。
- **扩展分流脚本**：将 [`clash-verge/Script.js`](clash-verge/Script.js) 写入客户端配置目录的 `profiles/Script.js`，并在订阅条目中关联 `script: Script`（保持 `enable_builtin_enhanced: true`）。
  - 纯自建节点时自动启用 **极简 4 分组**（`🚀 节点选择`、`🤖 AI 专用`、`⚡ 自动测速`、`🎯 全球直连`）；
  - 切换为多地区机场订阅时自动展开完整地区分组 + 流媒体分组；
  - 挂载 8 个 `cdn.jsdelivr.net` 规则集（`reject` / `direct` / `private` / `cncidr` / `lancidr` / `ai` / `youtube` / `netflix`），每 24 小时自动更新。
- **当前网络环境一键真速选优（[`scripts/best-node.ps1`](scripts/best-node.ps1) / [`scripts/best-node.sh`](scripts/best-node.sh)）**：
  - 每次切换 Wi-Fi / 宽带 / 手机热点后，一键实测当前网络下所有存活节点的**真实下载速率（Mbps）+ 延迟（ms）**，打印排行榜并一键自动切换到最优节点：
  ```powershell
  # Windows (PowerShell，自动实测并切换到最优节点)
  powershell -ExecutionPolicy Bypass -File .\scripts\best-node.ps1 -AutoSwitch
  ```
  ```bash
  # macOS / Linux
  bash ./scripts/best-node.sh --auto
  ```
  - 日常无感切换：在 Clash Verge Rev 中将 `🚀 节点选择` 选在 **`⚡ 自动测速`** 上（已调优为 `interval: 120s`、`tolerance: 30ms`、`lazy: false`），切换网络后也会自动按最低连通延迟切到可用节点。
- **流畅度核心参数**：
  - 运行模式：`rule`
  - 服务模式（Service Mode）：已安装并启用 **TUN 模式**，`tun.stack: mixed`（关闭冗余系统代理）
  - 开启 `tcp-concurrent: true`（[`clash-verge/Merge.yaml`](clash-verge/Merge.yaml)）与 `fake-ip` + 国内 DoH 加速（[`clash-verge/dns_config.yaml`](clash-verge/dns_config.yaml)）

### 3. 手机端（iPhone — Shadowrocket 小火箭）
- **节点导入**：扫描 VPS 终端输出的聚合订阅二维码（或 `+ → Subscribe` 粘贴通用订阅链接）。
- **分流配置**：导入 [`shadowrocket/MyRule.conf`](shadowrocket/MyRule.conf)，首页「全局路由」选择 **「配置」**。
  - **策略设计**：采用 **「仅白名单海外软件走代理 + `FINAL,DIRECT`」**，确保银行 App、炒股软件、微信及所有国内软件 **100% 强制直连**；
  - 已内置代理覆盖：AI（OpenAI/ChatGPT、Claude/Anthropic、Gemini/AI Studio、Grok、Perplexity、Poe、Cursor）、X/Twitter、Telegram、Instagram、WhatsApp、YouTube、Google & Gmail。
  - 推荐设置：延迟测试方法 `CONNECT`、开启 `UDP 转发`、关闭 `按需求连接`。

---

## 新电脑快速同步指南

1. 克隆本仓库到目标电脑。
2. 安装 **Clash Verge Rev**（内置 Mihomo 内核）并开启 **Service Mode + TUN（`mixed`）**。
3. 在 Clash Verge Rev 中导入 VPS 通用聚合订阅链接。
4. 将 `clash-verge/Script.js`、`clash-verge/Merge.yaml`、`clash-verge/dns_config.yaml` 同步至客户端配置目录并绑定 `Script`。
5. 若由另一台电脑上的 AI Agent 接力优化，请先阅读 [`docs/AGENT_HANDOFF.md`](docs/AGENT_HANDOFF.md)。
