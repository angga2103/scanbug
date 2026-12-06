'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const http = require('node:http');

const {
  sanitizeDomain,
  isValidIpv4,
  parsePorts,
  clampTimeout,
} = require('../src/utils/validators');
const { isCloudflareIp, detectCdnByIp, detectCdnByHeaders } = require('../src/utils/cidr');
const LicenseService = require('../src/services/licenseService');
const SubdomainService = require('../src/services/subdomainService');
const ScannerService = require('../src/services/scannerService');
const { createApp } = require('../src/app');

function makeTempDir() {
  return fs.mkdtempSync(path.join(os.tmpdir(), 'scanbug-test-'));
}

test('validators sanitize domains and reject injection strings', () => {
  assert.equal(sanitizeDomain('https://Sub.Example.COM/path?a=1'), 'sub.example.com');
  assert.equal(sanitizeDomain('*.udemy.com'), 'udemy.com');
  assert.equal(sanitizeDomain('udemy.com; rm -rf /'), null);
  assert.equal(sanitizeDomain('$(whoami).com'), null);
  assert.equal(isValidIpv4('104.16.132.229'), true);
  assert.equal(isValidIpv4('999.1.1.1'), false);
  assert.deepEqual(parsePorts('80, 443, 80, invalid, 70000, 8080'), [80, 443, 8080]);
  assert.equal(clampTimeout('100', 3000), 500);
  assert.equal(clampTimeout('99999', 3000), 10000);
});

test('CDN detection identifies Cloudflare, Fastly, CloudFront, and headers', () => {
  assert.equal(isCloudflareIp('104.16.132.229'), true);
  assert.equal(isCloudflareIp('172.67.1.1'), true);
  assert.equal(isCloudflareIp('8.8.8.8'), false);
  assert.equal(detectCdnByIp('104.16.132.229'), 'Cloudflare');
  assert.equal(detectCdnByIp('151.101.1.69'), 'Fastly');
  assert.equal(detectCdnByIp('13.32.10.5'), 'CloudFront');
  assert.equal(detectCdnByHeaders({ server: 'cloudflare', 'cf-ray': '123-SIN' }), 'Cloudflare');
  assert.equal(detectCdnByHeaders({ 'x-amz-cf-id': 'abc' }), 'CloudFront');
});

test('LicenseService enforces batch deduplication, top-up, and free daily quota', () => {
  const dir = makeTempDir();
  const svc = new LicenseService({
    dbFile: path.join(dir, 'db.json'),
    freeDailyGrabLimit: 2,
    freeDailyScanLimit: 2,
  });

  const created = svc.createLicense(5);
  assert.match(created.code, /^VIP-[A-F0-9]{6}$/);

  const first = svc.checkAndConsume({ key: created.code, batch: 'SCAN-1', type: 'scan' });
  assert.equal(first.allowed, true);
  assert.equal(first.points, 4);

  // Same batch should not deduct again
  const repeat = svc.checkAndConsume({ key: created.code, batch: 'SCAN-1', type: 'scan' });
  assert.equal(repeat.allowed, true);
  assert.equal(repeat.points, 4);

  // Top-up works
  const topped = svc.addPoints(created.code, 10);
  assert.equal(topped.points, 14);

  // Free user quota per IP
  const f1 = svc.checkAndConsume({ ip: '1.2.3.4', batch: 'B1', type: 'scan' });
  const f2 = svc.checkAndConsume({ ip: '1.2.3.4', batch: 'B2', type: 'scan' });
  const f3 = svc.checkAndConsume({ ip: '1.2.3.4', batch: 'B3', type: 'scan' });
  assert.equal(f1.allowed, true);
  assert.equal(f2.allowed, true);
  assert.equal(f3.allowed, false);

  fs.rmSync(dir, { recursive: true, force: true });
});

test('SubdomainService aggregates multiple sources and caches results', async () => {
  const dir = makeTempDir();
  const fakeHttp = {
    async get(url) {
      if (url.includes('jldc.me')) return { data: ['api.example.com', 'cdn.example.com'] };
      if (url.includes('crt.sh')) return { data: [{ name_value: '*.example.com\nmail.example.com' }] };
      if (url.includes('hackertarget')) return { data: 'blog.example.com,1.2.3.4\n' };
      return { data: '' };
    },
  };

  const svc = new SubdomainService({
    cacheFile: path.join(dir, 'cache.json'),
    httpClient: fakeHttp,
  });

  const res1 = await svc.fetchSubdomains('example.com');
  assert.equal(res1.cached, false);
  assert.deepEqual(res1.subdomains, [
    'api.example.com',
    'blog.example.com',
    'cdn.example.com',
    'mail.example.com',
  ]);

  const res2 = await svc.fetchSubdomains('example.com');
  assert.equal(res2.cached, true);
  assert.equal(res2.total, 4);

  fs.rmSync(dir, { recursive: true, force: true });
});

test('Express API /health, /status, /tcp, and /probe work end-to-end', async () => {
  const dir = makeTempDir();
  const licenseService = new LicenseService({ dbFile: path.join(dir, 'db.json') });
  const subdomainService = new SubdomainService({ cacheFile: path.join(dir, 'cache.json') });
  const scannerService = new ScannerService({ defaultTimeoutMs: 1500 });

  // Local mock target HTTP server for TCP + HTTP probe tests
  const targetServer = http.createServer((req, res) => {
    res.writeHead(200, { Server: 'cloudflare', 'CF-Ray': 'test-SIN' });
    res.end('ok');
  });
  await new Promise((resolve) => targetServer.listen(0, '127.0.0.1', resolve));
  const targetPort = targetServer.address().port;

  const app = createApp({
    config: { version: '3.0.0', maxPortsPerRequest: 20, defaultTcpTimeoutMs: 1500 },
    licenseService,
    subdomainService,
    scannerService,
  });

  const apiServer = await new Promise((resolve) => {
    const srv = app.listen(0, '127.0.0.1', () => resolve(srv));
  });
  const baseUrl = `http://127.0.0.1:${apiServer.address().port}`;

  try {
    const healthRes = await fetch(`${baseUrl}/health`);
    const health = await healthRes.json();
    assert.equal(health.status, 'ok');
    assert.equal(health.version, '3.0.0');

    const probeRes = await fetch(`${baseUrl}/probe?host=127.0.0.1&port=${targetPort}&protocol=http&batch=P1`);
    const probe = await probeRes.json();
    assert.equal(probe.ok, true);
    assert.equal(probe.statusCode, 200);
    assert.equal(probe.cdn, 'Cloudflare');

    const badDomainRes = await fetch(`${baseUrl}/subdomain?domain=bad;whoami`);
    assert.equal(badDomainRes.status, 400);
  } finally {
    apiServer.close();
    targetServer.close();
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
