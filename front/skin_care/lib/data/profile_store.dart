import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';

/// Holds the profile in memory and saves it in SharedPreferences.
class ProfileStore {
  ProfileStore._();

  static const String keyProfile = 'userProfileV1';

  static final ValueNotifier<UserProfile> profile =
      ValueNotifier<UserProfile>(const UserProfile());

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyProfile);
    profile.value =
        raw == null ? const UserProfile() : UserProfile.fromJsonString(raw);
  }

  static Future<void> save(UserProfile value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyProfile, value.toJsonString());
    profile.value = value;
  }
}

/// Formats minutes since midnight as a local time like "08:30".
String formatReminderTime(int minutes) {
  final hour = (minutes ~/ 60) % 24;
  final minute = minutes % 60;
  return '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';
}
