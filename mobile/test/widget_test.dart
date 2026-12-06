import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scanbug_pro/data/repositories/scan_repository.dart';
import 'package:scanbug_pro/data/services/cdn_detector.dart';
import 'package:scanbug_pro/data/services/local_scanner_service.dart';
import 'package:scanbug_pro/data/services/storage_service.dart';
import 'package:scanbug_pro/domain/models/app_settings.dart';
import 'package:scanbug_pro/domain/models/scan_models.dart';
import 'package:scanbug_pro/main.dart';
import 'package:scanbug_pro/ui/features/scanner/view_models/scanner_view_model.dart';

void main() {
  group('CdnDetector & Target Parser', () {
    test('identifies Cloudflare, Fastly, CloudFront IPs accurately', () {
      expect(CdnDetector.isCloudflareIp('104.16.132.229'), isTrue);
      expect(CdnDetector.isCloudflareIp('172.67.10.20'), isTrue);
      expect(CdnDetector.isCloudflareIp('8.8.8.8'), isFalse);
      expect(CdnDetector.detectByIp('151.101.1.69'), equals('Fastly'));
      expect(CdnDetector.detectByIp('13.32.10.5'), equals('CloudFront'));
    });

    test('parses mixed domains, URLs, raw IPs, IP:port, and CIDR ranges cleanly', () {
      final targets = CdnDetector.parseTargets(
        'https://Sub.Example.COM/path\n104.16.132.229:443, 1.1.1.1 104.16.132.0/30',
      );
      expect(
        targets,
        equals([
          'sub.example.com',
          '104.16.132.229',
          '1.1.1.1',
          '104.16.132.1',
          '104.16.132.2',
        ]),
      );
      expect(CdnDetector.sanitizeDomain('bad;whoami'), isNull);
    });

    test('detects CDN from HTTP headers and CNAME records', () {
      expect(
        CdnDetector.detectByHeaders({'Server': 'cloudflare', 'CF-Ray': 'abc-SIN'}),
        equals('Cloudflare'),
      );
      expect(
        CdnDetector.detectByCnames(['d111111abcdef8.cloudfront.net']),
        equals('CloudFront'),
      );
    });
  });

  group('AppSettings & Export Formatters', () {
    test('serializes and parses settings safely', () {
      const settings = AppSettings(
        autoSubdomain: false,
        ports: '80, 443, invalid, 8080',
        threads: 12,
        customSni: 'bug.example.com',
      );
      final restored = AppSettings.fromJsonString(settings.toJsonString());
      expect(restored.autoSubdomain, isFalse);
      expect(restored.parsedPorts, equals([80, 443, 8080]));
      expect(restored.threads, equals(12));
      expect(restored.customSni, equals('bug.example.com'));
    });

    test('formats active text and CSV reports', () {
      final repo = ScanRepository(
        localService: LocalScannerService(),
        storageService: StorageService(),
      );
      const sample = [
        DomainScanResult(
          target: 'cf.example.com',
          isActive: true,
          cnames: ['cf.example.com.cdn.cloudflare.net'],
          ipResults: [
            IpScanResult(
              ip: '104.16.132.229',
              country: 'US',
              isp: 'Cloudflare',
              cdn: 'Cloudflare',
              isCf: true,
              ports: [PortResult(port: 443, ok: true, latencyMs: 42)],
              probe: ProbeResult(
                ok: true,
                port: 443,
                protocol: 'https',
                statusCode: 200,
                latencyMs: 55,
                server: 'cloudflare',
                websocket: true,
                cdn: 'Cloudflare',
              ),
            ),
          ],
        ),
      ];

      final txt = repo.formatActiveReport(sample);
      expect(txt, contains('104.16.132.229'));
      expect(txt, contains('[Cloudflare]'));
      expect(txt, contains('[WS]'));

      final csv = repo.formatCsvReport(sample);
      expect(csv, contains('"cf.example.com","Active","104.16.132.229"'));
      expect(csv, contains('"YES"'));
    });
  });

  testWidgets('ScanbugProApp renders auto-scan home without duplicate FAB and Donation tab cleanly',
      (WidgetTester tester) async {
    final repo = ScanRepository(
      localService: LocalScannerService(),
      storageService: StorageService(),
    );
    final vm = ScannerViewModel(repository: repo);
    await tester.pumpWidget(ScanbugProApp(viewModel: vm));

    expect(find.text('Scanbug Pro v3.1'), findsOneWidget);
    expect(find.text('Mulai Scan Otomatis'), findsOneWidget);
    expect(find.text('Grab Subs'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);

    // Navigate to Donasi tab
    await tester.tap(find.text('Donasi'));
    await tester.pumpAndSettle();

    expect(find.text('Chat WhatsApp Admin'), findsOneWidget);
    expect(find.textContaining('TANPA VPS', findRichText: true), findsNothing);
    expect(find.textContaining('koneksi internet HP', findRichText: true), findsNothing);
    expect(find.textContaining('github', findRichText: true), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Donasi Sukarela (QRIS)'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Donasi Sukarela (QRIS)'), findsOneWidget);
    expect(find.byType(Image), findsAtLeastNWidgets(2));
  });
}
