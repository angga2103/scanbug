'use strict';

const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });

const DATA_DIR = process.env.DATA_DIR
  ? path.resolve(process.env.DATA_DIR)
  : path.join(__dirname, '..', 'data');

module.exports = {
  version: '3.0.0',
  port: parseInt(process.env.PORT, 10) || 3001,
  host: process.env.HOST || '0.0.0.0',
  botToken: (process.env.BOT_TOKEN || '').trim(),
  adminId: (process.env.ADMIN_ID || '').trim(),
  freeDailyGrabLimit: parseInt(process.env.FREE_DAILY_GRAB_LIMIT, 10) || 3,
  freeDailyScanLimit: parseInt(process.env.FREE_DAILY_SCAN_LIMIT, 10) || 3,
  cacheTtlMs: (parseInt(process.env.CACHE_TTL_HOURS, 10) || 24) * 60 * 60 * 1000,
  defaultTcpTimeoutMs: parseInt(process.env.DEFAULT_TCP_TIMEOUT_MS, 10) || 3000,
  maxPortsPerRequest: parseInt(process.env.MAX_PORTS_PER_REQUEST, 10) || 20,
  dataDir: DATA_DIR,
  dbFile: path.join(DATA_DIR, 'database.json'),
  cacheFile: path.join(DATA_DIR, 'cache.json'),
};
