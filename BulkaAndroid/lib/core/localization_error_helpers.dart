part of '../main.dart';

String localizeErrorMessage(
  Object? error, {
  String fallbackKey = 'error_generic',
}) {
  final code = error is ApiException ? error.code : null;
  switch (code) {
    case 'DELIVERY_RESOLUTION_INVALID_SLOT':
      return 'delivery_choice_slot_changed'.tr;
    case 'DELIVERY_RESOLUTION_CONFLICT':
    case 'DELIVERY_RESOLUTION_DELIVERY_ACTIVE':
      return 'delivery_choice_changed'.tr;
    case 'DELIVERY_TEMPORARILY_UNAVAILABLE':
      return 'checkout_delivery_unavailable'.tr;
    case 'CHECKOUT_BONUS_CHANGED':
    case 'CHECKOUT_BONUS_UNAVAILABLE':
      return 'checkout_bonus_changed'.tr;
    case 'PROMO_DELIVERY_ONLY':
      return 'checkout_promo_delivery_only'.tr;
    case 'CHECKOUT_QUOTE_CHANGED':
      return 'checkout_quote_changed'.tr;
    case 'CHECKOUT_DELIVERY_UNAVAILABLE':
      return 'checkout_delivery_estimate_unavailable'.tr;
    case 'CHECKOUT_DELIVERY_SLOT_UNAVAILABLE':
      return 'checkout_delivery_no_slots'.tr;
    case 'INVALID_CREDENTIALS':
      return 'error_login'.tr;
    case 'ACCOUNT_NOT_FOUND':
      return 'auth_account_not_found'.tr;
    case 'PASSWORD_SETUP_REQUIRED':
      return 'auth_password_setup_required'.tr;
    case 'ACCOUNT_EXISTS':
      return 'auth_account_exists'.tr;
    case 'CASHIER_INVITE_UNAVAILABLE':
      return 'cashier_qr_unavailable'.tr;
    case 'INVALID_PASSWORD':
      return 'auth_password_rules'.tr;
    case 'OTP_RATE_LIMITED':
      return 'otp_request_wait'.tr;
    case 'OTP_SMS_IP_LIMITED':
      return 'otp_sms_network_limit'.tr;
    case 'OTP_SMS_CHALLENGE':
      return 'otp_sms_challenge_error'.tr;
    case 'OTP_SMS_PROOF_USED':
      return 'otp_sms_request_used'.tr;
    case 'OTP_CHANNEL_UNAVAILABLE':
      return 'otp_channel_unavailable'.tr;
    case 'OTP_INVALID_PHONE':
      return 'otp_kz_phone_required'.tr;
    case 'OTP_SEND_FAILED':
      return 'error_send_code'.tr;
    case 'OTP_PROVIDER_UNAVAILABLE':
    case 'OTP_UNAVAILABLE':
      return fallbackKey == 'error_verify_code'
          ? 'error_verify_code'.tr
          : 'error_send_code'.tr;
    case 'ONLINE_ORDERING_DISABLED':
      return 'checkout_online_ordering_disabled'.tr;
    case 'SESSION_IDENTITY_CHANGED':
      return 'error_session_changed'.tr;
    case 'LOGOUT_RETRY_REQUIRED':
      return 'logout_failed_retry'.tr;
    case 'INVALID_OTP':
      return 'error_invalid_code'.tr;
    case 'OTP_EXPIRED':
      return 'error_otp_inactive'.tr;
    case 'OTP_ATTEMPTS_EXCEEDED':
      return 'error_otp_attempts'.tr;
    case 'WRONG_OTP_PURPOSE':
      return 'error_otp_wrong_purpose'.tr;
  }
  final raw = error is ApiException ? error.message : (error?.toString() ?? '');
  final deliveryMinimum = RegExp(
    r'Минимальная сумма доставки\s*[—–:-]?\s*(\d[\d\s\u00a0\u202f]*)\s*₸',
    caseSensitive: false,
  ).firstMatch(raw);
  if (deliveryMinimum != null) {
    return 'checkout_delivery_minimum'.trArgs({
      'amount': deliveryMinimum
          .group(1)!
          .trim()
          .replaceAll(RegExp(r'[\s\u00a0\u202f]+'), ' '),
    });
  }
  final value = raw.toLowerCase();
  if (value.contains('city') || value.contains('город')) {
    return 'error_load_cities'.tr;
  }
  if (value.contains('send') && value.contains('code') ||
      value.contains('отправ') && value.contains('код')) {
    return 'error_send_code'.tr;
  }
  if (value.contains('invalid code') ||
      value.contains('wrong code') ||
      value.contains('неверн') && value.contains('код')) {
    return 'error_invalid_code'.tr;
  }
  if (value.contains('registr')) return 'error_register'.tr;
  if (value.contains('session') || value.contains('сесси')) {
    return 'error_session_missing'.tr;
  }
  if (value.contains('delet') || value.contains('удал')) {
    return 'error_delete_account'.tr;
  }
  if (value.contains('sav') || value.contains('сохран')) {
    return 'error_save'.tr;
  }
  if (value.contains('whatsapp')) return 'error_open_whatsapp'.tr;
  if (value.contains('telegram')) return 'error_open_telegram'.tr;
  if (value.contains('wallet')) return 'wallet_unavailable'.tr;
  if (value.contains('network') ||
      value.contains('socket') ||
      value.contains('timeout') ||
      value.contains('сет')) {
    return 'error_network'.tr;
  }
  return fallbackKey.tr;
}

void showApiErrorSnackBar(
  BuildContext context,
  Object error, {
  String fallbackKey = 'error_generic',
}) {
  final message = localizeErrorMessage(error, fallbackKey: fallbackKey);
  final supportCode = error is ApiException ? error.supportCode : null;
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      bulkaSnackBar(
        behavior: SnackBarBehavior.floating,
        content: Semantics(
          liveRegion: true,
          child: Text(
            supportCode == null
                ? message
                : '$message\n${'support_code'.trArgs({'code': supportCode})}',
          ),
        ),
        action: supportCode == null
            ? null
            : SnackBarAction(
                label: 'copy_support_code'.tr,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: supportCode));
                  messenger.showSnackBar(
                    bulkaSnackBar(content: Text('support_code_copied'.tr)),
                  );
                },
              ),
      ),
    );
}
