import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/services/cdn_detector.dart';
import '../../../../domain/models/scan_models.dart';
import '../view_models/scanner_view_model.dart';

class ResultsTabView extends StatelessWidget {
  const ResultsTabView({
    super.key,
    required this.viewModel,
    required this.onNotify,
  });

  final ScannerViewModel viewModel;
  final void Function(String message, {bool isError}) onNotify;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final items = viewModel.filteredResults;
        return Column(
          children: [
            if (viewModel.liveActivity.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                child: Row(
                  children: [
                    if (viewModel.isScanning)
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    Expanded(
                      child: Text(
                        viewModel.liveActivity,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 11.5,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: viewModel.setSearchQuery,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        hintText: 'Cari domain, IP, ISP, negara, CDN...',
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButtonHideUnderline(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Theme.of(context).dividerColor),
                      ),
                      child: DropdownButton<ResultSort>(
                        value: viewModel.sort,
                        isDense: true,
                        style: Theme.of(context).textTheme.bodySmall,
                        items: const [
                          DropdownMenuItem(value: ResultSort.newest, child: Text('Terbaru')),
                          DropdownMenuItem(value: ResultSort.latency, child: Text('Tercepat')),
                          DropdownMenuItem(value: ResultSort.activeFirst, child: Text('Aktif')),
                        ],
                        onChanged: (v) {
                          if (v != null) viewModel.setSort(v);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _FilterChip(
                    label: 'SEMUA (${viewModel.results.length})',
                    selected: viewModel.filter == ResultFilter.all,
                    onTap: () => viewModel.setFilter(ResultFilter.all),
                  ),
                  _FilterChip(
                    label: 'ACTIVE (${viewModel.activeCount})',
                    selected: viewModel.filter == ResultFilter.active,
                    onTap: () => viewModel.setFilter(ResultFilter.active),
                  ),
                  _FilterChip(
                    label: 'CLOUDFLARE',
                    selected: viewModel.filter == ResultFilter.cf,
                    onTap: () => viewModel.setFilter(ResultFilter.cf),
                  ),
                  _FilterChip(
                    label: 'CDN LAIN',
                    selected: viewModel.filter == ResultFilter.otherCdn,
                    onTap: () => viewModel.setFilter(ResultFilter.otherCdn),
                  ),
                  _FilterChip(
                    label: 'NON-CF',
                    selected: viewModel.filter == ResultFilter.nonCf,
                    onTap: () => viewModel.setFilter(ResultFilter.nonCf),
                  ),
                  _FilterChip(
                    label: 'WS READY',
                    selected: viewModel.filter == ResultFilter.ws,
                    onTap: () => viewModel.setFilter(ResultFilter.ws),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.radar_rounded,
                            size: 44,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            viewModel.isScanning
                                ? 'Sedang memindai target...'
                                : viewModel.results.isEmpty
                                    ? 'Masukkan domain atau IP di Home lalu tekan Scan'
                                    : 'Tidak ada hasil sesuai filter',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                      itemCount: items.length,
                      itemBuilder: (context, index) => _ResultCard(
                        item: items[index],
                        onCopy: (text) async {
                          await Clipboard.setData(ClipboardData(text: text));
                          onNotify('Disalin: $text');
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.item, required this.onCopy});

  final DomainScanResult item;
  final void Function(String text) onCopy;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => onCopy(item.target),
                    child: Text(
                      item.target,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: item.isActive
                        ? Colors.green.withValues(alpha: 0.15)
                        : Colors.red.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.isActive ? 'ACTIVE' : 'DEAD',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: item.isActive
                          ? (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
                          : Colors.redAccent,
                    ),
                  ),
                ),
              ],
            ),
            if (item.cnames.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'CNAME: ${item.cnames.join(" → ")}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                    ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 6),
            if (item.ipResults.isEmpty)
              Text(
                item.diagnosticNote ?? 'DNS tidak mengembalikan alamat IPv4.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.orangeAccent),
              )
            else ...[
              ...item.ipResults.map((ip) => _IpRow(ip: ip, onCopy: onCopy)),
              if (!item.isActive && item.diagnosticNote != null) ...[
                const SizedBox(height: 6),
                Text(
                  item.diagnosticNote!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10.5),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _IpRow extends StatelessWidget {
  const _IpRow({required this.ip, required this.onCopy});

  final IpScanResult ip;
  final void Function(String text) onCopy;

  @override
  Widget build(BuildContext context) {
    final flag = CdnDetector.countryFlag(ip.country);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              GestureDetector(
                onTap: () => onCopy(ip.ip),
                child: Text(
                  ip.ip,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
              if (ip.cdn != null) _MiniBadge(text: ip.cdn!.toUpperCase(), color: Colors.orange),
              if (ip.probe?.websocket == true) const _MiniBadge(text: 'WS', color: Colors.purple),
              if ((ip.probe?.statusCode ?? 0) > 0)
                _MiniBadge(
                  text: '${ip.probe!.protocol.toUpperCase()} ${ip.probe!.statusCode}',
                  color: Colors.blue,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$flag ${ip.country}${ip.isp.isNotEmpty ? " • ${ip.isp}" : ""}'
            '${(ip.probe?.server ?? "").isNotEmpty ? " • Server: ${ip.probe!.server}" : ""}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10.5),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: ip.ports.map((p) {
              Color bg;
              Color fg;
              if (!p.ok) {
                bg = Colors.grey.withValues(alpha: 0.14);
                fg = Colors.grey;
              } else if (p.latencyMs < 250) {
                bg = Colors.green.withValues(alpha: 0.18);
                fg = Colors.green;
              } else if (p.latencyMs < 600) {
                bg = Colors.orange.withValues(alpha: 0.18);
                fg = Colors.orange;
              } else {
                bg = Colors.red.withValues(alpha: 0.18);
                fg = Colors.redAccent;
              }
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  p.ok ? '${p.port} • ${p.latencyMs}ms' : '${p.port} ✕',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
