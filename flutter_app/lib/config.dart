class AppConfig {
  static String get apiBaseUrl => const String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://digital-product-ai-studio1.ethiodeploy.xyz',
  );

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://mbsjddlqmifzoytgwqox.supabase.co',
  );

  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static const authRedirectUrl =
      'com.digitalempire.digitalproductaistudio://login-callback';
}
