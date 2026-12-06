import 'package:flutter_test/flutter_test.dart';
import 'package:scanbug_pro/data/repositories/scan_repository.dart';
import 'package:scanbug_pro/data/services/cdn_detector.dart';
import 'package:scanbug_pro/data/services/local_scanner_service.dart';
import 'package:scanbug_pro/data/services/remote_api_service.dart';
import 'package:scanbug_pro/data/services/storage_service.dart';
import 'package:scanbug_pro/domain/models/app_settings.dart';
import 'package:scanbug_pro/domain/models/scan_models.dart';
import 'package:scanbug_pro/main.dart';
import 'package:scanbug_pro/ui/features/scanner/view_models/scanner_view_model.dart';

void main() {
  group('CdnDetector', () {
    test('identifies Cloudflare, Fastly, CloudFront IPs accurately', () {
      expect(CdnDetector.isCloudflareIp('104.16.132.229'), isTrue);
      expect(CdnDetector.isCloudflareIp('172.67.10.20'), isTrue);
      expect(CdnDetector.isCloudflareIp('8.8.8.8'), isFalse);
      expect(CdnDetector.detectByIp('151.101.1.69'), equals('Fastly'));
      expect(CdnDetector.detectByIp('13.32.10.5'), equals('CloudFront'));
    });

    test('expands CIDR ranges and sanitizes domains', () {
      final ips = CdnDetector.expandCidr('104.16.132.0/30');
      expect(ips, equals(['104.16.132.1', '104.16.132.2']));
      expect(CdnDetector.sanitizeDomain('https://Sub.Example.COM/test'), equals('sub.example.com'));
      expect(CdnDetector.sanitizeDomain('bad;whoami'), isNull);
    });

    test('detects CDN from HTTP response headers', () {
      expect(
        CdnDetector.detectByHeaders({'Server': 'cloudflare', 'CF-Ray': 'abc-SIN'}),
        equals('Cloudflare'),
      );
      expect(
        CdnDetector.detectByHeaders({'x-amz-cf-id': 'xyz'}),
        equals('CloudFront'),
      );
    });
  });

  group('AppSettings & Export Formatters', () {
    test('serializes and parses ports safely', () {
      const settings = AppSettings(
        engineMode: EngineMode.vps,
        vpsUrl: 'http://1.2.3.4:3001',
        ports: '80, 443, invalid, 8080',
        threads: 12,
      );
      final restored = AppSettings.fromJsonString(settings.toJsonString());
      expect(restored.engineMode, equals(EngineMode.vps));
      expect(restored.vpsUrl, equals('http://1.2.3.4:3001'));
      expect(restored.parsedPorts, equals([80, 443, 8080]));
      expect(restored.threads, equals(12));
    });

    test('formats active text and CSV reports', () {
      final repo = ScanRepository(
        localService: LocalScannerService(),
        remoteService: RemoteApiService(),
        storageService: StorageService(),
      );
      const sample = [
        DomainScanResult(
          target: 'cf.example.com',
          isActive: true,
          ipResults: [
            IpScanResult(
              ip: '104.16.132.229',
              country: 'US',
              cdn: 'Cloudflare',
              isCf: true,
              ports: [PortResult(port: 443, ok: true, latencyMs: 42)],
              probe: ProbeResult(
                ok: true,
                port: 443,
                protocol: 'https',
                statusCode: 101,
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

  testWidgets('ScanbugProApp renders home shell cleanly', (WidgetTester tester) async {
    final repo = ScanRepository(
      localService: LocalScannerService(),
      remoteService: RemoteApiService(),
      storageService: StorageService(),
    );
    final vm = ScannerViewModel(repository: repo);
    await tester.pumpWidget(ScanbugProApp(viewModel: vm));

    expect(find.text('Scanbug Pro v3.0'), findsOneWidget);
    expect(find.text('Grab Subs'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
  });
}
