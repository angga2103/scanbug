# 🚀 Scanbug Pro v3.0 (Android APK + Web PWA + Node.js API)

[![CI Verification](https://github.com/angga2103/scanbug/actions/workflows/ci.yml/badge.svg)](https://github.com/angga2103/scanbug/actions/workflows/ci.yml)
[![Build Android APK](https://github.com/angga2103/scanbug/actions/workflows/build-apk.yml/badge.svg)](https://github.com/angga2103/scanbug/actions/workflows/build-apk.yml)

**Scanbug Pro v3.0** adalah versi pengembangan dan perapihan menyeluruh dari proyek **Scanner Pro v2.7 (tanilink/Scanbug)**. Kini hadir dengan arsitektur monorepo yang rapi, perbaikan celah keamanan kritis, **aplikasi Android native (APK)** dengan **Mode Lokal tanpa VPS**, **HTTP/WebSocket Bug Host Prober**, deteksi **Multi-CDN**, serta **GitHub Actions CI/CD otomatis untuk build APK**.

---

## ✨ Peningkatan & Fitur Baru di v3.0

### 📱 Aplikasi Android Native (`mobile/` — Flutter APK)
- **Dual Engine Mode:**
  - **Mode Lokal (Direct / Tanpa VPS):** Menjalankan DNS lookup, TCP port scan, HTTP/HTTPS/WebSocket Bug Probe, GeoIP, dan 6-source Subdomain Grabber **langsung dari perangkat Android** tanpa perlu menyewa VPS.
  - **Mode Server VPS API:** Terhubung penuh dengan backend Node.js v3.0 & sistem lisensi poin VIP.
- **Multi-Source Subdomain Grabber (6 Sumber Paralel):** JLDC Anubis, crt.sh, AlienVault OTX, ThreatMiner, HackerTarget, dan RapidDNS.
- **Support Domain, IPv4 & CIDR Expansion:** Mendukung input gabungan domain, IP mentah (`104.16.132.229`), hingga rentang CIDR (`104.16.132.0/28`).
- **HTTP / WebSocket Bug Host Probe:** Mengecek kode status HTTP (`200`, `101 WS`, `403`, `301`), header `Server`, `CF-Ray`, serta kesiapan upgrade `WebSocket`.
- **Deteksi Multi-CDN Akurat:** Otomatis mengenali **Cloudflare, Fastly, CloudFront, dan Akamai** (dari IP CIDR maupun HTTP headers).
- **UI Modern Material 3:** Dark/Light Mode, progress bar real-time, pencarian & pengurutan (Terbaru / Ping Tercepat / Aktif), filter chip (`SEMUA`, `ACTIVE`, `CLOUDFLARE`, `CDN LAIN`, `NON-CF`, `WS READY`), riwayat scan tersimpan, serta **Export TXT/CSV & Share native**.

### 🌐 Web PWA v3.0 (`web/`)
- Kode dipisah modular (`web/index.html`, `web/css/style.css`, `web/js/app.js`, `web/js/cdn.js`, `web/js/export.js`, `web/sw.js`).
- Semua bug v2.7 diperbaiki: counter **CF IPs** & **progress bar** kini aktif real-time, seluruh setting (`threads`, `timeout`, `ports`, `probeHttp`, `theme`) tersimpan ke `localStorage`, proteksi XSS, impor file `.txt`, dan tombol **Tes API**.

### ⚙️ Backend Node.js & Telegram Admin Bot (`backend/`)
- Dipisahkan bersih dari `install.sh` ke modul terstruktur (`src/services/`, `src/utils/`) + automated test (`npm test`).
- **Perbaikan Keamanan Kritis:** Menghapus celah *Command Injection* (`exec("curl ...")`) dan menggantinya dengan `axios` + validasi domain/IP/port ketat.
- **Endpoint Baru:** `GET /health`, `GET /status`, `GET /dns`, `GET /probe` (HTTP/WS/SNI), serta penyempurnaan `/subdomain` (6 sumber) dan `/tcp` (GeoIP cache + multi-CDN + custom timeout).
- **Telegram Admin Panel v3.0:** Tambahan fitur **Top-up Poin**, **Statistik Server**, dan **Clear Cache** langsung dari Telegram.

---

## 📂 Struktur Proyek

```text
scanbug/
├── .github/workflows/
│   ├── build-apk.yml     # Auto-build APK (Universal + Split-per-ABI) & GitHub Release
│   └── ci.yml            # Unit test backend & Flutter analyze/test
├── backend/              # Server API Node.js + Telegram Admin Bot
├── web/                  # Aplikasi Web PWA v3.0
├── mobile/               # Source code Android APK (Flutter)
├── install.sh            # One-Click VPS Auto-Installer (Ubuntu/Debian)
└── qris.jpeg             # QRIS donasi proyek asli
```

---

## 📥 Download Android APK (GitHub Actions)

Setiap push ke `main` otomatis membangun file APK melalui workflow **Build Android APK**:
1. Buka tab **Actions** → pilih workflow **Build Android APK** terbaru yang berstatus hijau.
2. Unduh artifact **`scanbug-pro-apks`** yang berisi:
   - `ScanbugPro-v3.0.0-universal.apk` (kompatibel di semua perangkat Android)
   - `ScanbugPro-v3.0.0-arm64-v8a.apk` (Android modern 64-bit, ukuran lebih kecil)
   - `ScanbugPro-v3.0.0-armeabi-v7a.apk` (Android 32-bit)
   - `ScanbugPro-v3.0.0-x86_64.apk` (Emulator/x86)
   - `SHA256SUMS.txt`
3. Untuk menerbitkan ke halaman **Releases**, cukup buat tag baru (misal `git tag v3.0.0 && git push origin v3.0.0`) atau jalankan `workflow_dispatch` dengan opsi `create_release: true`.

---

## 🛠️ Instalasi Backend VPS (Auto-Installer)

```bash
bash <(curl -Ls https://raw.githubusercontent.com/angga2103/scanbug/main/install.sh)
```

Atau jalankan secara lokal untuk pengembangan:

```bash
cd backend
cp .env.example .env
npm install
npm test
npm start
```

---

## ☕ Kredit & Donasi

Berbasis dari karya asli **Scanner Pro v2.7** oleh Mas Angga/Ansor (`tanilink/Scanbug`), dirapikan dan dikembangkan ke **Scanbug Pro v3.0**.

<p align="center">
  <img src="qris.jpeg" alt="QRIS Donasi" width="300">
</p>
