'use strict';

const express = require('express');
const cors = require('cors');
const {
  sanitizeDomain,
  isValidIpv4,
  isValidHost,
  parsePorts,
  clampTimeout,
  extractClientIp,
} = require('./utils/validators');

function createApp({ config, licenseService, subdomainService, scannerService }) {
  const app = express();
  app.use(cors());
  app.use(express.json({ limit: '256kb' }));

  app.get('/health', (req, res) => {
    res.json({
      status: 'ok',
      name: 'Scanbug Pro API',
      version: config.version,
      uptimeSeconds: Math.floor(process.uptime()),
      cache: subdomainService.getCacheStats(),
    });
  });

  app.get('/status', (req, res) => {
    const ip = extractClientIp(req);
    const status = licenseService.getStatus({ key: req.query.key, ip });
    if (!status.valid) {
      return res.status(404).json(status);
    }
    return res.json(status);
  });

  app.get('/dns', async (req, res) => {
    const host = req.query.host || req.query.domain;
    if (!isValidHost(host)) {
      return res.status(400).json({ error: 'Parameter host/domain tidak valid.' });
    }
    try {
      const result = await scannerService.resolveHost(host);
      return res.json(result);
    } catch (err) {
      return res.status(500).json({ error: err.message || 'Gagal resolve DNS.' });
    }
  });

  app.get('/subdomain', async (req, res) => {
    const domain = sanitizeDomain(req.query.domain);
    if (!domain) {
      return res.status(400).json({ error: 'Domain wajib diisi dengan format valid.' });
    }

    const ip = extractClientIp(req);
    const auth = licenseService.checkAndConsume({
      key: req.query.key,
      batch: req.query.batch,
      ip,
      type: 'grab',
    });

    if (!auth.allowed) {
      return res.status(403).json({ error: auth.error, needTopup: true, auth });
    }

    try {
      const bypassCache = req.query.refresh === '1' || req.query.refresh === 'true';
      const result = await subdomainService.fetchSubdomains(domain, { bypassCache });
      return res.json({ ...result, auth });
    } catch (err) {
      return res.status(500).json({ error: err.message || 'Gagal mengambil subdomain.', auth });
    }
  });

  app.get('/tcp', async (req, res) => {
    const ipTarget = String(req.query.ip || '').trim();
    const ports = parsePorts(req.query.ports, config.maxPortsPerRequest);

    if (!isValidIpv4(ipTarget)) {
      return res.status(400).json({ error: 'Parameter IP harus berupa IPv4 valid.' });
    }
    if (ports.length === 0) {
      return res.status(400).json({ error: 'Parameter ports wajib diisi (1-65535).' });
    }

    const clientIp = extractClientIp(req);
    const auth = licenseService.checkAndConsume({
      key: req.query.key,
      batch: req.query.batch,
      ip: clientIp,
      type: 'scan',
    });

    if (!auth.allowed) {
      return res.status(403).json({ error: auth.error, needTopup: true, auth });
    }

    const timeout = clampTimeout(req.query.timeout, config.defaultTcpTimeoutMs);
    const scanResult = await scannerService.scanTcp(ipTarget, ports, timeout);
    return res.json({ ...scanResult, auth });
  });

  app.get('/probe', async (req, res) => {
    const host = String(req.query.host || '').trim();
    if (!isValidHost(host)) {
      return res.status(400).json({ error: 'Host atau IP tidak valid.' });
    }

    const clientIp = extractClientIp(req);
    const auth = licenseService.checkAndConsume({
      key: req.query.key,
      batch: req.query.batch,
      ip: clientIp,
      type: 'probe',
    });

    if (!auth.allowed) {
      return res.status(403).json({ error: auth.error, needTopup: true, auth });
    }

    const protocol = req.query.protocol === 'https' ? 'https' : 'http';
    const defaultPort = protocol === 'https' ? 443 : 80;
    const portNum = parseInt(req.query.port, 10);
    const port = Number.isInteger(portNum) && portNum >= 1 && portNum <= 65535 ? portNum : defaultPort;
    const sni = req.query.sni ? sanitizeDomain(req.query.sni) || '' : '';
    const timeout = clampTimeout(req.query.timeout, 4000);
    const checkWs = req.query.ws !== '0' && req.query.ws !== 'false';

    const probeResult = await scannerService.probeHttp({
      host,
      port,
      protocol,
      sni,
      timeout,
      checkWs,
    });
    return res.json({ ...probeResult, auth });
  });

  return app;
}

module.exports = { createApp };
