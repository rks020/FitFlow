import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/colors.dart';

/// Üyelik başlangıç/bitiş tarihleri için ortak yardımcılar.
class MembershipUtils {
  static const defaultReminderDays = [7];

  /// 0 = bitiş günü
  static const reminderDayOptions = [0, 1, 2, 3, 4, 5, 6, 7, 10, 14, 30];

  static String reminderDayLabel(int day) =>
      day == 0 ? 'Bitiş günü' : '$day gün kala';

  /// Veritabanındaki DATE kolonu için saat içermeyen 'yyyy-MM-dd' metni.
  static String? toDbDate(DateTime? date) =>
      date == null ? null : DateFormat('yyyy-MM-dd', 'en_US').format(date);

  static DateTime? parseDbDate(dynamic value) =>
      value == null ? null : DateTime.tryParse(value.toString());

  static String format(DateTime? date) =>
      date == null ? '-' : DateFormat('dd.MM.yyyy').format(date);

  static int daysUntil(DateTime date) {
    final now = DateTime.now();
    return DateTime.utc(date.year, date.month, date.day)
        .difference(DateTime.utc(now.year, now.month, now.day))
        .inDays;
  }

  static String statusText(DateTime endDate) {
    final days = daysUntil(endDate);
    if (days < 0) return 'Üyelik süresi doldu';
    if (days == 0) return 'Üyelik bugün bitiyor';
    return 'Üyeliğin bitmesine $days gün kaldı';
  }

  static Color statusColor(DateTime endDate) {
    final days = daysUntil(endDate);
    if (days <= 0) return AppColors.accentRed;
    if (days <= 3) return AppColors.accentOrange;
    if (days <= 7) return AppColors.primaryYellow;
    return AppColors.accentGreen;
  }
}
