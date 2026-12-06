'use strict';

const net = require('net');
const http = require('http');
const https = require('https');
const dns = require('dns').promises;
const axios = require('axios');
const { detectCdnByIp, detectCdnByHeaders, isCloudflareIp } = require('../utils/cidr');
const { isValidIpv4, sanitizeDomain } = require('../utils/validators');

class ScannerService {
  constructor({ defaultTimeoutMs = 3000 } = {}) {
    this.defaultTimeoutMs = defaultTimeoutMs;
    this.geoCache = new Map();
    this.geoCacheTtlMs = 6 * 60 * 60 * 1000;
  }

  checkPort(ip, port, timeout = this.defaultTimeoutMs) {
    return new Promise((resolve) => {
      const socket = new net.Socket();
      const startTime = Date.now();
      let settled = false;

      const finish = (ok) => {
        if (settled) return;
        settled = true;
        socket.destroy();
        resolve({
          port,
          ok,
          latency: ok ? Date.now() - startTime : -1,
        });
      };

      socket.setTimeout(timeout);
      socket.once('connect', () => finish(true));
      socket.once('timeout', () => finish(false));
      socket.once('error', () => finish(false));
      socket.connect(port, ip);
    });
  }

  async lookupGeo(ip) {
    const cached = this.geoCache.get(ip);
    if (cached && Date.now() - cached.ts < this.geoCacheTtlMs) {
      return cached.data;
    }

    let data = { country: 'UNK', isp: '', org: '' };
    try {
      const res = await axios.get(
        `http://ip-api.com/json/${encodeURIComponent(ip)}?fields=status,countryCode,isp,org`,
        { timeout: 2500 }
      );
      if (res.data && res.data.status === 'success') {
        data = {
          country: res.data.countryCode || 'UNK',
          isp: res.data.isp || '',
          org: res.data.org || '',
        };
      }
    } catch {
      // Keep default fallback
    }

    if (this.geoCache.size > 2000) {
      this.geoCache.clear();
    }
    this.geoCache.set(ip, { ts: Date.now(), data });
    return data;
  }

  async scanTcp(ip, ports, timeout = this.defaultTimeoutMs) {
    const [geo, results] = await Promise.all([
      this.lookupGeo(ip),
      Promise.all(ports.map((p) => this.checkPort(ip, p, timeout))),
    ]);

    const cdn = detectCdnByIp(ip);
    return {
      ip,
      country: geo.country,
      isp: geo.isp,
      org: geo.org,
      cdn,
      isCf: isCloudflareIp(ip),
      results,
    };
  }

  async resolveHost(host) {
    const trimmed = String(host || '').trim();
    if (isValidIpv4(trimmed)) {
      return {
        host: trimmed,
        ips: [trimmed],
        cnames: [],
        cdn: detectCdnByIp(trimmed),
        isCf: isCloudflareIp(trimmed),
      };
    }

    const domain = sanitizeDomain(trimmed);
    if (!domain) {
      throw new Error('Host tidak valid.');
    }

    const [aRes, cnameRes] = await Promise.allSettled([
      dns.resolve4(domain),
      dns.resolveCname(domain),
    ]);

    const ips = aRes.status === 'fulfilled' ? aRes.value : [];
    const cnames = cnameRes.status === 'fulfilled' ? cnameRes.value : [];
    const cdn = ips.map((ip) => detectCdnByIp(ip)).find(Boolean) || null;

    return {
      host: domain,
      ips,
      cnames,
      cdn,
      isCf: ips.some((ip) => isCloudflareIp(ip)),
    };
  }

  probeHttp({ host, port = 80, protocol = 'http', sni = '', timeout = 4000, checkWs = true }) {
    return new Promise((resolve) => {
      const startTime = Date.now();
      const useTls = protocol === 'https' || port === 443;
      const client = useTls ? https : http;
      const headers = {
        Host: sni || host,
        'User-Agent': 'ScanbugPro/3.0',
        Connection: checkWs ? 'Upgrade' : 'close',
      };

      if (checkWs) {
        headers.Upgrade = 'websocket';
        headers['Sec-WebSocket-Version'] = '13';
        headers['Sec-WebSocket-Key'] = 'dGhlIHNhbXBsZSBub25jZQ==';
      }

      const options = {
        hostname: host,
        port,
        path: '/',
        method: 'GET',
        headers,
        timeout,
        rejectUnauthorized: false,
      };
      if (useTls && sni) {
        options.servername = sni;
      }

      let settled = false;
      const done = (payload) => {
        if (settled) return;
        settled = true;
        resolve(payload);
      };

      const req = client.request(options, (res) => {
        const latency = Date.now() - startTime;
        const respHeaders = res.headers || {};
        res.destroy();

        const server = respHeaders.server || '';
        const cfRay = respHeaders['cf-ray'] || '';
        const upgradeHeader = String(respHeaders.upgrade || '').toLowerCase();
        const cdn =
          detectCdnByHeaders(respHeaders) || (isValidIpv4(host) ? detectCdnByIp(host) : null);

        done({
          ok: true,
          host,
          port,
          protocol: useTls ? 'https' : 'http',
          statusCode: res.statusCode,
          latency,
          server,
          cfRay,
          location: respHeaders.location || '',
          websocket: res.statusCode === 101 || upgradeHeader.includes('websocket'),
          cdn,
        });
      });

      req.on('upgrade', (res, socket) => {
        const latency = Date.now() - startTime;
        socket.destroy();
        const respHeaders = res.headers || {};
        done({
          ok: true,
          host,
          port,
          protocol: useTls ? 'https' : 'http',
          statusCode: 101,
          latency,
          server: respHeaders.server || '',
          cfRay: respHeaders['cf-ray'] || '',
          location: '',
          websocket: true,
          cdn: detectCdnByHeaders(respHeaders) || (isValidIpv4(host) ? detectCdnByIp(host) : null),
        });
      });

      req.on('timeout', () => {
        req.destroy();
        done({
          ok: false,
          host,
          port,
          protocol: useTls ? 'https' : 'http',
          statusCode: 0,
          latency: -1,
          error: 'TIMEOUT',
          websocket: false,
          cdn: null,
        });
      });

      req.on('error', (err) => {
        done({
          ok: false,
          host,
          port,
          protocol: useTls ? 'https' : 'http',
          statusCode: 0,
          latency: -1,
          error: err.code || err.message,
          websocket: false,
          cdn: null,
        });
      });

      req.end();
    });
  }
}

module.exports = ScannerService;
