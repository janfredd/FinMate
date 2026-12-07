import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import '../../data/datasources/api_service.dart';
import '../../data/models/models.dart';

final authStateProvider = StateProvider<bool>((_) => false);
final pendingPaymentOrderProvider = StateProvider<String?>((_) => null);

// Persists the user's theme choice so dark mode survives app restarts.
class ThemeController extends StateNotifier<ThemeMode> {
  ThemeController(super.state);

  static const _prefsKey = 'theme_mode';

  Future<void> _persist(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _prefsKey, mode == ThemeMode.dark ? 'dark' : 'light');
    } catch (_) {
      // Persisting is best-effort; the in-memory choice still applies.
    }
  }

  void setMode(ThemeMode mode) {
    if (state == mode) return;
    state = mode;
    _persist(mode);
  }

  void toggle() => setMode(
      state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);

  static Future<ThemeMode> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_prefsKey) == 'dark'
          ? ThemeMode.dark
          : ThemeMode.light;
    } catch (_) {
      return ThemeMode.light;
    }
  }
}

final themeProvider =
    StateNotifierProvider<ThemeController, ThemeMode>((_) =>
        ThemeController(ThemeMode.light));

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient();
  client.onUnauthorized = () async {
    ref.read(authStateProvider.notifier).state = false;
    appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
  };
  return client;
});
final apiProvider = Provider((ref) => ApiService(ref.watch(apiClientProvider)));

final categoriesProvider = FutureProvider<List<Category>>(
    (ref) => ref.watch(apiProvider).categories());
final profileProvider = FutureProvider<Map<String, dynamic>>(
    (ref) => ref.watch(apiProvider).profile());
final txnsProvider =
    FutureProvider<List<Txn>>((ref) => ref.watch(apiProvider).transactions());
final summaryProvider =
    FutureProvider<Summary>((ref) => ref.watch(apiProvider).summary());
final breakdownProvider = FutureProvider<List<Map<String, dynamic>>>(
    (ref) => ref.watch(apiProvider).breakdown());
final budgetsProvider =
    FutureProvider<List<Budget>>((ref) => ref.watch(apiProvider).budgets());
final insightsProvider = FutureProvider<List<Map<String, dynamic>>>(
    (ref) => ref.watch(apiProvider).insights(refresh: true));

// Chat state for AI Assistant screen.
class ChatMsg {
  final String role; // user | ai
  final String text;
  final bool showUpgrade;
  ChatMsg(this.role, this.text, {this.showUpgrade = false});
}

class ChatNotifier extends StateNotifier<List<ChatMsg>> {
  ChatNotifier() : super([]);
  void addUser(String t) => state = [...state, ChatMsg('user', t)];
  void addAi(String t, {bool showUpgrade = false}) =>
      state = [...state, ChatMsg('ai', t, showUpgrade: showUpgrade)];
}

final chatProvider =
    StateNotifierProvider<ChatNotifier, List<ChatMsg>>((_) => ChatNotifier());

void refreshAll(WidgetRef ref) {
  ref.invalidate(txnsProvider);
  ref.invalidate(summaryProvider);
  ref.invalidate(breakdownProvider);
  ref.invalidate(budgetsProvider);
  ref.invalidate(categoriesProvider);
  ref.invalidate(profileProvider);
}
