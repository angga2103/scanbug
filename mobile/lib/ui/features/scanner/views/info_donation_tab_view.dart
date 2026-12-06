import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../view_models/scanner_view_model.dart';

class InfoDonationTabView extends StatelessWidget {
  const InfoDonationTabView({
    super.key,
    required this.viewModel,
    required this.onNotify,
  });

  final ScannerViewModel viewModel;
  final void Function(String message, {bool isError}) onNotify;

  static const _danaNumber = '081775700114';
  static const _waNumber = '6281775700114';

  Future<void> _openWhatsApp() async {
    final uri = Uri.parse(
      'https://wa.me/$_waNumber?text=${Uri.encodeComponent("Halo Mas Angga, saya pengguna aplikasi Scanbug Pro v3.1...")}',
    );
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await Clipboard.setData(const ClipboardData(text: _danaNumber));
        onNotify('Nomor WA $_danaNumber disalin ke clipboard.');
      }
    } catch (_) {
      await Clipboard.setData(const ClipboardData(text: _danaNumber));
      onNotify('Nomor WA $_danaNumber disalin ke clipboard.');
    }
  }

  void _openFullscreenQris(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.asset(
                      'assets/images/qris.jpeg',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.radar_rounded, size: 30, color: cs.primary),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Scanbug Pro v3.1',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '100% GRATIS • TANPA LIMIT • TANPA VPS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: cs.primary,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Tools Bug Hunter, Subdomain Finder, Port Scanner, & HTTP/WebSocket Prober langsung dari koneksi internet HP Anda.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'INFO DEVELOPER',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                ),
                const SizedBox(height: 10),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Icon(Icons.person_rounded),
                  ),
                  title: Text(
                    'Mas Angga / Mas Ansor',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  subtitle: Text(
                    'MAS ANGGA STORE • Pulsa & Internet',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: _openWhatsApp,
                    icon: const Icon(Icons.chat_rounded, size: 18),
                    label: const Text('Hubungi WhatsApp Support (081775700114)'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.volunteer_activism_rounded, color: cs.primary, size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'Donasi Sukarela (QRIS)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Aplikasi ini sepenuhnya gratis tanpa lisensi. Jika Scanbug Pro membantu aktivitas Anda, dukungan sukarela sangat berarti untuk pengembangan fitur selanjutnya.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () => _openFullscreenQris(context),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.asset(
                            'assets/images/qris.jpeg',
                            width: 240,
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'MAS ANGGA STORE, PULSA & INTERNET',
                          style: TextStyle(
                            color: Colors.black87,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Text(
                          'Ketuk gambar untuk memperbesar QRIS',
                          style: TextStyle(color: Colors.black54, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Mendukung DANA, OVO, GoPay, ShopeePay & semua m-Banking',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openFullscreenQris(context),
                        icon: const Icon(Icons.zoom_in_rounded, size: 17),
                        label: const Text('Perbesar', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          final msg = await viewModel.shareQrisImage();
                          onNotify(msg);
                        },
                        icon: const Icon(Icons.share_rounded, size: 17),
                        label: const Text('Simpan / Bagikan', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DANA / E-WALLET',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              _danaNumber,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              'A.N. Mas Angga / Ansor',
                              style: TextStyle(fontSize: 10.5),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          await Clipboard.setData(const ClipboardData(text: _danaNumber));
                          onNotify('Nomor DANA $_danaNumber disalin!');
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Salin'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
