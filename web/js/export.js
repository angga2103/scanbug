export function formatActiveText(items) {
  const active = items.filter((x) => x.status === 'Active');
  let txt = '=== IP AKTIF SCANBUG PRO v3.0 ===\n\n';
  for (const d of active) {
    txt += `Target: ${d.dom}\n`;
    for (const s of d.ipStats) {
      const openPorts = s.ports.filter((p) => p.ok).map((p) => `${p.port}(${p.latency}ms)`).join(', ');
      if (openPorts) {
        const tag = s.cdn || 'NON-CF';
        const ws = s.probe?.websocket ? ' [WS]' : '';
        const code = s.probe?.statusCode ? ` HTTP:${s.probe.statusCode}` : '';
        txt += `  IP: ${s.ip} [${tag}] [${s.country}] Ports: ${openPorts}${code}${ws}\n`;
      }
    }
    txt += '---------------------------------\n';
  }
  return txt;
}

export function formatCsv(items) {
  const rows = [['Domain', 'Status', 'IP', 'Country', 'CDN', 'OpenPorts', 'MinLatencyMs', 'HttpStatus', 'Server', 'WebSocket']];
  for (const d of items) {
    if (d.ipStats.length === 0) {
      rows.push([d.dom, d.status, '', '', '', '', '', '', '', '']);
      continue;
    }
    for (const s of d.ipStats) {
      const okPorts = s.ports.filter((p) => p.ok);
      const minLat = okPorts.length ? Math.min(...okPorts.map((p) => p.latency)) : '';
      rows.push([
        d.dom,
        d.status,
        s.ip,
        s.country || 'UNK',
        s.cdn || 'NON-CF',
        okPorts.map((p) => p.port).join('|'),
        minLat,
        s.probe?.statusCode || '',
        s.probe?.server || '',
        s.probe?.websocket ? 'YES' : 'NO',
      ]);
    }
  }
  return rows
    .map((r) => r.map((v) => `"${String(v ?? '').replace(/"/g, '""')}"`).join(','))
    .join('\n');
}

export function downloadFile(content, filename, mimeType = 'text/plain;charset=utf-8') {
  const blob = new Blob([content], { type: mimeType });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  URL.revokeObjectURL(url);
}
