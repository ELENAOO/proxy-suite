# Proxy Suite（跨设备自建节点与分流配置方案）

一套覆盖 **自建新加坡 VPS + Windows / macOS（Clash Verge Rev）+ iPhone（Shadowrocket 小火箭）** 的极简、高性能代理与分流配置项目，兼顾 **千兆家宽、校园网与移动 5G** 多网络切换场景。

> **安全说明**：本仓库已完全脱敏，**不包含**真实服务器 IP、订阅 Token、UUID、密码或密钥。所有敏感凭据仅保存在 VPS 本机 `/etc/vps-proxy/env`（目录 `0700`、文件 `0600`）与各终端客户端中。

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
│   └── vps.sh                             # 自建 VPS 极简管理脚本 v2.9.0（sing-box 4 协议 + Hy2 自适应BBR + 可选 CF CDN 复活甲 + 证书续签告警推送 + 沙盒化自适应 HTTPS 订阅，快捷命令: sb）
├── clash-verge/
│   ├── Script.js                          # Clash Verge Rev 全局扩展分流脚本（用途解耦 + 校园网 UDP 自动回退 TCP + 代理拉取 GitHub 官方规则 + 大文件直连）
│   ├── Merge.yaml                         # 全局合并优化模板（tcp-concurrent + unified-delay + store-fake-ip）
│   ├── dns_config.yaml                    # Fake-IP + 国内 DoH 加速 DNS 覆写模板（仅监听 127.0.0.1:1053）
│   └── config.tun.example.yaml            # TUN (stack: mixed) 核心参数参考
└── shadowrocket/
    └── MyRule.conf                        # iPhone 小火箭配置（用途解耦 + 被墙清单 GFWList + FINAL,DIRECT 保障国内软件直连）
```

---

## 整体架构

### 1. VPS 服务端（[`vps/vps.sh`](vps/vps.sh) — v2.9.0）
- **单内核零冗余**：基于官方最新 `SagerNet/sing-box`（优先通过无限流的 `releases.atom` 获取稳定版，支持 `amd64` / `arm64`；更新内核前自动先校验现有配置，校验不通过则保留原内核）。
- **4 协议常开 + 自适应拥塞控制 + AnyTLS 官方填充抗特征 + 双栈 IPv6 晚高峰专线 + 可选 Cloudflare CDN 复活甲**：
  | 节点名称 | 协议 | 传输层 | 适用场景 |
  | :--- | :--- | :--- | :--- |
  | `SG-Reality-日常稳定` | VLESS + Reality + Vision (`TFO`) | TCP (IPv4) | 日常主力：AI（GPT/Claude/Gemini/Muse）、X、Gmail、网页与校园网 TCP 回退 |
  | `SG-Hy2-视频极速` | Hysteria2（**默认自适应 BBR**，可选 Brutal + 端口跳跃 + 可选 Salamander 混淆） | UDP / QUIC (IPv4) | 看视频主力：4K YouTube/Netflix，在千兆家宽/校园网/5G 间自动伸缩速率不丢包 |
  | `SG-TUIC-秒开备用` | TUIC v5（BBR + `zero_rtt_handshake`） | UDP / QUIC (IPv4) | 低延迟交互与高速备胎 |
  | `SG-AnyTLS-抗封备用` | AnyTLS（常开 + 官方 `stop=8` 填充抗特征） | TCP (IPv4) | 第 4 道防线：轻量抗特征 TCP 备选，兼容新版 Clash Verge Rev 与小火箭 |
  | `SG-Reality-IPv6晚高峰` | VLESS + Reality + Vision (`TFO`) | TCP (IPv6) | 晚高峰专线：本地宽带有原生 IPv6 时避开拥堵 IPv4 出口 |
  | `SG-Hy2-IPv6极速` | Hysteria2（自适应 BBR + IPv6 端口跳跃） | UDP / QUIC (IPv6) | 晚高峰双栈极限看视频通道 |
  | `SG-CDN-复活备用` *(可选)* | VLESS + WebSocket + TLS（独立 `CDN_UUID`，过 Cloudflare 橙云 CDN） | TCP / WS | 「复活甲」兜底：平时被客户端隔离不参与测速，直连受阻时救场（开启时需在云商安全列表放行对应 TCP 端口如 `2053`） |
- **安全、隐私与权限加固（v2.9.0）**：
  - **目录与进程隔离**：`/etc/vps-proxy` 锁死 `0700`，密钥与订阅配置 `0600`；订阅服务从配置文件读取 Token（不在 `ps aux` 暴露），配合 systemd 严格沙盒（`ProtectSystem=strict` / `NoNewPrivileges` / `MemoryMax=128M` / 并发连接上限 + `vnstat` 15 秒内存缓存），且升级时尊重用户手动关闭订阅的状态；
  - **双层私网隔离与防封号**：`sing-box` 路由层拦截 `bittorrent`（防甲骨文 DMCA 封号），并在 **DNS 解析前与解析后** 双层拦截 `ip_is_private`（防恶意域名解析至回环或云元数据地址）；
  - **服务端加密 DoH**：使用 Cloudflare `1.1.1.1` / Google `8.8.8.8` DoH 替代机房明文 DNS；
  - **防火墙防重复与默认 DROP 兜底**：裸 `iptables`/`ip6tables` 自动去重重建 `vps-allow` 规则、支持默认 `DROP` 链并在卸载时干净清理；
  - **一键系统安全加固（菜单 `10` / `sb --harden`）**：自动配置 `fail2ban` 保护当前 SSH 端口、开启 Ubuntu 安全补丁自动更新与 `journald` 100MB 日志封顶，并真实核验各项服务生效状态。
- **域名真证书 / Cloudflare CDN 复活甲 / 证书续签告警推送（菜单 `11` / `sb --bind-domain` / `sb --cert-notify`）**：
  - 基于轻量 `acme.sh` + Cloudflare DNS-01（无需开放 80 端口，输入 Token 隐藏回显），自动签发 Let's Encrypt ECC-256 真证书并每 60 天静默续签；
  - 支持一键开启独立橙云子域名的 **Cloudflare CDN 复活甲兜底节点**（自动复用已存 `CF_Token` 签发独立真证书，开启时明确提醒在云商安全列表放行入站 TCP 端口）；
  - **内置证书续签巡检与多端告警推送（菜单 `11 → 6`）**：每日零常驻 cron 静默巡检证书剩余有效期，一旦自动续签失败（剩余 ≤ 25 天且抢救仍失败）立刻通过 **Telegram Bot / iPhone Bark / 企业微信群机器人** 发送告警，**消息头自动携带你自定义的机器名称（如 `[新加坡甲骨文]`）**，方便多机区分，且支持一键发送测试消息。
- **实时月流量配额与手动校准（菜单 `12` / `sb --traffic`）**：基于 `vnstat` 按月统计出站流量（默认 `10240 GB` / 每月 `1` 号），支持手动校准云商后台真实已用 GB（换周期自动归零），并通过标准 `Subscription-Userinfo` 响应头在 Clash Verge Rev、小火箭与 `sb` 顶部同步显示进度条。
- **老牌机场级自适应聚合订阅**：原生双栈防卡死 HTTPS 订阅（`GET`/`HEAD` + 禁缓存），**1 个通用链接按 `User-Agent` 自动识别客户端**（保留 `/clash.yaml` 与 `/sub.txt` 兼容），自动下发 `Content-Disposition` 友好命名（菜单 `4 → 4` 自定义）、`Profile-Update-Interval: 24` 自动刷新与实时流量进度条。
- **零缓存自更新与公网 IP 变化检测（菜单 `8` / `sb --self-update`）**：穿透 GitHub Raw CDN 缓存实时拉取最新版，升级与体检时自动检测公网 IPv4/IPv6 是否变动。

### 2. 电脑端（Windows / macOS — Clash Verge Rev）
- **订阅导入**：直接粘贴 VPS 提供的通用聚合订阅链接（支持自动命名与 24h 自动静默更新）。
- **扩展分流脚本（[`clash-verge/Script.js`](clash-verge/Script.js)）**：
  - **节点用途解耦 + 校园网 UDP 封锁无感回退 TCP**：
    - `🚀 节点选择` → 默认 `⚡ 自动测速`（日常网页/社交/默认全能，自动隔离 CDN 复活甲）；
    - `🤖 AI 专用` → 默认 `🛡️ 稳定防跳IP`（`fallback` 优先主力 IPv4，末尾 CDN 兜底，覆盖 OpenAI/Claude/Gemini/Meta Muse 等）；
    - `📺 影音流媒体` → 默认 `📺 影音自动`（`fallback` 优先走 `🎬 极速流媒体` 的 Hy2/TUIC 大带宽节点；**在校园网禁用 UDP 时自动无感回退到 `⚡ 自动测速` 里的 TCP Reality/AnyTLS**）；
  - **HTTPS 防劫持测速**：全部测速链接统一使用 `https://www.gstatic.com/generate_204`，避免校园网认证页劫持 HTTP 返回假在线；
  - **代理拉取官方规则集**：8 个规则集全部经 `proxy: "🚀 节点选择"` 直接从 GitHub 官方源拉取，不再受国内 `cdn.jsdelivr.net` 波动影响；
  - **大文件防偷跑直连**：自动直连 Apple 系统更新/App Store CDN、Windows Update、Steam 游戏本体下载 CDN（Steam 商店与社区仍走代理）；
  - **多地区智能识别**：支持任意 2 位地区前缀（如 `SG`/`US`/`JP`/`CA`/`DE`），多地区自动隐藏空组且绝不向代理组混入 `DIRECT`；仅直连合法纯 VPS IP 防 SSH 断连。
- **DNS 与 TUN 安全参数**：
  - [`clash-verge/dns_config.yaml`](clash-verge/dns_config.yaml) 仅绑定本机回环 `127.0.0.1:1053`（防止在校园网/公共 Wi-Fi 暴露 DNS 端口），在 Clash Verge Rev 设置中保持 **开启 DNS 覆写（`enable_dns_settings: true`）** 与 **Service Mode + TUN（`stack: mixed`）**。

### 3. 手机端（iPhone — Shadowrocket 小火箭）
- **节点导入**：扫描 VPS 终端输出的聚合订阅二维码（或 `+ → Subscribe` 粘贴通用订阅链接）。
- **分流配置一键远程订阅**（在小火箭底部 **「配置」→ 右上角 `+`** 粘贴下载并设为「使用配置」，以后规则更新只需点一下「更新」即可同步）：
  - **推荐（GitHub Raw 直链）**：`https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/shadowrocket/MyRule.conf`
  - **策略设计**：
    - **节点用途解耦**：`🤖 AI 专用` 绑定 `🛡️ 稳定防跳IP`（锁定 IPv4 排除 IPv6/CDN），`📺 影音流媒体` 绑定 `🎬 极速流媒体`（覆盖 Hy2/TUIC/Reality，校园网禁 UDP 自动回退 TCP），全部使用 HTTPS 测速防劫持；
    - **白名单核心兜底 + 被墙清单 + `FINAL,DIRECT`**：内置 GitHub 与常用 AI/Google/YouTube/Meta Muse/Telegram/X 核心域名，所有外部规则集直拉 GitHub 官方源，并在 `FINAL,DIRECT` 前挂载 Loyalsoldier `gfw.txt` 被墙清单——新海外 App 与外网网页开箱即用，而国内银行、炒股、微信、校园内网与未命中规则的国内流量仍走 `FINAL,DIRECT` 直连。
  - 推荐设置：首页「全局路由」选 **「配置」**、延迟测试方法 `CONNECT`、开启 `UDP 转发`、关闭 `按需求连接`。

---

## 新电脑 / 跨设备一键同步指南

### 方式 A：直接交给新电脑上的 Antigravity（最省心）
在另一台 Windows 或 MacBook 上打开 Antigravity，直接发这一句话即可让它全自动完成拉取与配置：
> 请先阅读 `https://github.com/ELENAOO/proxy-suite`（尤其是 `docs/AGENT_HANDOFF.md`），帮我把仓库里最新的 Clash Verge Rev 分流策略（`Script.js`、`Merge.yaml`、`dns_config.yaml`）同步并配置到我这台电脑上，不要修改我现有的订阅链接。

### 方式 B：终端安全一键同步（先下载校验全部成功再备份覆盖，失败绝不破坏原配置）
- **Windows (PowerShell)**：
  ```powershell
  $ErrorActionPreference="Stop"; $d="$env:APPDATA\io.github.clash-verge-rev.clash-verge-rev"; $t=Join-Path $env:TEMP "ps-sync"; New-Item -ItemType Directory -Force -Path $t | Out-Null
  $base="https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/clash-verge"
  foreach($f in @("Script.js","Merge.yaml","dns_config.yaml")){ curl.exe -fsSL "$base/$f" -o "$t\$f"; if($LASTEXITCODE -ne 0){ throw "下载失败: $f" } }
  Copy-Item "$d\profiles\Script.js" "$d\profiles\Script.js.bak" -ErrorAction SilentlyContinue; Copy-Item "$d\profiles\Merge.yaml" "$d\profiles\Merge.yaml.bak" -ErrorAction SilentlyContinue; Copy-Item "$d\dns_config.yaml" "$d\dns_config.yaml.bak" -ErrorAction SilentlyContinue
  Copy-Item "$t\Script.js" "$d\profiles\Script.js" -Force; Copy-Item "$t\Merge.yaml" "$d\profiles\Merge.yaml" -Force; Copy-Item "$t\dns_config.yaml" "$d\dns_config.yaml" -Force; Remove-Item $t -Recurse -Force
  Write-Host "全部 3 个文件校验并同步完成！请在 Clash Verge Rev 中点击刷新订阅并确认开启 DNS 覆写。" -ForegroundColor Green
  ```
- **macOS (Terminal)**：
  ```bash
  set -e; d="$HOME/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev"; t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
  base="https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/clash-verge"
  for f in Script.js Merge.yaml dns_config.yaml; do curl -fsSL "$base/$f" -o "$t/$f"; done
  cp -f "$d/profiles/Script.js" "$d/profiles/Script.js.bak" 2>/dev/null || true; cp -f "$d/profiles/Merge.yaml" "$d/profiles/Merge.yaml.bak" 2>/dev/null || true; cp -f "$d/dns_config.yaml" "$d/dns_config.yaml.bak" 2>/dev/null || true
  cp -f "$t/Script.js" "$d/profiles/Script.js" && cp -f "$t/Merge.yaml" "$d/profiles/Merge.yaml" && cp -f "$t/dns_config.yaml" "$d/dns_config.yaml"
  echo "全部 3 个文件校验并同步完成！请在 Clash Verge Rev 中点击刷新订阅并确认开启 DNS 覆写。"
  ```
- 首次在新电脑使用 Clash Verge Rev 时，确保已开启 **Service Mode + TUN（`mixed`）** 与 **DNS 覆写**，导入 VPS 聚合订阅后关联全局扩展脚本 `Script` 即可。
