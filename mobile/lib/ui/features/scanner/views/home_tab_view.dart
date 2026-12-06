import 'package:flutter/material.dart';

import '../view_models/scanner_view_model.dart';

class HomeTabView extends StatefulWidget {
  const HomeTabView({
    super.key,
    required this.viewModel,
    required this.onNotify,
    required this.onStartScan,
  });

  final ScannerViewModel viewModel;
  final void Function(String message, {bool isError}) onNotify;
  final VoidCallback onStartScan;

  @override
  State<HomeTabView> createState() => _HomeTabViewState();
}

class _HomeTabViewState extends State<HomeTabView> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.viewModel.rawInput);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _syncControllerFromVm() {
    if (_controller.text != widget.viewModel.rawInput) {
      _controller.text = widget.viewModel.rawInput;
      _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        _syncControllerFromVm();
        final net = vm.networkInfo;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.network_check_rounded, size: 18, color: cs.primary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '100% Gratis • Langsung Koneksi HP',
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            net == null
                                ? 'Ketuk tombol cek untuk melihat IP & Operator HP'
                                : net.ok
                                    ? '${net.ip} • ${net.isp.isEmpty ? net.country : net.isp}'
                                    : (net.error ?? 'Koneksi offline'),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cek IP & Operator HP',
                      onPressed: vm.isCheckingNetwork ? null : vm.refreshDeviceNetwork,
                      icon: vm.isCheckingNetwork
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MASUKKAN DOMAIN, IP, ATAU CIDR',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _controller,
                      maxLines: 5,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                      decoration: const InputDecoration(
                        hintText:
                            'Bebas campur domain, IP, atau CIDR (1 per baris):\ncloudflare.com\n104.16.132.229\n104.16.132.0/29',
                      ),
                      onChanged: vm.setRawInput,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '${vm.parsedTargetCount} target terdeteksi',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            vm.setRawInput('cloudflare.com\n104.16.132.229\n1.1.1.1');
                            widget.onNotify('Contoh target dimasukkan');
                          },
                          child: const Text('Contoh', style: TextStyle(fontSize: 11)),
                        ),
                        TextButton(
                          onPressed: () {
                            vm.dedupeInput();
                            widget.onNotify('Target dirapikan & duplikat dihapus');
                          },
                          child: const Text('Rapikan', style: TextStyle(fontSize: 11)),
                        ),
                        TextButton(
                          onPressed: () {
                            vm.setRawInput('');
                            widget.onNotify('Input dibersihkan');
                          },
                          style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                          child: const Text('Clear', style: TextStyle(fontSize: 11)),
                        ),
                      ],
                    ),
                    const Divider(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Auto Cari Subdomain (Otomatis)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Aktif otomatis untuk domain; dilewati otomatis jika input IP/CIDR',
                        style: TextStyle(fontSize: 10.5),
                      ),
                      value: vm.settings.autoSubdomain,
                      onChanged: vm.isScanning ? null : vm.toggleAutoSubdomain,
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: vm.isScanning ? vm.stopScan : widget.onStartScan,
                        style: FilledButton.styleFrom(
                          backgroundColor: vm.isScanning ? Colors.redAccent : cs.primary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        icon: Icon(vm.isScanning ? Icons.stop_rounded : Icons.radar_rounded),
                        label: Text(
                          vm.isScanning ? 'Hentikan Pemindaian' : 'Mulai Scan Otomatis',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _StatCard(label: 'TOTAL', value: '${vm.results.length}', color: cs.onSurface),
                const SizedBox(width: 8),
                _StatCard(
                  label: 'ACTIVE',
                  value: '${vm.activeCount}',
                  color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                ),
                const SizedBox(width: 8),
                _StatCard(label: 'CF IPs', value: '${vm.activeCfIpCount}', color: Colors.orange),
                const SizedBox(width: 8),
                _StatCard(
                  label: 'WS/CDN',
                  value: '${vm.wsOrCdnActiveCount}',
                  color: Colors.purpleAccent,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'EXPORT & BAGIKAN HASIL',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final msg = await vm.copyActiveToClipboard();
                              widget.onNotify(msg, isError: vm.activeCount == 0);
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Salin Aktif', style: TextStyle(fontSize: 11)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final msg = await vm.shareReport(asCsv: true);
                              widget.onNotify(msg, isError: vm.results.isEmpty);
                            },
                            icon: const Icon(Icons.table_chart_rounded, size: 16),
                            label: const Text('Export CSV', style: TextStyle(fontSize: 11)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonalIcon(
                        onPressed: () async {
                          final msg = await vm.shareReport(asCsv: false);
                          widget.onNotify(msg, isError: vm.results.isEmpty);
                        },
                        icon: const Icon(Icons.share_rounded, size: 16),
                        label: const Text('Bagikan Ringkasan Hasil'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
