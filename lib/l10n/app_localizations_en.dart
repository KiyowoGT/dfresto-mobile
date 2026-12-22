// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'D\'Fresto POS';

  @override
  String get navDashboard => 'Home';

  @override
  String get navPos => 'Cashier';

  @override
  String get navStock => 'Stock';

  @override
  String get navMenu => 'Menu';

  @override
  String get navExpenses => 'Expenses';

  @override
  String get navAnalytics => 'Reports';

  @override
  String get navUsers => 'Users';

  @override
  String get navSettings => 'Settings';

  @override
  String get darkMode => 'Dark Mode';

  @override
  String get language => 'App Language';

  @override
  String get aboutApp => 'About App';

  @override
  String get changePassword => 'Change My Password';

  @override
  String get deleteAccount => 'Delete Account & Data';

  @override
  String get logout => 'Sign Out (Logout)';

  @override
  String get loginTitle => 'Sign In to POS';

  @override
  String get loginButton => 'Sign In';

  @override
  String get posCart => 'Cart';

  @override
  String get posPay => 'Pay';
}
