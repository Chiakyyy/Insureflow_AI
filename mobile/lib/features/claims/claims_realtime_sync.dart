import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_controller.dart';
import '../notifications/notification_center_screen.dart';
import 'claims_repository.dart';

// Subscribes to realtime claim updates for the authenticated policyholder.
final claimsRealtimeSyncProvider = Provider<void>((ref) {
  final authState = ref.watch(authControllerProvider);
  final user = authState.session?.user;
  if (user == null || authState.isStaffBlocked) {
    return;
  }

  final client = Supabase.instance.client;
  Timer? debounce;

  void scheduleRefresh() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () {
      ref.invalidate(homeClaimsSummaryProvider);
      ref.invalidate(inAppNotificationsProvider);
      ref.invalidate(claimDetailProvider);
    });
  }

  final channel = client.channel('policyholder-claims-${user.id}');

  try {
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'claims',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'owner_id',
            value: user.id,
          ),
          callback: (_) => scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'claim_status_history',
          callback: (_) => scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'claim_document_requests',
          callback: (_) => scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'claim_attachments',
          callback: (_) => scheduleRefresh(),
        )
        .subscribe();
  } catch (_) {
    // Ignores realtime subscription errors when offline.
  }

  ref.onDispose(() {
    debounce?.cancel();
    client.removeChannel(channel);
  });
});
