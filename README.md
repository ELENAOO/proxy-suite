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

## v2.11.0 一键更新（自建 Clash 订阅）

1. 仅首次在 VPS 的 `sb` 菜单选 `8` 升级。保留现有订阅链接，先在 Clash 刷新原订阅，查看订阅原文是否包含 `suite` 规则和 `personal` 的 `type: inline`。
2. 备份本机扩展脚本后，旧用户将全局脚本更新到本版一次（新版识别整合订阅并跳过重写）。该订阅关闭本地 DNS 覆写，使用订阅自带 DNS。新电脑使用本项目整合订阅无需手动安装扩展。
3. 此后点订阅卡片的「更新」。VPS 直接读取 `rules/personal.list` 和 `clash-verge/policy.json`，将个人清单、分流规则、DNS、域名识别和节点一起下发。GitHub 缓存有时延迟几分钟。第三方规则库仍按各自周期刷新。客户端开关、其他订阅和 iPhone 不受此按钮管理。

维护者只改个人名单无需构建。整合订阅以 `policy.json` 为准，若从旧版扩展和 DNS 模板同步策略，需在安装 js-yaml 4 的开发环境运行 `node clash-verge/build-policy.cjs` 并核对、提交生成文件。

VPS 仅下载公开策略数据，不执行远程 JS。下载失败沿用进程内上次策略，重启后首次获取失败返回 503，保留客户端旧订阅后重试。订阅服务升级仍需 `sb → 8`。下方手动同步仅供旧版或其他订阅使用。

## 目录结构

电脑端模型接口直连修复：更新全局扩展脚本；若当前订阅启用了 DNS 覆写，还需同步 DNS 模板。仅刷新 `personal` 不会更新脚本或 DNS。模型接口使用系统 DNS，系统解析服务可见该域名。开启直连 DNS 跟随策略后，已有的其他自定义 DNS 策略也会用于直连。

**方案 A（2026-12-13）**：电脑和手机的未匹配流量都直连。新增个人网站只需编辑 [共享清单](rules/personal.list)，每行一条 `DOMAIN-SUFFIX,example.org`，不写策略名或私人信息。应用库使用两端对应格式，电脑保留广告和大文件等专属规则。

先发布清单并确认可访问，再按下文在每台电脑一次性同步扩展，手机更新远程配置。之后 Clash 的 `personal` 规则集每 24 小时检查更新，也可在规则集页面手动刷新。手机需更新规则集。刷新节点订阅不等于刷新规则。若个人清单未加载，未被其他规则覆盖的网站会直连。只导入 VPS 订阅不会安装扩展。

```text
.
├── README.md                              # 项目说明与多端快速部署指南
├── docs/
│   └── AGENT_HANDOFF.md                   # 给其他电脑 / 接力 AI Agent 的完整交接上下文
├── vps/
│   └── vps.sh                             # 自建 VPS 极简管理脚本 v2.11.0，快捷命令 sb
├── clash-verge/
│   ├── Script.js                          # Clash Verge Rev 全局扩展分流脚本（自建单机极简 1 主分组一处切换 + 识别国旗 Emoji + 保留全部国内与大文件直连规则）
│   ├── Merge.yaml                         # 全局合并优化模板（tcp-concurrent + unified-delay + store-fake-ip）
│   ├── dns_config.yaml                    # Fake-IP + 国内 DoH 加速 DNS 覆写模板（仅监听 127.0.0.1:1053）
│   └── config.tun.example.yaml            # TUN (stack: mixed) 核心参数参考
└── shadowrocket/
    └── MyRule.conf                        # iPhone 小火箭极简配置（零策略组，首页单节点直选 + 被墙清单 GFWList + FINAL,DIRECT 保障国内软件直连）
```

---

## 整体架构

### 1. VPS 服务端（[`vps/vps.sh`](vps/vps.sh) — v2.11.0）
- **单内核零冗余**：基于官方最新 `SagerNet/sing-box`（优先通过无限流的 `releases.atom` 获取稳定版，支持 `amd64` / `arm64`；更新内核前自动先校验现有配置，校验不通过则保留原内核）。
- **国旗 Emoji 节点 + 运营商订阅自动命名**：自动按 VPS 地区与归属识别国旗 Emoji 与运营商简称——订阅卡片默认自动命名为 **`🇸🇬 Oracle`** / **`🇺🇸 RackNerd`**（菜单 `4 → 4` 随时自定义），节点名去掉冗长字母前缀、简洁直观：
  | 节点名称 | 协议 | 传输层 | 适用场景 |
  | :--- | :--- | :--- | :--- |
  | `🇸🇬 Reality-日常稳定` | VLESS + Reality + Vision (`TFO`) | TCP (IPv4) | 校园网 / 日常主力：最稳抗封，就算校园网禁用 UDP 也能秒开 |
  | `🇸🇬 Hy2-家宽极速` | Hysteria2（**Brutal 80/300 Mbps** + 端口跳跃，同端口双模式零新开端口） | UDP / QUIC (IPv4) | **家里千兆 Wi-Fi 专享**：晚高峰暴力拉满 4K/8K 与大文件（不参与自动测速，在家手动点选） |
  | `🇸🇬 Hy2-自适应` | Hysteria2（**自适应 BBR** + 端口跳跃 + 可选 Salamander 混淆） | UDP / QUIC (IPv4) | 校园网 / 手机 5G 流量自适应加速，不丢包不限速 |
  | `🇸🇬 TUIC-秒开备用` | TUIC v5（BBR + `zero_rtt_handshake`） | UDP / QUIC (IPv4) | 低延迟交互与高速备胎 |
  | `🇸🇬 AnyTLS-抗封备用` | AnyTLS（常开 + 官方 `stop=8` 填充抗特征） | TCP (IPv4) | 第 4 道防线：轻量抗特征 TCP 备选，兼容新版 Clash Verge Rev 与小火箭 |
  | `🇸🇬 Reality-IPv6晚高峰` | VLESS + Reality + Vision (`TFO`) | TCP (IPv6) | 晚高峰专线：本地宽带有原生 IPv6 时避开拥堵 IPv4 出口 |
  | `🇸🇬 Hy2-IPv6极速` | Hysteria2（自适应 BBR + IPv6 端口跳跃） | UDP / QUIC (IPv6) | 晚高峰双栈极限看视频通道 |
  | `🇸🇬 CDN-复活备用` *(可选)* | VLESS + WebSocket + TLS（独立 `CDN_UUID`，过 Cloudflare 橙云 CDN） | TCP / WS | 「复活甲」兜底：平时被客户端隔离不参与测速，直连受阻时救场（开启时需在云商安全列表放行对应 TCP 端口如 `2053`） |
- **安全、隐私与权限加固（v2.9.0）**：
  - **目录与进程隔离**：`/etc/vps-proxy` 锁死 `0700`，密钥与订阅配置 `0600`；订阅服务从配置文件读取 Token（不在 `ps aux` 暴露），配合 systemd 严格沙盒（`ProtectSystem=strict` / `NoNewPrivileges` / `MemoryMax=128M` / 并发连接上限 + `vnstat` 15 秒内存缓存），且升级时尊重用户手动关闭订阅的状态；
  - **双层私网隔离与防封号**：`sing-box` 路由层拦截 `bittorrent`（防甲骨文 DMCA 封号），并在 **DNS 解析前与解析后** 双层拦截 `ip_is_private`（防恶意域名解析至回环或云元数据地址）；
  - **服务端加密 DoH**：使用 Cloudflare `1.1.1.1` / Google `8.8.8.8` DoH 替代机房明文 DNS；
  - **防火墙防重复与默认 DROP 兜底**：裸 `iptables`/`ip6tables` 自动去重重建 `vps-allow` 规则、支持默认 `DROP` 链并在卸载时干净清理；
  - **一键系统安全加固（菜单 `10` / `sb --harden`）**：自动配置 `fail2ban` 保护当前 SSH 端口、开启 Ubuntu 安全补丁自动更新与 `journald` 100MB 日志封顶，并真实核验各项服务生效状态。
- **域名真证书 / Cloudflare CDN 复活甲 / 证书续签告警推送（菜单 `11` / `sb --bind-domain` / `sb --cert-notify`）**：
  - 基于轻量 `acme.sh` + Cloudflare DNS-01（无需开放 80 端口，输入 Token 隐藏回显），自动签发 Let's Encrypt ECC-256 真证书并每 60 天静默续签；
  - 支持一键开启独立橙云子域名的 **Cloudflare CDN 复活甲兜底节点**（自动复用已存 `CF_Token` 签发独立真证书，开启时明确提醒在云商安全列表放行入站 TCP 端口）；
  - **内置四合一静默巡检与多端告警推送（菜单 `11 → 6`）**：每日零常驻 cron 静默巡检 **证书续签失败、月出站流量超 80%/90% 防偷跑、节点掉线自动拉起自愈、公网 IP 变动**，异常时通过 **Telegram Bot / iPhone Bark / 企业微信群机器人** 第一时间告警，**消息头自动携带自定义机器名称（如 `[新加坡甲骨文]`）**，平时正常零打扰。
- **实时月流量配额与手动校准（菜单 `12` / `sb --traffic`）**：基于 `vnstat` 按月统计出站流量（默认 `10240 GB` / 每月 `1` 号），支持手动校准云商后台真实已用 GB（换周期自动归零），并通过标准 `Subscription-Userinfo` 响应头在 Clash Verge Rev、小火箭与 `sb` 顶部同步显示进度条。
- **老牌机场级自适应聚合订阅**：原生双栈防卡死 HTTPS 订阅（`GET`/`HEAD` + 禁缓存），**1 个通用链接按 `User-Agent` 自动识别客户端**（保留 `/clash.yaml` 与 `/sub.txt` 兼容），自动下发 `Content-Disposition` 友好命名（菜单 `4 → 4` 自定义）、`Profile-Update-Interval: 24` 自动刷新与实时流量进度条。
- **零缓存自更新与公网 IP 变化检测（菜单 `8` / `sb --self-update`）**：穿透 GitHub Raw CDN 缓存实时拉取最新版，升级与体检时自动检测公网 IPv4/IPv6 是否变动。

### 2. 电脑端（Windows / macOS — Clash Verge Rev）
- **订阅导入**：直接粘贴 VPS 提供的通用聚合订阅链接（支持自动命名与 24h 自动静默更新）。
- **扩展分流脚本（[`clash-verge/Script.js`](clash-verge/Script.js)）**：
  - **自建单机极致精简（告别套娃）**：仅保留 1 个主控分组 **`🚀 节点选择`**（直接列出你的全部国旗 Emoji 节点 + 1 个可选 `⚡ 自动测速`，且自动测速自动排除 `家宽极速` 与 `CDN 复活`），**点选哪个节点，AI / YouTube / 海外网页就全部走哪个节点，一处切换全局生效**；
  - **多地区自动展开**：未来若同时挂载多国节点或导入第三方机场，自动按国旗/地区展开分组且绝不混入 `DIRECT`；
  - **100% 保留底层分流与直连规则**：国内域名/IP/银行/微信/校园内网直连、Apple/Windows 系统更新与 Steam 游戏下载 CDN 直连、广告拦截、YouTube UDP 443 防卡顿、VPS 纯 IP 直连防 SSH 断连，全部规则集经代理直拉 GitHub 官方源，测速统一采用 `https://www.gstatic.com/generate_204`。
- **DNS 与 TUN 安全参数**：
  - [`clash-verge/dns_config.yaml`](clash-verge/dns_config.yaml) 仅绑定本机回环 `127.0.0.1:1053`（防止在校园网/公共 Wi-Fi 暴露 DNS 端口），在 Clash Verge Rev 设置中保持 **开启 DNS 覆写（`enable_dns_settings: true`）** 与 **Service Mode + TUN（`stack: mixed`）**。

### 3. 手机端（iPhone — Shadowrocket 小火箭）
- **节点导入**：扫描 VPS 终端输出的聚合订阅二维码（或 `+ → Subscribe` 粘贴通用订阅链接）。
- **分流配置一键远程订阅**（在小火箭底部 **「配置」→ 右上角 `+`** 粘贴下载并设为「使用配置」，以后规则更新只需点一下「更新」即可同步）：
  - **推荐（GitHub Raw 直链）**：`https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/shadowrocket/MyRule.conf`
  - **策略设计（极简零分组）**：
    - 彻底移除所有冗余 `[Proxy Group]`，所有海外白名单软件（AI 含 Meta Muse、YouTube/Netflix/Disney+/Twitch、Google/Gmail、TG、X、IG、WhatsApp、GitHub）与 `Loyalsoldier/surge-rules` 被墙清单（`gfw.txt`）**全部统一走 `PROXY`（小火箭首页你直接点选的单节点）**；
    - 底部维持 **`FINAL,DIRECT`**，所有国内银行、炒股、微信、校园内网与未命中规则的网站 100% 强制国内直连。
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
