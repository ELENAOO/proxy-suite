# Agent Handoff（跨设备接力开发与运维交接文档）

本文档用于帮助在其他设备（另一台 Windows、MacBook）上接力的 AI Agent 快速掌握本项目背景、已完成状态、硬性约束和后续优化方向。

---

## 1. 设备与基础设施全景
- **VPS**：1 台新加坡 Oracle Cloud（ARM64 / aarch64，4 核 24GB RAM，150GB 存储，Ubuntu 24.04 LTS），旧的第三方脚本（`ygkkk`、`kjkkk`、`mtg` 容器等）已全部清理，目前仅运行 `vps-sing-box.service` 和 `vps-sub.service`。
- **桌面端**：2 台 Windows 电脑（家/办公室）+ 1 台 MacBook，均使用 **Clash Verge Rev**（内置 `verge-mihomo` 内核）。
- **移动端**：iPhone，使用 **Shadowrocket（小火箭）**。

---

## 2. 已完成事项（截至 2026-12-06）
1. **VPS 端重构与 v2.8.0 完整形态（`vps/vps.sh`，快捷命令已统一为 `sb`）**：
   - 官方 `SagerNet/sing-box`（1.13/1.14 兼容，含 `route.default_domain_resolver` 与原子配置校验替换）单核常开 **4 协议**（`VLESS-Reality` + `Hysteria2` + `TUIC v5` + `AnyTLS` 官方 `stop=8` 随机填充抗特征、`tfo: false` + `min-idle-session: 0` 防 EOF），4 主力节点锁定 IPv4 + 真域名严验签、2 IPv6 专线独立走 IPv6，并新增**可选 Cloudflare CDN 复活甲兜底节点**（菜单 `11 → 4` / `sb --cdn`，VLESS+WS+TLS 过 CF 橙云 `2053/2083/8443` 等端口，支持复用 `CF_Token` 自动签独立真证书）。
   - **老牌机场级自适应聚合订阅**：`vps-sub` 双栈防卡死 HTTPS 服务全面支持 `GET`/`HEAD`、`User-Agent` 智能客户端识别（含 `?target=` 覆写与旧 `/clash.yaml`、`/sub.txt` 兼容）、`Content-Disposition` 自动命名（菜单 `4 → 4` 可自定义）、`Cache-Control: no-store`、`Profile-Update-Interval: 24` 自动定时刷新与 `Subscription-Userinfo` 实时流量进度条。
   - **实时月流量统计与手动校准（菜单 `12` / `sb --traffic`）**：集成轻量 `vnstat` 跨重启按月/自定义重置日统计出站流量（默认 `10240 GB` / 每月 `1` 号），支持手动校准云商后台真实已用 GB（下周期自动归零），并通过 `Subscription-Userinfo` 响应头在 Clash Verge Rev、Shadowrocket 与 `sb` 顶部四端同步原生显示剩余流量进度条。
   - **一键绑定域名与真 TLS 证书（菜单 `11` / `sb --bind-domain`）**：通过 `acme.sh` + Cloudflare DNS-01 自动签发与 60 天静默续签 Let's Encrypt ECC-256 证书，彻底消除 `skip-cert-verify` 自签特征（主力直连域名仅需添加单条灰云 `A` 记录，避免被宽带 IPv6 阻断）。
   - **安全与隐私加固**：`sing-box` 路由层拦截 `bittorrent`（防甲骨文 DMCA 封号）与 `ip_is_private`（防内网/云元数据探测）；服务端 DNS 升级为原生加密 DoH（`1.1.1.1` / `8.8.8.8`）；低扎堆 Reality SNI 自动优选（排除 `www.apple.com` 扎堆池，当前新加坡实测已优选 `addons.mozilla.org`）；新增 **菜单 `10` / `sb --harden`** 一键部署 `fail2ban` + 无人值守安全补丁 + `journald` 100MB 日志封顶 + systemd OOM/内存看门狗。
   - **一键智能全自动调优（菜单 `5` / `sb --auto-tune`）** + **菜单 `8` / `sb --self-update`** 通过 `commits/main.atom` 实时拉取最新 SHA 穿透 GitHub Raw 缓存；服务端 `config.json` 未变时自动跳过重载。
   - **客户端全端升级（节点用途解耦 + 大文件防偷跑直连 + CDN 隔离）**：
     - Clash Verge Rev `Script.js` 实现 **用途解耦分组**：`🚀 节点选择`（默认 `⚡ 自动测速`，自动隔离 CDN 复活甲）、`🤖 AI 专用`（默认 `🛡️ 稳定防跳IP` 优先主力 IPv4，末尾 CDN 兜底）、`📺 影音流媒体`（默认 `🎬 极速流媒体` 优先 `Hy2`/`TUIC` 大带宽，覆盖 YouTube/Netflix/Disney+/Twitch/Spotify）；
     - 新增 **大文件防偷跑直连**（Apple 系统更新/App Store、Windows Update、Steam 游戏本体下载 CDN 均直连满速，Steam 商店社区仍走代理）；
     - `Script.js` 自动从当前订阅提取自建 VPS 的服务器 IPv4/IPv6 加入直连规则（零硬编码敏感 IP，彻底杜绝重启 `sing-box` 时 FinalShell SSH 断连），并支持命中 `>= 2` 个地区自动展开完整地区分组；
     - `Merge.yaml` 补齐 `unified-delay: true`、`find-process-mode: strict`、`store-fake-ip: true`，`Script.js` 自动节点级注入 `client-fingerprint: chrome`（兼容 Mihomo v1.19+）并精准拦截 YouTube UDP 443 QUIC 抢跑；
     - iPhone `shadowrocket/MyRule.conf` 同步实现用途解耦（`🛡️ 稳定防跳IP` + `🎬 极速流媒体` + `⚡ 自动测速` 隔离 CDN 兜底），补齐 Netflix/Disney+/Twitch 走 `📺 影音流媒体`，维持 `FINAL,DIRECT` 底线并支持远程一键拉取更新。
2. **第一台 Windows 电脑优化完成**：
   - 备份原配置（`.bak`），修复原 `config.yaml` 中无效的 `tun.stack: mips` → `mixed`。
   - 开启 `tcp-concurrent: true`（`Merge.yaml`）、优化 `dns_config.yaml`（`fake-ip` + 国内 DoH 加速）、确认 Service Mode + TUN (`Meta`) 正常运行且关闭冗余系统代理。
   - 写入 `Script.js`（已兼容 `SG-Reality` / `SG-Hy2` / `SG-TUIC` 识别极简 4 分组），挂载 8 个 `cdn.jsdelivr.net` 规则集并通过 `verge-mihomo -t` 及实时管道验证全部加载。
3. **iPhone Shadowrocket 配置完成（`shadowrocket/MyRule.conf`）**：
   - 排查替换了原本仅含 2 条 AppleNews 规则的失效配置，定制为「白名单海外应用走代理 + `FINAL,DIRECT`」，100% 保障银行、炒股、微信等国内敏感应用强制直连。

---

## 3. 接力 Agent 必须遵守的硬性约束
1. **严禁提交任何敏感信息到 Git 仓库**：禁止提交真实 VPS IP、订阅 Token、UUID、密钥、SSH 端口、客户端 `profiles.yaml` / `clash-verge.yaml` 等本地文件。
2. **严禁擅自删除或改写用户现有订阅 URL 与节点内容**：在客户端修改 `profiles.yaml` 或 `Script.js` 前，务必先退出客户端或确认不会触发覆盖，并做好 `.bak` 备份。
3. **客户端删除旧订阅时的已知坑**：在 Clash Verge Rev 中删除绑定了 `script: Script` 的旧订阅时，客户端可能连带删除 `uid: Script` 和 `profiles/Script.js`。新增/替换订阅后，务必检查 `profiles.yaml` 中 `uid: Script` 是否存在并重新绑定。
4. **手机端分流底线**：用户明确要求手机端银行、炒股、微信及一切未指定国内软件 **绝对不走代理**，因此 `shadowrocket/MyRule.conf` 必须保持 `FINAL,DIRECT` 架构，新增海外应用时仅在 `FINAL,DIRECT` 之前追加规则。
5. **Windows 修改 Clash Verge Rev 时注意断网窗口**：停止 `clash-verge.exe` 会导致当前机器代理瞬间断开，务必在同一自动化脚本里尽快重启客户端，避免长时间中断。

---

## 4. 后续可继续迭代的方向（Roadmap）
- [ ] **同步到另外两台电脑**：在第二台 Windows 与 MacBook 上，直接按 `README.md` 同步 `Script.js`、`Merge.yaml`、`dns_config.yaml` 并确认开启 `Service Mode + TUN (stack: mixed)` 及 `enable_dns_settings: true`（注意：千万不要改动或删除用户现有订阅 URL）。
- [x] **VPS 端 Cloudflare 域名 + 真 TLS 证书 + HTTPS 订阅**：已在 `vps.sh` v2.6 菜单 `11`（`sb --bind-domain`）完整实现（`acme.sh` + CF DNS-01 自动签发/续签 + 原生 HTTPS 订阅）。
- [ ] **新增第二台廉价美国 VPS 时**：在新机运行 `README.md` 一键命令，随后执行 `sb` → 按 `5`（自动识别 `US` + 32MB BDP + 实测 Brutal）、按 `7`（体检 AI/Netflix 解锁，受限时按 `6` 开原生 WARP）、按 `10`（一键安全加固）。
- [ ] **Shadowrocket 规则维护**：按用户后续新增的海外 App（如 GitHub、TikTok、Spotify 等）在 `shadowrocket/MyRule.conf` 的 `FINAL,DIRECT` 上方按需增补 `RULE-SET` 或 `DOMAIN-SUFFIX`，推送后用户只需在小火箭点一下远程配置「更新」即可同步。
