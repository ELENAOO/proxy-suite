# Proxy Suite 项目总需求表、更新日志与开发交接文档

> **文档定位**：本项目的**唯一权威总需求表 + 版本更新日志（Changelog）+ 跨模型/跨设备开发交接书**。
> **强制维护规范**：**以后无论由哪位 AI 编程助手或在哪台电脑修改本项目，每次提交代码推送到 GitHub 时，必须同步更新本文档顶部的「总需求一览表」与「版本迭代与更新记录表（Changelog）」！**
>
> **最近更新**：2026-12-13（对应版本 **`v2.11.3`**）
>
> **严正说明**：
> 1. 本文档严格脱敏，**不包含**真实服务器 IPv4/IPv6、真实主力/CDN 域名、密码、API Token、Bot Token、Chat ID、UUID、私钥、完整订阅链接、个人 SSH/订阅端口或本机用户名路径。
> 2. 全文严格区分四类信息来源，接手 AI **绝对不得**将【AI 自己的推测与建议】当成【用户明确要求】擅自执行：
>    - **`【用户明确要求】`**：用户本人在历次对话中明确提出、确认或否决的硬性需求。
>    - **`【历史测试验证结果】`**：经实机运行、抓包、终端输出、测速或用户实测确认的事实结果。
>    - **`【当前代码实际行为】`**：经直接核对仓库当前最新代码（`v2.11.3`）确认的真实逻辑。
>    - **`【AI 自己的推测与建议】`**：AI 基于工程经验提出的分析、假设或可选建议（仅供参考，未获用户确认前不得落地）。
> 3. 凡无历史或代码依据、无法核实的信息，均明确标注为 **`未知`**，绝不编造。

---

## ⭐ 总需求一览表（当前生效需求速查）

| 需求编号 | 所属模块 | 需求内容（`【用户明确要求】`） | 是否红线 | 当前代码状态 |
| :--- | :--- | :--- | :---: | :--- |
| **R01** | 仓库与安全 | 公开仓库 `ELENAOO/proxy-suite` 绝对零泄密（无真实 IP/域名/Token/UUID/密码/订阅链接） | 🔒 红线 | ✅ 已落地并每次推送必检 |
| **R02** | 规则与分流 | **方案 A（2026-12-13 拍板）**：电脑 Clash 与手机小火箭**统一采用「未命中规则默认直连」**（Clash `MATCH,DIRECT` + iPhone `FINAL,DIRECT`），100% 保障银行、炒股、微信、校园内网直连 | 🔒 红线 | ✅ 已落地（`v2.11.0+`） |
| **R03** | 规则与分流 | 电脑与手机**共用一份 GitHub 个人代理清单** [`rules/personal.list`](../rules/personal.list)（AI 含 Meta Muse、社交、影音、Google 等 35 条）+ 各端官方应用规则集 + `gfw.txt`，一处维护全端生效 | 🔒 红线 | ✅ 已落地（`v2.11.0+`） |
| **R04** | 客户端更新 | **电脑端真正「一键更新订阅」**：Clash Verge Rev 点一次「更新订阅」即可由 VPS 合并拉取最新节点 + 共享个人规则 + 分流策略 + DNS（无需手动复制粘贴 `Script.js` / `dns_config.yaml`），且带磁盘缓存容错防 `503` | 🔒 红线 | ✅ 家用 Win + VPS 已实测通（`v2.11.2/v2.11.3`） |
| **R05** | 策略组与交互 | **极简无套娃**：Clash 自建单机仅保留 1 个主控选择组 `🚀 节点选择`（+ 1 个排除家宽极速与 CDN 的低频后台 `⚡ 自动测速`）；小火箭**零 `[Proxy Group]`**，首页单节点直选 `PROXY` | 🔒 红线 | ✅ 已落地 |
| **R06** | 节点与命名 | 去掉 `SG-` 等字母前缀，统一**国旗 Emoji + 协议 + 用途**（如 `🇸🇬 Reality-日常稳定`）；订阅卡片/分组自动命名为**「国旗 + 运营商」**（如 `🇸🇬 Oracle`、`🇺🇸 RackNerd`），Clash 与小火箭均自动生效 | 🔒 红线 | ✅ 已落地 |
| **R07** | 跨网络速度 | **Hy2 同端口双模式共存**（零新开端口）：家里千兆 Wi-Fi 专享 `🇸🇬 Hy2-家宽极速`（Brutal `80/300 Mbps`，按实测 517/113M 与 764/118M 设定）+ 校园网/5G 用 `🇸🇬 Hy2-自适应`（BBR） | 🔒 红线 | ✅ 已落地 |
| **R08** | 服务端核心 | 单核 `sing-box`（4 主力协议 Reality/Hy2/TUIC/AnyTLS + 2 IPv6 专线 + 可选 CF CDN 复活甲），快捷命令固定为 **`sb`**，支持一键无缓存自更新（`sb → 8`）与热重载防 SSH 断连 | 🔒 红线 | ✅ 已落地（CDN 已开启） |
| **R09** | 证书与订阅 | 自有域名 Cloudflare DNS-01 自动签发/续签 Let's Encrypt ECC-256 真证书 + 原生 HTTPS 订阅 + systemd 沙盒隔离 + 尊重手动关闭 `vps-sub` 的状态 | 🔒 红线 | ✅ 已落地 |
| **R10** | 流量与告警 | `vnstat` 月出站流量统计（默认 10TB / 1 号重置）+ **手动校准** + 客户端进度条（保留 `expire` 重置日）；每日静默巡检（服务自愈与通知解耦）+ Telegram 异常告警（**必带机器标识**，正常零打扰） | 🔒 红线 | ✅ 已落地（`v2.11.1` 已解耦自愈） |
| **R11** | 稳定性与排错 | 针对偶发 15～30 分钟全断问题：服务端双 DoH 分流（Google/gstatic 走 `8.8.8.8`、其余走 `1.1.1.1`）、降自动测速频率（`lazy: true / 600s`）、关闭客户端 Reality TFO、开机自动恢复防火墙、`sb --diag` 一键导出脱敏诊断报告（支持默认 **24 小时**回溯或按**故障时间点 `HH:MM` 前后 20 分钟**精准截取，白天在学校记时间、晚上回家精准排查） | ✅ 确认需求 | ✅ 代码完成并端到端实测通过（`v2.11.3`） |
| **R12** | 本地工具兼容 | 开启 Clash 时 DeepSeek Harness 等本地 AI 工具调用 `znbcode.com` 保持正常（精确直连 + 系统 DNS 例外） | ✅ 确认需求 | ✅ 已落地并实测恢复 |
| **R13** | 文档与协作 | GitHub 维护统一需求表与每次更新记录（本文档），方便跨设备与多模型接力；沟通风格保持**简短直观、大白话、先确认再动手** | 🔒 红线 | ✅ 已建立并持续维护 |

---

## 📋 版本迭代与每次更新记录表（Changelog）

> **维护规则**：每次向 `ELENAOO/proxy-suite` 推送更新后，必须在下表最上方追加一条记录，写明**版本号、日期、提交哈希、改了什么、为什么改、各设备实机同步状态**。

| 版本 | 日期 | Commit | 核心变更内容与解决的问题 | 涉及主要文件 | 实机同步状态（截至 2026-12-13） |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`v2.11.3`** | 2026-12-13 | *(本次提交)* | **跨模型深度复核（GPT-6.3 Astar + 逐行核验）稳定性全面修复版**：<br>1. **修复 P0 `sb --diag` 无法生成报告**：消除 `<<'PYDIAG'` 与 `<<<"${raw_report}"` 的 stdin 冲突（改用 `0600` 临时文件传参并端到端实测通过）；修复 Google DoH 检测改用 `/resolve` 并校验 JSON `Status==0` 区分连通与真实解析；新增按**故障时间点（如 `sb --diag 10:30`）截取前后各 20 分钟完整日志**与缓存最后更新时间展示；<br>2. **整合订阅边界加固**：并发锁超时放宽至 `14s`、新增失败 `30s` 冷却防重复卡顿、写缓存失败打印 `stderr` 告警、systemd 补 `CacheDirectoryMode=0700`、`with_policy` 仅提取 `,DIRECT,no-resolve` 避免规则重复；<br>3. **修复 `vnstat` 失败误报 0 流量**：返回 `vnstat_ok` 状态位，守护进程失败复用旧缓存不掉 0，巡检与菜单异常明确提示而不误判为 `0%`；<br>4. **守住红线与一致性**：解绑域名与菜单 `13 → 3` 重启服务均改用 `restart_sub_if_enabled` 尊重手动关闭状态；双模式开启时旧 `HY2_CC_MODE=brutal` 不再污染 `Hy2-自适应`/`Hy2-IPv6极速`；基础 `clash.yaml` 末条统一改为 `MATCH,DIRECT` + `1.1.1.1/8.8.8.8` 代理规则；菜单交互加 `\|\| true` 防 WARP 失败退出菜单；清理过时影音组提示与 `README.md` DNS 覆写文档矛盾。 | `vps/vps.sh`, `README.md`, `docs/PROJECT_REQUIREMENTS.md`, `docs/AGENT_HANDOFF.md` | VPS：待跑 `sb → 8`（无损升级）<br>家用 Win：已通 `v2.11.2` 整合订阅<br>学校 Win / Mac / iPhone：待顺手同步 |
| **`v2.11.2`** | 2026-12-13 | `5d8e296` | **紧急修复方案 A (`MATCH,DIRECT`) 下 DNS 死锁导致订阅无法更新 + `sb --diag` 升级默认回溯 24 小时日志**：<br>1. 根因定位：切至方案 A `MATCH,DIRECT` 后，因 `respect-rules: true`，上游 DoH `1.1.1.1`/`8.8.8.8` 误命中 `MATCH,DIRECT` 在国内直连超时，且未开 DNS 覆写的旧订阅缺 `direct-nameserver`，导致非 CN 直连域名（含订阅域名、`example.com` 等）全部 DNS 解析失败并报 `tls handshake eof`；<br>2. 在 `Script.js`、`policy.json` 顶部补齐 `IP-CIDR,1.1.1.1/32` 与 `8.8.8.8/32` 强制走 `🚀 节点选择`（`no-resolve`），并在 `Script.js` 与 `vps.sh` 基础 `clash.yaml` 中自动补齐 `direct-nameserver`（`223.5.5.5` / `doh.pub`）与 `direct-nameserver-follow-policy: true`；<br>3. 响应“白天在学校断网、只有家里电脑能登 VPS”场景，升级 `sb --diag [小时数]` 与菜单 `13 → 2` 默认回溯 **24 小时**。 | `clash-verge/Script.js`, `clash-verge/policy.json`, `vps/vps.sh`, `docs/PROJECT_REQUIREMENTS.md`, `docs/AGENT_HANDOFF.md`, `README.md` | VPS + 家用 Win 已升级并实测刷新订阅成功 |
| **`v2.11.1`** | 2026-12-13 | `ccd9406` | **整合订阅防 `503` 加固 + 轻量稳定性与脱敏诊断升级 + 总需求表与 Changelog 正式建立**：<br>1. `sub_server.py` 增加 `/var/cache/vps-sub/policy_cache.json` 磁盘缓存（systemd `CacheDirectory=vps-sub`）、6s 超时、并发单飞等待与 `--warm-policy` 预热，`HEAD` 复用缓存，彻底消除冷启动/网络抖动触发 `503`；<br>2. 服务端 DNS 增加 `dns.rules` 将 Google/gstatic/YouTube 解析分流至 `8.8.8.8`、其余走 `1.1.1.1`，并去掉 `resolve` 对 `dns-cf` 的硬编码，避免单 DNS 抖动导致全节点误红；<br>3. `⚡ 自动测速` 改为 `interval: 600` + `lazy: true`（降低每 2 分钟无意义高频并发握手），客户端 Reality 关 `tfo`（防校园网/移动网握手黑洞）；<br>4. 每日巡检 `do_cert_watchdog` 与通知解耦（即使关闭通知也会自动拉起异常停止的 `sing-box` 并尝试抢救过期证书）；`--apply-hop` 增加 `open_firewall` 防重启丢规则；<br>5. 新增 `sb --diag`（菜单 `13 → 2`）一键生成全自动脱敏排错报告；<br>6. 升级本文档为「总需求表 + 更新日志」权威总表，对齐 `README.md` 与 `AGENT_HANDOFF.md`。 | `vps/vps.sh`, `clash-verge/Script.js`, `docs/PROJECT_REQUIREMENTS.md`, `docs/AGENT_HANDOFF.md`, `README.md` | 已被 `v2.11.2` 顺延替代 |
| **`v2.11.0`** | 2026-12-13 | `c6172e9` | **电脑端 Clash 真·一键更新订阅**（由 GPT-6.3 实现）：VPS 订阅服务实时读取仓库 `clash-verge/policy.json` + `rules/personal.list` 合并进 `clash.yaml` 下发（保留 VPS IPv4/IPv6 直连规则）；`Script.js` 自动识别整合订阅并跳过重写；新增 `clash-verge/build-policy.cjs`、`policy.json` 与 `.gitattributes`。 | `vps/vps.sh`, `clash-verge/Script.js`, `clash-verge/policy.json`, `clash-verge/build-policy.cjs`, `.gitattributes`, `README.md` | 仅推 GitHub，未上 VPS（已被 `v2.11.1` 增强替代） |
| **`v2.10.3`** | 2026-12-13 | `2cf285c` | **修复 DeepSeek Harness 模型接口代理冲突**（由 GPT-6.3 实现）：在 `Script.js` 与 `dns_config.yaml` 中为 `znbcode.com` 增加精确直连与 `system` DNS 例外，开启 `direct-nameserver-follow-policy: true`。 | `clash-verge/Script.js`, `clash-verge/dns_config.yaml`, `README.md` | 家用 Win 已手动粘贴实测通过 |
| **`v2.10.3`** | 2026-12-13 | `92e5585` | **方案 A：电脑与手机统一默认直连 + 共用个人域名清单**（由 GPT-6.3 实现）：新建 `rules/personal.list`（35 条）；Clash `Script.js` 改用共享 `personal` + `app-*` + `gfw` 规则集并改为 `MATCH,DIRECT`；小火箭 `MyRule.conf` 引用同一份 `rules/personal.list`。 | `rules/personal.list`, `clash-verge/Script.js`, `shadowrocket/MyRule.conf`, `README.md`, `docs/PROJECT_REQUIREMENTS.md` | 家用 Win 已粘贴；iPhone 待刷新 |
| **`docs`** | 2026-12-13 | `ff61299` | 首次创建 20 章节脱敏项目需求与开发交接文档 `docs/PROJECT_REQUIREMENTS.md`。 | `docs/PROJECT_REQUIREMENTS.md` | 已推送 |
| **`v2.10.2+`** | 2026-12-13 | `110b07b` | **小火箭苹果 APNs 推送优化**：`MyRule.conf` 顶部置顶 `DOMAIN-SUFFIX,push.apple.com,DIRECT`，`skip-proxy` 与 `always-real-ip` 补入 `push.apple.com` / `*.push.apple.com` / `captive.apple.com`。 | `shadowrocket/MyRule.conf` | iPhone 已刷新实测 |
| **`v2.10.2`** | 2026-12-06 | `e46a27e` | **四合一静默运维巡检**：每日 `04:17` cron 扩展为同时巡检 `sing-box` 崩溃自动拉起、月流量 80%/90% 防偷跑预警、公网 IPv4 变动提醒、主力与 CDN 证书续签告警；同日完成 CF 控制台 CDN 橙云域名配置。 | `vps/vps.sh`, `README.md` | VPS 确认已开 CDN；脚本是否已升至 `v2.10.2` 未知 |
| **`v2.10.1`** | 2026-12-06 | `5b670f6` | **修复双端订阅自动命名与小火箭更新报错**：`Content-Disposition` 改单一 RFC 5987 + `Profile-Title`；小火箭 Base64 正文首行注入 `REMARKS=🇸🇬 Oracle`；`MyRule.conf` 置顶 `githubassets.com` / `jsdelivr.net` 走 `PROXY`。 | `vps/vps.sh`, `shadowrocket/MyRule.conf` | 已在 Clash / 小火箭验证 |
| **`v2.10.0`** | 2026-12-06 | `cd77f9a` | **去套娃极简化 + 国旗 Emoji 命名 + Hy2 同端口双模式**：彻底删除单机多层套娃分组（Clash 仅留 `🚀 节点选择`，小火箭零分组）；节点改国旗 Emoji、订阅改「国旗+运营商」；同端口提供 `Hy2-家宽极速 (80/300M)` + `Hy2-自适应 (BBR)`。 | `vps/vps.sh`, `clash-verge/Script.js`, `shadowrocket/MyRule.conf`, `README.md`, `docs/AGENT_HANDOFF.md` | 已上线验证 |
| **`v2.9.0`** | 2026-12-06 | `dab3255` | **跨模型审计（Claude + ChatGPT 6.2）全面修复与加固**：修 `RETURN` trap、`iptables` 重复规则与卸载清理、双层 `ip_is_private`、YAML 全引号、`dns_config.yaml` 锁 `127.0.0.1:1053`、`vps-sub` systemd 沙盒 + 隐藏 Token + 15s 缓存 + 尊重关闭状态、规则集改经代理拉 GitHub、小火箭加 `gfw.txt`、新增带机器标识的 Telegram/Bark/企微告警。 | `vps/vps.sh`, `clash-verge/*`, `shadowrocket/MyRule.conf`, `.gitignore`, `README.md` | VPS 已配置并验证 Telegram 推送 |
| **`v2.8.1`** | 2026-12-06 | `9fba2a1` | **新增 Meta Muse AI 规则**：`meta.ai` / `muse.ai` / `ai.meta.com` 走代理。 | `clash-verge/Script.js`, `shadowrocket/MyRule.conf` | 双端已生效 |
| **`v2.8.0`** | 2026-12-06 | `a9c7dc3` | 升级单链接 UA 自适应订阅头、新增可选 Cloudflare CDN 复活甲入站、新增 Apple/Windows/Steam 下载 CDN 直连（同期试用的多分组解耦后于 `v2.10.0` 移除）。 | `vps/vps.sh`, `clash-verge/Script.js`, `shadowrocket/MyRule.conf` | 已迭代至新版 |
| **`v2.7.0~2.7.2`** | 2026-12-06 | `e5b1938`..`754f655` | 新增 `vnstat` 月流量配额 + 手动校准 + 进度条；修复 `sub_server.py` 主线程 TLS 死锁（子线程 + 8s 超时 + 双栈）；主力 4 节点锁 IPv4 + 真域名严验签、AnyTLS 关 `tfo` + `min-idle-session: 0`；`Script.js` 仅直连纯 IP；切换至干净域名签发真证书并删除主力 `AAAA`。 | `vps/vps.sh`, `clash-verge/Script.js`, `README.md`, `docs/AGENT_HANDOFF.md` | 已全量验证通过 |
| **`v2.6.0`** | 2026-12-06 | `2fb1fa9` | 新增 `acme.sh` + Cloudflare DNS-01 自动签发/续签真 TLS 证书与原生 HTTPS 订阅。 | `vps/vps.sh` | VPS 已签发 ECC-256 真证书（到期 `2027-03-05`） |
| **`v2.0~2.5.3`** | 2026-12-05 | `155ed3a`..`3176d8a` | 初始跨设备套件开源建仓；`vps` 命令统一为 `sb`；新增 AnyTLS/IPv6/WARP/BDP/自更新穿透缓存/一键安全加固/BT 与私网拦截/SSH 零断连热重载；小火箭配置托管至 GitHub。 | 全仓初始架构 | 已完成并迭代 |

---

## 1. 项目的开发初衷、使用场景与个人使用需求

### 1.1 开发初衷
- **`【用户明确要求】`** 最初为了优化 Windows Clash Verge Rev 达到类似 macOS 的顺滑体验，随后扩展到 iPhone 小火箭，并将新加坡甲骨文 VPS 上零散的第三方脚本（`ygkkk`、`kjkkk`、Docker `mtg`）彻底清理，重构为一套**个人自用、功能精简、跨 4 台设备一键同步、免操心维护**的自建代理与分流套件。
- **`【用户明确要求】`** 用户非专业网络工程师，倾向通过 GitHub 公开仓库（`ELENAOO/proxy-suite`）+ AI 编程助手协作维护，需要**统一的需求表与更新日志**防止跨电脑或切换大模型时出现理解偏差与来回回退。

### 1.2 核心使用场景与日常应用
- **`【用户明确要求】`** 三大网络场景：
  1. **家里千兆宽带 Wi-Fi**（最高频、对 4K 视频与大文件下载带宽要求最高）；
  2. **学校办公校园网**（网速较慢、可能限制/封禁 UDP 或存在认证页，同时需正常访问校园内网）；
  3. **外出手机 5G/蜂窝流量**（带宽动态变化）。
- **`【用户明确要求】`** 核心需代理软件：ChatGPT、Claude、Gemini、Meta Muse AI、Grok、Perplexity、Poe、Cursor、X/Twitter、Telegram（含视频加载）、Instagram、WhatsApp、YouTube、Netflix、Disney+、Twitch、Google/Gmail、GitHub 及常规被墙网站。
- **`【用户明确要求】`** 必须直连场景：国内银行、炒股、微信、QQ、校园内网、国内视频/购物软件、Apple/Windows/Steam 大文件更新下载、DeepSeek Harness 模型接口 `znbcode.com` 及一切未命中代理清单的普通网站。

### 1.3 个人使用习惯与沟通偏好
- **`【用户明确要求】`** **极简无套娃、手动直选**：单机只有几个节点，不要复杂多层策略组，节点用国旗 Emoji + 中文场景用途，订阅用国旗 + 运营商名。
- **`【用户明确要求】`** **两端规则统一且一键更新**：电脑和手机尽量使用同一套默认直连规则与共用个人名单，不想每改一次规则就在 3 台电脑上分别手工复制粘贴脚本。
- **`【用户明确要求】`** **沟通简洁明了（2026-12-13 明确提出）**：反感大段理论废话与企业级黑话，偏好**简短中文、直观表格、先列改动点确认再动手**。

---

## 2. 服务器、电脑、手机及网络环境

### 2.1 VPS 服务器环境
- **`【历史测试验证结果】`** 主力服务器（1 台）：
  - **云商与地区**：Oracle Cloud（甲骨文云），新加坡区域；
  - **账号状态**：原免费账号已升级按量付费（PAYG），Always Free 额度内（4 核 24GB / 10TB 月出站），历史账单 `0`，豁免 30 天闲置回收；
  - **硬件规格**：ARM64（`aarch64`），4 OCPU、24 GB RAM（实测 `23972 MB`）、~150 GB 硬盘；
  - **系统与内核**：`Ubuntu 24.04.5 LTS`，内核已升级至 `GNU/Linux 7.0.0-1017-oracle aarch64`；
  - **网络**：独立公网 IPv4（`<VPS_IPV4>`）+ 独立公网 IPv6（`<VPS_IPV6>`），国际出口实测约 `1208 Mbps`，月免费出站配额 `10 TB`（自然月 1 号重置）；
  - **域名与证书**：Cloudflare 托管自有域名；主力子域名 `<PRIMARY_DOMAIN>`（灰云仅 `A` 记录，已删 `AAAA`，Let's Encrypt ECC-256 真证书到期 `2027-03-05`）；CDN 复活甲子域名 `<CDN_DOMAIN>`（橙云 `A` 记录，SSL `Full`，WebSockets `ON`）；**用户于 2026-12-13 确认已在 VPS 开启 CDN 复活甲**，WARP 可能未开启；
  - **管理方式**：FinalShell SSH（自定义端口 `<SSH_PORT>`，`root` 登录，快捷命令 `sb`）。
- **`【用户明确要求】`** 未来备用 VPS 意向（尚未购买）：预算 ¥100/年以内越低越好，要求独立 IPv4 + KVM，不考虑香港，优先美西或日本。

### 2.2 客户端设备环境（共 4 台）
1. **家用 Windows 电脑**：`Microsoft Windows 11 专业版` `10.0.26300` (64 位)，**Clash Verge Rev `2.5.10`**（内置 **`Mihomo Meta v1.19.33 windows amd64 with go1.26.10` `with_gvisor`**）`【历史测试验证结果】`；
2. **学校/办公室 Windows 电脑**：Clash Verge Rev，具体系统与客户端版本 **`未知`**；
3. **MacBook**：Clash Verge Rev，具体型号/macOS/客户端版本 **`未知`**；
4. **iPhone**：Shadowrocket（小火箭），具体机型/iOS/小火箭版本 **`未知`**。

### 2.3 网络环境与实测数据
- **`【历史测试验证结果】`** **家里千兆宽带**（标称 1000M，支持原生 IPv6）：电脑实测 `517 Mbps 下行 / 113 Mbps 上行`，手机实测 `764 Mbps 下行 / 118 Mbps 上行`；新加坡直连延迟约 `75~101 ms`，IPv6 专线约 `86 Mbps`。
- **`【用户明确要求】`** **学校校园网 / 手机移动数据**：具体带宽 **`未知`**；用户反馈偶发在校园网和手机移动数据下**同时出现所有节点测速失败且所有海外网站无法打开，持续约 15～30 分钟后自行恢复**（目前缺乏当时现场日志，根因 **`未知`**）。

---

## 3. 历史功能需求演化摘要

所有需求均已汇总在文档顶部的 **「⭐ 总需求一览表」** 与 **「📋 版本迭代与每次更新记录表」** 中，核心演化脉络为：
1. `v1.0 → v2.5`：Windows/iOS 规则梳理 → 清理旧 VPS 杂乱脚本 → 自研 `sing-box` 单核 `sb` 脚本、聚合订阅、4 协议 + IPv6 + WARP + 安全加固 + SSH 防断连；
2. `v2.6 → v2.8`：Cloudflare DNS-01 真证书与原生 HTTPS 订阅 → `vnstat` 月流量进度条与手动校准 → 解决双栈域名 IPv6 EOF、订阅主线程 TLS 死锁与免费后缀 SNI 阻断 → 可选 CF CDN 复活甲 + Meta Muse AI；
3. `v2.9 → v2.10.2`：吸纳 Claude + ChatGPT 6.2 跨模型审计修复底层 Bug 与沙盒加固 → **彻底去掉套娃分组**、升级国旗 Emoji + 运营商命名、Hy2 同端口双模式（家宽 80/300M Brutal + 自适应 BBR）→ 四合一静默巡检 + Telegram 告警 → 小火箭 APNs 优化；
4. `v2.11.0 → v2.11.1`（2026-12-13 新阶段）：**拍板方案 A（电脑与手机统一默认直连 + 共用 `rules/personal.list`）** → 修通 DeepSeek Harness `znbcode.com` → **实现 Clash 真·一键更新订阅（VPS 合并策略 + 磁盘缓存防 `503`）** → 落地轻量稳定性改进与 `sb --diag` 一键脱敏排错 → 建立本总需求表与更新记录规范。

---

## 4. 用户明确拒绝过或试用后否决的设计方案及原因

以下均为 **`【用户明确要求】`**：

| 被拒绝 / 否决的方案 | 决策阶段 | 原因 |
| :--- | :--- | :--- |
| **购买 iOS 付费软件 Stash** | 2026-12-05 | 已有 Shadowrocket，不想额外花钱。 |
| **上网前手动运行本地测速选优脚本** | 2026-12-05 | 太麻烦，不可能每次用网前先手动跑脚本。 |
| **VPS 一键备份与迁移功能** | 2026-12-05、12-06、12-13 **多次拒绝** | 重装脚本再扫码订阅并不麻烦，不需增加冗余功能。 |
| **住宅 IP / 家宽落地（“加速宽”）& SOCKS5 链式代理** | 2026-12-06 | 甲骨文新加坡 IP 干净够快，内置 WARP 已够应急解锁。 |
| **多套娃策略组（用途解耦分组）** | 2026-12-06 (`v2.10.0` 移除) | 单机同 IP 下手选节点最直观，多层分组鸡肋怪异。 |
| **强制禁用无域名 HTTP 引导模式 / 前置 Nginx 反代 / 自建签名发布系统 / 删 `expire` 字段 / 开 Windows `strict-route: true` / 关 TUIC `0-RTT`** | 2026-12-06 | 过度企业化工程，损害自用便利性或导致校园内网断网。 |
| **3.0 重型重构（每 60 秒常驻轮询监控、90 天本地数据库、四级发布环境、大规模拆多文件）** | 2026-12-13 | 个人 1 台 VPS 严重杀鸡用牛刀，改用按需执行的轻量脱敏诊断报告。 |
| **电脑端继续保留“未命中默认走代理”与手机端割裂的策略** | 2026-12-13（方案 A 变更） | 用户实测后明确希望电脑与手机统一采用默认直连 + 共享个人名单，减少维护割裂。 |
| **电脑端每次改策略都要人工复制粘贴 `Script.js` / `dns_config.yaml`** | 2026-12-13 (`v2.11.0+`) | 用户要求像小火箭一样点一次「更新订阅」即可全量同步。 |
| **甲骨文 4 核 24G 降配 / 再注册免费甲骨文 / 买香港备机 / 主 CF 号部署 `edgetunnel`** | 2026-12-06 ~ 12-11 | 4 核 24G 始终免费；规避封号与风险；备机不考虑香港。 |

---

## 5. 当前核心功能设计原因与当初解决的问题

| 功能 / 设计决策 | 解决的历史痛点 | 来源分类 |
| :--- | :--- | :--- |
| **VPS 整合 Clash 订阅（`policy.json` + `personal.list`）+ `/var/cache/vps-sub/policy_cache.json` 磁盘缓存** | 解决 Clash Verge Rev 原生刷新订阅不会更新本地 `Script.js` 与 `dns_config.yaml` 的痛点，同时修补了 `v2.11.0` 无磁盘缓存、3s 超时与并发竞争容易返回 `503` 的隐患；`CacheDirectory=vps-sub` 在不放宽 `ProtectSystem=strict` 与 `ReadOnlyPaths=/etc/vps-proxy` 前提下实现持久化缓存，并在 `sb --upgrade` 自动预热。 | `【当前代码实际行为】` + `【用户明确要求】` |
| **两端统一默认直连 + 共用 `rules/personal.list`** | 解决修改个人代理网站要分别改电脑与手机两套文件、以及家里 Windows 脚本被重置后仅剩 4 条规则难察觉的痛点；未命中规则默认直连最大限度保护银行/炒股/微信/校园内网。 | `【当前代码实际行为】` + `【用户明确要求】` |
| **Hy2 同端口双模式（`Hy2-家宽极速 80/300M` + `Hy2-自适应 BBR`）** | 解决早期按 VPS 出口速率硬推 Brutal 导致校园网/5G 严重丢包，又兼顾家里千兆宽带高速看视频需求，且不新开任何端口。 | `【当前代码实际行为】` + `【历史测试验证结果】` |
| **服务端双 DoH 拆分路由（`dns-google` 负责 Google/gstatic/YouTube，`dns-cf` 为 `final`）** | 解决早期 `route.rules` 硬编码 `server: "dns-cf"` 导致 `dns-google` 吃灰、单一 DNS 抖动即可让 `gstatic` 测速全红的隐患。 | `【当前代码实际行为】` |
| **`⚡ 自动测速` 调整为 `interval: 600` + `lazy: true`；客户端 Reality 关闭 `tfo`** | 消除空载时每 2 分钟并发向同一单 IP 握手的规律心跳，并降低校园网/移动网因 TFO 兼容性导致的握手黑洞超时风险。 | `【当前代码实际行为】` |
| **巡检自愈与通知解耦 + `--apply-hop` 自动恢复防火墙** | 解决早期关闭通知就跳过 `sing-box` 崩溃自愈和证书抢救续签的缺陷，以及防止甲骨文重启后裸 `iptables` 放行规则丢失。 | `【当前代码实际行为】` |
| **`sb --diag`（菜单 `13 → 2`）一键脱敏排错诊断** | 针对 15～30 分钟偶发全断但缺乏现场数据的问题，零常驻后台，手动一键采集系统负载、重启次数、OOM、近期日志、双 DoH 连通性并自动打码所有敏感凭据，可直接发给任意 AI 分析。 | `【当前代码实际行为】` + `【用户明确要求】` |
| **主力 4 节点绑定 IPv4 + 真域名 SNI 严验签；IPv6 节点直连 IPv6；AnyTLS 关 `tfo` + `min-idle-session: 0`** | 根治双栈域名劫持主力节点走不稳定 IPv6 引发的 AnyTLS EOF 与断流，同时保留完整真证书校验与 IPv6 晚高峰专线。 | `【当前代码实际行为】` + `【历史测试验证结果】` |
| **DeepSeek Harness 模型接口 `znbcode.com` 精确直连 + `system` DNS** | 解决开启 Clash 后 DoH 无法解析 `znbcode.com` 导致模型调用 `ECONNRESET` 的问题。 | `【当前代码实际行为】` + `【历史测试验证结果】` |

---

## 6. VPS 脚本（`vps/vps.sh` — `v2.11.1`）功能清单与设计决策

以下均为 **`【当前代码实际行为】`**（快捷命令 `/usr/local/bin/sb`，配置目录 `/etc/vps-proxy` `0700`，密钥 `0600`，策略缓存 `/var/cache/vps-sub` `0700`）：

### 6.1 菜单与 CLI 参数
| 菜单 | CLI 参数 | 功能 |
| :--- | :--- | :--- |
| `1` | `--install` | 全新安装/重置（二次确认），装依赖、拉最新稳定版 `sing-box`、优选低扎堆 Reality SNI、配 BBR/BDP、生成 4 协议+IPv6+聚合订阅、预热策略缓存 |
| `2` | — | 查看聚合订阅链接（单链接 UA 自适应 + `/clash.yaml` + `/sub.txt`）及小火箭二维码 |
| `3` | — | 打印单节点链接与本地基础 Clash YAML |
| `4` | — | 订阅服务管理：开启 / 临时关闭（升级与续签均尊重关闭状态）/ 重置 32 位 Token / 自定义订阅名称 |
| `5` | `--auto-tune` | 一键智能全自动调优（硬件/地区/运营商/BDP/IPv6/低扎堆 SNI/AI 解锁探测，Hy2 保持自适应 BBR，配置无变化不重载内核）/ 手动高级微调 |
| `6` | — | WARP 原生 WireGuard 解锁管理（支持自定义附加域名） |
| `7` | `--check` | 一键网络体检（三网回程 / AI 与流媒体解锁 / 单线程测速 / 公网 IP 检测） |
| `8` | `--self-update` | 穿透 GitHub Raw CDN 缓存一键拉取最新 `vps.sh` 并无损升级（`--upgrade`） |
| `9` | — | 更新官方 `sing-box` 内核（优先 `releases.atom`，新内核先校验 `config.json` 通过后再覆盖） |
| `10` | `--harden` | 一键系统安全加固（`fail2ban` + 自动安全更新 + `journald` 100MB/14天封顶，真实核验状态） |
| `11` | `--bind-domain` / `--cdn` / `--cert-notify` | 域名真证书（CF DNS-01 隐藏输入 Token）、解绑恢复自签、查证书、开关 CF CDN 复活甲（独立 `CDN_UUID`，仅 CF 端口 `2053/2083/2087/2096/8443`，自动复用 `CF_Token` 签独立证书并提示云防火墙放行）、配置 Telegram/Bark/企微通知 |
| `12` | `--traffic` | `vnstat` 月流量配额管理（默认 `10240 GB` / 1 号重置）、云商已用 GB 手动校准（换周期自动归零） |
| `13` | `--diag` | 子菜单：`1` 查看服务状态、`2` **一键生成脱敏排错诊断报告**（保存 `/tmp/sb-diag-sanitized.txt` `0600`）、`3` 重启服务 |
| `14` | — | 彻底卸载（二次确认，清理服务、sysctl、NAT 跳跃、`vps-allow` 规则、cron、`/etc/vps-proxy` 与 `/var/cache/vps-sub`） |
| *(内部)* | `--setup` / `--upgrade` / `--apply-hop` / `--cert-watchdog` | 无损安装升级入口、`ExecStartPre` 恢复跳跃与防火墙入口、每日 `04:17` cron 自愈与告警巡检 |

### 6.2 服务端生成节点清单
1. `🇸🇬 Reality-日常稳定`（VLESS-Reality-Vision，IPv4，客户端 `tfo: false`）
2. `🇸🇬 Hy2-家宽极速`（Hysteria2 Brutal `80/300 Mbps` + 端口跳跃，IPv4）
3. `🇸🇬 Hy2-自适应`（Hysteria2 自适应 BBR + 端口跳跃，IPv4，同端口共存）
4. `🇸🇬 TUIC-秒开备用`（TUIC v5 + BBR + `0-RTT`，IPv4）
5. `🇸🇬 AnyTLS-抗封备用`（AnyTLS + `stop=8` padding，客户端 `tfo: false` + `min-idle-session: 0`，IPv4）
6. `🇸🇬 Reality-IPv6晚高峰`（VLESS-Reality，直连 IPv6，客户端 `tfo: false`）
7. `🇸🇬 Hy2-IPv6极速`（Hysteria2 自适应 BBR + IPv6 端口跳跃，直连 IPv6）
8. `🇸🇬 CDN-复活备用`（VLESS-WS-TLS，独立 `CDN_UUID`，端口 `2053`，`udp: false`，已开启）

---

## 7. Clash Verge Rev 的配置需求与分流原则（方案 A + v2.11.1 整合订阅）

### 7.1 策略组与更新架构
- **`【用户明确要求】`** + **`【当前代码实际行为】`**
  - **推荐模式（VPS 升级至 `v2.11.1` 后）**：VPS 返回的 Clash 订阅直接整合 `dns`、`proxies`、`proxy-groups`、`sniffer`、`rule-providers`（内联 `rules/personal.list`）与完整 `rules`（含 VPS IPv4/IPv6 防 SSH 断连直连）；客户端点一次订阅卡片「更新」即全部同步；**使用整合订阅时应关闭本机 Clash 的「DNS 覆写」开关**，避免本地旧 DNS 覆盖订阅自带 DNS。
  - **向后兼容（旧版 VPS 或第三方机场订阅）**：[`clash-verge/Script.js`](../clash-verge/Script.js) 开头自动检测若订阅已整合（`rule-providers.personal.type === 'inline'` 且规则包含 `RULE-SET,personal,🚀 节点选择`）则直接放行不重写；否则按同等方案 A 逻辑注入规则，多地区订阅自动展开地区组与 `🤖 AI 专用`。
  - **策略组**：自建单机仅 1 个 `🚀 节点选择`（全部节点 + `⚡ 自动测速` + `DIRECT`）+ 1 个 `⚡ 自动测速`（`https://www.gstatic.com/generate_204`，**`interval: 600`，`lazy: true`**，排除 `CDN|复活|家宽极速`）。

### 7.2 分流规则优先级（[`clash-verge/policy.json`](../clash-verge/policy.json) 与 [`clash-verge/Script.js`](../clash-verge/Script.js)）
1. `vpsDirectRules`（纯 IPv4/IPv6 VPS 服务器地址直连，防 SSH 断连且不误伤域名订阅）；
2. `DOMAIN,znbcode.com,DIRECT`（DeepSeek Harness 模型接口直连）；
3. `DOMAIN-SUFFIX,push.apple.com,DIRECT`（苹果推送直连）；
4. `github.com` / `githubusercontent.com` / `githubassets.com` / `jsdelivr.net` → `🚀 节点选择`；
5. `RULE-SET,private,DIRECT` + `RULE-SET,lancidr,DIRECT,no-resolve`；
6. `RULE-SET,reject,REJECT`（广告/追踪拦截）；
7. `bulkDownloadDirectRules`（Apple/Windows 系统更新、App Store、Steam 游戏本体下载 CDN 直连）；
8. `AND,((NETWORK,UDP),(DST-PORT,443),(RULE-SET,youtube)),REJECT`（拦截 YouTube QUIC 防卡顿）；
9. **`RULE-SET,personal,🚀 节点选择`**（共享 35 条个人域名，整合订阅中由 VPS 直接内联）；
10. 11 个 `blackmatrix7` Clash 应用规则集（OpenAI/Claude/Anthropic/Gemini/Twitter/Telegram/Instagram/Whatsapp/YouTube/Netflix/Google）+ `Loyalsoldier` `gfw.txt` → `🚀 节点选择`（多地区下 AI 集走 `🤖 AI 专用`）；
11. `RULE-SET,direct,DIRECT` + `RULE-SET,cncidr,DIRECT,no-resolve` + `GEOIP,CN,DIRECT,no-resolve`；
12. **`MATCH,DIRECT`**（方案 A：未命中规则一律默认直连）。

### 7.3 DNS、Merge 与 TUN 参数
- **`【当前代码实际行为】`**：
  - `dns`（`dns_config.yaml` / `policy.json`）：`listen: 127.0.0.1:1053`、`fake-ip`、`ipv6: true`、`respect-rules: true`、`direct-nameserver-follow-policy: true`；`znbcode.com: [system]`、`geosite:cn,private` 走阿里/腾讯 DoH、其余走 Cloudflare/Google DoH；
  - `Merge.yaml`：`tcp-concurrent: true`、`unified-delay: true`、`find-process-mode: strict`、`store-selected: true`、`store-fake-ip: true`；
  - `config.tun.example.yaml`：Service Mode + TUN（`stack: mixed`、`strict-route: false`、`allow-lan: false`）。

---

## 8. Shadowrocket（小火箭）的配置需求与分流原则

- **`【用户明确要求】`** + **`【当前代码实际行为】`**（[`shadowrocket/MyRule.conf`](../shadowrocket/MyRule.conf)）：
  - **零 `[Proxy Group]`**，所有代理规则统一走 `PROXY`（首页手选单节点）；
  - `[General]`：`bypass-system = true`、`skip-proxy` 与 `always-real-ip` 含 `captive.apple.com, push.apple.com, *.push.apple.com`、国内 DoH + `fallback-dns-server = system`、`ipv6 = true`、`prefer-ipv6 = false`；
  - `[Rule]` 顺序：`push.apple.com` 直连 → GitHub/jsDelivr 代理 → `Lan.list` 直连 → **共享个人清单 `RULE-SET,https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/rules/personal.list,PROXY`** → `blackmatrix7` Shadowrocket 版各应用规则集 → `Loyalsoldier` `gfw.txt` → **`FINAL,DIRECT`**；
  - 客户端设置：全局路由 = `配置`、开启「通过代理更新」、延迟测试 `CONNECT`、开启 `UDP 转发`、关闭 `按需求连接`。

---

## 9. 手机和电脑在统一方案 A 后仍保留的平台差异

- **`【用户明确要求】`** + **`【当前代码实际行为】`** 两端已统一核心分流方向（**均默认直连 + 共用 `rules/personal.list`**），仅保留因客户端原生机制不同的必要技术差异：

| 维度 | 电脑端（Clash Verge Rev） | 手机端（Shadowrocket） | 保留原因 |
| :--- | :--- | :--- | :--- |
| **策略组形态** | 自建单机 1 主组 `🚀 节点选择` + 后台低频 `⚡ 自动测速`（多地区自动展开） | 0 策略组，全部走首页单节点 `PROXY` | 贴合两款客户端原生交互习惯 |
| **大文件/广告/QUIC 规则** | 额外带 `reject` 广告拦截、Apple/Win/Steam 下载 CDN 直连、YouTube UDP 443 拦截、`znbcode.com` 本地模型直连 | 仅精简白名单 + 共享清单 + `gfw.txt` + `FINAL,DIRECT` | iOS 扩展内存受限且 App Store/国内应用已靠 `FINAL,DIRECT` 天然直连 |
| **更新入口** | VPS 整合订阅（点订阅卡片「更新」同步节点+个人清单+策略+DNS） | 节点刷订阅（含 `REMARKS=` 自动命名），规则点远程配置「更新」 | 两款客户端协议/配置架构不同 |

---

## 10. 用户对网速、延迟、稳定性、安全性、隐私性的要求

- **网速与延迟（`【用户明确要求】`）**：家里千兆宽带追求高吞吐（`Hy2-家宽极速 80/300M`），校园网与 5G 追求不丢包不卡顿（`Reality-日常稳定` / `Hy2-自适应`）。
- **稳定性（`【用户明确要求】`）**：拒绝莫名其妙全断 15～30 分钟却无从查起；反感 `sb` 常规维护踢断 FinalShell SSH；重视长期防封号与防超额扣费；要求异常时带机器标识 Telegram 告警、正常零打扰。
- **安全性与隐私性（`【用户明确要求】`）**：公开仓库零泄密；主力走真 TLS 证书严验签 + HTTPS 订阅 + 目录 `0700`/文件 `0600` + `vps-sub` 沙盒 + 双层私网与 BT 拦截 + `fail2ban` + 本机 DNS 仅监听 `127.0.0.1`；国内银行/炒股/微信/校园内网 100% 直连。

---

## 11. 曾经出现过的故障、错误及最终处理结果

以下均为 **`【历史测试验证结果】`**：

| # | 故障现象 | 根因 | 最终处理 |
| :--- | :--- | :--- | :--- |
| 1 | Win Clash TUN 异常卡顿 | 原 `config.yaml` 含无效 `tun.stack: mips` | 修正为 `mixed` + Service Mode + DNS 覆写 |
| 2 | 删除旧订阅后本机 `Script.js` 被清空（2026-12-06/07 再次复发仅剩 4 条规则） | Clash Verge Rev 删除旧订阅会连带重置绑定脚本 | 已记录此坑；通过 `v2.11.0/v2.11.1` 整合订阅从根源减少对本地脚本的依赖，并同步本机 `Script.js` |
| 3 | 小火箭最初规则无效 & 更新配置报 TLS/网络错误 | 原配失效 `AppleNews.list`；`配置`模式下 GitHub/jsDelivr 落入直连 | 定制 `MyRule.conf` 托管 GitHub + 置顶 GitHub/jsDelivr 走代理 + 开「通过代理更新」 |
| 4 | FinalShell 执行 `sb` 调优/升级踢断 SSH | SSH 走了代理 + 未变配置也重启 `sing-box` | `Script.js`/订阅仅直连 VPS 纯 IP + 配置 SHA-256 不变跳过重载 + `SIGHUP` 热重载 |
| 5 | `sing-box` 1.13/1.14 报错 & 自更新拉到旧脚本 | 缺 `default_domain_resolver`；GitHub Raw CDN 缓存 | 补齐字段 + 原子 `sing-box check`；`sb → 8` 读 `commits/main.atom` 穿透缓存 |
| 6 | AnyTLS EOF/timeout & Clash 刷新 `fail to fetch`（多层并发故障） | ① `sub_server.py` 主线程 TLS 握手被扫描器卡死；② 主力双栈域名诱导走不稳定 IPv6；③ `Script.js` 误直连域名；④ 旧免费后缀被 TCP SNI 阻断 | ① 子线程 TLS + 8s 超时 + 双栈；② 主力 4 节点锁 IPv4 + 严验签、删主力 `AAAA`、AnyTLS 关 `tfo` & `min-idle-session: 0`；③ 仅直连纯 IP；④ 换干净域名重签 ECC-256 真证书 |
| 7 | `vps.sh` 报 `tmpdir: unbound variable`、`iptables` 重复规则等 | `set -u` 下函数 `trap ... RETURN` 缺陷、查重漏注释等 | `v2.9.0` 全部修复并单元测试验证 |
| 8 | Telegram `@userinfobot` 改名拿不到 Chat ID / `getUpdates` 404 | 第三方 Bot 改名为 `UnisGuardBot` + URL 拼写错误 | 改用官方 `api.telegram.org/bot<TOKEN>/getUpdates` 拿到 Chat ID 并推送验证通过 |
| 9 | Clash 卡片显示 `remote file` / 小火箭未自动改名 `🇸🇬 Oracle` | 双参数 `Content-Disposition` 触发降级；小火箭需 `REMARKS=` | `v2.10.1` 改单一 RFC 5987 + `Profile-Title` + 首行 `REMARKS=`（注：刷新已有卡片不改旧名） |
| 10 | iPhone Meta Muse AI 打开报“网络代理不对” | 域名未收录落入 `FINAL,DIRECT` | `v2.8.1` 加入 `meta.ai`/`muse.ai`/`ai.meta.com` 后对话正常 |
| 11 | 开启 Clash 后 DeepSeek Harness 模型调用报 `ECONNRESET`（2026-12-13） | `znbcode.com` 虽走直连但 Clash DoH 解析失败 | `2cf285c` 为 `znbcode.com` 加精确直连 + `system` DNS 例外，用户实测对话恢复 |
| 12 | iPhone 后台/锁屏收不到 Meta Muse AI 推送通知（2026-12-13） | 对照测试微信正常、全局代理与关小火箭均收不到 → **已 100% 排除代理原因** | 已完成 `push.apple.com` 规则优化；卸载重装 Muse 结果待用户反馈 |
| 13 | 偶发校园网 + 手机 5G 同时断网 15～30 分钟后自愈 | **根因尚未抓到现场日志（`未知`）**，可能涉及单 IP 临时阻断/QoS、OCI 波动或服务端 DNS | `v2.11.1/v2.11.2` 已加入双 DoH 拆分、降测速频率、关 Reality TFO、自愈解耦与 `sb --diag`（默认回溯 24h 日志），待下次复现用「测 CDN + 记时间 + 跑 `sb --diag`」定性 |
| 14 | 切到方案 A (`MATCH,DIRECT`) 后 Clash 无法更新订阅（报 `tls handshake eof`）且未收录海外直连站超时（2026-12-13） | `respect-rules: true` + `MATCH,DIRECT` 导致 `1.1.1.1`/`8.8.8.8` DoH 走国内直连超时，且未开 DNS 覆写的旧订阅缺 `direct-nameserver` | `v2.11.2` 在 `Script.js`、`policy.json` 增加 `1.1.1.1/32` 与 `8.8.8.8/32` 走代理，并补齐 `direct-nameserver`（国内 DoH）与 `direct-nameserver-follow-policy: true` |

---

## 12. 曾经尝试过但效果不好的方案

1. 手动本地测速选优脚本（`v2.3`）→ 繁琐已删除；
2. 用 VPS 出口带宽（~1208M）硬算客户端 Hy2 Brutal（`v2.4`）→ 导致校园网/5G 丢包，已改为同端口双模式；
3. 单机多套娃策略组（`v2.5~v2.9`）→ 实测鸡肋，已在 `v2.10.0` 移除；
4. `cdn.jsdelivr.net` 拉取规则集 → 国内抽风，已改为经代理拉 GitHub 官方源；
5. 主力节点挂双栈域名 + `Script.js` 直连域名 + 旧免费后缀域名 → 引发 IPv6 EOF 与 SNI 阻断，已修复；
6. `v2.11.0` 无磁盘缓存 3s 超时实时拉取策略（`c6172e9`）→ 冷启动或网络抖动易报 `503`，已在 `v2.11.1` 升级为磁盘缓存 + 预热 + 并发等待容错。

---

## 13. 当前已经验证有效的功能和配置

以下均来自 **`【历史测试验证结果】`**：
1. 新加坡 Oracle 4 核 24G VPS 的 4 协议 + IPv6 专线 + 真 TLS 证书 + HTTPS 订阅 + `vnstat` 进度条与手动校准；用户确认已开启 CDN 复活甲；
2. Telegram 带机器标识推送已实测送达；
3. 家里电脑与手机千兆实测速率及 `80/300M` 家宽 Brutal 甜点值设定；
4. 开启 Clash 后 DeepSeek Harness 调用 `znbcode.com` 已实测正常；
5. 小火箭在开代理锁屏时，微信及其他常见 App 推送与国内直连正常；
6. `v2.11.1` 全套脚本语法、内嵌 Python 编译与单元测试（含磁盘缓存降级、HEAD 复用、脱敏诊断过滤）、Mihomo 配置校验与全仓脱敏扫描 `secret_hits=0`。

---

## 14. 尚未解决的问题和已知不足

1. **偶发校园网 + 移动数据同时断网 15～30 分钟（根因 `未知`）**：
   - **`【AI 自己的推测与建议】`** 下次再发生时先勿重启 VPS：① 立刻切 `🇸🇬 CDN-复活备用` 测能否打开网页（区分“直连 IP 临时阻断”还是“VPS/服务本身异常”）；② 在 FinalShell 运行 `sb --diag`（或 `sb → 13 → 2`）导出脱敏诊断报告交给 AI 精准定性。
2. **iPhone Meta Muse AI 锁屏推送未闭环**：已排除代理原因，待用户反馈卸载重装 Muse 后的结果。
3. **跨设备与 VPS 实机升级验收待完成**（见第 19 节）。
4. **隐私备忘（`【AI 自己的推测与建议】`）**：`clash-verge/Script.js`、`dns_config.yaml`、`policy.json` 中包含第三方模型接口域名 `znbcode.com`（已在公开仓库中）；若未来不再使用该中转站或介意公开该域名，可随时清理。
5. **无法全自动测真实下载带宽选优**：受客户端 `url-test` 仅测 HTTP 204 延迟的机制限制，仍以清晰的国旗 + 场景节点名由用户直观手选。

---

## 15. 用户明确要求绝对不能改变的内容（项目红线）

以下全部为 **`【用户明确要求】`**：
1. **公开仓库绝对零泄密**（严禁提交真实 IP、真实主力/CDN 域名、Token、UUID、密码、私钥、SSH 端口、完整订阅 URL、本地 `profiles.yaml` / `verge.yaml`）。
2. **严禁擅自删除或篡改用户客户端现有订阅 URL 与节点**；改本机客户端前必先 `.bak` 备份。
3. **电脑与手机统一「未命中默认直连」+ 共享 `rules/personal.list`**（保障银行、炒股、微信、校园内网 100% 直连，绝不能破坏）。
4. **严禁恢复多层套娃策略组**：Clash 单机仅留 `🚀 节点选择`（+ 低频 `⚡ 自动测速`），小火箭维持零 `[Proxy Group]`。
5. **保留国旗 Emoji 节点命名与「国旗 + 运营商」订阅命名**。
6. **保留 Hy2 同端口双模式**（`Hy2-家宽极速 80/300M` + `Hy2-自适应 BBR`）。
7. **VPS 快捷命令保持 `sb`**，保留流量进度条与 `expire` 重置日，尊重手动关闭 `vps-sub` 的状态，告警必带机器标识且正常零打扰。
8. **先确认再动手**，绝不擅自加回已否决功能（一键备份迁移、SOCKS5 链式、重型常驻监控、Nginx 反代等）。
9. **每次更新项目必须同步更新本文档顶部「总需求一览表」与「版本迭代与更新记录表」**。

---

## 16. 软件版本、系统版本及兼容性注意事项

| 组件 | 已核实版本 | 来源 |
| :--- | :--- | :--- |
| VPS 系统与内核 | `Ubuntu 24.04.5 LTS` / `7.0.0-1017-oracle aarch64` | `【历史测试验证结果】` |
| VPS `sing-box` | 历史见 `1.10.7` / `1.12.0` / `1.14.0`（当前实机确切小版本 **`未知`**） | `【历史测试验证结果】` |
| VPS 脚本 `vps/vps.sh` | 仓库最新 **`v2.11.3`** | `【当前代码实际行为】` |
| 家用 Windows & Clash | `Windows 11 专业版 10.0.26300` x64 / **Clash Verge Rev `2.5.10`** / **`Mihomo Meta v1.19.33` (`go1.26.10`, `with_gvisor`)** | `【历史测试验证结果】` |
| 学校 Windows / MacBook / iPhone 版本 | **`未知`** | — |

**关键兼容性注意（`【当前代码实际行为】`）**：
1. `sing-box` 1.12–1.14：`dns.rules` 使用显式 `"action": "route"`；必须保留 `route.default_domain_resolver`；WARP 使用 `endpoints`；更新内核前必先 `new_bin check -c config.json`。
2. `vps-sub.service` 沙盒：`ProtectSystem=strict` + `ReadOnlyPaths=/etc/vps-proxy` + `CacheDirectory=vps-sub` + `CacheDirectoryMode=0700`（用于持久化策略缓存 `/var/cache/vps-sub/policy_cache.json`）+ `RestrictAddressFamilies` 必须保留 `AF_NETLINK`（否则 `ip route` 拿不到网卡）。
3. 甲骨文云防火墙：`iptables` 放行插在 `REJECT`/`DROP` 之前并在 `ExecStartPre`（`--apply-hop`）自动重挂防重启丢失；云控制台安全列表需独立放行对应端口（如 CDN `TCP 2053`）。
4. 整合订阅协同：维护者如修改 `clash-verge/Script.js` 里的规则/DNS 或 `clash-verge/dns_config.yaml`，必须同步更新并提交 `clash-verge/policy.json`（仅增删 `rules/personal.list` 时无需重建 `policy.json`）。
5. 跨平台换行：`.gitattributes` 已强制 `vps/vps.sh` 与 `clash-verge/policy.json` 使用 LF；本机 Shell 为 Windows PowerShell 5.1（无 `&&`）。

---

## 17. 每个文件的职责及相互关系（`【当前代码实际行为】`）

| 文件 | 核心职责 | 与其他文件的关系 |
| :--- | :--- | :--- |
| [`vps/vps.sh`](../vps/vps.sh) | VPS 全栈管理脚本（`v2.11.3`，快捷命令 `sb`），含 4 协议+IPv6+CDN、`sub_server.py` 整合订阅与磁盘缓存、证书、流量、自愈巡检与 `sb --diag` 脱敏诊断（支持 24h/精准故障时间点）。 | 生成下发给 Clash（合并 `policy.json` + `personal.list`）和小火箭（含 `REMARKS=`）的订阅；节点命名与 `Script.js` 正则保持一致。 |
| [`rules/personal.list`](../rules/personal.list) | **电脑与手机共用的个人代理域名清单**（35 条，每行 `DOMAIN`/`DOMAIN-SUFFIX`，不写策略名与隐私）。 | 同时被 VPS `sub_server.py`（内联进 Clash 订阅）、`clash-verge/Script.js` 与 `shadowrocket/MyRule.conf` 引用；新增网站改这一个文件即全端生效。 |
| [`clash-verge/policy.json`](../clash-verge/policy.json) | 供 VPS 整合订阅读取的声明式 Clash 策略快照（`dns`、`rules`、`rule-providers`、`sniffer`）。 | 由 `clash-verge/build-policy.cjs` 根据 `Script.js` + `dns_config.yaml` 生成；修改 `Script.js` 规则或 `dns_config.yaml` 时须同步更新。 |
| [`clash-verge/build-policy.cjs`](../clash-verge/build-policy.cjs) | 用虚构单机配置从 `Script.js` + `dns_config.yaml` 生成 `policy.json` 的构建脚本（需 Node + `js-yaml`）。 | 仅维护者更新策略结构时使用，不读取任何私密信息。 |
| [`clash-verge/Script.js`](../clash-verge/Script.js) | Clash Verge Rev 兼容扩展脚本：识别已整合订阅则跳过重写；对旧版订阅或第三方机场按方案 A 注入规则与低频自动测速。 | 与 `vps.sh` 节点命名及 `policy.json` 保持同步。 |
| [`clash-verge/dns_config.yaml`](../clash-verge/dns_config.yaml) | Clash DNS 模板（`127.0.0.1:1053` + `znbcode.com: [system]`）。 | 用于生成 `policy.json` 或旧版客户端本地 DNS 覆写（整合订阅上线后客户端应关本地 DNS 覆写）。 |
| [`clash-verge/Merge.yaml`](../clash-verge/Merge.yaml) | Clash 全局 Merge 模板（`tcp-concurrent` / `unified-delay` / `strict` / `store-*`）。 | 与 Clash 客户端协同生效。 |
| [`clash-verge/config.tun.example.yaml`](../clash-verge/config.tun.example.yaml) | Win/Mac TUN (`mixed`) 基础参数参考。 | 纯参考样板。 |
| [`shadowrocket/MyRule.conf`](../shadowrocket/MyRule.conf) | iPhone 小火箭远程配置（零分组 + 共享 `personal.list` + 应用集 + `gfw.txt` + APNs 置顶直连 + `FINAL,DIRECT`）。 | 由小火箭通过 GitHub Raw 远程订阅更新。 |
| [`README.md`](../README.md) | 仓库主页说明、一键安装/升级与多端同步指引。 | 置顶链接本文档。 |
| [`docs/PROJECT_REQUIREMENTS.md`](PROJECT_REQUIREMENTS.md) | **本文档**：总需求表 + 版本更新日志 + 完整交接书。 | 每次代码更新必同步。 |
| [`docs/AGENT_HANDOFF.md`](AGENT_HANDOFF.md) | 简明跨设备快速接力卡。 | 指向本文档作为权威总表。 |
| [`.gitattributes`](../.gitattributes) / [`.gitignore`](../.gitignore) | 强制 LF 换行 + 屏蔽本地备份/订阅/密钥防误提交。 | 工程与安全护栏。 |

---

## 18. 后续 AI 修改项目必须遵守的开发规范

1. **简体中文 + 极简直观**：面向用户统一用自然简短的简体中文与清晰表格沟通，不写大段无意义说教。
2. **先确认再动手**：任何架构改动、默认策略变更、操作服务器或推送 GitHub，先列简短清单获确认后执行。
3. **每次更新必记账（硬性新规）**：每次功能修改或 Bug 修复推送前，**必须同步更新本文件顶部的「⭐ 总需求一览表」与「📋 版本迭代与每次更新记录表」**，并同步对齐 `vps.sh` 版本号与 `README.md`。
4. **同步维护 `policy.json`**：只增减 `rules/personal.list` 无需重建；只要改了 `Script.js` 分流/DNS 或 `dns_config.yaml`，必须同步更新 `clash-verge/policy.json` 并确认通过 `verge-mihomo -t` 校验。
5. **每次 `git push` 前必做 3 项验证**：
   - `bash -n vps/vps.sh` + 内嵌 Python `py_compile` 及核心逻辑单测（保证 LF 换行与 `set -u` 安全）；
   - `shadowrocket/MyRule.conf` 无全角逗号且保留 `FINAL,DIRECT`；
   - 全仓敏感信息扫描 **`secret_hits = 0`**。
6. **客户端安全操守**：改本地 Clash 前先 `.bak` 备份、绝不篡改订阅 URL、尽量不造成长时间断网。

---

## 19. 当前 GitHub 仓库与实际部署环境之间已知的差异

| 部署位置 | 仓库最新状态（`v2.11.3`） | 实机当前状态（2026-12-13） | 后续动作 |
| :--- | :--- | :--- | :--- |
| **家用 Windows 电脑（本机）** | `v2.11.2/v2.11.3` 整合订阅 + 兼容 `Script.js`（已含 `1.1.1.1/8.8.8.8` 代理与 `direct-nameserver`） | **已实测通过并生效**（`17:32` 已拉取整合订阅，本机该订阅 DNS 覆写已关闭） | 无需操作，后续只需点刷新 |
| **新加坡 Oracle VPS** | `vps/vps.sh` **`v2.11.3`**（修复 `sb --diag` 并支持按故障时间点检索、订阅锁/冷却、`vnstat` 防误报 0、重启尊重关闭状态、旧 Hy2 兼容） | 已升级至 **`v2.11.2`** 并实测整合订阅可用；**待升级 `v2.11.3`** | FinalShell 执行 `sb → 8` 无损升级即可 |
| **iPhone Shadowrocket** | `MyRule.conf` 已接入共享 `rules/personal.list` + APNs 置顶直连 | 之前已更新到 `110b07b`，**尚未刷新接入 `personal.list` 的新版** | 小火箭「配置」里点一次「更新」即可；另待对照测试 Telegram 视频与重装 Muse 后通知状态 |
| **学校 Windows & MacBook** | `v2.11.3` 整合订阅（无需本地脚本） | 仍为旧版未同步 | 清空旧「全局扩展脚本」→ 关该订阅 DNS 覆写 → 刷新 `🇸🇬 Oracle` → 在「规则」搜 `znbcode` 验证 |

---

## 20. 对下一位接手 AI 的补充建议（`【AI 自己的推测与建议】`）

1. **排障优先拿证据再改参数**：针对校园网 + 5G 同时断网 15～30 分钟的问题，`v2.11.1` 已配好 `sb --diag` 脱敏报告与无打扰稳定性基线；下次再发生时优先引导用户「先切 `🇸🇬 CDN-复活备用` 测连通 + 跑 `sb --diag` 发报告」，拿到确凿证据后再决定是否需要买备用美西 VPS 或进一步调参数。
2. **严控复杂度**：用户是一人四设备日常自用，任何新想法先问自己“这会不会让日常操作多一步、代码是不是杀鸡用牛刀”，能 10 行解决绝不写 500 行。
3. **多机扩展已就绪**：若用户后续入手第二台廉价美西/日本 VPS，直接跑 `README.md` 一键命令即自动按地区和运营商命名并接入同一个 Telegram 机器人，且 Clash 端 `Script.js` 会自动按多地区展开分组。
