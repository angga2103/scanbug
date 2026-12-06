import 'package:flutter/material.dart';

import '../../../../domain/models/app_settings.dart';
import '../view_models/scanner_view_model.dart';

class SettingsTabView extends StatefulWidget {
  const SettingsTabView({
    super.key,
    required this.viewModel,
    required this.onNotify,
  });

  final ScannerViewModel viewModel;
  final void Function(String message, {bool isError}) onNotify;

  @override
  State<SettingsTabView> createState() => _SettingsTabViewState();
}

class _SettingsTabViewState extends State<SettingsTabView> {
  late EngineMode _mode;
  late TextEditingController _urlCtrl;
  late TextEditingController _licenseCtrl;
  late TextEditingController _portsCtrl;
  late int _threads;
  late int _timeoutMs;
  late bool _probeHttp;
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    final s = widget.viewModel.settings;
    _mode = s.engineMode;
    _urlCtrl = TextEditingController(text: s.vpsUrl);
    _licenseCtrl = TextEditingController(text: s.licenseKey);
    _portsCtrl = TextEditingController(text: s.ports);
    _threads = s.threads;
    _timeoutMs = s.timeoutMs;
    _probeHttp = s.probeHttp;
    _themeMode = s.themeMode;
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _licenseCtrl.dispose();
    _portsCtrl.dispose();
    super.dispose();
  }

  AppSettings _buildCandidate() {
    return AppSettings(
      engineMode: _mode,
      vpsUrl: _urlCtrl.text.trim(),
      licenseKey: _licenseCtrl.text.trim(),
      threads: _threads,
      timeoutMs: _timeoutMs,
      ports: _portsCtrl.text.trim().isEmpty ? '80,443' : _portsCtrl.text.trim(),
      probeHttp: _probeHttp,
      themeMode: _themeMode,
    );
  }

  Future<void> _save() async {
    await widget.viewModel.updateSettings(_buildCandidate());
    widget.onNotify('Pengaturan berhasil disimpan!');
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MESIN PEMINDAI (ENGINE MODE)',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<EngineMode>(
                      segments: const [
                        ButtonSegment(
                          value: EngineMode.local,
                          label: Text('Lokal (Direct)'),
                          icon: Icon(Icons.smartphone_rounded, size: 16),
                        ),
                        ButtonSegment(
                          value: EngineMode.vps,
                          label: Text('VPS Server API'),
                          icon: Icon(Icons.dns_rounded, size: 16),
                        ),
                      ],
                      selected: {_mode},
                      onSelectionChanged: (set) => setState(() => _mode = set.first),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _mode == EngineMode.local
                          ? 'Mode Lokal menjalankan DNS, TCP Port, HTTP/WS Probe & Subdomain Grabber langsung dari HP tanpa butuh VPS.'
                          : 'Mode VPS menghubungkan aplikasi ke server Node.js Scanbug Pro & sistem Lisensi VIP.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            if (_mode == EngineMode.vps) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'KONFIGURASI VPS & VIP',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _urlCtrl,
                              style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                              decoration: const InputDecoration(
                                labelText: 'URL Server API',
                                hintText: 'http://ip-vps:3001',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: vm.isTestingHealth
                                ? null
                                : () async {
                                    final res = await vm.testVpsConnection(_buildCandidate());
                                    widget.onNotify(res.statusSummary, isError: !res.ok);
                                  },
                            child: Text(vm.isTestingHealth ? '...' : 'Tes API'),
                          ),
                        ],
                      ),
                      if (vm.lastHealthMessage != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          vm.lastHealthMessage!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _licenseCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Kode Lisensi VIP (Opsional)',
                          hintText: 'VIP-XXXXXX',
                          prefixIcon: Icon(Icons.vpn_key_rounded, size: 18),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PARAMETER SCANNER',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _portsCtrl,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Target Ports (pisah koma)',
                        hintText: '80,443,8080,8443',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [
                        ActionChip(
                          label: const Text('80,443', style: TextStyle(fontSize: 11)),
                          onPressed: () => setState(() => _portsCtrl.text = '80,443'),
                        ),
                        ActionChip(
                          label: const Text('80,443,8080,8443', style: TextStyle(fontSize: 11)),
                          onPressed: () => setState(() => _portsCtrl.text = '80,443,8080,8443'),
                        ),
                        ActionChip(
                          label: const Text('CF Full', style: TextStyle(fontSize: 11)),
                          onPressed: () =>
                              setState(() => _portsCtrl.text = '80,443,2052,2082,2086,2095,8080,8443'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Concurrency / Threads', style: TextStyle(fontSize: 12)),
                        Text('$_threads', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    Slider(
                      value: _threads.toDouble(),
                      min: 1,
                      max: 30,
                      divisions: 29,
                      onChanged: (v) => setState(() => _threads = v.round()),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Timeout (ms)', style: TextStyle(fontSize: 12)),
                        Text('$_timeoutMs ms', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    Slider(
                      value: _timeoutMs.toDouble(),
                      min: 500,
                      max: 8000,
                      divisions: 15,
                      onChanged: (v) => setState(() => _timeoutMs = v.round()),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'HTTP / WebSocket Bug Probe',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Cek kode HTTP, header Server, CDN & dukungan WebSocket',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: _probeHttp,
                      onChanged: (v) => setState(() => _probeHttp = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Mode Gelap (Dark Theme)',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      value: _themeMode == ThemeMode.dark,
                      onChanged: (isDark) => setState(
                        () => _themeMode = isDark ? ThemeMode.dark : ThemeMode.light,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save_rounded),
                label: const Text('Simpan Pengaturan'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
