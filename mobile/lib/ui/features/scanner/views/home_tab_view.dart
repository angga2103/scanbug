import 'package:flutter/material.dart';

import '../../../../domain/models/app_settings.dart';
import '../view_models/scanner_view_model.dart';

class HomeTabView extends StatefulWidget {
  const HomeTabView({
    super.key,
    required this.viewModel,
    required this.onNotify,
    required this.onOpenResults,
  });

  final ScannerViewModel viewModel;
  final void Function(String message, {bool isError}) onNotify;
  final VoidCallback onOpenResults;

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

    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        _syncControllerFromVm();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          vm.settings.engineMode == EngineMode.local
                              ? Icons.bolt_rounded
                              : Icons.cloud_done_rounded,
                          size: 18,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            vm.settings.engineMode == EngineMode.local
                                ? 'Mode Lokal (Langsung dari Perangkat — Gratis & Unlimited)'
                                : 'Mode Server VPS (${vm.settings.vpsUrl.isEmpty ? "Belum diatur" : vm.settings.vpsUrl})',
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                    if (vm.authInfo != null && vm.settings.engineMode == EngineMode.vps) ...[
                      const SizedBox(height: 6),
                      Text(
                        vm.authInfo!.isPremium
                            ? 'VIP Aktif • Sisa ${vm.authInfo!.points ?? 0} Poin'
                            : 'Mode Gratis VPS • Sisa limit: ${vm.authInfo!.freeLimitRemaining ?? 0}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.amber.shade600,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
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
                    Row(
                      children: [
                        Text(
                          'TARGET DOMAIN / IP / CIDR',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                        ),
                        const Spacer(),
                        FilledButton.tonalIcon(
                          onPressed: vm.isGrabbing
                              ? null
                              : () async {
                                  final msg = await vm.grabSubdomains();
                                  widget.onNotify(msg);
                                },
                          icon: vm.isGrabbing
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.radar_rounded, size: 16),
                          label: Text(vm.isGrabbing ? 'Grabbing...' : 'Grab Subs'),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _controller,
                      maxLines: 6,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                      decoration: const InputDecoration(
                        hintText: 'Masukkan 1 target per baris:\nudemy.com\n104.16.132.229\n104.16.132.0/29',
                      ),
                      onChanged: vm.setRawInput,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '${vm.parsedTargetCount} target siap dipindai',
                          style: Theme.of(context).textTheme.bodySmall,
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
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF34D399)
                      : const Color(0xFF059669),
                ),
                const SizedBox(width: 8),
                _StatCard(label: 'CF IPs', value: '${vm.activeCfIpCount}', color: Colors.orange),
                const SizedBox(width: 8),
                _StatCard(label: 'WS/CDN', value: '${vm.wsOrCdnActiveCount}', color: Colors.purpleAccent),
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
                      'EXPORT & BAGIKAN',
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
                      child: FilledButton.icon(
                        onPressed: () async {
                          final msg = await vm.shareReport(asCsv: false);
                          widget.onNotify(msg, isError: vm.results.isEmpty);
                        },
                        icon: const Icon(Icons.share_rounded, size: 16),
                        label: const Text('Share Hasil Scan'),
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
