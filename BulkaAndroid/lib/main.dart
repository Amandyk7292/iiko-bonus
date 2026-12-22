import 'screens/play_view.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'dart:async';
import 'widgets/quantity_hold.dart';
import 'package:clock/clock.dart' show clock;
import 'package:local_auth/local_auth.dart' as biometric;
import 'package:flutter_secure_storage/flutter_secure_storage.dart' as vault;
import 'package:cryptography/cryptography.dart' as crypt;
import 'package:crypto/crypto.dart' as digests;
import 'dart:convert';
import 'dart:io' as io;
import 'dart:math';
import 'dart:ui' as ui;
import 'widgets/order_motion.dart';
import 'widgets/sushi_banner.dart';
import 'widgets/home_banner_rail.dart';
import 'widgets/quiet_light.dart';
export 'widgets/quiet_light.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart'
    show CupertinoPicker;
import 'core/gift_contacts_stub.dart'
    if (dart.library.js_interop) 'core/gift_contacts_web.dart'
    as gift_contacts;
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary, RenderSliver, RenderViewport;
import 'package:flutter/services.dart';
import 'core/foreground_notice_stub.dart'
    if (dart.library.js_interop) 'core/foreground_notice_web.dart' as system_notice;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:home_widget/home_widget.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:latlong2/latlong.dart' hide Path;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:app_links/app_links.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pinput/pinput.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'core/cart_provider.dart';
import 'core/memoized_input.dart';
import 'core/product_image_cache.dart';
import 'core/api_origin.dart';
import 'core/browser_form_factor.dart';
import 'core/http_client_backend.dart';
import 'core/push_dedupe_lock.dart';
import 'core/customer_session_hint.dart';
import 'core/session_storage_backend.dart';
import 'core/staff_push_enrollment_store.dart';
import 'core/staff_push_bridge_contract.dart';
import 'core/url_navigation.dart';
import 'core/network_recovery.dart';
import 'core/referral_link.dart';
import 'core/cashier_invite.dart';
import 'core/cashier_live_camera.dart';
import 'core/cashier_qr_decoder.dart' deferred as cashier_qr;
import 'core/photo_orientation.dart' deferred as pickup_photo_orientation;
import 'screens/fortune_prizes_view.dart' as fortune_prizes;
import 'core/orientation_policy.dart';
import 'core/referral_device_identity.dart';
import 'core/walking_rewards_native.dart';
import 'api/sms_challenge.dart';
import 'firebase_options.dart';
import 'widgets/admin_portal_webview.dart';
import 'widgets/forte_checkout_webview.dart';
import 'widgets/pickup_camera.dart' as pickup_camera;
import 'widgets/yandex_map/yandex_map.dart';
part 'api/bulka_api_client.dart';
part 'screens/checkout_pickup_photo.dart';
part 'api/delivery_resolution_api.dart';
part 'api/family_api.dart';
part 'api/faq_api.dart';
part 'core/family_copy.dart';
part 'screens/family_screen.dart';
part 'widgets/family_letter.dart';
part 'screens/family_forms.dart';
part 'screens/family_child_screen.dart';
part 'screens/family_child_login.dart';
part 'widgets/family_qr.dart';
part 'widgets/family_visuals.dart';
part 'api/walking_rewards_api.dart';
part 'api/fortune_api.dart';
part 'core/fortune_claim.dart';
part 'widgets/walking_rewards_card.dart';
part 'screens/referral_widgets.dart';
part 'screens/cashier_invite_widgets.dart';
part 'screens/cashier_qr_scanner.dart';
part 'screens/cashier_qr_scanner_view.dart';
part 'api/staff_api_client.dart';
part 'core/staff_account_session.dart';

part 'staff/cashier_workspace.dart';
part 'staff/cashier_pos_devices.dart';
part 'staff/cashier_catalog.dart';
part 'staff/cashier_search.dart';
part 'staff/cashier_reports.dart';
part 'staff/cashier_production.dart';
part 'staff/staff_touch_input.dart';
part 'staff/staff_desktop_login.dart';
part 'staff/staff_count_badge.dart';
part 'staff/staff_empty_state.dart';
part 'api/admin_portal_login_client.dart';
part 'widgets/admin_password_login_form.dart';
part 'widgets/auth_login_widgets.dart';
part 'staff/staff_app.dart';
part 'staff/staff_kitchen.dart';
part 'staff/staff_workspace.dart';
part 'staff/staff_customers.dart';
part 'staff/staff_components.dart';
part 'staff/staff_orders.dart';
part 'staff/staff_overview.dart';
part 'staff/staff_transactions.dart';
part 'staff/staff_resource.dart';
part 'staff/staff_support.dart';
part 'staff/staff_content.dart';
part 'staff/staff_settings.dart';
part 'staff/staff_access.dart';
part 'staff/staff_locations.dart';
part 'staff/staff_menu.dart';
part 'staff/staff_product_options.dart';
part 'staff/staff_dispatch.dart';
part 'staff/staff_marketing.dart';
part 'staff/staff_contacts_tiers.dart';
part 'staff/staff_system.dart';
part 'staff/staff_broadcast.dart';
part 'staff/staff_taplink.dart';
part 'staff/staff_whatsapp.dart';
part 'staff/staff_shell_tools.dart';
part 'staff/staff_chart.dart';
part 'staff/staff_dashboard_preferences.dart';
part 'staff/staff_bonus_promos.dart';
part 'staff/staff_dashboard.dart';
part 'staff/staff_report.dart';
part 'staff/staff_report_builder.dart';
part 'app/app.dart';
part 'app/delivery_resolution_coordinator.dart';
part 'core/app_release.dart';
part 'core/admin_portal_wakelock.dart';
part 'core/helpers.dart';
part 'core/support_whatsapp.dart';
part 'core/live_refresh.dart';
part 'core/product_links.dart';
part 'core/chatgpt_cart.dart';
part 'core/chatgpt_cart_handoff.dart';
part 'core/catalog_search.dart';
part 'core/home_widget_sync.dart';
part 'core/favorite_store.dart';
part 'core/gift_purchase_store.dart';
part 'core/pending_card_setup.dart';
part 'core/localization.dart';
part 'core/localization_error_helpers.dart';
part 'core/localization_messages_navigation.dart';
part 'core/localization_messages_states.dart';
part 'core/localization_messages_commerce.dart';
part 'core/localization_messages_home.dart';
part 'core/localization_messages_faq.dart';
part 'core/localization_messages_login.dart';
part 'core/localization_messages_common.dart';
part 'core/localization_messages_locations.dart';
part 'core/localization_messages_account.dart';
part 'core/localization_messages_orders.dart';
part 'core/localization_delivery_resolution.dart';
part 'core/motion.dart';
part 'core/customer_motion.dart';
part 'core/order_live_status.dart';
part 'core/session_store.dart';
part 'core/push_notifications.dart';
part 'core/theme.dart';
part 'models/fulfillment_slot.dart';
part 'models/models.dart';
part 'models/bonus_expiry_models.dart';
part 'models/engagement_models.dart';
part 'models/content_location_models.dart';
part 'models/order_models.dart';
part 'models/delivery_resolution.dart';
part 'repositories/address_repository.dart';
part 'repositories/contact_center_repository.dart';
part 'screens/address_map_screen.dart';
part 'screens/address_selection_screen.dart';
part 'screens/app_update_screen.dart';
part 'screens/admin_portal_screen.dart';
part 'screens/welcome_screen.dart';
part 'screens/permission_welcome.dart';
part 'screens/home_screen.dart';
part 'screens/launch_offer.dart';
part 'screens/lenta_screen.dart';
part 'screens/home_feed_controller.dart';
part 'screens/login_screen.dart';
part 'screens/welcome_award.dart';
part 'screens/login_actions.dart';
part 'screens/login_recovery_link.dart';
part 'screens/login_forms.dart';
part 'screens/login_otp_widgets.dart';
part 'screens/checkout_payment_widgets.dart';
part 'screens/checkout_card_picker.dart';
part 'screens/checkout_bonus_switch.dart';
part 'screens/orders_screen.dart';
part 'screens/delivery_resolution_dialog.dart';
part 'screens/orders_empty_state.dart';
part 'screens/orders_cart_suggestions.dart';
part 'screens/payment_dot.dart';
part 'screens/orders_payment.dart';
part 'screens/orders_cart_widgets.dart';
part 'screens/orders_cart_summary.dart';
part 'screens/orders_cart_quote.dart';
part 'screens/orders_checkout_screen.dart';
part 'screens/orders_checkout_state.dart';
part 'screens/orders_checkout_schedule.dart';
part 'screens/orders_checkout_quote.dart';
part 'screens/orders_checkout_layout.dart';
part 'screens/orders_pickup_sheet.dart';
part 'screens/pickup_lines.dart';
part 'screens/orders_checkout_bottom_bar.dart';
part 'screens/orders_checkout_ordering_notice.dart';
part 'screens/orders_checkout_widgets.dart';
part 'widgets/checkout_total_row.dart';
part 'screens/balance_history_screen.dart';
part 'screens/balance_history_item.dart';
part 'screens/customer_orders_screen.dart';
part 'screens/order_details_screen.dart';
part 'screens/order_tracking_points.dart';
part 'screens/purchase_summary.dart';
part 'screens/order_support_screen.dart';
part 'screens/notification_settings_screen.dart';
part 'screens/forte_payment_screen.dart';
part 'screens/notifications_screen.dart';
part 'screens/legal_documents_screen.dart';
part 'screens/faq_screen.dart';
part 'screens/profile_screen.dart';
part 'screens/settings07.dart';
part 'widgets/bulka_action_menu.dart';
part 'screens/payment_methods_screen.dart';
part 'screens/saved_card_deck.dart';
part 'screens/personal_account_screen.dart';
part 'screens/promos_screen.dart';
part 'screens/rewards_screen.dart';
part 'screens/gift_checkout_ui.dart';
part 'screens/gift_book.dart';
part 'screens/gift_schedule.dart';
part 'screens/fortune_prizes_screen.dart';
part 'screens/personal_data_screen.dart';
part 'screens/avatar_crop_screen.dart';
part 'screens/locations_screen.dart';
part 'screens/location_directory_screen.dart';
part 'repositories/location_cache_repository.dart';
part 'screens/catalog_screen.dart';
part 'screens/catalog_route_controller.dart';
part 'screens/catalog_route_branch.dart';
part 'screens/catalog_screen_helpers.dart';
part 'screens/catalog_data_controller.dart';
part 'screens/catalog_fulfillment_controller.dart';
part 'screens/catalog_stock_controller.dart';
part 'screens/catalog_interaction_controller.dart';
part 'screens/catalog_branch_guard.dart';
part 'screens/catalog_weight_picker.dart';
part 'screens/catalog_screen_view.dart';
part 'screens/catalog_screen_layout.dart';
part 'screens/catalog_product_grid.dart';
part 'screens/catalog_feed_layout.dart';
part 'screens/catalog_scroll_controller.dart';
part 'screens/catalog_product_card.dart';
part 'widgets/product_badge_chips.dart';
part 'screens/catalog_stock_badge.dart';
part 'screens/catalog_models.dart';
part 'screens/catalog_widgets.dart';
part 'screens/catalog_filter_screen.dart';
part 'screens/catalog_categories_screen.dart';
part 'screens/product_details_widgets.dart';
part 'screens/product_details_screen.dart';
part 'screens/product_saved_variants.dart';
part 'shell/main_shell.dart';
part 'widgets/loyalty_panel.dart';
part 'widgets/loyalty_tier_card.dart';
part 'widgets/network_image.dart';
part 'widgets/qr_dialog.dart';
part 'widgets/stories.dart';
part 'widgets/story_modal.dart';
part 'widgets/story_viewer.dart';
part 'widgets/gradient_button.dart';
part 'widgets/premium_button_surface.dart';
part 'widgets/action_dialog.dart';
part 'widgets/language_bottom_sheet.dart';
part 'widgets/bulka_nav_icon.dart';
part 'widgets/customer_avatar.dart';
part 'widgets/desktop_phone_viewport.dart';
part 'widgets/input_dismissal.dart';
part 'widgets/native_launch_video.dart';
part 'widgets/native_launch_artwork.dart';
part 'widgets/branch_closed_sheet.dart';
part 'models/payment_receipt.dart';
part 'core/catalog_copy.dart';
part 'core/catalog_copy.g.dart';
part 'api/payment_receipt_api.dart';
part 'screens/payment_receipt_screen.dart';
part 'core/payment_receipt_pdf.dart';
part 'core/localization_messages_receipts.dart';

Widget _buildBulkaAppViewport(BuildContext _, Widget? child) {
  return BulkaDesktopPhoneViewport(
    child: BulkaInputDismissal(child: child ?? const SizedBox.shrink()),
  );
}

@immutable
class BulkaErrorReport {
  const BulkaErrorReport({
    required this.source,
    required this.errorType,
    required this.stackTrace,
  });

  final String source;
  final String errorType;
  final StackTrace stackTrace;
}

typedef BulkaErrorReporter = FutureOr<void> Function(BulkaErrorReport report);

BulkaErrorReporter? _bulkaErrorReporter;

@visibleForTesting
void configureBulkaErrorReporter(BulkaErrorReporter? reporter) {
  _bulkaErrorReporter = reporter;
}

void _reportUnhandledError(
  Object error,
  StackTrace stackTrace, {
  required String source,
}) {
  final report = BulkaErrorReport(
    source: source,
    errorType: error.runtimeType.toString(),
    stackTrace: stackTrace,
  );
  final reporter = _bulkaErrorReporter;
  if (reporter != null) {
    try {
      final result = reporter(report);
      if (result is Future<void>) {
        unawaited(
          result.catchError((Object reporterError, StackTrace reporterStack) {
            debugPrint(
              'Bulka error reporter unavailable: '
              '${reporterError.runtimeType}',
            );
            debugPrintStack(stackTrace: reporterStack);
          }),
        );
      }
      return;
    } catch (reporterError, reporterStack) {
      debugPrint(
        'Bulka error reporter unavailable: ${reporterError.runtimeType}',
      );
      debugPrintStack(stackTrace: reporterStack);
    }
  }
  // Do not print exception messages here: network/provider messages can
  // contain customer data. The error type and stack are enough for the local
  // debug fallback; production reporters receive the same PII-free envelope.
  debugPrint('Unhandled Bulka $source error: ${error.runtimeType}');
  debugPrintStack(stackTrace: stackTrace);
}

// Flutter web may consume the URL fragment before the session is restored.
NotificationTarget? _initialFamilyInvitation;
bool _initialOrdersLink = false;

NotificationTarget? familyInvitationFromUri(Uri uri) {
  if (uri.path != '/profile') return null;
  final match = RegExp(
    r'^family-invite=([a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12})$',
    caseSensitive: false,
  ).firstMatch(uri.fragment);
  if (match == null) return null;
  return NotificationTarget(
    NotificationTargetKind.familyInvitation,
    resourceId: match.group(1)!.toLowerCase(),
  );
}

void main([List<String> args = const []]) {
  runZonedGuarded(
    () {
      if (kIsWeb) useClientHistory();
      WidgetsFlutterBinding.ensureInitialized();
      BulkaOrientationPolicy.instance.start();
      if (kIsWeb) {
        final uri = currentClientUri();
        _initialFamilyInvitation = familyInvitationFromUri(uri);
        _initialOrdersLink =
            uri.path == '/profile' && uri.fragment == 'customer-orders';
        if (_initialFamilyInvitation != null || _initialOrdersLink) {
          replaceClientUri(
            _initialOrdersLink ? Uri(path: '/orders') : uri.removeFragment(),
          );
        }
        PendingChatGptCartLink.capture(currentClientUri());
      }
      FlutterError.onError = (details) {
        if (kDebugMode) FlutterError.presentError(details);
        _reportUnhandledError(
          details.exception,
          details.stack ?? StackTrace.current,
          source: 'flutter',
        );
      };
      ui.PlatformDispatcher.instance.onError = (error, stackTrace) {
        _reportUnhandledError(error, stackTrace, source: 'platform');
        return true;
      };
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: _milkyBackground,
          systemNavigationBarIconBrightness: Brightness.dark,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
        ),
      );
      runApp(
        ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: _BulkaBootstrap(args.contains('wrapper_open')),
        ),
      );
    },
    (error, stackTrace) {
      _reportUnhandledError(error, stackTrace, source: 'zone');
    },
  );
}

class _BulkaBootstrap extends StatefulWidget {
  const _BulkaBootstrap(this.opened);
  final bool opened;

  @override
  State<_BulkaBootstrap> createState() => _BulkaBootstrapState();
}

class _BulkaBootstrapState extends State<_BulkaBootstrap> {
  late final Future<void> _initialization = _initialize();
  StreamSubscription<Uri>? _browserRouteSubscription;
  Timer? _optionalServicesTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_initialization);
    _browserRouteSubscription = clientPopStateUris().listen(
      applyExternalClientRoute,
    );
  }

  @override
  void dispose() {
    _browserRouteSubscription?.cancel();
    _optionalServicesTimer?.cancel();
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      await AppLang.init();
    } catch (error) {
      debugPrint('Language initialization unavailable: $error');
    }
    if (kIsWeb) {
      _optionalServicesTimer = Timer(
        const Duration(milliseconds: 900),
        () => unawaited(_initializeOptionalServices()),
      );
    } else {
      unawaited(WidgetsBinding.instance.waitUntilFirstFrameRasterized.then<void>((_) async {
        if (mounted) await _initializeOptionalServices();
      }));
    }
  }

  Future<void> _initializeOptionalServices() async {
    try {
      await Future.wait([
        PushNotifications.initialize(),
        if (!kIsWeb) HomeWidgetSync.initialize(),
      ]);
    } catch (error) {
      debugPrint('Optional startup service unavailable: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = BulkaInitializationView(
      initialization: _initialization,
      child: kIsWeb
          ? const BulkaBonusApp()
          : const BulkaWelcomeGate(child: BulkaBonusApp()),
    );
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.iOS &&
            defaultTargetPlatform != TargetPlatform.android)) {
      return view;
    }
    return BulkaLaunchWrapper(opened: widget.opened, child: view);
  }
}
