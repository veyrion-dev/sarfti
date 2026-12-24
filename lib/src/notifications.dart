/// Local notifications: commitment reminders reconciled from stored
/// intent on every change/launch, plus immediate budget alerts.
/// No exact-alarm permission: inexact scheduling is enough for a
/// 9am reminder and avoids policy-sensitive powers.
library;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'controller.dart';
import 'l10n.dart';
import 'logic.dart';
import 'models.dart';
import 'money.dart';

class LocalReminderService implements ReminderService {
  LocalReminderService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const _channelId = 'sarfti_reminders';
  static const _budgetChannelId = 'sarfti_budget_alerts';

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(local.identifier));
    } catch (_) {
      // Fall back to the timezone package default; reminders still fire,
      // possibly offset, rather than crashing the app.
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _initialized = true;
  }

  @override
  Future<bool> requestPermission() async {
    // Plugin failures (denied/revoked permission, OEM quirks) must never
    // crash the app; reminders simply stay off.
    try {
      await _ensureInitialized();
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> reconcile(AppData data, AppStrings strings) async {
    try {
      await _reconcile(data, strings);
    } catch (_) {
      // Scheduling failure (permission revoked, XOS restrictions, plugin
      // error) is recoverable: next launch/change reconciles again.
    }
  }

  Future<void> _reconcile(AppData data, AppStrings strings) async {
    await _ensureInitialized();
    await _plugin.cancelAll();
    if (!data.settings.remindersEnabled) return;
    final now = DateTime.now();
    final today = dateOnly(now);
    var id = 1000;
    for (final commitment in data.commitments) {
      if (!commitment.active) continue;
      // Schedule the next few occurrences so reminders survive without
      // opening the app; reconcile on launch tops them up again.
      final horizon = today.add(const Duration(days: 370));
      final occurrences = occurrencesBetween(commitment, today, horizon)
          .where(
            (d) =>
                commitment.lastPaidDate == null ||
                d.isAfter(parseDateKey(commitment.lastPaidDate!)),
          )
          .take(6);
      for (final due in occurrences) {
        final remindDay = due.subtract(
          Duration(days: commitment.reminderDaysBefore),
        );
        final fireAt = DateTime(
          remindDay.year,
          remindDay.month,
          remindDay.day,
          9,
        );
        if (!fireAt.isAfter(now)) continue;
        final currency = data.settings.currency;
        final amount =
            '${formatMinor(commitment.amountMinor, currency)} ${currency.symbol(strings.arabic)}';
        await _plugin.zonedSchedule(
          id: id++,
          title: strings.t('reminder_title'),
          body: strings
              .t('reminder_body')
              .replaceAll('{title}', commitment.title)
              .replaceAll('{amount}', amount)
              .replaceAll('{date}', formatDate(strings, due, today: today)),
          scheduledDate: tz.TZDateTime.from(fireAt, tz.local),
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              strings.t('reminders'),
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    }
  }

  @override
  Future<void> showBudgetAlert({
    required String title,
    required String body,
    required int id,
  }) async {
    try {
      await _showBudgetAlert(title: title, body: body, id: id);
    } catch (_) {
      // A failed alert must never break the transaction that triggered it.
    }
  }

  Future<void> _showBudgetAlert({
    required String title,
    required String body,
    required int id,
  }) async {
    await _ensureInitialized();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _budgetChannelId,
          'Budget alerts',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      ),
    );
  }
}
