'use strict';

const DOMAIN_REGEX = /^(?!-)[a-zA-Z0-9-]{1,63}(?<!-)(\.[a-zA-Z0-9-]{1,63})+$/;
const IPV4_REGEX = /^((25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)$/;

function sanitizeDomain(input) {
  if (typeof input !== 'string') return null;
  const cleaned = input
    .trim()
    .toLowerCase()
    .replace(/^https?:\/\//, '')
    .replace(/\/.*$/, '')
    .replace(/:\d+$/, '')
    .replace(/^\*\./, '');

  if (!cleaned || cleaned.length > 253 || !DOMAIN_REGEX.test(cleaned)) {
    return null;
  }
  return cleaned;
}

function isValidIpv4(input) {
  return typeof input === 'string' && IPV4_REGEX.test(input.trim());
}

function isValidHost(input) {
  if (typeof input !== 'string') return false;
  const trimmed = input.trim();
  return isValidIpv4(trimmed) || sanitizeDomain(trimmed) !== null;
}

function parsePorts(rawPorts, maxPorts = 20) {
  if (typeof rawPorts !== 'string') return [];
  const unique = new Set();
  for (const part of rawPorts.split(',')) {
    const num = parseInt(part.trim(), 10);
    if (Number.isInteger(num) && num >= 1 && num <= 65535) {
      unique.add(num);
      if (unique.size >= maxPorts) break;
    }
  }
  return Array.from(unique);
}

function clampTimeout(rawTimeout, fallback = 3000, min = 500, max = 10000) {
  const num = parseInt(rawTimeout, 10);
  if (!Number.isFinite(num)) return fallback;
  return Math.max(min, Math.min(max, num));
}

function extractClientIp(req) {
  const forwarded = req.headers && req.headers['x-forwarded-for'];
  let ip = Array.isArray(forwarded)
    ? forwarded[0]
    : typeof forwarded === 'string'
      ? forwarded.split(',')[0].trim()
      : (req.socket && req.socket.remoteAddress) || '127.0.0.1';

  if (ip.includes(':')) {
    const last = ip.split(':').pop();
    if (isValidIpv4(last)) ip = last;
  }
  return ip || '127.0.0.1';
}

module.exports = {
  sanitizeDomain,
  isValidIpv4,
  isValidHost,
  parsePorts,
  clampTimeout,
  extractClientIp,
};
