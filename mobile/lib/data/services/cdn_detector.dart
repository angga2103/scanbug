class CdnDetector {
  static const Map<String, List<String>> cdnRanges = {
    'Cloudflare': [
      '173.245.48.0/20',
      '103.21.244.0/22',
      '103.22.200.0/22',
      '103.31.4.0/22',
      '141.101.64.0/18',
      '108.162.192.0/18',
      '190.93.240.0/20',
      '188.114.96.0/20',
      '197.234.240.0/22',
      '198.41.128.0/17',
      '162.158.0.0/15',
      '104.16.0.0/13',
      '104.24.0.0/14',
      '172.64.0.0/13',
      '131.0.72.0/22',
    ],
    'Fastly': [
      '23.235.32.0/20',
      '43.249.72.0/22',
      '103.244.50.0/24',
      '103.245.222.0/23',
      '103.245.224.0/24',
      '104.156.80.0/20',
      '140.248.64.0/18',
      '140.248.128.0/17',
      '146.75.0.0/17',
      '151.101.0.0/16',
      '157.52.64.0/18',
      '167.82.0.0/17',
      '172.111.64.0/18',
      '185.31.16.0/22',
      '199.27.72.0/21',
      '199.232.0.0/16',
    ],
    'CloudFront': [
      '13.32.0.0/15',
      '13.35.0.0/16',
      '13.224.0.0/14',
      '18.64.0.0/14',
      '18.154.0.0/15',
      '18.160.0.0/15',
      '52.84.0.0/15',
      '54.182.0.0/16',
      '54.192.0.0/16',
      '54.230.0.0/16',
      '99.84.0.0/16',
      '108.138.0.0/15',
      '130.176.0.0/16',
      '143.204.0.0/16',
      '205.251.192.0/19',
    ],
    'Akamai': [
      '23.0.0.0/12',
      '23.32.0.0/11',
      '23.64.0.0/14',
      '23.192.0.0/11',
      '104.64.0.0/10',
      '184.24.0.0/13',
      '184.50.0.0/15',
      '184.84.0.0/14',
    ],
  };

  static final RegExp _ipv4Regex = RegExp(
    r'^((25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)$',
  );

  static final RegExp _cidrRegex = RegExp(
    r'^((25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)/(\d|[12]\d|3[0-2])$',
  );

  static final RegExp _domainRegex = RegExp(
    r'^(?!-)[a-zA-Z0-9-]{1,63}(?<!-)(\.[a-zA-Z0-9-]{1,63})+$',
  );

  static bool isIpv4(String input) => _ipv4Regex.hasMatch(input.trim());

  static bool isCidr(String input) => _cidrRegex.hasMatch(input.trim());

  static String _stripSchemeAndPort(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'/.*$'), '')
        .replaceFirst(RegExp(r':\d+$'), '')
        .replaceFirst(RegExp(r'^\*\.'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  static String? sanitizeDomain(String input) {
    final cleaned = _stripSchemeAndPort(input);
    if (cleaned.isEmpty ||
        cleaned.length > 253 ||
        isIpv4(cleaned) ||
        !_domainRegex.hasMatch(cleaned)) {
      return null;
    }
    return cleaned;
  }

  static int ipToUint32(String ip) {
    final parts = ip.split('.');
    int result = 0;
    for (final p in parts) {
      result = ((result << 8) | int.parse(p)) & 0xFFFFFFFF;
    }
    return result;
  }

  static String uint32ToIp(int value) {
    return '${(value >> 24) & 0xFF}.${(value >> 16) & 0xFF}.${(value >> 8) & 0xFF}.${value & 0xFF}';
  }

  static bool cidrContains(String cidr, String ip) {
    if (!isIpv4(ip)) return false;
    final parts = cidr.split('/');
    if (parts.length != 2 || !isIpv4(parts[0])) return false;
    final bits = int.tryParse(parts[1]);
    if (bits == null || bits < 0 || bits > 32) return false;
    final mask = bits == 0 ? 0 : ((0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF);
    return (ipToUint32(ip) & mask) == (ipToUint32(parts[0]) & mask);
  }

  static bool isCloudflareIp(String ip) {
    return cdnRanges['Cloudflare']!.any((cidr) => cidrContains(cidr, ip));
  }

  static String? detectByIp(String ip) {
    if (!isIpv4(ip)) return null;
    for (final entry in cdnRanges.entries) {
      if (entry.value.any((cidr) => cidrContains(cidr, ip))) {
        return entry.key;
      }
    }
    return null;
  }

  static String? detectByCnames(List<String> cnames) {
    for (final raw in cnames) {
      final c = raw.toLowerCase();
      if (c.contains('cloudflare')) return 'Cloudflare';
      if (c.contains('cloudfront')) return 'CloudFront';
      if (c.contains('fastly')) return 'Fastly';
      if (c.contains('akamai') || c.contains('edgekey') || c.contains('edgesuite')) {
        return 'Akamai';
      }
      if (c.contains('vercel')) return 'Vercel';
      if (c.contains('azureedge') || c.contains('azurefd')) return 'Azure CDN';
    }
    return null;
  }

  static String? detectByHeaders(Map<String, String> headers) {
    final lower = {
      for (final e in headers.entries) e.key.toLowerCase(): e.value.toLowerCase(),
    };
    final server = lower['server'] ?? '';
    if (lower.containsKey('cf-ray') || server.contains('cloudflare')) return 'Cloudflare';
    if (lower.containsKey('x-amz-cf-id') || server.contains('cloudfront')) return 'CloudFront';
    if ((lower['x-served-by'] ?? '').contains('cache-') || lower.containsKey('fastly-restarts')) {
      return 'Fastly';
    }
    if (server.contains('akamai') || lower.containsKey('x-akamai-transformed')) return 'Akamai';
    if (server.contains('gws') || server.contains('esf') || server.contains('sffe')) {
      return 'Google';
    }
    if (server.contains('vercel')) return 'Vercel';
    return null;
  }

  static List<String> expandCidr(String cidr, {int maxHosts = 256}) {
    if (!isCidr(cidr)) return const [];
    final parts = cidr.split('/');
    final bits = int.parse(parts[1]);
    final mask = bits == 0 ? 0 : ((0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF);
    final network = ipToUint32(parts[0]) & mask;
    final hostCount = 1 << (32 - bits);
    final capped = hostCount > maxHosts ? maxHosts : hostCount;
    final start = bits <= 30 ? 1 : 0;
    final end = bits <= 30 ? capped - 1 : capped;
    final list = <String>[];
    for (int i = start; i < end; i++) {
      list.add(uint32ToIp((network + i) & 0xFFFFFFFF));
    }
    return list;
  }

  /// Parses mixed domains, URLs, IPv4, IPv4:port, and CIDR ranges cleanly.
  static List<String> parseTargets(String rawInput) {
    final tokens = rawInput
        .split(RegExp(r'[\r\n,;\s]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);

    final out = <String>{};
    for (final token in tokens) {
      if (isCidr(token)) {
        out.addAll(expandCidr(token, maxHosts: 256));
        continue;
      }
      final cleaned = _stripSchemeAndPort(token);
      if (isIpv4(cleaned)) {
        out.add(cleaned);
      } else {
        final dom = sanitizeDomain(cleaned);
        if (dom != null) out.add(dom);
      }
    }
    return out.toList();
  }

  static String countryFlag(String cc) {
    if (cc.length != 2 || cc == 'UN') return '🌐';
    final upper = cc.toUpperCase();
    final first = upper.codeUnitAt(0) + 127397;
    final second = upper.codeUnitAt(1) + 127397;
    return String.fromCharCodes([first, second]);
  }
}
