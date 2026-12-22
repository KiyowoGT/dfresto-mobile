import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme_extension.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/local_db_service.dart';
import 'backup_restore_screen.dart';
import 'owner_override_login_sheet.dart';

/// Login cepat kasir menggunakan PIN 6-digit.
/// PIN dibuat & diberitahukan oleh Owner (lihat halaman Akun).
class CashierPinLoginScreen extends StatefulWidget {
  /// Jika true, layar ini berjalan sebagai root / layar utama login (di device kasir).
  final bool isStandalone;

  const CashierPinLoginScreen({super.key, this.isStandalone = false});

  @override
  State<CashierPinLoginScreen> createState() => _CashierPinLoginScreenState();
}

class _CashierPinLoginScreenState extends State<CashierPinLoginScreen>
    with SingleTickerProviderStateMixin {
  static const _len = 6;
  String _pin = '';
  bool _isLoading = false;
  String? _errorMsg;

  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _onDigit(String d) {
    if (_isLoading || _pin.length >= _len) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin += d;
      _errorMsg = null;
    });
    if (_pin.length == _len) _attemptLogin();
  }

  void _onBackspace() {
    if (_isLoading || _pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _errorMsg = null;
    });
  }

  Future<void> _attemptLogin() async {
    setState(() => _isLoading = true);
    AppUser? user;
    String? blocked;
    try {
      user = await LocalDbService.instance.authenticateByPinAsync(_pin);
    } catch (e) {
      blocked = e.toString().replaceAll('Exception: ', '');
    }
    if (!mounted) return;
    if (blocked != null) {
      HapticFeedback.heavyImpact();
      setState(() {
        _isLoading = false;
        _pin = '';
        _errorMsg = blocked;
      });
      _shake.forward(from: 0);
      return;
    }
    if (user == null) {
      HapticFeedback.heavyImpact();
      setState(() {
        _isLoading = false;
        _pin = '';
        final left = LocalDbService.instance.loginFailCount;
      _errorMsg = left >= 5 && LocalDbService.instance.loginLockoutSeconds > 0
          ? 'PIN salah. Terkunci sementara, tunggu '
              '${(LocalDbService.instance.loginLockoutSeconds / 60).ceil()} menit.'
          : 'PIN salah ($left/5). Coba lagi atau hubungi Owner.';
      });
      _shake.forward(from: 0);
      return;
    }
    // Tutup layar PIN yang di-push agar tidak menutupi halaman kasir.
    Navigator.of(context).popUntil((r) => r.isFirst);
    AuthService.instance.login(user);
  }

  void _openOwnerOverride() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const OwnerOverrideLoginSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    return Scaffold(
      backgroundColor: t.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const SizedBox(height: 48),
                    const Spacer(),
                    _header(t),
                    const SizedBox(height: 28),
                    _dots(t),
                    SizedBox(
                      height: 40,
                      child: Center(
                        child: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _errorMsg ?? '',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: t.danger,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _keypad(),
                    const Spacer(),
                    _footer(),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(AppThemeTokens t) => Column(
    children: [
      Container(
        width: 72,
        height: 72,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: t.surface,
          shape: BoxShape.circle,
          border: Border.all(color: t.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: t.isDark ? 0.35 : 0.12),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipOval(
          child: Image.asset(
            'assets/logo.png',
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Icon(
              Icons.restaurant_rounded,
              size: 32,
              color: t.primary,
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        'Masukkan PIN',
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: t.textDark,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        "D'Fresto POS • Login Kasir",
        style: TextStyle(fontSize: 13, color: t.textMuted),
      ),
    ],
  );

  Widget _dots(AppThemeTokens t) => AnimatedBuilder(
    animation: _shake,
    builder: (_, child) {
      final dx =
          (1 - _shake.value) *
          12 *
          (_shake.value == 0
              ? 0
              : ((_shake.value * 8).floor().isEven ? 1 : -1));
      return Transform.translate(offset: Offset(dx, 0), child: child);
    },
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_len, (i) {
        final filled = i < _pin.length;
        final err = _errorMsg != null;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(horizontal: 9),
          width: filled ? 16 : 14,
          height: filled ? 16 : 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? t.primary : Colors.transparent,
            border: Border.all(
              color: err
                  ? t.danger
                  : filled
                  ? t.primary
                  : t.textMuted.withValues(alpha: 0.5),
              width: 1.8,
            ),
          ),
        );
      }),
    ),
  );

  Widget _keypad() {
    Widget key(String l) => _Key(label: l, onTap: () => _onDigit(l));
    Widget row(List<String> ls) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final l in ls)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: key(l),
            ),
        ],
      ),
    );
    return Column(
      children: [
        row(['1', '2', '3']),
        row(['4', '5', '6']),
        row(['7', '8', '9']),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 28 + 76),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: key('0'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: _Key(
                  icon: Icons.backspace_outlined,
                  onTap: _onBackspace,
                  onLongPress: () => setState(() => _pin = ''),
                  plain: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _footer() => widget.isStandalone
      ? Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const BackupRestoreScreen(isPreLogin: true),
                ),
              ),
              icon: const Icon(Icons.restore_page_outlined, size: 16),
              label: const Text('Pulihkan Data'),
            ),
            TextButton.icon(
              onPressed: _openOwnerOverride,
              icon: const Icon(Icons.vpn_key_rounded, size: 16),
              label: const Text('Login Owner'),
            ),
          ],
        )
      : TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kembali ke Login Utama'),
        );
}

class _Key extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool plain;

  const _Key({
    this.label,
    this.icon,
    required this.onTap,
    this.onLongPress,
    this.plain = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    return Semantics(
      button: true,
      label: label ?? 'Hapus',
      child: Material(
        color: plain ? Colors.transparent : t.surface,
        shape: CircleBorder(
          side: plain ? BorderSide.none : BorderSide(color: t.border),
        ),
        elevation: plain || t.isDark ? 0 : 1,
        shadowColor: Colors.black26,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          onLongPress: onLongPress,
          child: SizedBox(
            width: 76,
            height: 76,
            child: Center(
              child: icon != null
                  ? Icon(icon, size: 26, color: t.textMuted)
                  : Text(
                      label!,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w500,
                        color: t.textDark,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
