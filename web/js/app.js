import { isIpv4, isCidr, expandCidr, isCloudflare, detectCdn } from './cdn.js';
import { formatActiveText, formatCsv, downloadFile } from './export.js';

if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  });
}

const STORAGE_KEYS = {
  settings: 'scanbug_v3_settings',
  history: 'scanbug_v3_history',
  theme: 'scanbug_v3_theme',
};

const state = {
  stop: false,
  scanning: false,
  db: [],
  currentFilter: 'all',
  searchQuery: '',
  sortBy: 'newest',
  settings: {
    url: '',
    license: '',
    threads: 10,
    timeout: 3000,
    ports: '80,443,8080,8443',
    probeHttp: true,
  },
};

const $ = (id) => document.getElementById(id);

function escapeHtml(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function getFlag(cc) {
  if (!cc || cc === 'UNK' || cc === '-' || cc.length !== 2) return '🏳️';
  return cc.toUpperCase().replace(/./g, (c) => String.fromCodePoint(c.charCodeAt(0) + 127397));
}

function showToast(msg, type = 'info') {
  const container = $('toastContainer');
  const toast = document.createElement('div');
  let icon = 'fa-info-circle text-blue-400';
  let bg = 'bg-gray-900 border-gray-800';
  if (type === 'success') icon = 'fa-check-circle text-emerald-400';
  if (type === 'error') {
    icon = 'fa-exclamation-circle text-red-400';
    bg = 'bg-red-950 border-red-900';
  }
  if (type === 'loading') icon = 'fa-circle-notch fa-spin text-emerald-300';

  const cleanMsg = escapeHtml(String(msg).replace(/(https?:\/\/[^\s]+)/g, '').trim() || 'Terjadi kesalahan koneksi');
  toast.className = `pointer-events-auto flex items-center gap-3 px-4 py-3 rounded-2xl ${bg} text-white text-[11px] font-medium shadow-2xl toast-enter w-full border`;
  toast.innerHTML = `<i class="fas ${icon} text-sm"></i><span class="flex-1 leading-snug">${cleanMsg}</span>`;
  container.appendChild(toast);

  setTimeout(() => {
    toast.classList.remove('toast-enter');
    toast.classList.add('toast-exit');
    setTimeout(() => toast.remove(), 260);
  }, 3000);
}

function applyTheme(mode) {
  const isDark = mode === 'dark';
  document.documentElement.classList.toggle('dark', isDark);
  $('themeIcon').className = isDark ? 'fas fa-sun text-yellow-400' : 'fas fa-moon';
  localStorage.setItem(STORAGE_KEYS.theme, mode);
}

function loadSettings() {
  try {
    const saved = JSON.parse(localStorage.getItem(STORAGE_KEYS.settings) || '{}');
    state.settings = { ...state.settings, ...saved };
  } catch {}
  $('setNodeUrl').value = state.settings.url;
  $('setLicense').value = state.settings.license;
  $('setThreads').value = state.settings.threads;
  $('setTimeout').value = state.settings.timeout;
  $('setPorts').value = state.settings.ports;
  $('setProbeHttp').checked = Boolean(state.settings.probeHttp);
  updateVipBadges(state.settings.license ? { isPremium: true, points: '?' } : null);
}

function saveSettings() {
  state.settings = {
    url: $('setNodeUrl').value.trim().replace(/\/$/, ''),
    license: $('setLicense').value.trim(),
    threads: Math.max(1, Math.min(50, parseInt($('setThreads').value, 10) || 10)),
    timeout: Math.max(500, Math.min(10000, parseInt($('setTimeout').value, 10) || 3000)),
    ports: $('setPorts').value.trim() || '80,443',
    probeHttp: $('setProbeHttp').checked,
  };
  localStorage.setItem(STORAGE_KEYS.settings, JSON.stringify(state.settings));
  updateVipBadges(state.settings.license ? { isPremium: true, points: '?' } : null);
  $('settingsModal').classList.add('hidden');
  showToast('Pengaturan berhasil disimpan!', 'success');
}

function updateVipBadges(auth) {
  if (auth && auth.isPremium) {
    $('freeBadge').classList.add('hidden');
    $('vipBadge').classList.remove('hidden');
    $('pointsValue').textContent = auth.points ?? '?';
  } else {
    $('freeBadge').classList.remove('hidden');
    $('vipBadge').classList.add('hidden');
    if (auth && typeof auth.limit === 'number') {
      $('freeBadge').textContent = `Gratis (Sisa ${auth.limit})`;
    }
  }
}

function parseTargets(rawText) {
  const lines = rawText
    .split(/[\r\n,]+/)
    .map((s) => s.trim().replace(/^https?:\/\//i, '').replace(/\/.*$/, ''))
    .filter(Boolean);

  const expanded = [];
  for (const line of lines) {
    if (isCidr(line)) {
      expanded.push(...expandCidr(line, 256));
    } else {
      expanded.push(line);
    }
  }
  return [...new Set(expanded)];
}

function updateTargetCount() {
  const count = parseTargets($('domainsInput').value).length;
  $('targetCountLabel').textContent = `${count} target siap dipindai`;
}

function updateStats(doneCount, totalCount) {
  const activeItems = state.db.filter((x) => x.status === 'Active');
  const cfIpCount = new Set(
    activeItems.flatMap((x) => x.ipStats.filter((s) => s.isCf && s.ports.some((p) => p.ok)).map((s) => s.ip))
  ).size;
  const wsOrCdnCount = activeItems.filter((x) =>
    x.ipStats.some((s) => s.probe?.websocket || Boolean(s.cdn))
  ).length;

  $('statTotal').textContent = state.db.length;
  $('statActive').textContent = activeItems.length;
  $('statCf').textContent = cfIpCount;
  $('statWs').textContent = wsOrCdnCount;

  const pct = totalCount > 0 ? Math.round((doneCount / totalCount) * 100) : 0;
  $('progressBar').style.width = `${pct}%`;
  $('progressText').textContent = `${doneCount} / ${totalCount} (${pct}%)`;
}

function getMinLatency(item) {
  const latencies = item.ipStats
    .flatMap((s) => s.ports.filter((p) => p.ok && p.latency >= 0).map((p) => p.latency));
  return latencies.length ? Math.min(...latencies) : Number.MAX_SAFE_INTEGER;
}

function renderResults() {
  const q = state.searchQuery.toLowerCase();
  let filtered = state.db.filter((d) => {
    const hasAct = d.status === 'Active';
    const hasCf = d.ipStats.some((s) => s.isCf);
    const hasOtherCdn = d.ipStats.some((s) => s.cdn && s.cdn !== 'Cloudflare');
    const hasWs = d.ipStats.some((s) => s.probe?.websocket);

    if (state.currentFilter === 'active' && !hasAct) return false;
    if (state.currentFilter === 'cf' && (!hasCf || !hasAct)) return false;
    if (state.currentFilter === 'cdn' && (!hasOtherCdn || !hasAct)) return false;
    if (state.currentFilter === 'non-cf' && (hasCf || !hasAct)) return false;
    if (state.currentFilter === 'ws' && !hasWs) return false;

    if (!q) return true;
    const hay = [
      d.dom,
      ...d.ipStats.map((s) => `${s.ip} ${s.country} ${s.cdn || ''} ${s.probe?.server || ''}`),
    ]
      .join(' ')
      .toLowerCase();
    return hay.includes(q);
  });

  if (state.sortBy === 'latency') {
    filtered = [...filtered].sort((a, b) => getMinLatency(a) - getMinLatency(b));
  } else if (state.sortBy === 'active') {
    filtered = [...filtered].sort((a, b) => (b.status === 'Active') - (a.status === 'Active'));
  } else {
    filtered = [...filtered].reverse();
  }

  const list = $('resultList');
  if (filtered.length === 0) {
    list.innerHTML = `<div class="text-center py-12 text-xs opacity-50">Tidak ada hasil yang sesuai filter.</div>`;
    return;
  }

  list.innerHTML = filtered
    .map((d) => {
      const isActive = d.status === 'Active';
      const rows = d.ipStats.length
        ? d.ipStats
            .map((s) => {
              const flag = getFlag(s.country);
              const cdnBadge = s.cdn
                ? `<span class="text-[8px] px-1.5 py-0.5 rounded font-bold uppercase tracking-wider bg-orange-500/15 text-orange-600 dark:text-orange-400 border border-orange-500/20">${escapeHtml(s.cdn)}</span>`
                : '';
              const wsBadge = s.probe?.websocket
                ? `<span class="text-[8px] px-1.5 py-0.5 rounded font-bold uppercase tracking-wider bg-purple-500/15 text-purple-600 dark:text-purple-400 border border-purple-500/20">WS</span>`
                : '';
              const httpBadge = s.probe?.statusCode
                ? `<span class="text-[8px] px-1.5 py-0.5 rounded font-bold bg-blue-500/15 text-blue-600 dark:text-blue-400">HTTP ${s.probe.statusCode}</span>`
                : '';
              const serverLine = s.probe?.server
                ? `<div class="text-[9px] opacity-60 truncate max-w-[180px] mt-0.5">Server: ${escapeHtml(s.probe.server)}</div>`
                : '';
              const portsHtml = s.ports
                .map((p) => {
                  const cls = p.ok
                    ? p.latency < 250
                      ? 'ping-fast'
                      : p.latency < 600
                        ? 'ping-med'
                        : 'ping-slow'
                    : 'bg-gray-500/10 opacity-40';
                  return `<div class="px-2 py-0.5 rounded text-[10px] font-bold ${cls}">${p.port}${p.ok ? ` <span class="font-normal opacity-80">${p.latency}ms</span>` : ''}</div>`;
                })
                .join('');

              return `
                <div class="flex justify-between items-start gap-2 py-2 border-b border-gray-500/10 last:border-0">
                  <div class="min-w-0">
                    <div class="text-[11px] font-mono select-all font-bold flex items-center flex-wrap gap-1">
                      ${escapeHtml(s.ip)} ${cdnBadge} ${wsBadge} ${httpBadge}
                    </div>
                    <div class="text-[9px] opacity-60 mt-0.5 font-bold uppercase tracking-wider">${flag} ${escapeHtml(s.country || 'UNK')}${s.isp ? ` · ${escapeHtml(s.isp)}` : ''}</div>
                    ${serverLine}
                  </div>
                  <div class="flex gap-1 flex-wrap justify-end max-w-[50%]">${portsHtml}</div>
                </div>`;
            })
            .join('')
        : `<div class="text-[10px] opacity-50 py-1">Tidak ada record DNS A ditemukan.</div>`;

      return `
        <div class="glass-card p-3.5">
          <div class="flex justify-between items-center mb-2.5 gap-2">
            <div class="font-bold text-xs truncate font-mono">${escapeHtml(d.dom)}</div>
            <span class="text-[9px] font-bold px-2 py-0.5 rounded-md uppercase tracking-widest ${isActive ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400' : 'bg-gray-500/15 opacity-60'}">
              ${d.status}
            </span>
          </div>
          <div class="rounded-xl p-2.5" style="background: var(--bg-soft);">${rows}</div>
        </div>`;
    })
    .join('');
}

function saveHistorySnapshot(totalTargets) {
  if (!state.db.length) return;
  const activeCount = state.db.filter((x) => x.status === 'Active').length;
  const cfCount = state.db.filter((x) => x.status === 'Active' && x.ipStats.some((s) => s.isCf)).length;
  const entry = {
    id: Date.now(),
    date: new Date().toLocaleString('id-ID'),
    totalTargets,
    activeCount,
    cfCount,
    sample: state.db.slice(0, 3).map((x) => x.dom),
    results: state.db,
  };
  let history = [];
  try {
    history = JSON.parse(localStorage.getItem(STORAGE_KEYS.history) || '[]');
  } catch {}
  history.unshift(entry);
  localStorage.setItem(STORAGE_KEYS.history, JSON.stringify(history.slice(0, 15)));
  renderHistory();
}

function renderHistory() {
  let history = [];
  try {
    history = JSON.parse(localStorage.getItem(STORAGE_KEYS.history) || '[]');
  } catch {}
  const el = $('historyList');
  if (!history.length) {
    el.innerHTML = `<div class="text-center py-12 text-xs opacity-50">Belum ada riwayat scan tersimpan.</div>`;
    return;
  }
  el.innerHTML = history
    .map(
      (h, idx) => `
      <div class="glass-card p-3.5 flex justify-between items-center gap-3">
        <div class="min-w-0">
          <div class="text-xs font-bold truncate">${escapeHtml(h.sample.join(', '))}</div>
          <div class="text-[10px] opacity-60 mt-0.5">${escapeHtml(h.date)} · ${h.totalTargets} target · <span class="text-emerald-500 font-bold">${h.activeCount} aktif</span> · ${h.cfCount} CF</div>
        </div>
        <button data-load-history="${idx}" class="px-3 py-1.5 rounded-lg bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 text-[10px] font-bold whitespace-nowrap">
          Buka
        </button>
      </div>`
    )
    .join('');

  el.querySelectorAll('[data-load-history]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const item = history[Number(btn.dataset.loadHistory)];
      if (!item) return;
      state.db = item.results || [];
      updateStats(state.db.length, state.db.length);
      renderResults();
      switchView('viewResults');
      showToast('Riwayat dimuat ke tab Hasil', 'info');
    });
  });
}

function switchView(viewId) {
  ['viewHome', 'viewResults', 'viewHistory'].forEach((id) => {
    $(id).classList.toggle('hidden', id !== viewId);
  });
  document.querySelectorAll('.nav-item').forEach((btn) => {
    const active = btn.dataset.view === viewId;
    btn.classList.toggle('text-emerald-500', active);
    btn.classList.toggle('opacity-50', !active);
  });
  if (viewId === 'viewHistory') renderHistory();
}

function triggerPremiumModal(message) {
  const el = $('modalMessage');
  if (message) {
    el.textContent = String(message).replace(/(https?:\/\/[^\s]+)/g, '').trim();
    el.classList.remove('hidden');
  } else {
    el.classList.add('hidden');
  }
  $('premiumModal').classList.remove('hidden');
}

async function resolveDomainIps(target, baseUrl) {
  if (isIpv4(target)) return [target];
  try {
    const r = await fetch(`https://dns.google/resolve?name=${encodeURIComponent(target)}&type=A`);
    const j = await r.json();
    if (Array.isArray(j.Answer)) {
      const ips = j.Answer.filter((a) => a.type === 1).map((a) => a.data);
      if (ips.length) return ips;
    }
  } catch {}
  if (baseUrl) {
    try {
      const r = await fetch(`${baseUrl}/dns?host=${encodeURIComponent(target)}`);
      const j = await r.json();
      if (Array.isArray(j.ips)) return j.ips;
    } catch {}
  }
  return [];
}

async function startScan() {
  const targets = parseTargets($('domainsInput').value);
  if (!targets.length) return showToast('Isi minimal 1 target domain atau IP!', 'error');

  const baseUrl = state.settings.url;
  if (!baseUrl) {
    $('settingsModal').classList.remove('hidden');
    return showToast('Isi URL Server API di Pengaturan dulu!', 'error');
  }

  const ports = state.settings.ports
    .split(',')
    .map((p) => parseInt(p.trim(), 10))
    .filter((p) => p >= 1 && p <= 65535);
  if (!ports.length) return showToast('Target Port tidak valid!', 'error');

  const batchId = `SCAN-${Date.now()}`;
  const queue = [...targets];
  const totalCount = targets.length;
  let doneCount = 0;
  let accessDenied = false;

  state.stop = false;
  state.scanning = true;
  state.db = [];
  updateStats(0, totalCount);
  $('resultList').innerHTML = '';
  $('fabStart').classList.add('hidden');
  $('fabStop').classList.remove('hidden');
  $('statusBadge').textContent = 'SCANNING';
  $('statusBadge').classList.add('text-emerald-500');
  switchView('viewResults');

  const worker = async () => {
    while (queue.length && !state.stop && !accessDenied) {
      const target = queue.shift();
      const ips = await resolveDomainIps(target, baseUrl);
      const ipStats = [];

      for (const ip of ips) {
        if (state.stop || accessDenied) break;
        try {
          const tcpUrl = `${baseUrl}/tcp?ip=${encodeURIComponent(ip)}&ports=${ports.join(',')}&timeout=${state.settings.timeout}&key=${encodeURIComponent(state.settings.license)}&batch=${batchId}`;
          const res = await fetch(tcpUrl);
          const json = await res.json();

          if (res.status === 403 || (json.auth && !json.auth.allowed)) {
            accessDenied = true;
            triggerPremiumModal(json.error);
            break;
          }
          if (json.auth) updateVipBadges(json.auth);

          const openPorts = (json.results || []).filter((p) => p.ok);
          let probe = null;
          if (state.settings.probeHttp && openPorts.length > 0) {
            const preferredPort = openPorts.find((p) => p.port === 443 || p.port === 80)?.port || openPorts[0].port;
            const proto = preferredPort === 443 || preferredPort === 8443 ? 'https' : 'http';
            try {
              const pRes = await fetch(
                `${baseUrl}/probe?host=${encodeURIComponent(target)}&port=${preferredPort}&protocol=${proto}&timeout=${state.settings.timeout}&key=${encodeURIComponent(state.settings.license)}&batch=${batchId}`
              );
              if (pRes.ok) probe = await pRes.json();
            } catch {}
          }

          ipStats.push({
            ip,
            country: json.country || 'UNK',
            isp: json.isp || '',
            cdn: json.cdn || probe?.cdn || detectCdn(ip),
            isCf: Boolean(json.isCf || isCloudflare(ip)),
            ports: json.results || [],
            probe,
          });
        } catch {
          ipStats.push({
            ip,
            country: 'ERR',
            isp: '',
            cdn: detectCdn(ip),
            isCf: isCloudflare(ip),
            ports: [],
            probe: null,
          });
        }
      }

      if (accessDenied) break;
      const anyOk = ipStats.some((s) => s.ports.some((p) => p.ok));
      state.db.push({ dom: target, ipStats, status: anyOk ? 'Active' : 'Dead' });
      doneCount++;
      updateStats(doneCount, totalCount);
      renderResults();
    }
  };

  await Promise.all(Array.from({ length: state.settings.threads }, worker));

  state.scanning = false;
  $('fabStart').classList.remove('hidden');
  $('fabStop').classList.add('hidden');
  $('statusBadge').textContent = state.stop ? 'STOPPED' : 'DONE';
  $('statusBadge').classList.remove('text-emerald-500');

  if (state.db.length > 0) saveHistorySnapshot(totalCount);
  if (!accessDenied && !state.stop) showToast('Pemindaian selesai!', 'success');
}

async function grabSubdomains() {
  const targets = parseTargets($('domainsInput').value).filter((t) => !isIpv4(t));
  if (!targets.length) return showToast('Masukkan domain utama terlebih dahulu!', 'error');
  const baseUrl = state.settings.url;
  if (!baseUrl) {
    $('settingsModal').classList.remove('hidden');
    return showToast('Isi URL Server API di Pengaturan dulu!', 'error');
  }

  const btn = $('btnGrabSub');
  const ori = btn.innerHTML;
  btn.innerHTML = '<i class="fas fa-circle-notch fa-spin"></i> Loading...';
  btn.disabled = true;
  showToast('Mengambil subdomain dari 6 sumber intelijen...', 'loading');

  const batchId = `GRAB-${Date.now()}`;
  const found = [];

  for (const domain of targets) {
    try {
      const res = await fetch(
        `${baseUrl}/subdomain?domain=${encodeURIComponent(domain)}&key=${encodeURIComponent(state.settings.license)}&batch=${batchId}`
      );
      const json = await res.json();
      if (res.status === 403 || (json.auth && !json.auth.allowed)) {
        triggerPremiumModal(json.error);
        break;
      }
      if (json.auth) updateVipBadges(json.auth);
      if (Array.isArray(json.subdomains)) found.push(...json.subdomains);
    } catch {
      showToast(`Gagal menghubungi server untuk ${domain}`, 'error');
    }
  }

  if (found.length) {
    const merged = [...new Set([...parseTargets($('domainsInput').value), ...found])];
    $('domainsInput').value = merged.join('\n');
    updateTargetCount();
    showToast(`Berhasil menemukan ${found.length} subdomain!`, 'success');
  } else {
    showToast('Tidak ada subdomain baru ditemukan.', 'info');
  }

  btn.innerHTML = ori;
  btn.disabled = false;
}

async function testServerConnection() {
  const url = $('setNodeUrl').value.trim().replace(/\/$/, '');
  const key = $('setLicense').value.trim();
  const info = $('serverHealthInfo');
  if (!url) return showToast('Masukkan URL Server API dulu!', 'error');

  info.classList.remove('hidden');
  info.textContent = 'Menghubungi server...';
  const t0 = performance.now();
  try {
    const hRes = await fetch(`${url}/health`);
    const health = await hRes.json();
    const ms = Math.round(performance.now() - t0);
    let extra = '';
    try {
      const sRes = await fetch(`${url}/status?key=${encodeURIComponent(key)}`);
      const st = await sRes.json();
      if (st.isPremium) {
        extra = ` · VIP (${st.points} poin)`;
        updateVipBadges(st);
      } else if (st.limits) {
        extra = ` · Gratis (Grab:${st.limits.grab}, Scan:${st.limits.scan})`;
      } else if (st.error) {
        extra = ` · ${st.error}`;
      }
    } catch {}
    info.textContent = `Online v${health.version || '?'} (${ms}ms)${extra}`;
    showToast('Koneksi server API berhasil!', 'success');
  } catch {
    info.textContent = 'Gagal terhubung ke server API.';
    showToast('Server API tidak dapat dijangkau', 'error');
  }
}

// Event bindings
window.addEventListener('DOMContentLoaded', () => {
  applyTheme(localStorage.getItem(STORAGE_KEYS.theme) || 'dark');
  loadSettings();
  updateTargetCount();

  $('btnThemeToggle').addEventListener('click', () => {
    const next = document.documentElement.classList.contains('dark') ? 'light' : 'dark';
    applyTheme(next);
  });

  $('domainsInput').addEventListener('input', updateTargetCount);
  $('clearBtn').addEventListener('click', () => {
    $('domainsInput').value = '';
    updateTargetCount();
    showToast('Daftar target dibersihkan');
  });

  $('btnDedupe').addEventListener('click', () => {
    const cleaned = parseTargets($('domainsInput').value);
    $('domainsInput').value = cleaned.join('\n');
    updateTargetCount();
    showToast(`Dirapikan: ${cleaned.length} target unik`, 'success');
  });

  $('fileImport').addEventListener('change', async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const content = await file.text();
    const merged = [...new Set([...parseTargets($('domainsInput').value), ...parseTargets(content)])];
    $('domainsInput').value = merged.join('\n');
    updateTargetCount();
    showToast(`Impor selesai (${merged.length} target)`, 'success');
    e.target.value = '';
  });

  $('btnGrabSub').addEventListener('click', grabSubdomains);
  $('fabStart').addEventListener('click', startScan);
  $('fabStop').addEventListener('click', () => {
    state.stop = true;
    showToast('Menghentikan pemindaian...', 'error');
  });

  $('btnSettings').addEventListener('click', () => $('settingsModal').classList.remove('hidden'));
  $('btnCloseSettings').addEventListener('click', () => $('settingsModal').classList.add('hidden'));
  $('btnSaveSettings').addEventListener('click', saveSettings);
  $('btnTestServer').addEventListener('click', testServerConnection);
  $('btnClosePremium').addEventListener('click', () => $('premiumModal').classList.add('hidden'));

  document.querySelectorAll('.nav-item').forEach((btn) => {
    btn.addEventListener('click', () => switchView(btn.dataset.view));
  });

  document.querySelectorAll('.filter-tab').forEach((btn) => {
    btn.addEventListener('click', () => {
      state.currentFilter = btn.dataset.filter;
      document.querySelectorAll('.filter-tab').forEach((b) => {
        b.classList.toggle('tab-active', b === btn);
        b.classList.toggle('tab-inactive', b !== btn);
      });
      renderResults();
    });
  });

  $('searchInput').addEventListener('input', (e) => {
    state.searchQuery = e.target.value.trim();
    renderResults();
  });

  $('sortSelect').addEventListener('change', (e) => {
    state.sortBy = e.target.value;
    renderResults();
  });

  $('btnClearHistory').addEventListener('click', () => {
    localStorage.removeItem(STORAGE_KEYS.history);
    renderHistory();
    showToast('Riwayat dihapus');
  });

  $('btnCopyActive').addEventListener('click', async () => {
    const active = state.db.filter((x) => x.status === 'Active');
    if (!active.length) return showToast('Belum ada IP aktif!', 'error');
    await navigator.clipboard.writeText(formatActiveText(state.db));
    showToast('Daftar IP aktif disalin ke clipboard!', 'success');
  });

  $('btnExportTxt').addEventListener('click', () => {
    if (!state.db.length) return showToast('Belum ada hasil untuk diekspor!', 'error');
    downloadFile(formatActiveText(state.db), `scanbug-active-${Date.now()}.txt`);
    showToast('File TXT diunduh', 'success');
  });

  $('btnExportCsv').addEventListener('click', () => {
    if (!state.db.length) return showToast('Belum ada hasil untuk diekspor!', 'error');
    downloadFile(formatCsv(state.db), `scanbug-results-${Date.now()}.csv`, 'text/csv;charset=utf-8');
    showToast('File CSV diunduh', 'success');
  });

  $('btnShareData').addEventListener('click', async () => {
    if (!state.db.length) return showToast('Lakukan scan terlebih dahulu!', 'error');
    const txt = formatActiveText(state.db);
    if (navigator.share) {
      navigator.share({ title: 'Scanbug Pro v3.0', text: txt }).catch(() => {});
    } else {
      await navigator.clipboard.writeText(txt);
      showToast('Teks disalin (browser tidak mendukung Share)', 'info');
    }
  });
});
