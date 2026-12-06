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
│   └── vps.sh                             # 自建 VPS 极简管理脚本 v2.8.0（sing-box 4 协议 + 可选 CF CDN 复活甲兜底 + 域名真证书/自适应自动命名HTTPS订阅 + 月流量进度条与校准 + 智能调优，快捷命令: sb）
├── clash-verge/
│   ├── Script.js                          # Clash Verge Rev 全局扩展分流脚本（节点用途解耦：日常自动测速 / AI 稳定防跳IP / 影音极速大带宽 + 大文件防偷跑直连 + CDN 复活甲智能隔离）
│   ├── Merge.yaml                         # 全局合并优化模板（tcp-concurrent + Chrome 统一指纹 + store-fake-ip）
│   ├── dns_config.yaml                    # Fake-IP + 国内 DoH 加速 DNS 覆写模板
│   └── config.tun.example.yaml            # TUN (stack: mixed) 核心参数参考
└── shadowrocket/
    └── MyRule.conf                        # iPhone 小火箭配置（仅指定海外软件走代理，国内银行/炒股/微信 100% 直连）
```

---

## 整体架构

### 1. VPS 服务端（[`vps/vps.sh`](vps/vps.sh) — v2.8.0）
- **单内核零冗余**：基于官方最新 `SagerNet/sing-box`（优先通过无限流的 `releases.atom` 获取稳定版，支持 `amd64` / `arm64`）。
- **4 协议常开 + 全链路 0-RTT + AnyTLS 官方填充抗特征 + 双栈 IPv6 晚高峰专线 + 可选 Cloudflare CDN 复活甲兜底**：
  | 节点名称 | 协议 | 传输层 | 适用场景 |
  | :--- | :--- | :--- | :--- |
  | `SG-Reality-日常稳定` | VLESS + Reality + Vision (`TFO`) | TCP (IPv4) | 日常主力：AI（GPT/Claude/Gemini）、X、Gmail、网页 |
  | `SG-Hy2-视频极速` | Hysteria2（**Brutal 50/200 Mbps** + 端口跳跃 + 可选 Salamander 混淆） | UDP / QUIC (IPv4) | 看视频主力：Telegram 大视频、YouTube 4K、晚高峰抗丢包与烂线路提速 |
  | `SG-TUIC-秒开备用` | TUIC v5（BBR + 0-RTT `reduce_rtt`） | UDP / QUIC (IPv4) | 低延迟交互与高速备胎 |
  | `SG-AnyTLS-抗封备用` | AnyTLS（常开 + 官方填充抗特征） | TCP (IPv4) | 第 4 道防线：轻量抗特征 TCP 备选，兼容新版 Clash Verge Rev 与小火箭 |
  | `SG-Reality-IPv6晚高峰` | VLESS + Reality + Vision (`TFO`) | TCP (IPv6) | 晚高峰专线：本地宽带有原生 IPv6 时避开拥堵 IPv4 出口 |
  | `SG-Hy2-IPv6极速` | Hysteria2（Brutal + IPv6 端口跳跃） | UDP / QUIC (IPv6) | 晚高峰双栈极限看视频通道 |
  | `SG-CDN-复活备用` *(可选)* | VLESS + WebSocket + TLS（过 Cloudflare 橙云 CDN，支持 2053/2083/8443 等端口） | TCP / WS | 「复活甲」兜底：平时被客户端隔离不参与日常测速，仅在直连 IP 临时受阻时应急救场 |
- **内存自适应 BDP 调优 + 防踩坑工程加固**：
  - `< 512MB` 廉价小鸡自动限 8MB 缓冲防 OOM；`>= 512MB` 按亚洲 16MB / 欧美 32MB 动态调优（绝不更换第三方魔改内核）；
  - 防火墙支持 `ufw` / `firewalld` 以及裸 `iptables`/`ip6tables` 自动插队放行到第一条 `REJECT`/`DROP` 之前；
  - 支持 `SIGHUP` 热重载（改带宽/端口跳跃/WARP 规则不中断现有连接）与 `readline` 方向键菜单编辑。
- **安全、隐私与长期稳定加固（v2.5）**：
  - **防封号与内网隔离**：`sing-box` 路由层原生拦截 `bittorrent`（防甲骨文 DMCA 版权封号）与 `ip_is_private`（防内网/云元数据探测）；
  - **服务端加密 DoH**：使用 Cloudflare `1.1.1.1` / Google `8.8.8.8` DoH 替代机房明文 DNS；
  - **低扎堆 Reality SNI 自动优选**：新装及自动调优时自动优选支持 TLS 1.3 + H2 且握手最快的低扎堆域名；
  - **一键系统安全加固（菜单 `10` / `sb --harden`）**：自动配置 `fail2ban` 保护当前 SSH 端口、开启 Ubuntu 无人值守安全补丁（绝不更换内核）与 `systemd-journald` 100MB 日志封顶 + systemd OOM/内存看门狗。
- **实时月流量配额、剩余显示与手动校准（菜单 `12` / `sb --traffic`）**：基于轻量 `vnstat` 跨重启持久化按月统计真实出站流量（默认甲骨文 `10240 GB` / 每月 `1` 号重置，适配任意 VPS 自定义上限与重置日），支持对照云商后台一键**手动校准已用流量**（换周期自动归零），并通过标准 `Subscription-Userinfo` 响应头让 **Clash Verge Rev、iPhone 小火箭与 `sb` 主菜单顶部** 四端同步显示实时流量进度条。
- **一键绑定 Cloudflare 域名 / 真 TLS 证书 / CDN 复活甲兜底（菜单 `11` / `sb --bind-domain` / `sb --cdn`）**：基于轻量 `acme.sh` + Cloudflare DNS-01（无需开放 80 端口，零常驻服务），自动签发 Let's Encrypt ECC-256 真证书并每 60 天静默续签；自动为 Hysteria2 / TUIC / AnyTLS 取消 `skip-cert-verify`，聚合订阅原生升级为 `https://`；并支持一键开启独立橙云子域名的 **Cloudflare CDN 复活甲兜底节点**（自动复用已存 `CF_Token` 签发独立真证书，兼容 CF 严格 SSL）。
- **一键智能全自动调优（菜单 `5` / `sb --auto-tune`）**：无需手动逐项设置，自动探测本机 CPU/内存、地区前缀、三网回程延迟、国际出口实测带宽与公网 IPv6 连通性，一键自动匹配最佳 BDP 缓冲档位、Hy2 Brutal 上下行带宽、端口跳跃与双栈配置（服务端核心配置无变化时跳过重启，SSH 连接零闪断）。
- **一键拉取最新脚本并更新（菜单 `8` / `sb --self-update`）**：通过 `commits/main.atom` 实时获取最新 commit SHA 穿透 CDN 缓存拉取最新版，自动语法校验并无损同步升级；更新官方 `sing-box` 内核独立为菜单 `9`。
- **内置一键精准网络体检（菜单 `7` / `sb --check`）**：实时检测三网回程线路（电信/联通/移动）、延迟丢包、Reality SNI 握手状态、ChatGPT/Gemini/Claude/Netflix 原生解锁状态与单线程出口测速，并直接给出优化建议。
- **内置原生 WARP 分流解锁（菜单 `6`）**：基于 `sing-box` 原生 WireGuard Endpoint，支持**自定义追加分流域名**，未来购买廉价美国脏 IP VPS 时一键解锁 AI / Netflix / 任意站点。
- **老牌机场级自适应聚合订阅**：内置轻量 Python3 原生双栈防卡死 HTTPS 订阅服务（32 位随机 Token + `nginx` 响应头伪装 + `HEAD`/`GET` 支持 + 禁缓存），**1 个通用链接自动按 `User-Agent` 识别客户端**（Clash/Mihomo/FlClash/Stash 下发 `clash.yaml`，小火箭等下发 Base64，兼容 `?target=` 强制指定与旧 `/clash.yaml`、`/sub.txt` 路径），自动下发 **`Content-Disposition` 友好命名**（菜单 `4 → 4` 可自定义名称）、**`Profile-Update-Interval: 24` 自动定时静默刷新**与 **`Subscription-Userinfo` 实时流量进度条**。
- **一键安装 / 无损升级（FinalShell）**：
  ```bash
  curl -fsSL https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/vps/vps.sh -o /usr/local/bin/sb && chmod +x /usr/local/bin/sb && sb --setup
  ```
  `--setup` 会**自动判断**：新机器执行全自动安装；已有旧部署的机器自动执行**无损升级**（保留原有端口、密钥与订阅 URL，升级完各设备直接点「更新订阅」即可生效）。
- **日常管理**：SSH 登录 VPS 后随时输入 `sb` 打开纯数字中文菜单（支持自定义地区前缀如 `SG` / `US`）。

### 2. 电脑端（Windows / macOS — Clash Verge Rev）
- **订阅导入**：直接粘贴 VPS 提供的通用聚合订阅链接。
- **扩展分流脚本**：将 [`clash-verge/Script.js`](clash-verge/Script.js) 写入客户端配置目录的 `profiles/Script.js`，并在订阅条目中关联 `script: Script`（保持 `enable_builtin_enhanced: true`）。
  - 纯自建节点时自动启用 **节点用途解耦分组**：
    - `🚀 节点选择` → 默认 `⚡ 自动测速`（日常网页/社交/默认全能，自动隔离 CDN 复活甲节点）；
    - `🤖 AI 专用` → 默认 `🛡️ 稳定防跳IP`（`fallback` 优先主力 IPv4 顺序防 ChatGPT/Claude 风控，末尾 CDN 兜底）；
    - `📺 影音流媒体` → 默认 `🎬 极速流媒体`（`url-test` 优先大带宽 `Hy2`/`TUIC` 视频节点，覆盖 YouTube / Netflix / Disney+ / Twitch / Spotify，4K 秒开且不抢占日常测速）；
  - 切换为多地区自建或第三方机场订阅时（命中 `>= 2` 个不同地区）自动展开完整地区分组；
  - **大文件防偷跑直连**：自动直连 Apple 系统更新/App Store CDN、Windows Update、Steam 游戏本体下载 CDN（Steam 商店与社区仍走代理），省流且直连满速；
  - 自动将当前订阅中自建 VPS 的服务器 IPv4 / IPv6 设为直连（防 SSH 套娃绕代理，在 VPS 菜单里重启或修改 `sing-box` 时 FinalShell 永不断开）；
  - 挂载 8 个 `cdn.jsdelivr.net` 规则集（`reject` / `direct` / `private` / `cncidr` / `lancidr` / `ai` / `youtube` / `netflix`），每 24 小时自动更新，并精准拦截 YouTube 的 UDP 443 (QUIC) 抢跑；
- **流畅度与指纹参数**：
  - 运行模式：`rule`
  - 服务模式（Service Mode）：已安装并启用 **TUN 模式**，`tun.stack: mixed`（关闭冗余系统代理）
  - 开启 `tcp-concurrent: true`、`unified-delay: true`、`find-process-mode: strict`、`store-fake-ip: true`（[`clash-verge/Merge.yaml`](clash-verge/Merge.yaml)），节点级自动统一 `client-fingerprint: chrome`（兼容 Mihomo v1.19+），搭配 `fake-ip` + 国内 DoH 加速（[`clash-verge/dns_config.yaml`](clash-verge/dns_config.yaml)）

### 3. 手机端（iPhone — Shadowrocket 小火箭）
- **节点导入**：扫描 VPS 终端输出的聚合订阅二维码（或 `+ → Subscribe` 粘贴通用订阅链接）。
- **分流配置一键远程订阅**（在小火箭底部 **「配置」→ 右上角 `+`** 粘贴下载并设为「使用配置」，以后规则更新只需点一下「更新」即可自动同步）：
  - **推荐（GitHub Raw 直链）**：`https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/shadowrocket/MyRule.conf`
  - **备用（jsDelivr 加速直链）**：`https://cdn.jsdelivr.net/gh/ELENAOO/proxy-suite@main/shadowrocket/MyRule.conf`
  - **策略设计**：采用 **「仅白名单海外软件走代理 + `FINAL,DIRECT`」**，确保银行 App、炒股软件、微信、系统更新及所有国内软件 **100% 强制直连**；同步实现 **节点用途解耦**：`🤖 AI 专用` 绑定 `🛡️ 稳定防跳IP`（锁定 IPv4 排除 IPv6/CDN 防风控），`📺 影音流媒体` 绑定 `🎬 极速流媒体`（优先 `Hy2`/`TUIC` 大带宽），`⚡ 自动测速` 自动排除 CDN 复活甲兜底节点。
  - 已内置代理覆盖：AI（OpenAI/ChatGPT、Claude/Anthropic、Gemini/AI Studio、Meta Muse AI、Grok、Perplexity、Poe、Cursor）、X/Twitter、Telegram、Instagram、WhatsApp、影音流媒体（YouTube、Netflix、Disney+、Twitch）、Google & Gmail、GitHub。
  - 推荐设置：首页「全局路由」选 **「配置」**、延迟测试方法 `CONNECT`、开启 `UDP 转发`、关闭 `按需求连接`。

---

## 新电脑 / 跨设备一键同步指南

### 方式 A：直接交给新电脑上的 Antigravity（最省心）
在另一台 Windows 或 MacBook 上打开 Antigravity，直接发这一句话即可让它全自动完成拉取与配置：
> 请先阅读 `https://github.com/ELENAOO/proxy-suite`（尤其是 `docs/AGENT_HANDOFF.md`），帮我把仓库里最新的 Clash Verge Rev 分流策略（`Script.js`、`Merge.yaml`、`dns_config.yaml`）同步并配置到我这台电脑上，不要修改我现有的订阅链接。

### 方式 B：终端 1 行命令手动一键同步（无需安装 Git）
- **Windows (PowerShell)**：
  ```powershell
  $d="$env:APPDATA\io.github.clash-verge-rev.clash-verge-rev"; curl.exe --ssl-no-revoke -fsSL https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/clash-verge/Script.js -o "$d\profiles\Script.js"; curl.exe --ssl-no-revoke -fsSL https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/clash-verge/Merge.yaml -o "$d\profiles\Merge.yaml"; curl.exe --ssl-no-revoke -fsSL https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/clash-verge/dns_config.yaml -o "$d\dns_config.yaml"; Write-Host "同步完成，请在 Clash Verge Rev 中点击刷新订阅！"
  ```
- **macOS (Terminal)**：
  ```bash
  d="$HOME/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev" && curl -fsSL https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/clash-verge/Script.js -o "$d/profiles/Script.js" && curl -fsSL https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/clash-verge/Merge.yaml -o "$d/profiles/Merge.yaml" && curl -fsSL https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/clash-verge/dns_config.yaml -o "$d/dns_config.yaml" && echo "同步完成，请在 Clash Verge Rev 中点击刷新订阅！"
  ```
- 首次在新电脑使用 Clash Verge Rev 时，确保已开启 **Service Mode + TUN（`mixed`）**，导入 VPS 聚合订阅后关联全局扩展脚本 `Script` 即可。
