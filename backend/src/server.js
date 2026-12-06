'use strict';

const config = require('./config');
const LicenseService = require('./services/licenseService');
const SubdomainService = require('./services/subdomainService');
const ScannerService = require('./services/scannerService');
const { startTelegramBot } = require('./services/telegramBot');
const { createApp } = require('./app');

const licenseService = new LicenseService({
  dbFile: config.dbFile,
  freeDailyGrabLimit: config.freeDailyGrabLimit,
  freeDailyScanLimit: config.freeDailyScanLimit,
});

const subdomainService = new SubdomainService({
  cacheFile: config.cacheFile,
  cacheTtlMs: config.cacheTtlMs,
});

const scannerService = new ScannerService({
  defaultTimeoutMs: config.defaultTcpTimeoutMs,
});

const app = createApp({
  config,
  licenseService,
  subdomainService,
  scannerService,
});

startTelegramBot({
  botToken: config.botToken,
  adminId: config.adminId,
  licenseService,
  subdomainService,
});

app.listen(config.port, config.host, () => {
  console.log(`Scanbug Pro v${config.version} Backend berjalan di http://${config.host}:${config.port}`);
});
