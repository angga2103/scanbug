class PortResult {
  const PortResult({
    required this.port,
    required this.ok,
    required this.latencyMs,
  });

  final int port;
  final bool ok;
  final int latencyMs;

  Map<String, dynamic> toJson() => {
        'port': port,
        'ok': ok,
        'latency': latencyMs,
      };

  factory PortResult.fromJson(Map<String, dynamic> json) => PortResult(
        port: (json['port'] as num?)?.toInt() ?? 0,
        ok: (json['ok'] as bool?) ?? false,
        latencyMs: (json['latency'] as num?)?.toInt() ?? -1,
      );
}

class ProbeResult {
  const ProbeResult({
    required this.ok,
    required this.port,
    required this.protocol,
    required this.statusCode,
    required this.latencyMs,
    this.server = '',
    this.cfRay = '',
    this.location = '',
    this.websocket = false,
    this.cdn,
    this.error,
  });

  final bool ok;
  final int port;
  final String protocol;
  final int statusCode;
  final int latencyMs;
  final String server;
  final String cfRay;
  final String location;
  final bool websocket;
  final String? cdn;
  final String? error;

  Map<String, dynamic> toJson() => {
        'ok': ok,
        'port': port,
        'protocol': protocol,
        'statusCode': statusCode,
        'latency': latencyMs,
        'server': server,
        'cfRay': cfRay,
        'location': location,
        'websocket': websocket,
        'cdn': cdn,
        'error': error,
      };

  factory ProbeResult.fromJson(Map<String, dynamic> json) => ProbeResult(
        ok: (json['ok'] as bool?) ?? false,
        port: (json['port'] as num?)?.toInt() ?? 80,
        protocol: (json['protocol'] as String?) ?? 'http',
        statusCode: (json['statusCode'] as num?)?.toInt() ?? 0,
        latencyMs: (json['latency'] as num?)?.toInt() ?? -1,
        server: (json['server'] as String?) ?? '',
        cfRay: (json['cfRay'] as String?) ?? '',
        location: (json['location'] as String?) ?? '',
        websocket: (json['websocket'] as bool?) ?? false,
        cdn: json['cdn'] as String?,
        error: json['error'] as String?,
      );
}

class IpScanResult {
  const IpScanResult({
    required this.ip,
    required this.country,
    required this.ports,
    this.isp = '',
    this.cdn,
    this.isCf = false,
    this.probe,
  });

  final String ip;
  final String country;
  final String isp;
  final String? cdn;
  final bool isCf;
  final List<PortResult> ports;
  final ProbeResult? probe;

  bool get hasOpenPort => ports.any((p) => p.ok);

  int? get minLatency {
    final open = ports.where((p) => p.ok && p.latencyMs >= 0).map((p) => p.latencyMs);
    if (open.isEmpty) return null;
    return open.reduce((a, b) => a < b ? a : b);
  }

  Map<String, dynamic> toJson() => {
        'ip': ip,
        'country': country,
        'isp': isp,
        'cdn': cdn,
        'isCf': isCf,
        'ports': ports.map((p) => p.toJson()).toList(),
        'probe': probe?.toJson(),
      };

  factory IpScanResult.fromJson(Map<String, dynamic> json) => IpScanResult(
        ip: (json['ip'] as String?) ?? '',
        country: (json['country'] as String?) ?? 'UNK',
        isp: (json['isp'] as String?) ?? '',
        cdn: json['cdn'] as String?,
        isCf: (json['isCf'] as bool?) ?? false,
        ports: ((json['ports'] as List?) ?? [])
            .map((e) => PortResult.fromJson(e as Map<String, dynamic>))
            .toList(),
        probe: json['probe'] != null
            ? ProbeResult.fromJson(json['probe'] as Map<String, dynamic>)
            : null,
      );
}

class DomainScanResult {
  const DomainScanResult({
    required this.target,
    required this.ipResults,
    required this.isActive,
    this.cnames = const [],
    this.diagnosticNote,
  });

  final String target;
  final List<IpScanResult> ipResults;
  final bool isActive;
  final List<String> cnames;
  final String? diagnosticNote;

  bool get hasCloudflare => ipResults.any((r) => r.isCf);
  bool get hasOtherCdn => ipResults.any((r) => r.cdn != null && r.cdn != 'Cloudflare');
  bool get hasWebSocket => ipResults.any((r) => r.probe?.websocket == true);

  int get bestLatency {
    int? min;
    for (final ip in ipResults) {
      final lat = ip.minLatency;
      if (lat != null && (min == null || lat < min)) {
        min = lat;
      }
    }
    return min ?? 999999;
  }

  Map<String, dynamic> toJson() => {
        'target': target,
        'isActive': isActive,
        'cnames': cnames,
        'diagnosticNote': diagnosticNote,
        'ipResults': ipResults.map((e) => e.toJson()).toList(),
      };

  factory DomainScanResult.fromJson(Map<String, dynamic> json) => DomainScanResult(
        target: (json['target'] as String?) ?? '',
        isActive: (json['isActive'] as bool?) ?? false,
        cnames: ((json['cnames'] as List?) ?? const []).map((e) => e.toString()).toList(),
        diagnosticNote: json['diagnosticNote'] as String?,
        ipResults: ((json['ipResults'] as List?) ?? [])
            .map((e) => IpScanResult.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class DeviceNetworkInfo {
  const DeviceNetworkInfo({
    required this.ok,
    this.ip = '',
    this.isp = '',
    this.country = '',
    this.city = '',
    this.error,
  });

  final bool ok;
  final String ip;
  final String isp;
  final String country;
  final String city;
  final String? error;
}

class ScanHistoryEntry {
  const ScanHistoryEntry({
    required this.id,
    required this.timestamp,
    required this.totalTargets,
    required this.activeCount,
    required this.cfCount,
    required this.results,
  });

  final int id;
  final DateTime timestamp;
  final int totalTargets;
  final int activeCount;
  final int cfCount;
  final List<DomainScanResult> results;

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'totalTargets': totalTargets,
        'activeCount': activeCount,
        'cfCount': cfCount,
        'results': results.map((e) => e.toJson()).toList(),
      };

  factory ScanHistoryEntry.fromJson(Map<String, dynamic> json) => ScanHistoryEntry(
        id: (json['id'] as num?)?.toInt() ?? 0,
        timestamp: DateTime.tryParse((json['timestamp'] as String?) ?? '') ?? DateTime.now(),
        totalTargets: (json['totalTargets'] as num?)?.toInt() ?? 0,
        activeCount: (json['activeCount'] as num?)?.toInt() ?? 0,
        cfCount: (json['cfCount'] as num?)?.toInt() ?? 0,
        results: ((json['results'] as List?) ?? [])
            .map((e) => DomainScanResult.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
