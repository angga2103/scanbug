'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

class LicenseService {
  constructor({ dbFile, freeDailyGrabLimit = 3, freeDailyScanLimit = 3 }) {
    this.dbFile = dbFile;
    this.freeDailyLimits = {
      grab: freeDailyGrabLimit,
      scan: freeDailyScanLimit,
      probe: freeDailyScanLimit,
    };
    this.ipTracker = {};
    this.currentDate = new Date().toDateString();
    this.processedBatches = {};
    this._ensureDb();
  }

  _ensureDb() {
    const dir = path.dirname(this.dbFile);
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
    if (!fs.existsSync(this.dbFile)) {
      this._writeDb({ 'VIP-TRIAL': 50 });
    }
  }

  readDb() {
    try {
      return JSON.parse(fs.readFileSync(this.dbFile, 'utf8'));
    } catch {
      return {};
    }
  }

  _writeDb(data) {
    const tmpFile = `${this.dbFile}.tmp`;
    fs.writeFileSync(tmpFile, JSON.stringify(data, null, 2));
    fs.renameSync(tmpFile, this.dbFile);
  }

  createLicense(points) {
    const numPoints = parseInt(points, 10);
    if (!Number.isInteger(numPoints) || numPoints <= 0) {
      throw new Error('Points must be a positive integer');
    }
    const db = this.readDb();
    let code;
    do {
      code = `VIP-${crypto.randomBytes(3).toString('hex').toUpperCase()}`;
    } while (db[code] !== undefined);
    db[code] = numPoints;
    this._writeDb(db);
    return { code, points: numPoints };
  }

  addPoints(code, delta) {
    const numDelta = parseInt(delta, 10);
    if (!Number.isInteger(numDelta) || numDelta <= 0) {
      throw new Error('Additional points must be a positive integer');
    }
    const db = this.readDb();
    if (db[code] === undefined) {
      return null;
    }
    db[code] += numDelta;
    this._writeDb(db);
    return { code, points: db[code] };
  }

  deleteLicense(code) {
    const db = this.readDb();
    if (db[code] === undefined) return false;
    delete db[code];
    this._writeDb(db);
    return true;
  }

  _resetDailyIfNeeded() {
    const today = new Date().toDateString();
    if (this.currentDate !== today) {
      this.ipTracker = {};
      this.currentDate = today;
    }
  }

  getStatus({ key = '', ip = '127.0.0.1' }) {
    this._resetDailyIfNeeded();
    const db = this.readDb();
    const cleanKey = String(key || '').trim();

    if (cleanKey) {
      if (db[cleanKey] !== undefined) {
        return {
          valid: true,
          isPremium: true,
          points: db[cleanKey],
          key: cleanKey,
        };
      }
      return {
        valid: false,
        isPremium: false,
        error: 'Kode lisensi tidak valid atau tidak ditemukan.',
      };
    }

    const usage = this.ipTracker[ip] || { grab: 0, scan: 0, probe: 0 };
    return {
      valid: true,
      isPremium: false,
      limits: {
        grab: Math.max(0, this.freeDailyLimits.grab - usage.grab),
        scan: Math.max(0, this.freeDailyLimits.scan - usage.scan),
        probe: Math.max(0, this.freeDailyLimits.probe - usage.probe),
      },
      maxLimits: { ...this.freeDailyLimits },
    };
  }

  checkAndConsume({ key = '', batch = '', ip = '127.0.0.1', type = 'scan' }) {
    this._resetDailyIfNeeded();
    const db = this.readDb();
    const cleanKey = String(key || '').trim();
    const cleanBatch = String(batch || '').trim();

    if (cleanKey) {
      if (db[cleanKey] === undefined) {
        return { allowed: false, error: 'Kode lisensi VIP tidak ditemukan!' };
      }
      if (db[cleanKey] <= 0) {
        return { allowed: false, error: 'Poin lisensi habis! Silakan top-up.' };
      }
      if (cleanBatch) {
        if (!this.processedBatches[cleanKey]) this.processedBatches[cleanKey] = [];
        if (!this.processedBatches[cleanKey].includes(cleanBatch)) {
          db[cleanKey] -= 1;
          this._writeDb(db);
          this.processedBatches[cleanKey].push(cleanBatch);
          if (this.processedBatches[cleanKey].length > 50) {
            this.processedBatches[cleanKey].shift();
          }
        }
      } else {
        db[cleanKey] -= 1;
        this._writeDb(db);
      }
      return { allowed: true, isPremium: true, points: db[cleanKey] };
    }

    if (!this.ipTracker[ip]) {
      this.ipTracker[ip] = { grab: 0, scan: 0, probe: 0 };
    }
    const maxForType = this.freeDailyLimits[type] ?? 3;
    const ipBatchKey = `${ip}-${type}`;
    const alreadyInBatch =
      cleanBatch &&
      this.processedBatches[ipBatchKey] &&
      this.processedBatches[ipBatchKey].includes(cleanBatch);

    if (!alreadyInBatch && this.ipTracker[ip][type] >= maxForType) {
      return { allowed: false, error: 'Batas gratis harian habis!' };
    }

    if (cleanBatch) {
      if (!this.processedBatches[ipBatchKey]) this.processedBatches[ipBatchKey] = [];
      if (!this.processedBatches[ipBatchKey].includes(cleanBatch)) {
        this.ipTracker[ip][type] += 1;
        this.processedBatches[ipBatchKey].push(cleanBatch);
        if (this.processedBatches[ipBatchKey].length > 20) {
          this.processedBatches[ipBatchKey].shift();
        }
      }
    } else {
      this.ipTracker[ip][type] += 1;
    }

    return {
      allowed: true,
      isPremium: false,
      limit: Math.max(0, maxForType - this.ipTracker[ip][type]),
    };
  }

  getStats() {
    this._resetDailyIfNeeded();
    const db = this.readDb();
    const keys = Object.keys(db);
    const totalPoints = keys.reduce((acc, k) => acc + (Number(db[k]) || 0), 0);
    return {
      totalLicenses: keys.length,
      totalPoints,
      activeFreeIpsToday: Object.keys(this.ipTracker).length,
    };
  }
}

module.exports = LicenseService;
