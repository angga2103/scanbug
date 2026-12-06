'use strict';

const { isValidIpv4 } = require('./validators');

const CDN_RANGES = {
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

function ipToUint32(ip) {
  return (
    ip
      .split('.')
      .reduce((acc, octet) => ((acc << 8) | parseInt(octet, 10)) >>> 0, 0) >>> 0
  );
}

function cidrContains(cidr, ip) {
  if (!isValidIpv4(ip)) return false;
  const [range, bitsStr] = cidr.split('/');
  const bits = parseInt(bitsStr, 10);
  if (!isValidIpv4(range) || !Number.isInteger(bits) || bits < 0 || bits > 32) {
    return false;
  }
  const mask = bits === 0 ? 0 : (~((1 << (32 - bits)) - 1)) >>> 0;
  return ((ipToUint32(ip) & mask) >>> 0) === ((ipToUint32(range) & mask) >>> 0);
}

function isCloudflareIp(ip) {
  return CDN_RANGES.Cloudflare.some((cidr) => cidrContains(cidr, ip));
}

function detectCdnByIp(ip) {
  if (!isValidIpv4(ip)) return null;
  for (const [provider, cidrs] of Object.entries(CDN_RANGES)) {
    if (cidrs.some((cidr) => cidrContains(cidr, ip))) {
      return provider;
    }
  }
  return null;
}

function detectCdnByHeaders(headers = {}) {
  const lower = {};
  for (const [k, v] of Object.entries(headers)) {
    lower[k.toLowerCase()] = String(v || '').toLowerCase();
  }
  const server = lower['server'] || '';
  if (lower['cf-ray'] || server.includes('cloudflare')) return 'Cloudflare';
  if (lower['x-amz-cf-id'] || server.includes('cloudfront')) return 'CloudFront';
  if (lower['x-served-by']?.includes('cache-') || lower['fastly-restarts']) return 'Fastly';
  if (server.includes('akamai') || lower['x-akamai-transformed']) return 'Akamai';
  if (server.includes('gws') || server.includes('esf') || server.includes('sffe')) return 'Google';
  if (server.includes('vercel')) return 'Vercel';
  return null;
}

module.exports = {
  CDN_RANGES,
  ipToUint32,
  cidrContains,
  isCloudflareIp,
  detectCdnByIp,
  detectCdnByHeaders,
};
