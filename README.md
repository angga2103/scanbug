# 🚀 Scanbug Pro v3.1 (Android APK — Full Free Edition)

**Scanbug Pro v3.1** adalah aplikasi Android native (*standalone*) untuk **Bug Hunting, Subdomain Discovery Otomatis, Port Scanning, Deteksi Multi-CDN, dan HTTP/TLS/WebSocket Probing** yang berjalan **100% gratis langsung menggunakan koneksi data seluler atau Wi-Fi HP tanpa butuh VPS, tanpa lisensi, dan tanpa limit harian**.

---

## ✨ Fitur Utama v3.1

- **⚡ 100% Gratis & Tanpa VPS:** Semua proses DNS, TCP socket, HTTP/TLS SNI probe, dan subdomain finder berjalan langsung dari koneksi internet HP Anda — lebih akurat untuk menguji *bug host* pada jaringan operator seluler.
- **🎯 Alur Serba Otomatis (1 Tombol SCAN):**
  - Cukup masukkan **Domain**, **IPv4**, **`IP:Port`**, atau **CIDR (`104.16.132.0/29`)** lalu tekan **Mulai Scan Otomatis**.
  - Jika input berupa **IP / CIDR**, langsung dipindai tanpa pesan error.
  - Jika input berupa **Domain** dan opsi **Auto Cari Subdomain** aktif, domain utama langsung dipindai terlebih dahulu sambil otomatis mencari & memindai subdomain di latar belakang.
- **🌐 3-Lapis DNS Resolver + CNAME:** System DNS → Cloudflare DoH → Google DoH + pembacaan record CNAME untuk ketangguhan maksimal di jaringan seluler.
- **🔐 Real TLS/SNI + HTTP/WebSocket Prober:** Mengirim SNI hostname yang benar (mendukung **Custom SNI** di Setting), menampilkan status HTTP (`200 / 301 / 403 / 101`), header `Server`, `CF-Ray`, serta badge **WS** dan multi-CDN (**Cloudflare, Fastly, CloudFront, Akamai**).
- **📊 Filter, Pencarian, Riwayat & Export:** Filter cepat (`SEMUA / ACTIVE / CLOUDFLARE / CDN LAIN / NON-CF / WS READY`), urutkan ping tercepat, riwayat scan tersimpan lokal, salin aktif, export **CSV**, dan **Share** native.
- **❤️ Halaman Info Developer & Donasi Sukarela QRIS:** Dilengkapi QRIS tertanam offline di aplikasi (bisa zoom fullscreen & simpan/bagikan) serta tombol salin DANA & chat WhatsApp Support.

---

## 📂 Struktur Proyek

```text
scanbug/
├── .github/workflows/
│   ├── ci.yml                  # Flutter analyze & unit/widget tests
│   └── build-apk.yml           # Auto-build APK (Universal + Split ABI) & Release
├── mobile/                     # Source code aplikasi Android (Flutter)
│   ├── assets/images/qris.jpeg # Aset QRIS offline di dalam APK
│   └── lib/                    # Clean Architecture (Domain / Data / UI MVVM)
├── qris.jpeg
└── README.md
```

---

## 📥 Build & Unduh APK

Setiap push ke branch `main` otomatis menjalankan workflow **Build Android APK** dan menghasilkan artifact **`scanbug-pro-apks`**:
- `ScanbugPro-v3.1.0-universal.apk` *(cocok untuk semua HP Android)*
- `ScanbugPro-v3.1.0-arm64-v8a.apk` *(HP Android 64-bit, ukuran lebih ringan)*
- `ScanbugPro-v3.1.0-armeabi-v7a.apk` *(HP Android 32-bit)*
- `ScanbugPro-v3.1.0-x86_64.apk` *(Emulator / x86)*
- `SHA256SUMS.txt`

---

## ☕ Dukungan & Donasi Sukarela

Aplikasi ini sepenuhnya **gratis tanpa batasan**. Jika bermanfaat, Anda dapat mendukung pengembangan secara sukarela melalui:

- 💳 **DANA / E-Wallet:** `081775700114` (A.N. Mas Angga / Ansor)
- 📱 **WhatsApp Support:** `081775700114`
- 📱 **QRIS (GPN):**

<p align="center">
  <img src="qris.jpeg" alt="QRIS Donasi Mas Angga Store" width="300">
</p>
<p align="center"><b>MAS ANGGA STORE, PULSA & INTERNET</b></p>
