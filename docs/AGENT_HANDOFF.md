# Agent Handoff（跨设备接力开发与运维交接文档）

> **权威总表入口**：最新完整需求、红线与**每次版本更新记录（Changelog）**请优先阅读 👉 [`docs/PROJECT_REQUIREMENTS.md`](PROJECT_REQUIREMENTS.md)（每次更新代码必同步该文档）。
>
> **v2.11.3 当前架构速览**：电脑（Clash Verge Rev）与手机（Shadowrocket）已统一采用 **方案 A（未命中规则默认直连 + 共用 `rules/personal.list`）**，并已强制 `1.1.1.1`/`8.8.8.8` DoH 走代理 + 国内 `direct-nameserver` 兜底防止 `MATCH,DIRECT` 下 DNS 死锁；自建单机 Clash 订阅由 VPS 合并公开策略（带磁盘缓存、14s 并发等待与 30s 失败冷却防 `503`），`sb --diag` 支持默认 24 小时回溯或按故障时间点（如 `10:30`）精准抓取脱敏日志。以下早期搭建记录保留作历史参考。

本文档用于帮助在其他设备（另一台 Windows、MacBook）上接力的 AI Agent 快速掌握本项目背景、已完成状态、硬性约束和后续优化方向。

---

## 1. 设备与基础设施全景
- **VPS**：1 台新加坡 Oracle Cloud（ARM64 / aarch64，4 核 24GB RAM，150GB 存储，Ubuntu 24.04 LTS），旧的第三方脚本（`ygkkk`、`kjkkk`、`mtg` 容器等）已全部清理，目前仅运行 `vps-sing-box.service` 和 `vps-sub.service`。
- **桌面端**：2 台 Windows 电脑（家/办公室）+ 1 台 MacBook，均使用 **Clash Verge Rev**（内置 `verge-mihomo` 内核）。
- **移动端**：iPhone，使用 **Shadowrocket（小火箭）**。

---

## 2. 已完成事项（截至 2026-12-06）
1. **VPS 端重构与 v2.10.0 完整形态（`vps/vps.sh`，快捷命令已统一为 `sb`）**：
   - **国旗 Emoji 命名 + 运营商订阅自动命名**：自动按地区码生成国旗 Emoji（如 `🇸🇬 Reality-日常稳定` / `🇺🇸 Reality-日常稳定`），订阅卡片默认自动命名为「国旗 + 运营商」（如 `🇸🇬 Oracle`、`🇺🇸 RackNerd`，菜单 `4 → 4` 可自定义）。
   - **Hy2 同端口双模式共存**：不增加新端口、不改云防火墙，同时提供 `🇸🇬 Hy2-家宽极速`（Brutal 上行 `80` / 下行 `300 Mbps`，基于用户千兆宽带电脑 517/113M 与手机 764/118M 实测稳妥甜点值）与 `🇸🇬 Hy2-自适应`（BBR，校园网/5G 不丢包），搭配 `Reality` / `TUIC v5` / `AnyTLS` / 双栈 IPv6 / 可选 Cloudflare CDN 复活甲。
   - **安全、权限与告警全套加固**：双层 `ip_is_private` 私网隔离、`iptables` 去重与卸载清理、YAML 全引号防纯数字 `short-id` 炸订阅、升级内核前先校验配置、`/etc/vps-proxy` 锁 `0700`/`0600`、`vps-sub` 隐藏 Token 命令行并启用 systemd 沙盒 + 并发上限 + 15 秒缓存（尊重手动关闭状态）、公网 IP 变动检测、以及菜单 `11 → 6` 每日零常驻 cron 证书续签告警推送（支持 Telegram Bot / Bark / 企业微信，消息头带自定义机器标识，用户已验证 Telegram 推送成功）。
   - **客户端全端极致精简（告别套娃，一处手选全局生效，100% 保留直连规则）**：
     - Clash Verge Rev `Script.js`：自建单机仅展示 1 个主控分组 **`🚀 节点选择`**（节点列表 + 可选 `⚡ 自动测速` 排除家宽极速与 CDN），识别国旗 Emoji，100% 保留国内网站/IP 直连、Apple/Windows/Steam 下载 CDN 直连、广告拦截、YouTube QUIC 防卡顿、VPS 纯 IP 直连、代理直拉 GitHub 官方规则集；`dns_config.yaml` 仅监听 `127.0.0.1:1053`。
     - iPhone `shadowrocket/MyRule.conf`：彻底清空 `[Proxy Group]` 冗余分组，所有海外规则（含 Meta Muse AI、YouTube/Netflix、GitHub 与 Loyalsoldier `gfw.txt` 被墙清单）统一走 **`PROXY`**（首页单节点直选），保持 **`FINAL,DIRECT`** 保障国内银行/炒股/微信/校园内网 100% 直连。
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
