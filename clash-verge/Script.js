// Clash Verge Rev 全局扩展分流脚本（自建单机极简 1 主分组一处切换全局生效 + 识别国旗 Emoji + 保留全部国内直连与大文件防偷跑规则）
function main(config, profileName) {
  // 已整合策略的订阅保留服务端规则，其他订阅仍用原逻辑。
  if (config['rule-providers'] && config['rule-providers'].personal &&
      config['rule-providers'].personal.type === 'inline' && config.rules &&
      config.rules.includes('RULE-SET,personal,🚀 节点选择')) return config;
  if (!config.proxies || config.proxies.length === 0) return config;

  // 1. 过滤机场订阅中的非节点提示信息，并为 TLS 协议节点统一注入 Chrome 浏览器指纹（兼容 Mihomo v1.19+）
  const infoRegex = /到期|剩余|流量|永久|重要提示|官网|\[国内\]/i;
  const validProxies = config.proxies.filter((p) => p && p.name && !infoRegex.test(p.name));
  for (const p of validProxies) {
    if (["vless", "vmess", "trojan", "anytls"].includes(p.type) && !p["client-fingerprint"]) {
      p["client-fingerprint"] = "chrome";
    }
  }
  const allProxies = validProxies.map((p) => p.name);
  if (allProxies.length === 0) return config;

  // 自动测速池排除「家宽极速」(Brutal 仅在家手动点选) 与「CDN/复活」(应急兜底)，防止出门误选
  const excludeFromAutoRegex = /CDN|复活|家宽极速/i;
  const autoPoolRaw = allProxies.filter((n) => !excludeFromAutoRegex.test(n));
  const autoPool = autoPoolRaw.length > 0 ? autoPoolRaw : allProxies;

  // 识别单地区纯自建节点订阅（兼容国旗 Emoji 如「🇸🇬 Reality-日常稳定」与旧「SG-Reality」前缀）vs 多地区/机场订阅
  const regionDefs = [
    { name: "🇭🇰 香港节点", regex: /🇭🇰|香港|\bHK\b|Hong Kong/i },
    { name: "🇸🇬 新加坡节点", regex: /🇸🇬|新加坡|狮城|\bSG\b|Singapore/i },
    { name: "🇯🇵 日本节点", regex: /🇯🇵|日本|\bJP\b|Japan/i },
    { name: "🇺🇸 美国节点", regex: /🇺🇸|美国|\bUS\b|United States/i },
    { name: "🇹🇼 台湾节点", regex: /🇹🇼|台湾|\bTW\b|Taiwan/i },
  ];
  const matchedRegionCount = regionDefs.filter((r) => allProxies.some((n) => r.regex.test(n))).length;
  const isMultiRegion = matchedRegionCount >= 2;
  const selfHostedRegex = /^(?:[\u{1F1E6}-\u{1F1FF}]{2}\s+|🌐\s+|[A-Z]{2}-)(?:Reality|Hy2|TUIC|AnyTLS|CDN)/iu;
  const isSingleSelfHosted =
    !isMultiRegion &&
    allProxies.every(
      (name) => name.includes("甲骨文") || name.includes("instance-") || selfHostedRegex.test(name)
    );

  const healthUrl = "https://www.gstatic.com/generate_204";

  // 2. 构建策略组：自建单机极致精简（告别套娃，1 个「🚀 节点选择」手选即全局生效）；多国/机场自动展开地区组
  let proxyGroups;
  let aiTarget = "🚀 节点选择";
  if (isSingleSelfHosted) {
    proxyGroups = [
      {
        name: "🚀 节点选择",
        type: "select",
        proxies: [...allProxies, "⚡ 自动测速", "DIRECT"],
      },
      {
        name: "⚡ 自动测速",
        type: "url-test",
        url: healthUrl,
        interval: 600,
        tolerance: 30,
        lazy: true,
        proxies: autoPool,
      },
    ];
  } else {
    const activeRegions = regionDefs
      .map((r) => ({ name: r.name, proxies: autoPool.filter((n) => r.regex.test(n)) }))
      .filter((r) => r.proxies.length > 0);
    const activeRegionNames = activeRegions.map((r) => r.name);
    const aiRegionNames = activeRegionNames.filter((n) => !n.includes("香港"));
    const aiNodes = autoPool.filter((n) => !/🇭🇰|香港|\bHK\b|Hong Kong/i.test(n));
    const effectiveAiNodes = aiNodes.length > 0 ? aiNodes : autoPool;
    aiTarget = "🤖 AI 专用";

    proxyGroups = [
      {
        name: "🚀 节点选择",
        type: "select",
        proxies: ["⚡ 自动测速", ...activeRegionNames, ...allProxies, "DIRECT"],
      },
      {
        name: "🤖 AI 专用",
        type: "select",
        proxies: [...aiRegionNames, ...effectiveAiNodes],
      },
      {
        name: "⚡ 自动测速",
        type: "url-test",
        url: healthUrl,
        interval: 600,
        tolerance: 30,
        lazy: true,
        proxies: autoPool,
      },
      ...activeRegions.map((r) => ({
        name: r.name,
        type: "url-test",
        url: healthUrl,
        interval: 300,
        proxies: r.proxies,
      })),
    ];
  }

  config["proxy-groups"] = proxyGroups;

  // 3. 挂载外部规则集（经代理从 GitHub 官方源稳定拉取，摆脱国内 CDN 波动，每 24 小时自动更新）
  const ruleProviderCommon = {
    type: "http",
    behavior: "domain",
    interval: 86400,
    proxy: "🚀 节点选择",
  };
  config["rule-providers"] = {
    reject: {
      ...ruleProviderCommon,
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/reject.txt",
      path: "./ruleset/reject.yaml",
    },
    direct: {
      ...ruleProviderCommon,
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/direct.txt",
      path: "./ruleset/direct.yaml",
    },
    private: {
      ...ruleProviderCommon,
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/private.txt",
      path: "./ruleset/private.yaml",
    },
    cncidr: {
      ...ruleProviderCommon,
      behavior: "ipcidr",
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/cncidr.txt",
      path: "./ruleset/cncidr.yaml",
    },
    lancidr: {
      ...ruleProviderCommon,
      behavior: "ipcidr",
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/lancidr.txt",
      path: "./ruleset/lancidr.yaml",
    },
    youtube: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo/geosite/classical/youtube.yaml",
      path: "./ruleset/youtube.yaml",
    },
  };

  // 与小火箭共用个人清单。第三方应用库使用各自客户端支持的格式。
  const raw = "https://raw.githubusercontent.com/";
  const appRules = [];
  function addList(name, source, target) {
    config["rule-providers"][name] = {
      ...ruleProviderCommon, behavior: "classical", format: "text",
      url: raw + source, path: `./ruleset/suite-${name}.list`,
    };
    appRules.push(`RULE-SET,${name},${target}`);
  }
  const selected = "🚀 节点选择";
  addList("personal", "ELENAOO/proxy-suite/main/rules/personal.list", selected);
  const aiApps = ["OpenAI", "Claude", "Anthropic", "Gemini"];
  for (const app of [...aiApps, "Twitter", "Telegram", "Instagram", "Whatsapp", "YouTube", "Netflix", "Google"]) {
    addList(`app-${app}`, `blackmatrix7/ios_rule_script/master/rule/Clash/${app}/${app}.list`,
      aiApps.includes(app) ? aiTarget : selected);
  }
  addList("gfw", "Loyalsoldier/surge-rules/release/ruleset/gfw.txt", selected);

  // 4. 定义分流优先级（仅对合法纯 IPv4/IPv6 VPS 服务器直连防 SSH 套娃断连，国内网站/银行/微信/大文件更新全部 DIRECT 直连）
  const vpsDirectRules = [];
  const seenIps = new Set();
  const ipv4Re = /^(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)$/;
  const ipv6Re = /^[0-9a-fA-F:]+$/;
  for (const p of validProxies) {
    const h = p && p.server ? String(p.server).trim().replace(/^\[|\]$/g, "") : "";
    if (!h || seenIps.has(h)) continue;
    if (ipv4Re.test(h)) {
      seenIps.add(h);
      vpsDirectRules.push(`IP-CIDR,${h}/32,DIRECT,no-resolve`);
    } else if (ipv6Re.test(h) && (h.match(/:/g) || []).length >= 2) {
      seenIps.add(h);
      vpsDirectRules.push(`IP-CIDR6,${h}/128,DIRECT,no-resolve`);
    }
    if (seenIps.size >= 20) break;
  }

  // 大文件下载防偷跑直连（Apple 系统更新/App Store、Windows Update、Steam 游戏本体下载 CDN 均直连满速，Steam 商店社区仍走代理）
  const bulkDownloadDirectRules = [
    "DOMAIN-SUFFIX,updates.cdn-apple.com,DIRECT",
    "DOMAIN-SUFFIX,updates-http.cdn-apple.com,DIRECT",
    "DOMAIN-SUFFIX,appldnld.apple.com,DIRECT",
    "DOMAIN-SUFFIX,swcdn.apple.com,DIRECT",
    "DOMAIN-SUFFIX,swdist.apple.com,DIRECT",
    "DOMAIN-SUFFIX,mzstatic.com,DIRECT",
    "DOMAIN-SUFFIX,aaplimg.com,DIRECT",
    "DOMAIN-SUFFIX,windowsupdate.com,DIRECT",
    "DOMAIN-SUFFIX,update.microsoft.com,DIRECT",
    "DOMAIN-SUFFIX,download.microsoft.com,DIRECT",
    "DOMAIN-SUFFIX,delivery.mp.microsoft.com,DIRECT",
    "DOMAIN-SUFFIX,tlu.dl.delivery.mp.microsoft.com,DIRECT",
    "DOMAIN-SUFFIX,steamcontent.com,DIRECT",
    "DOMAIN-SUFFIX,steamserver.net,DIRECT",
    "DOMAIN-SUFFIX,dl.steam.clngaa.com,DIRECT",
    "DOMAIN-SUFFIX,st.dl.bscstorage.net,DIRECT",
    "DOMAIN-SUFFIX,st.dl.eccdnx.com,DIRECT",
    "DOMAIN-SUFFIX,st.dl.pinyuncloud.com,DIRECT",
    "DOMAIN-SUFFIX,xz.pphimalayanrt.com,DIRECT",
  ];

  // 部分订阅未启用客户端 DNS 覆写，需在订阅自带的 DNS 中也补齐直连 DNS 与模型域名例外（防止 MATCH,DIRECT 下回退到被墙的 1.1.1.1/8.8.8.8）。
  const modelHost = "znbcode.com";
  if (config.dns && config.dns.enable) {
    const dns = config.dns;
    dns["nameserver-policy"] = { ...dns["nameserver-policy"], [modelHost]: ["system"] };
    if (!Array.isArray(dns["direct-nameserver"]) || dns["direct-nameserver"].length === 0) {
      dns["direct-nameserver"] = ["https://223.5.5.5/dns-query", "https://doh.pub/dns-query"];
    }
    dns["direct-nameserver-follow-policy"] = true;
  }
  config["rules"] = [
    `DOMAIN,${modelHost},DIRECT`,
    ...vpsDirectRules,
    "DOMAIN-SUFFIX,push.apple.com,DIRECT",
    `IP-CIDR,1.1.1.1/32,${selected},no-resolve`,
    `IP-CIDR,8.8.8.8/32,${selected},no-resolve`,
    ...["github.com", "githubusercontent.com", "githubassets.com", "jsdelivr.net"]
      .map(host => `DOMAIN-SUFFIX,${host},${selected}`),
    "RULE-SET,private,DIRECT",
    "RULE-SET,lancidr,DIRECT,no-resolve",
    "RULE-SET,reject,REJECT",
    ...bulkDownloadDirectRules,
    "AND,((NETWORK,UDP),(DST-PORT,443),(RULE-SET,youtube)),REJECT",
    ...appRules,
    "RULE-SET,direct,DIRECT",
    "RULE-SET,cncidr,DIRECT,no-resolve",
    "GEOIP,CN,DIRECT,no-resolve",
    "MATCH,DIRECT",
  ];

  // 5. 开启域名嗅探
  config["sniffer"] = {
    enable: true,
    sniff: {
      TLS: { ports: [443, 8443] },
      HTTP: { ports: [80, "8080-8880"], "override-destination": true },
    },
  };

  return config;
}
