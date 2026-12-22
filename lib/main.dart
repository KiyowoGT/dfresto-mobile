import 'package:flutter/material.dart' hide Text;

import 'shared/text.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_text.dart';
import 'models/models.dart';
import 'screens/analytics_screen.dart';
import 'screens/business_type_picker_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/inventory_screen.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_credentials_screen.dart';
import 'screens/pos_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/users_screen.dart';
import 'services/accessibility_service.dart';
import 'services/analytics_service.dart';
import 'services/app_update_service.dart';
import 'services/auth_service.dart';
import 'services/business_preset_service.dart';
import 'services/local_db_service.dart';
import 'services/locale_service.dart';
import 'services/receipt_service.dart';
import 'services/theme_service.dart';
import 'core/theme/app_theme_extension.dart';
import 'theme/app_theme.dart';
import 'widgets/accessibility_floating_tab.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

const ColorFilter _grayscaleFilter = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
]);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalDbService.instance.initialize();
  await ThemeService.load();
  await LocaleService.load();
  await AccessibilityService.instance.load();
  await ReceiptService.instance.load();
  await AnalyticsService.initializeSafe();
  runApp(const DFrestoMobileApp());
}

class DFrestoMobileApp extends StatelessWidget {
  const DFrestoMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        ThemeService.mode,
        LocaleService.locale,
        AccessibilityService.instance,
      ]),
      builder: (context, _) {
        final themeMode = ThemeService.mode.value;
        final locale = LocaleService.locale.value;
        final a11y = AccessibilityService.instance.state;

        return MaterialApp(
          navigatorKey: rootNavigatorKey,
          title: "D'Fresto POS",
          debugShowCheckedModeBanner: false,
          theme: AppTheme.applyAccessibility(AppTheme.build(), a11y),
          darkTheme: AppTheme.applyAccessibility(AppTheme.buildDark(), a11y),
          themeMode: themeMode,
          locale: locale,
          supportedLocales: const [Locale('id'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final baseMedia = MediaQuery.of(context);
            final adjustedMedia = baseMedia.copyWith(
              textScaler: TextScaler.linear(a11y.textScale),
              boldText: a11y.boldText || baseMedia.boldText,
              disableAnimations: a11y.reduceMotion || baseMedia.disableAnimations,
              accessibleNavigation:
                  a11y.voiceReader || baseMedia.accessibleNavigation,
            );
            Widget content = MediaQuery(
              data: adjustedMedia,
              child: Stack(
                children: [
                  child ?? const SizedBox.shrink(),
                  AccessibilityFloatingTab(navigatorKey: rootNavigatorKey),
                ],
              ),
            );
            if (a11y.monochrome) {
              content = ColorFiltered(
                colorFilter: _grayscaleFilter,
                child: content,
              );
            }
            return content;
          },
          home: ListenableBuilder(
            listenable: AuthService.instance,
            builder: (context, _) {
              if (!AuthService.instance.isLoggedIn) {
                return const LoginScreen();
              }
              if (AuthService.instance.mustChangeDefaultCredentials &&
                  !BusinessPresetService.instance.hasChosenBusinessType()) {
                return const BusinessTypePickerScreen();
              }
              if (AuthService.instance.mustChangeDefaultCredentials) {
                return const OnboardingCredentialsScreen();
              }
              return const MainShell();
            },
          ),
        );
      },
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;
  String _inventoryTab = 'menu';
  List<_NavEntry> _nav = const [];
  Map<String, dynamic>? _updateManifest;

  @override
  void initState() {
    super.initState();
    _checkForUpdates();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkExistingInstallBusinessType();
    });
  }

  Future<void> _checkExistingInstallBusinessType() async {
    final user = AuthService.instance.currentUser;
    if (user?.role != 'owner') return;

    if (!BusinessPresetService.instance.hasChosenBusinessType()) {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Update Baru: Jenis Usaha'),
          content: const Text(
            'DFresto kini mendukung mode Resto/F&B murni dan Toko Campuran (Resto + Retail). '
            'Ingin menyesuaikan profil usaha Anda sekarang?',
          ),
          actions: [
            TextButton(
              onPressed: () async {
                // Lewati -> simpan default FNB
                await BusinessPresetService.instance.applyBusinessType(BusinessType.fnb);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Lewati (Tetap F&B)'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const BusinessTypePickerScreen(isSettingsMode: true),
                  ),
                );
              },
              child: const Text('Pilih Sekarang'),
            ),
          ],
        ),
      );
    }
  }

  /// Cek update: prioritas online, fallback ke manifest offline (P2P/share).
  Future<void> _checkForUpdates() async {
    try {
      // 1) Coba cek online (jika perangkat punya internet)
      await AppUpdateService.instance.checkOnlineUpdate();
    } catch (_) {
      // ignore: fallthrough ke manifest offline
    }
    // 2) Fallback / supplement: manifest offline yang disimpan di DB
    final hasUpdate = await AppUpdateService.instance.checkOfflineUpdate();
    if (hasUpdate && mounted) {
      final manifest = AppUpdateService.instance.readOfflineManifest();
      setState(() => _updateManifest = manifest);
    }
  }

  /// Unduh & pasang APK terbaru dari manifest yang tersimpan.
  Future<void> _installUpdate() async {
    final manifest = _updateManifest;
    if (manifest == null) return;
    final url = (manifest['download_url'] ?? '').toString();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'URL unduh tidak tersedia. Gunakan file APK yang dibagikan Owner.',
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Mengunduh update...')),
    );
    final ok = await AppUpdateService.instance.downloadAndInstall();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok
              ? 'Unduhan selesai. Buka file APK untuk memasang update.'
              : 'Gagal mengunduh update. Coba lagi atau gunakan APK manual.'),
        ),
      );
    }
  }

  void _goTo(String route, {String inventoryTab = 'menu'}) {
    // pakai daftar nav yang benar-benar dibangun, bukan hitungan manual
    final idx = _nav.indexWhere((e) => e.route == route);
    if (idx == -1) return;
    setState(() {
      _inventoryTab = inventoryTab;
      _selectedIndex = idx;
    });
  }

  /// Mode kasir penuh hanya kalau akun cuma punya izin POS — berbasis izin,
  /// bukan nama role, supaya role custom "kasir malam" ikut kena.
  bool _isCashierOnly(AppUser u) {
    final perms = u.permissions.toSet();
    return perms.length == 1 && perms.contains(AppPermission.pos);
  }

  bool _canInventory(AppUser u) =>
      u.hasPermission(AppPermission.menu) ||
      u.hasPermission(AppPermission.stok) ||
      u.hasPermission(AppPermission.operasional);

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Akun?'),
        content: const Text(
          'Pesanan yang belum dibayar di keranjang akan hilang. '
          'Pesanan yang sudah ditahan tetap tersimpan di perangkat ini.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (ok == true) AuthService.instance.logout();
  }

  /// Pengaturan: tab kalau ada di nav, kalau tidak di-push (role non-owner).
  void _openSettings() {
    if (_nav.any((e) => e.route == 'pengaturan')) {
      _goTo('pengaturan');
    } else {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => const SettingsScreen(),
      ));
    }
  }

  Future<void> _openAccounts() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (routeCtx) => UsersScreenPage(
          onGoToSettings: () {
            Navigator.of(routeCtx).pop();
            _goTo('pengaturan');
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AuthService.instance,
        LocalDbService.instance,
      ]),
      builder: (context, _) {
        final user = AuthService.instance.currentUser!;
        final db = LocalDbService.instance;
        final cfg = db.config;
        final pending = db.pendingSyncCount;
        final cashierOnly = _isCashierOnly(user);
        final labels = BusinessPresetService.instance.getLabels();
        final t = context.appTokens;

        final navItems = <_NavEntry>[
          if (!cashierOnly)
            _NavEntry(
              route: 'beranda',
              label: AppText.tr(context, 'Beranda'),
              icon: Icons.dashboard_rounded,
              screen: DashboardScreen(
                onSelectTab: _goTo,
                onOpenAccounts: _openAccounts,
              ),
            ),
          if (user.hasPermission(AppPermission.pos))
            _NavEntry(
              route: 'kasir',
              label: AppText.tr(context, 'Kasir'),
              icon: Icons.point_of_sale_rounded,
              screen: const PosScreen(),
            ),
          if (_canInventory(user))
            _NavEntry(
              route: 'inventaris',
              // Label nav pendek; judul AppBar tetap jelas dan ikut jenis usaha.
              label: AppText.tr(context, 'Menu'),
              title: '${AppText.tr(context, labels.productLabel)} & ${AppText.tr(context, 'Stok')}',
              icon: Icons.inventory_2_outlined,
              screen: InventoryScreen(
                key: ValueKey(_inventoryTab),
                initialTab: _inventoryTab,
              ),
            ),
          if (user.hasPermission(AppPermission.laporan))
            _NavEntry(
              route: 'laporan',
              label: AppText.tr(context, 'Laporan'),
              icon: Icons.analytics_outlined,
              screen: const AnalyticsScreen(),
            ),
          // Sembunyikan Pengaturan untuk Kasir agar fokus hanya Logout/QR
          if (user.role == 'owner')
            _NavEntry(
              route: 'pengaturan',
              label: AppText.tr(context, 'Pengaturan'),
              icon: Icons.settings_rounded,
              screen: const SettingsScreen(),
            ),
        ];

        _nav = navItems;
        final safeIdx = _selectedIndex >= navItems.length ? 0 : _selectedIndex;
        // Kasir SELALU layar penuh, baik dibuka dari shortcut maupun navbar.
        // AppBar global & bottom nav disembunyikan, diganti header milik POS.
        final posOnlyView = navItems[safeIdx].route == 'kasir';
        final hideNav = posOnlyView;

        return Scaffold(
          appBar: posOnlyView
              ? null
              : AppBar(
            leading: null,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(navItems[safeIdx].heading),
                Text(AppText.trf(context, '{0} ({1})', [user.name, user.role.toUpperCase()]),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: t.textMuted,
                  ),
                ),
              ],
            ),
            actions: [
              // Keluar selalu tersedia di semua role (dulu hanya kasir yang
              // punya tombol; role lain terkunci di dalam aplikasi).
              IconButton(
                icon: const Icon(Icons.logout_rounded),
                tooltip: AppText.tr(context, 'Keluar'),
                onPressed: _confirmLogout,
              ),
              // Pill status sinkronisasi -> buka halaman Pengaturan.
              // Tab itu hanya ada di nav owner, jadi role lain di-push.
              InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: _openSettings,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: cfg.isOnlineEnabled
                          ? t.successSoft
                          : t.warningSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          db.isSyncing
                              ? Icons.sync_rounded
                              : cfg.isOnlineEnabled
                                  ? Icons.cloud_done_rounded
                                  : Icons.storage_rounded,
                          size: 15,
                          color: cfg.isOnlineEnabled
                              ? t.success
                              : t.warningText,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          cfg.isOnlineEnabled
                              ? (pending > 0
                                  ? '${AppText.tr(context, 'Antre')} ($pending)'
                                  : AppText.tr(context, 'Cloud Sync'))
                              : '${AppText.tr(context, 'Lokal')} ($pending)',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: cfg.isOnlineEnabled
                                ? t.success
                                : t.warningText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: Column(
            children: [
              if (_updateManifest != null)
                UpdateBanner(
                  latestVersion:
                      (_updateManifest!['latest_version'] ?? '').toString(),
                  changelog:
                      (_updateManifest!['changelog'] ?? '').toString(),
                  onInstall: _installUpdate,
                ),
              if (AuthService.instance.mustChangeDefaultCredentials)
                Material(
                  color: t.warningSoft,
                  child: InkWell(
                    onTap: () => _goTo('pengaturan'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              color: t.warningText, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Anda masih memakai username & password default (owner/owner). Ketuk di sini untuk menggantinya sebelum membuat akun baru.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: t.warningText,
                              ),
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color: t.warningText),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: posOnlyView
                    ? PosScreen(
                        onBackToDashboard:
                            cashierOnly ? null : () => _goTo('beranda'),
                        onOpenSettings: _openSettings,
                        // Tab Kasir menyembunyikan appbar, jadi tombol keluar
                        // harus disediakan header POS untuk semua role.
                        onLogout: _confirmLogout,
                      )
                    : navItems[safeIdx].screen,
              ),
            ],
          ),
          bottomNavigationBar: (navItems.length <= 1 || hideNav)
              ? null
              : NavigationBar(
                  selectedIndex: safeIdx,
                  labelBehavior:
                      NavigationDestinationLabelBehavior.alwaysShow,
                  onDestinationSelected: (i) => setState(() {
                    _selectedIndex = i;
                  }),
                  destinations: navItems
                      .map((e) => NavigationDestination(
                            icon: Icon(e.icon),
                            // Label nav: satu baris, elipsis kalau sempit,
                            // supaya teks tidak membungkus jadi dua baris berantakan.
                            label: e.label,
                            tooltip: e.heading,
                          ))
                      .toList(),
                ),
        );
      },
    );
  }
}

class _NavEntry {
  /// Kunci rute stabil, dipakai `_goTo`. Tidak ikut berubah saat label diganti.
  final String route;
  final String label;

  /// Judul panjang untuk AppBar; jatuh ke [label] kalau kosong.
  final String? title;
  final IconData icon;
  final Widget screen;
  const _NavEntry({
    required this.route,
    required this.label,
    this.title,
    required this.icon,
    required this.screen,
  });

  String get heading => title ?? label;
}
