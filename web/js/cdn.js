export const CDN_RANGES = {
  Cloudflare: [
    '173.245.48.0/20',
    '103.21.244.0/22',
    '103.22.200.0/22',
    '103.31.4.0/22',
    '141.101.64.0/18',
    '108.162.192.0/18',
    '190.93.240.0/20',
    '188.114.96.0/20',
    '197.234.240.0/22',
    '198.41.128.0/17',
    '162.158.0.0/15',
    '104.16.0.0/13',
    '104.24.0.0/14',
    '172.64.0.0/13',
    '131.0.72.0/22',
  ],
  Fastly: [
    '23.235.32.0/20',
    '43.249.72.0/22',
    '103.244.50.0/24',
    '103.245.222.0/23',
    '103.245.224.0/24',
    '104.156.80.0/20',
    '140.248.64.0/18',
    '140.248.128.0/17',
    '146.75.0.0/17',
    '151.101.0.0/16',
    '157.52.64.0/18',
    '167.82.0.0/17',
    '172.111.64.0/18',
    '185.31.16.0/22',
    '199.27.72.0/21',
    '199.232.0.0/16',
  ],
  CloudFront: [
    '13.32.0.0/15',
    '13.35.0.0/16',
    '13.224.0.0/14',
    '18.64.0.0/14',
    '18.154.0.0/15',
    '18.160.0.0/15',
    '52.84.0.0/15',
    '54.182.0.0/16',
    '54.192.0.0/16',
    '54.230.0.0/16',
    '99.84.0.0/16',
    '108.138.0.0/15',
    '130.176.0.0/16',
    '143.204.0.0/16',
    '205.251.192.0/19',
  ],
  Akamai: [
    '23.0.0.0/12',
    '23.32.0.0/11',
    '23.64.0.0/14',
    '23.192.0.0/11',
    '104.64.0.0/10',
    '184.24.0.0/13',
    '184.50.0.0/15',
    '184.84.0.0/14',
  ],
};

const IPV4_REGEX = /^((25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)$/;
const CIDR_REGEX = /^((25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\/(\d|[12]\d|3[0-2])$/;

export function isIpv4(str) {
  return IPV4_REGEX.test(str.trim());
}

export function isCidr(str) {
  return CIDR_REGEX.test(str.trim());
}

export function ipToUint32(ip) {
  return ip.split('.').reduce((acc, octet) => ((acc << 8) | parseInt(octet, 10)) >>> 0, 0) >>> 0;
}

export function uint32ToIp(num) {
  return [(num >>> 24) & 255, (num >>> 16) & 255, (num >>> 8) & 255, num & 255].join('.');
}

export function cidrContains(cidr, ip) {
  if (!isIpv4(ip)) return false;
  const [range, bitsStr] = cidr.split('/');
  const bits = parseInt(bitsStr, 10);
  const mask = bits === 0 ? 0 : (~((1 << (32 - bits)) - 1)) >>> 0;
  return ((ipToUint32(ip) & mask) >>> 0) === ((ipToUint32(range) & mask) >>> 0);
}

export function isCloudflare(ip) {
  return CDN_RANGES.Cloudflare.some((c) => cidrContains(c, ip));
}

export function detectCdn(ip) {
  if (!isIpv4(ip)) return null;
  for (const [provider, cidrs] of Object.entries(CDN_RANGES)) {
    if (cidrs.some((c) => cidrContains(c, ip))) return provider;
  }
  return null;
}

export function expandCidr(cidr, maxHosts = 256) {
  if (!isCidr(cidr)) return [];
  const [baseIp, bitsStr] = cidr.split('/');
  const bits = parseInt(bitsStr, 10);
  const mask = bits === 0 ? 0 : (~((1 << (32 - bits)) - 1)) >>> 0;
  const network = (ipToUint32(baseIp) & mask) >>> 0;
  const count = Math.min(2 ** (32 - bits), maxHosts);
  const results = [];
  const startOffset = bits <= 30 ? 1 : 0;
  const endOffset = bits <= 30 ? count - 1 : count;
  for (let i = startOffset; i < endOffset; i++) {
    results.push(uint32ToIp((network + i) >>> 0));
  }
  return results;
}
