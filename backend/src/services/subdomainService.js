'use strict';

const fs = require('fs');
const path = require('path');
const axios = require('axios');
const { sanitizeDomain } = require('../utils/validators');

class SubdomainService {
  constructor({ cacheFile, cacheTtlMs = 24 * 60 * 60 * 1000, httpClient = axios }) {
    this.cacheFile = cacheFile;
    this.cacheTtlMs = cacheTtlMs;
    this.http = httpClient;
    this._ensureCache();
  }

  _ensureCache() {
    const dir = path.dirname(this.cacheFile);
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
    if (!fs.existsSync(this.cacheFile)) {
      this._writeCache({});
    }
  }

  readCache() {
    try {
      return JSON.parse(fs.readFileSync(this.cacheFile, 'utf8'));
    } catch {
      return {};
    }
  }

  _writeCache(data) {
    const tmpFile = `${this.cacheFile}.tmp`;
    fs.writeFileSync(tmpFile, JSON.stringify(data, null, 2));
    fs.renameSync(tmpFile, this.cacheFile);
  }

  clearCache() {
    this._writeCache({});
  }

  getCacheStats() {
    const cache = this.readCache();
    return { cachedDomains: Object.keys(cache).length };
  }

  async fetchSubdomains(rawDomain, { bypassCache = false } = {}) {
    const domain = sanitizeDomain(rawDomain);
    if (!domain) {
      throw new Error('Format domain tidak valid.');
    }

    const cacheData = this.readCache();
    const now = Date.now();

    if (
      !bypassCache &&
      cacheData[domain] &&
      now - cacheData[domain].timestamp < this.cacheTtlMs
    ) {
      return {
        domain,
        subdomains: cacheData[domain].subdomains,
        total: cacheData[domain].subdomains.length,
        cached: true,
        sourcesResponded: cacheData[domain].sourcesResponded || 0,
      };
    }

    const encoded = encodeURIComponent(domain);
    const reqConfig = {
      timeout: 12000,
      headers: { 'User-Agent': 'ScanbugPro/3.0' },
    };

    const subs = new Set();
    let sourcesResponded = 0;

    const addCandidate = (value) => {
      const cleaned = sanitizeDomain(String(value || ''));
      if (cleaned && cleaned !== domain && cleaned.endsWith(`.${domain}`)) {
        subs.add(cleaned);
      }
    };

    const tasks = [
      // 1. JLDC Anubis
      this.http
        .get(`https://jldc.me/anubis/subdomains/${encoded}`, reqConfig)
        .then((r) => {
          if (Array.isArray(r.data)) {
            sourcesResponded++;
            r.data.forEach(addCandidate);
          }
        })
        .catch(() => {}),

      // 2. crt.sh Certificate Transparency
      this.http
        .get(`https://crt.sh/?q=%25.${encoded}&output=json`, reqConfig)
        .then((r) => {
          if (Array.isArray(r.data)) {
            sourcesResponded++;
            r.data.forEach((entry) => {
              if (entry && typeof entry.name_value === 'string') {
                entry.name_value.split('\n').forEach(addCandidate);
              }
            });
          }
        })
        .catch(() => {}),

      // 3. AlienVault OTX
      this.http
        .get(`https://otx.alienvault.com/api/v1/indicators/domain/${encoded}/passive_dns`, reqConfig)
        .then((r) => {
          if (r.data && Array.isArray(r.data.passive_dns)) {
            sourcesResponded++;
            r.data.passive_dns.forEach((entry) => addCandidate(entry && entry.hostname));
          }
        })
        .catch(() => {}),

      // 4. ThreatMiner
      this.http
        .get(`https://api.threatminer.org/v2/domain.php?q=${encoded}&rt=5`, reqConfig)
        .then((r) => {
          if (r.data && Array.isArray(r.data.results)) {
            sourcesResponded++;
            r.data.results.forEach(addCandidate);
          }
        })
        .catch(() => {}),

      // 5. HackerTarget (Safe axios instead of shell curl!)
      this.http
        .get(`https://api.hackertarget.com/hostsearch/?q=${encoded}`, {
          ...reqConfig,
          responseType: 'text',
        })
        .then((r) => {
          const text = typeof r.data === 'string' ? r.data : '';
          if (text && !text.toLowerCase().includes('error') && !text.includes('API count')) {
            sourcesResponded++;
            text.split('\n').forEach((line) => {
              const host = line.split(',')[0];
              if (host) addCandidate(host);
            });
          }
        })
        .catch(() => {}),

      // 6. RapidDNS HTML table parser
      this.http
        .get(`https://rapiddns.io/subdomain/${encoded}?full=1`, {
          ...reqConfig,
          responseType: 'text',
        })
        .then((r) => {
          const html = typeof r.data === 'string' ? r.data : '';
          if (html) {
            const matches = html.match(/[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/g) || [];
            if (matches.length > 0) sourcesResponded++;
            matches.forEach(addCandidate);
          }
        })
        .catch(() => {}),
    ];

    await Promise.allSettled(tasks);

    const finalSubs = Array.from(subs).sort();

    // Prune expired cache entries to prevent unbounded growth
    for (const [k, v] of Object.entries(cacheData)) {
      if (!v || now - v.timestamp >= this.cacheTtlMs) {
        delete cacheData[k];
      }
    }

    cacheData[domain] = {
      timestamp: now,
      subdomains: finalSubs,
      sourcesResponded,
    };
    this._writeCache(cacheData);

    return {
      domain,
      subdomains: finalSubs,
      total: finalSubs.length,
      cached: false,
      sourcesResponded,
    };
  }
}

module.exports = SubdomainService;
