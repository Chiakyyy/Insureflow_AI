import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../../policies/policy_models.dart';

// Provides the local policy expiry reminder service.
final expiryReminderServiceProvider = Provider<ExpiryReminderService>((ref) {
  return ExpiryReminderService();
});

// Tracks whether local expiry reminders are enabled by the user.
final expiryRemindersEnabledProvider =
    NotifierProvider<ExpiryRemindersEnabledNotifier, bool>(
  ExpiryRemindersEnabledNotifier.new,
);

// Manages the user preference for local expiry reminders.
class ExpiryRemindersEnabledNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  // Toggles local expiry reminders on or off.
  void setEnabled(bool enabled) {
    state = enabled;
  }
}

// Schedules thirty-day and seven-day local notifications for policy expiry.
class ExpiryReminderService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  // Initializes the local notifications plugin and timezone database.
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Africa/Casablanca'));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings();
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(settings: settings);
    _initialized = true;
  }

  // Requests android notification permission politely without blocking flows.
  Future<bool> requestPermissionIfNeeded() async {
    await initialize();
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      return (await androidImpl.requestNotificationsPermission()) ?? false;
    }
    return true;
  }

  // Schedules thirty-day and seven-day reminders at nine am local time.
  Future<void> scheduleForPolicy(
    PolicyModel policy, {
    int firstReminderDays = 30,
    int secondReminderDays = 7,
  }) async {
    if (policy.isArchived) {
      await cancelForPolicy(policy.id);
      return;
    }

    final granted = await requestPermissionIfNeeded();
    if (!granted) {
      return;
    }

    await cancelForPolicy(policy.id);

    await _scheduleOffset(
      policy: policy,
      daysBefore: firstReminderDays,
      notificationId: _notificationId(policy.id, firstReminderDays),
    );
    await _scheduleOffset(
      policy: policy,
      daysBefore: secondReminderDays,
      notificationId: _notificationId(policy.id, secondReminderDays),
    );
  }

  // Schedules a single offset reminder if its trigger date is in the future.
  Future<void> _scheduleOffset({
    required PolicyModel policy,
    required int daysBefore,
    required int notificationId,
  }) async {
    final targetDate = policy.endDate.subtract(Duration(days: daysBefore));
    final scheduled = tz.TZDateTime(
      tz.local,
      targetDate.year,
      targetDate.month,
      targetDate.day,
      9,
    );

    if (!scheduled.isAfter(tz.TZDateTime.now(tz.local))) {
      return;
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'insureflow_expiry_reminders',
        'Rappels d’échéance',
        channelDescription: 'Rappels locaux avant l’expiration des contrats.',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _plugin.zonedSchedule(
      id: notificationId,
      title: 'Rappel indicatif d’échéance',
      body:
          'Rappel indicatif : votre contrat ${policy.insurerName} (${policy.policyNumber}) '
          'expire dans $daysBefore jours.',
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  // Cancels both scheduled reminders for a given policy id.
  Future<void> cancelForPolicy(String policyId) async {
    await initialize();
    await _plugin.cancel(id: _notificationId(policyId, 30));
    await _plugin.cancel(id: _notificationId(policyId, 7));
  }

  // Cancels all scheduled local expiry reminders.
  Future<void> cancelAll() async {
    await initialize();
    await _plugin.cancelAll();
  }

  // Fires a high-importance test notification after five seconds.
  Future<bool> scheduleTestNotificationInFiveSeconds() async {
    final granted = await requestPermissionIfNeeded();
    if (!granted) {
      return false;
    }

    Future.delayed(const Duration(seconds: 5), () async {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'insureflow_expiry_test',
          'Test de rappels',
          channelDescription: 'Canal de test pour les notifications locales.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );
      await _plugin.show(
        id: 999001,
        title: 'InsureFlow AI — Test',
        body: 'Rappel indicatif (Test) : votre contrat expire prochainement.',
        notificationDetails: details,
      );
    });
    return true;
  }

  // Derives a deterministic positive integer id from policy id and offset.
  int _notificationId(String policyId, int offsetDays) {
    return (policyId.hashCode ^ offsetDays).abs() & 0x7FFFFFFF;
  }
}
