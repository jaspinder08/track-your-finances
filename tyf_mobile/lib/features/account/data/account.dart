import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme_controller.dart';

/// The display name belongs to the local profile.
final localProfileNameProvider = NotifierProvider<LocalProfileName, String?>(
  LocalProfileName.new,
);

class LocalProfileName extends Notifier<String?> {
  static const _key = 'user_name';

  @override
  String? build() {
    final name = ref.watch(sharedPreferencesProvider)?.getString(_key);
    return name == null || name.trim().isEmpty ? null : name;
  }

  Future<void> rename(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await ref.read(sharedPreferencesProvider)?.setString(_key, trimmed);
    state = trimmed;
  }
}
