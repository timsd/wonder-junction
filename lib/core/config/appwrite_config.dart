/// Appwrite configuration for Wonder Junction (separate project on the same
/// ALIVE-NG Appwrite server, using built-in Appwrite Push without FCM).
abstract final class AppwriteConfig {
  static const String endpoint = String.fromEnvironment(
    'WONDER_APPWRITE_ENDPOINT',
    defaultValue: 'https://api.alivenigeria.org/v1',
  );

  static const String projectId = String.fromEnvironment(
    'WONDER_APPWRITE_PROJECT_ID',
    defaultValue: '',
  );

  static const String databaseId = String.fromEnvironment(
    'WONDER_APPWRITE_DATABASE_ID',
    defaultValue: 'wonder_junction_db',
  );

  static const String profilesCollectionId = 'player_profiles';
  static const String followupCollectionId = 'followup_requests';
  static const String donationsCollectionId = 'donations';
  static const String appMetaTableId = 'app_meta';
  static const String latestReleaseRowId = 'latest_release';
  static const String followupAlertFunctionId = 'followup_alert';

  static const String currentAppVersion = String.fromEnvironment(
    'WONDER_APP_VERSION',
    defaultValue: '1.0.9',
  );
  static const int currentAppBuild = int.fromEnvironment(
    'WONDER_APP_BUILD',
    defaultValue: 10,
  );
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.alive.wonderjunction';

  static const int responseSlaMinutes = 10;

  static const String senderEmail = String.fromEnvironment(
    'SENDER_EMAIL',
    defaultValue: 'Wonder App <wj-msg@app.alivenigeria.org>',
  );
  static const String receiptSenderEmail = String.fromEnvironment(
    'RECEIPT_SENDER_EMAIL',
    defaultValue: 'Wonder App <wj-receipts@app.alivenigeria.org>',
  );
  static const String replyToEmail = String.fromEnvironment(
    'REPLY_TO_EMAIL',
    defaultValue: 'app@alivenigeria.org',
  );

  static const bool paystackTestMode = bool.fromEnvironment(
    'PAYSTACK_TEST_MODE',
    defaultValue: false,
  );
  static const String paystackPublicKey = String.fromEnvironment(
    'PAYSTACK_PUBLIC_KEY',
    defaultValue: '',
  );
  static const String paystackPaymentsProjectId = String.fromEnvironment(
    'ALIVE_MAIN_PROJECT_ID',
    defaultValue: '6a3bef53002f5090dedf',
  );
  static const String paystackPaymentsFunctionId = String.fromEnvironment(
    'PAYSTACK_PAYMENTS_FUNCTION_ID',
    defaultValue: 'paystack_payments',
  );
  static const String paystackCallbackUrl = String.fromEnvironment(
    'PAYSTACK_CALLBACK_URL',
    defaultValue: 'https://pay.alivenigeria.org/payment/return?app=wonder_junction',
  );
  static const String paystackWebhookUrl = String.fromEnvironment(
    'PAYSTACK_WEBHOOK_URL',
    defaultValue: 'https://api.alivenigeria.org/webhooks/paystack',
  );
  static const String keepersOfKingdomUrl = String.fromEnvironment(
    'KEEPERS_OF_KINGDOM_URL',
    defaultValue:
        'https://play.google.com/store/apps/details?id=com.aliveng.keepersofthekingdom',
  );
  static const String supportCheckoutUrl = String.fromEnvironment(
    'WONDER_DONATION_URL',
    defaultValue: 'https://app.alivenigeria.org/donation.html?app=wonder_junction',
  );

  static const String pushEndpoint = String.fromEnvironment(
    'WONDER_APPWRITE_PUSH_ENDPOINT',
    defaultValue: 'mqtts://api.alivenigeria.org:8883',
  );

  static bool get isConfigured => projectId.trim().isNotEmpty;
}
