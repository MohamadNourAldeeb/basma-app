import 'dart:io';

/// Result of validating a server URL typed by the user.
class ServerUrlCheck {
  const ServerUrlCheck._(this.url, this.error, this.insecurePublic);
  final String? url; // normalized, no trailing slash
  final String? error; // Arabic message when invalid
  final bool insecurePublic; // http:// to a non-local host

  bool get ok => url != null;
}

/// Validates and normalizes the server base URL.
///
/// Rules: http/https only, host required, no credentials, query or fragment;
/// trailing slashes removed; an optional path prefix (reverse proxy) is kept.
/// Plain http is accepted for private/local addresses (LAN testing); for any
/// public host it is flagged so the UI can refuse or warn.
ServerUrlCheck checkServerUrl(String input) {
  var raw = input.trim();
  if (raw.isEmpty) return const ServerUrlCheck._(null, 'اكتب رابط السيرفر', false);
  if (raw.length > 2048) return const ServerUrlCheck._(null, 'الرابط طويل جداً', false);
  if (!raw.contains('://')) raw = 'https://$raw';
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.host.isEmpty) return const ServerUrlCheck._(null, 'رابط غير صالح', false);
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    return const ServerUrlCheck._(null, 'يجب أن يبدأ الرابط بـ http أو https', false);
  }
  if (uri.userInfo.isNotEmpty) return const ServerUrlCheck._(null, 'لا تضع اسم مستخدم أو كلمة مرور داخل الرابط', false);
  if (uri.hasQuery || uri.hasFragment) return const ServerUrlCheck._(null, 'أزل ما بعد علامة ? أو # من الرابط', false);
  if (!RegExp(r'^[A-Za-z0-9.\-:\[\]]+$').hasMatch(uri.host)) {
    return const ServerUrlCheck._(null, 'اسم المضيف غير صالح', false);
  }
  var path = uri.path.replaceAll(RegExp(r'/+$'), '');
  // Users may paste the API path; the app adds /api/v1 itself.
  path = path.replaceAll(RegExp(r'/api/v1$'), '');
  final normalized = Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null, path: path).toString();
  final insecure = uri.scheme == 'http' && !isPrivateHost(uri.host);
  return ServerUrlCheck._(normalized, null, insecure);
}

bool isPrivateHost(String host) {
  final h = host.toLowerCase().replaceAll('[', '').replaceAll(']', '');
  if (h == 'localhost' || h.endsWith('.local') || h.endsWith('.lan') || h.endsWith('.internal')) return true;
  final ip = InternetAddress.tryParse(h);
  if (ip == null) return false;
  if (ip.isLoopback || ip.isLinkLocal) return true;
  final b = ip.rawAddress;
  if (ip.type == InternetAddressType.IPv4) {
    return b[0] == 10 ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
        (b[0] == 192 && b[1] == 168) ||
        (b[0] == 100 && b[1] >= 64 && b[1] <= 127); // CGNAT / Tailscale
  }
  return (b[0] & 0xfe) == 0xfc; // IPv6 unique local fc00::/7
}
