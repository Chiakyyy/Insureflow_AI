import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');

// Provides the lightweight internet reachability check service.
final internetCheckServiceProvider = Provider<InternetCheckService>((ref) {
  return InternetCheckService();
});

// Checks real server reachability with a bounded dns lookup timeout.
class InternetCheckService {
  // Returns true when the configured backend host is reachable.
  Future<bool> hasInternetAccess() async {
    if (kIsWeb) {
      return true;
    }

    final uri = Uri.tryParse(_supabaseUrl);
    final host =
        (uri != null && uri.host.isNotEmpty) ? uri.host : 'example.com';

    try {
      // Tests real tcp connectivity on port 443 to bypass stale dns cache.
      final socket = await Socket.connect(
        host,
        443,
        timeout: const Duration(milliseconds: 1500),
      );
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
