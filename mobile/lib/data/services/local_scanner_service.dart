import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../domain/models/scan_models.dart';
import 'cdn_detector.dart';

class GeoInfo {
  const GeoInfo({required this.country, this.isp = ''});
  final String country;
  final String isp;
}

class DnsResolution {
  const DnsResolution({
    required this.ips,
    this.cnames = const [],
    this.error,
  });

  final List<String> ips;
  final List<String> cnames;
  final String? error;
}

class LocalScannerService {
  LocalScannerService({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  final http.Client _client;
  final Map<String, GeoInfo> _geoCache = {};
  final Map<String, List<String>> _subCache = {};

  static const _tlsPorts = {443, 8443, 2053, 2083, 2087, 2096};

  Future<DeviceNetworkInfo> fetchDeviceNetworkInfo() async {
    try {
      final res = await _client
          .get(Uri.parse('https://ipwho.is/'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          final conn = data['connection'] as Map<String, dynamic>?;
          return DeviceNetworkInfo(
            ok: true,
            ip: (data['ip'] as String?) ?? '',
            isp: (conn?['isp'] as String?) ?? (conn?['org'] as String?) ?? '',
            country: (data['country_code'] as String?) ?? '',
            city: (data['city'] as String?) ?? '',
          );
        }
      }
    } catch (_) {}

    try {
      final res = await _client
          .get(Uri.parse('http://ip-api.com/json/?fields=status,query,countryCode,city,isp'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['status'] == 'success') {
          return DeviceNetworkInfo(
            ok: true,
            ip: (data['query'] as String?) ?? '',
            isp: (data['isp'] as String?) ?? '',
            country: (data['countryCode'] as String?) ?? '',
            city: (data['city'] as String?) ?? '',
          );
        }
      }
    } catch (_) {}

    return const DeviceNetworkInfo(
      ok: false,
      error: 'Gagal mendeteksi IP publik. Pastikan internet HP aktif.',
    );
  }

  /// 3-layer DNS resolver: System DNS -> Cloudflare DoH -> Google DoH + CNAME lookup.
  Future<DnsResolution> resolveHost(String target) async {
    final trimmed = target.trim();
    if (CdnDetector.isIpv4(trimmed)) {
      return DnsResolution(ips: [trimmed]);
    }

    final ips = <String>{};
    final cnames = <String>{};

    // 1. System DNS (fastest on Android Wi-Fi & cellular)
    try {
      final addrs = await InternetAddress.lookup(trimmed)
          .timeout(const Duration(seconds: 4));
      for (final a in addrs) {
        if (a.type == InternetAddressType.IPv4 && CdnDetector.isIpv4(a.address)) {
          ips.add(a.address);
        }
      }
    } catch (_) {}

    // 2. Cloudflare DoH (also retrieves CNAME records cleanly!)
    await _queryDoh(
      uri: Uri.parse(
        'https://cloudflare-dns.com/dns-query?name=${Uri.encodeComponent(trimmed)}&type=A',
      ),
      headers: const {'Accept': 'application/dns-json'},
      ipsOut: ips,
      cnamesOut: cnames,
    );

    // 3. Google DoH fallback if still empty
    if (ips.isEmpty) {
      await _queryDoh(
        uri: Uri.parse(
          'https://dns.google/resolve?name=${Uri.encodeComponent(trimmed)}&type=A',
        ),
        headers: const {'Accept': 'application/json'},
        ipsOut: ips,
        cnamesOut: cnames,
      );
    }

    if (ips.isEmpty) {
      return DnsResolution(
        ips: const [],
        cnames: cnames.toList(),
        error: 'DNS tidak menemukan record IPv4 untuk domain ini.',
      );
    }

    return DnsResolution(
      ips: ips.toList(),
      cnames: cnames.toList(),
    );
  }

  Future<void> _queryDoh({
    required Uri uri,
    required Map<String, String> headers,
    required Set<String> ipsOut,
    required Set<String> cnamesOut,
  }) async {
    try {
      final res = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return;
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final answers = (json['Answer'] as List?) ?? const [];
      for (final a in answers.whereType<Map<String, dynamic>>()) {
        final type = (a['type'] as num?)?.toInt();
        final data = (a['data'] as String?)?.trim() ?? '';
        if (type == 1 && CdnDetector.isIpv4(data)) {
          ipsOut.add(data);
        } else if (type == 5 && data.isNotEmpty) {
          cnamesOut.add(data.replaceAll(RegExp(r'\.$'), ''));
        }
      }
    } catch (_) {}
  }

  Future<PortResult> checkTcpPort(String ip, int port, {int timeoutMs = 3500}) async {
    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(
        ip,
        port,
        timeout: Duration(milliseconds: timeoutMs),
      );
      sw.stop();
      socket.destroy();
      return PortResult(port: port, ok: true, latencyMs: sw.elapsedMilliseconds);
    } catch (_) {
      sw.stop();
      return PortResult(port: port, ok: false, latencyMs: -1);
    }
  }

  Future<GeoInfo> lookupGeo(String ip) async {
    if (_geoCache.containsKey(ip)) return _geoCache[ip]!;

    GeoInfo info = const GeoInfo(country: 'UNK');

    // Primary: ipwho.is (HTTPS, reliable, generous limit)
    try {
      final res = await _client
          .get(Uri.parse('https://ipwho.is/${Uri.encodeComponent(ip)}'))
          .timeout(const Duration(milliseconds: 2200));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          final conn = data['connection'] as Map<String, dynamic>?;
          info = GeoInfo(
            country: (data['country_code'] as String?) ?? 'UNK',
            isp: (conn?['isp'] as String?) ?? (conn?['org'] as String?) ?? '',
          );
        }
      }
    } catch (_) {}

    // Fallback: ip-api.com
    if (info.country == 'UNK') {
      try {
        final res = await _client
            .get(Uri.parse(
              'http://ip-api.com/json/${Uri.encodeComponent(ip)}?fields=status,countryCode,isp',
            ))
            .timeout(const Duration(milliseconds: 2000));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          if (data['status'] == 'success') {
            info = GeoInfo(
              country: (data['countryCode'] as String?) ?? 'UNK',
              isp: (data['isp'] as String?) ?? '',
            );
          }
        }
      } catch (_) {}
    }

    if (_geoCache.length > 1000) _geoCache.clear();
    _geoCache[ip] = info;
    return info;
  }

  Future<({int statusCode, Map<String, String> headers, int latencyMs, String? error})>
      _sendRawHttpRequest({
    required String ip,
    required int port,
    required String hostHeader,
    required bool useTls,
    required bool wsUpgrade,
    required int timeoutMs,
  }) async {
    final sw = Stopwatch()..start();
    Socket? socket;
    try {
      final rawSocket = await Socket.connect(
        ip,
        port,
        timeout: Duration(milliseconds: timeoutMs),
      );

      if (useTls) {
        socket = await SecureSocket.secure(
          rawSocket,
          host: CdnDetector.isIpv4(hostHeader) ? null : hostHeader,
          onBadCertificate: (_) => true,
        ).timeout(Duration(milliseconds: timeoutMs));
      } else {
        socket = rawSocket;
      }

      final request = wsUpgrade
          ? 'GET / HTTP/1.1\r\n'
              'Host: $hostHeader\r\n'
              'User-Agent: ScanbugPro/3.1\r\n'
              'Connection: Upgrade\r\n'
              'Upgrade: websocket\r\n'
              'Sec-WebSocket-Version: 13\r\n'
              'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n'
          : 'HEAD / HTTP/1.1\r\n'
              'Host: $hostHeader\r\n'
              'User-Agent: ScanbugPro/3.1\r\n'
              'Accept: */*\r\n'
              'Connection: close\r\n\r\n';

      socket.write(request);
      await socket.flush();

      final buffer = StringBuffer();
      final completer = Completer<String>();
      late StreamSubscription<List<int>> sub;

      sub = socket.listen(
        (chunk) {
          buffer.write(utf8.decode(chunk, allowMalformed: true));
          final text = buffer.toString();
          if (text.contains('\r\n\r\n') || text.length > 4096) {
            if (!completer.isCompleted) completer.complete(text);
            sub.cancel();
          }
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(buffer.toString());
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete(buffer.toString());
        },
      );

      final rawResponse = await completer.future.timeout(
        Duration(milliseconds: timeoutMs),
        onTimeout: () {
          sub.cancel();
          return buffer.toString();
        },
      );
      sw.stop();
      socket.destroy();

      if (rawResponse.isEmpty) {
        return (
          statusCode: 0,
          headers: const <String, String>{},
          latencyMs: -1,
          error: 'NO_HTTP_RESPONSE',
        );
      }

      final headerBlock = rawResponse.split('\r\n\r\n').first;
      final lines = headerBlock.split('\r\n');
      final firstParts = lines.first.split(' ');
      final statusCode = firstParts.length >= 2 ? (int.tryParse(firstParts[1]) ?? 0) : 0;

      final headers = <String, String>{};
      for (final line in lines.skip(1)) {
        final idx = line.indexOf(':');
        if (idx > 0) {
          headers[line.substring(0, idx).trim().toLowerCase()] =
              line.substring(idx + 1).trim();
        }
      }

      return (
        statusCode: statusCode,
        headers: headers,
        latencyMs: sw.elapsedMilliseconds,
        error: null,
      );
    } catch (e) {
      sw.stop();
      socket?.destroy();
      return (
        statusCode: 0,
        headers: const <String, String>{},
        latencyMs: -1,
        error: e.toString(),
      );
    }
  }

  /// Reliable 2-step prober: clean HTTP HEAD (with proper TLS SNI) + non-destructive WS upgrade test.
  Future<ProbeResult> probeHttpWs({
    required String host,
    required String ip,
    required int port,
    String customSni = '',
    int timeoutMs = 3500,
  }) async {
    final useTls = _tlsPorts.contains(port);
    final protocol = useTls ? 'https' : 'http';
    final effectiveHost = customSni.trim().isNotEmpty ? customSni.trim() : host;

    final mainRes = await _sendRawHttpRequest(
      ip: ip,
      port: port,
      hostHeader: effectiveHost,
      useTls: useTls,
      wsUpgrade: false,
      timeoutMs: timeoutMs,
    );

    bool isWs = false;
    int finalStatus = mainRes.statusCode;
    Map<String, String> headers = mainRes.headers;
    int latency = mainRes.latencyMs;

    // Separate WS upgrade check so non-WS servers still keep their real HTTP status!
    if (mainRes.statusCode > 0) {
      final wsRes = await _sendRawHttpRequest(
        ip: ip,
        port: port,
        hostHeader: effectiveHost,
        useTls: useTls,
        wsUpgrade: true,
        timeoutMs: timeoutMs.clamp(1000, 2500),
      );
      final upgradeHdr = (wsRes.headers['upgrade'] ?? '').toLowerCase();
      if (wsRes.statusCode == 101 || upgradeHdr.contains('websocket')) {
        isWs = true;
      }
    } else {
      // Fallback: some endpoints only respond to GET
      final wsRes = await _sendRawHttpRequest(
        ip: ip,
        port: port,
        hostHeader: effectiveHost,
        useTls: useTls,
        wsUpgrade: true,
        timeoutMs: timeoutMs,
      );
      if (wsRes.statusCode > 0) {
        finalStatus = wsRes.statusCode;
        headers = wsRes.headers;
        latency = wsRes.latencyMs;
        final upgradeHdr = (wsRes.headers['upgrade'] ?? '').toLowerCase();
        isWs = wsRes.statusCode == 101 || upgradeHdr.contains('websocket');
      }
    }

    final cdn = CdnDetector.detectByHeaders(headers) ?? CdnDetector.detectByIp(ip);

    return ProbeResult(
      ok: finalStatus > 0,
      port: port,
      protocol: protocol,
      statusCode: finalStatus,
      latencyMs: latency,
      server: headers['server'] ?? '',
      cfRay: headers['cf-ray'] ?? '',
      location: headers['location'] ?? '',
      websocket: isWs,
      cdn: cdn,
      error: finalStatus > 0 ? null : mainRes.error,
    );
  }

  Future<DomainScanResult> scanTarget({
    required String target,
    required List<int> ports,
    required int timeoutMs,
    required bool probeHttp,
    String customSni = '',
  }) async {
    final dns = await resolveHost(target);
    if (dns.ips.isEmpty) {
      return DomainScanResult(
        target: target,
        ipResults: const [],
        isActive: false,
        cnames: dns.cnames,
        diagnosticNote: dns.error ?? 'DNS tidak mengembalikan alamat IPv4.',
      );
    }

    final cnameCdn = CdnDetector.detectByCnames(dns.cnames);
    final ipResults = <IpScanResult>[];

    for (final ip in dns.ips) {
      final portResults = await Future.wait(
        ports.map((p) => checkTcpPort(ip, p, timeoutMs: timeoutMs)),
      );
      final openPorts = portResults.where((p) => p.ok).toList();

      // Only lookup GeoIP & HTTP probe when at least one port is open!
      GeoInfo geo = const GeoInfo(country: 'UNK');
      ProbeResult? probe;

      if (openPorts.isNotEmpty) {
        final preferred = openPorts.firstWhere(
          (p) => p.port == 443 || p.port == 80,
          orElse: () => openPorts.first,
        );

        final geoFuture = lookupGeo(ip);
        final probeFuture = probeHttp
            ? probeHttpWs(
                host: target,
                ip: ip,
                port: preferred.port,
                customSni: customSni,
                timeoutMs: timeoutMs,
              )
            : Future<ProbeResult?>.value(null);

        final pair = await Future.wait([geoFuture, probeFuture]);
        geo = pair[0] as GeoInfo;
        probe = pair[1] as ProbeResult?;
      }

      final cdn = probe?.cdn ?? CdnDetector.detectByIp(ip) ?? cnameCdn;
      ipResults.add(
        IpScanResult(
          ip: ip,
          country: geo.country,
          isp: geo.isp,
          cdn: cdn,
          isCf: CdnDetector.isCloudflareIp(ip) || cdn == 'Cloudflare',
          ports: portResults,
          probe: probe,
        ),
      );
    }

    final isActive = ipResults.any((r) => r.hasOpenPort);
    return DomainScanResult(
      target: target,
      ipResults: ipResults,
      isActive: isActive,
      cnames: dns.cnames,
      diagnosticNote: isActive ? null : 'Semua port (${ports.join(",")}) tertutup atau timeout.',
    );
  }

  /// Fast passive subdomain discovery (capped to keep mobile scans snappy).
  Future<List<String>> discoverSubdomains(String rawDomain, {int maxResults = 150}) async {
    final domain = CdnDetector.sanitizeDomain(rawDomain);
    if (domain == null) return const [];
    if (_subCache.containsKey(domain)) return _subCache[domain]!;

    final encoded = Uri.encodeComponent(domain);
    final subs = <String>{};
    const headers = {'User-Agent': 'ScanbugPro/3.1'};

    void addCandidate(String raw) {
      if (subs.length >= maxResults) return;
      final cleaned = CdnDetector.sanitizeDomain(raw);
      if (cleaned != null && cleaned != domain && cleaned.endsWith('.$domain')) {
        subs.add(cleaned);
      }
    }

    await Future.wait([
      // 1. HackerTarget
      _client
          .get(Uri.parse('https://api.hackertarget.com/hostsearch/?q=$encoded'), headers: headers)
          .timeout(const Duration(seconds: 7))
          .then((r) {
        if (r.statusCode == 200 &&
            !r.body.toLowerCase().contains('error') &&
            !r.body.contains('API count')) {
          for (final line in r.body.split('\n')) {
            final host = line.split(',').first;
            if (host.isNotEmpty) addCandidate(host);
          }
        }
      }).catchError((_) {}),

      // 2. crt.sh
      _client
          .get(Uri.parse('https://crt.sh/?q=%25.$encoded&output=json'), headers: headers)
          .timeout(const Duration(seconds: 8))
          .then((r) {
        if (r.statusCode == 200) {
          final data = jsonDecode(r.body);
          if (data is List) {
            for (final entry in data) {
              if (entry is Map && entry['name_value'] is String) {
                for (final line in (entry['name_value'] as String).split('\n')) {
                  addCandidate(line);
                }
              }
            }
          }
        }
      }).catchError((_) {}),

      // 3. Subdomain Center
      _client
          .get(Uri.parse('https://api.subdomain.center/?domain=$encoded'), headers: headers)
          .timeout(const Duration(seconds: 7))
          .then((r) {
        if (r.statusCode == 200) {
          final data = jsonDecode(r.body);
          if (data is List) {
            for (final item in data) {
              addCandidate(item.toString());
            }
          }
        }
      }).catchError((_) {}),

      // 4. JLDC Anubis
      _client
          .get(Uri.parse('https://jldc.me/anubis/subdomains/$encoded'), headers: headers)
          .timeout(const Duration(seconds: 7))
          .then((r) {
        if (r.statusCode == 200) {
          final data = jsonDecode(r.body);
          if (data is List) {
            for (final item in data) {
              addCandidate(item.toString());
            }
          }
        }
      }).catchError((_) {}),

      // 5. AlienVault OTX
      _client
          .get(
            Uri.parse('https://otx.alienvault.com/api/v1/indicators/domain/$encoded/passive_dns'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 7))
          .then((r) {
        if (r.statusCode == 200) {
          final data = jsonDecode(r.body);
          if (data is Map && data['passive_dns'] is List) {
            for (final entry in data['passive_dns'] as List) {
              if (entry is Map && entry['hostname'] != null) {
                addCandidate(entry['hostname'].toString());
              }
            }
          }
        }
      }).catchError((_) {}),
    ]);

    final sorted = subs.toList()..sort();
    _subCache[domain] = sorted;
    return sorted;
  }
}
