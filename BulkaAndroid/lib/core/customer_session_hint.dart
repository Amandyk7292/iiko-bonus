import 'package:shared_preferences/shared_preferences.dart';

const customerWebSessionHintKey = 'bulka_customer_signed_in_v1';

/// A hint for restoring the HttpOnly cookie session without storing identity.
bool hasCustomerSessionHint(SharedPreferences prefs) =>
    prefs.getBool(customerWebSessionHintKey) == true ||
    prefs.getString('phone') != null;
