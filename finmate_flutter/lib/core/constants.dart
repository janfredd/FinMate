// Central constants: API base, defaults, regex helpers shared with backend.
class AppConstants {
  static const String apiBaseUrl =
      String.fromEnvironment('API_BASE_URL',
          defaultValue: 'https://finmate-production-2635dd5a.up.railway.app');
  static const List<String> defaultCategories = [
    'Food', 'Transportation', 'Shopping', 'Entertainment',
    'Bills', 'Health', 'Education', 'Others'
  ];
}
