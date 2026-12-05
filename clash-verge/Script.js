// Clash Verge Rev 全局扩展分流脚本（适配自建单机极简 5 分组含 AI 防跳 IP + 机场完整分组）
function main(config, profileName) {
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

  // 识别单地区纯自建节点订阅（SG/US/JP/HK 自建单机触发极简 4 分组；多地区混用则自动展开地区分组）
  const hasSG = allProxies.some((n) => /新加坡|狮城|\bSG\b|Singapore/i.test(n));
  const hasUS = allProxies.some((n) => /美国|\bUS\b|United States/i.test(n));
  const isMultiRegion = hasSG && hasUS;
  const isOracleOnly =
    !isMultiRegion &&
    allProxies.every(
      (name) =>
        name.includes("甲骨文") ||
        name.includes("instance-") ||
        /^(SG|US|JP|HK)-(Reality|Hy2|TUIC|AnyTLS)/i.test(name)
    );

  // 按地区精确归类（避免“新西兰”误匹配进新加坡）
  const filterByRegex = (regex) => {
    const matched = allProxies.filter((name) => regex.test(name));
    return matched.length > 0 ? matched : ["DIRECT"];
  };

  const hkProxies = filterByRegex(/香港|\bHK\b|Hong Kong/i);
  const twProxies = filterByRegex(/台湾|\bTW\b|Taiwan/i);
  const jpProxies = filterByRegex(/日本|\bJP\b|Japan/i);
  const sgProxies = isOracleOnly ? allProxies : filterByRegex(/新加坡|狮城|\bSG\b|Singapore/i);
  const usProxies = filterByRegex(/美国|\bUS\b|United States/i);
  const aiProxies = isOracleOnly
    ? allProxies
    : filterByRegex(
        /新加坡|狮城|\bSG\b|Singapore|日本|\bJP\b|Japan|美国|\bUS\b|United States|台湾|\bTW\b|Taiwan/i
      );
  // AI 稳定节点顺序：优先 IPv4 节点（避免 IPv4/IPv6 混跳触发 ChatGPT / Claude 风控），IPv6 作为兜底
  const aiStableOrder = [
    ...aiProxies.filter((n) => !/IPv6/i.test(n)),
    ...aiProxies.filter((n) => /IPv6/i.test(n)),
  ];

  // 2. 构建策略组
  let proxyGroups;
  if (isOracleOnly) {
    // 自建主力极简 5 分组（含 AI 专用粘性防跳 IP 故障转移组）
    proxyGroups = [
      {
        name: "🚀 节点选择",
        type: "select",
        proxies: ["⚡ 自动测速", "🛡️ 稳定防跳IP", ...allProxies, "DIRECT"],
      },
      {
        name: "🤖 AI 专用",
        type: "select",
        proxies: ["🛡️ 稳定防跳IP", "⚡ 自动测速", ...aiStableOrder],
      },
      {
        name: "🛡️ 稳定防跳IP",
        type: "fallback",
        url: "http://www.gstatic.com/generate_204",
        interval: 120,
        lazy: false,
        proxies: aiStableOrder,
      },
      {
        name: "⚡ 自动测速",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 120,
        tolerance: 30,
        lazy: false,
        proxies: allProxies,
      },
      {
        name: "🎯 全球直连",
        type: "select",
        proxies: ["DIRECT", "🚀 节点选择"],
      },
    ];
  } else {
    proxyGroups = [
      {
        name: "🚀 节点选择",
        type: "select",
        proxies: [
          "⚡ 自动测速",
          "🛡️ 稳定防跳IP",
          "🤖 AI 专用",
          "🇭🇰 香港节点",
          "🇸🇬 新加坡节点",
          "🇯🇵 日本节点",
          "🇺🇸 美国节点",
          "🇹🇼 台湾节点",
          ...allProxies,
        ],
      },
      {
        name: "🤖 AI 专用",
        type: "select",
        proxies: ["🛡️ 稳定防跳IP", "🇸🇬 新加坡节点", "🇺🇸 美国节点", "🇯🇵 日本节点", ...aiStableOrder],
      },
      {
        name: "🛡️ 稳定防跳IP",
        type: "fallback",
        url: "http://www.gstatic.com/generate_204",
        interval: 120,
        lazy: false,
        proxies: aiStableOrder,
      },
      {
        name: "📺 流媒体",
        type: "select",
        proxies: [
          "🚀 节点选择",
          "🇭🇰 香港节点",
          "🇹🇼 台湾节点",
          "🇸🇬 新加坡节点",
          "🇯🇵 日本节点",
          "🇺🇸 美国节点",
        ],
      },
      {
        name: "⚡ 自动测速",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 120,
        tolerance: 30,
        lazy: false,
        proxies: allProxies,
      },
      {
        name: "🇭🇰 香港节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: hkProxies,
      },
      {
        name: "🇸🇬 新加坡节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: sgProxies,
      },
      {
        name: "🇯🇵 日本节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: jpProxies,
      },
      {
        name: "🇺🇸 美国节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: usProxies,
      },
      {
        name: "🇹🇼 台湾节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: twProxies,
      },
      {
        name: "🎯 全球直连",
        type: "select",
        proxies: ["DIRECT", "🚀 节点选择"],
      },
    ];

    // 可选：当切换到第三方机场订阅时，可取消下方注释并将路径替换为本机自建节点订阅文件
    // if (!config["proxy-providers"]) config["proxy-providers"] = {};
    // config["proxy-providers"]["oracle_vps"] = {
    //   type: "file",
    //   path: "./profiles/<替换为本机自建订阅文件名>.yaml",
    //   "health-check": {
    //     enable: true,
    //     url: "http://www.gstatic.com/generate_204",
    //     interval: 300,
    //   },
    // };
    // proxyGroups[0].use = ["oracle_vps"];
    // proxyGroups[1].use = ["oracle_vps"];
    // proxyGroups[3].use = ["oracle_vps"];
    // proxyGroups[5].use = ["oracle_vps"];
  }

  config["proxy-groups"] = proxyGroups;

  // 3. 挂载外部规则集（每 24 小时自动更新，并有本地缓存和 GEOIP,CN 兜底）
  const ruleProviderCommon = { type: "http", behavior: "domain", interval: 86400 };
  config["rule-providers"] = {
    reject: {
      ...ruleProviderCommon,
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/reject.txt",
      path: "./ruleset/reject.yaml",
    },
    direct: {
      ...ruleProviderCommon,
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/direct.txt",
      path: "./ruleset/direct.yaml",
    },
    private: {
      ...ruleProviderCommon,
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/private.txt",
      path: "./ruleset/private.yaml",
    },
    cncidr: {
      ...ruleProviderCommon,
      behavior: "ipcidr",
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/cncidr.txt",
      path: "./ruleset/cncidr.yaml",
    },
    lancidr: {
      ...ruleProviderCommon,
      behavior: "ipcidr",
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/lancidr.txt",
      path: "./ruleset/lancidr.yaml",
    },
    ai: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/classical/category-ai-!cn.yaml",
      path: "./ruleset/ai.yaml",
    },
    youtube: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/classical/youtube.yaml",
      path: "./ruleset/youtube.yaml",
    },
    netflix: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/classical/netflix.yaml",
      path: "./ruleset/netflix.yaml",
    },
  };

  // 4. 定义分流优先级（VPS 自身管理 IP 自动直连防 SSH 套娃断连、国内直连、AI 专用、海外代理）
  const vpsDirectRules = [];
  const seenHosts = new Set();
  for (const p of validProxies) {
    const h = p && p.server ? String(p.server).trim() : "";
    if (!h || seenHosts.has(h)) continue;
    seenHosts.add(h);
    if (seenHosts.size > 20) break;
    if (/^\d{1,3}(\.\d{1,3}){3}$/.test(h)) {
      vpsDirectRules.push(`IP-CIDR,${h}/32,🎯 全球直连,no-resolve`);
    } else if (h.includes(":")) {
      vpsDirectRules.push(`IP-CIDR6,${h}/128,🎯 全球直连,no-resolve`);
    } else {
      vpsDirectRules.push(`DOMAIN,${h},🎯 全球直连`);
    }
  }

  const mediaTarget = isOracleOnly ? "🚀 节点选择" : "📺 流媒体";
  config["rules"] = [
    ...vpsDirectRules,
    "RULE-SET,private,🎯 全球直连",
    "RULE-SET,lancidr,🎯 全球直连,no-resolve",
    "RULE-SET,reject,REJECT",
    "AND,((NETWORK,UDP),(DST-PORT,443),(RULE-SET,youtube)),REJECT",
    "RULE-SET,ai,🤖 AI 专用",
    `RULE-SET,youtube,${mediaTarget}`,
    `RULE-SET,netflix,${mediaTarget}`,
    "RULE-SET,direct,🎯 全球直连",
    "RULE-SET,cncidr,🎯 全球直连,no-resolve",
    "GEOIP,CN,🎯 全球直连,no-resolve",
    "MATCH,🚀 节点选择",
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
