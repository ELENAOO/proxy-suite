// 用虚构单机生成公开策略，绝不读取任何客户端配置或 VPS 私有文件。
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const yaml = require('js-yaml');
const read = file => fs.readFileSync(path.join(__dirname, file), 'utf8');
const {dns} = yaml.load(read('dns_config.yaml'));
const main = vm.runInNewContext(read('Script.js') + '\nmain');
const result = main({dns, proxies: [{name: '🇸🇬 Reality-示例', type: 'vless', server: 'example.org'}]});
assert.equal(result['proxy-groups'].length, 2);
const policy = Object.fromEntries(['dns','rules','rule-providers','sniffer'].map(k => [k, result[k]]));
assert.equal(policy.rules.at(-1), 'MATCH,DIRECT');
assert.equal(policy.dns.listen, '127.0.0.1:1053');
// VPS 在每次刷新时直接读取个人名单并填入此位置。
delete policy['rule-providers'].personal;
fs.writeFileSync(path.join(__dirname,'policy.json'), JSON.stringify(policy, null, 2) + '\n');
