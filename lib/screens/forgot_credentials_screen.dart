import 'dart:async';
import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme_extension.dart';
import '../models/models.dart';
import '../services/local_db_service.dart';
import '../l10n/app_text.dart';

/// Layar Pemulihan Akun Owner (100% Offline):
/// Jalur 1: Menggunakan Master Recovery Key (DFR-XXXX-...)
/// Jalur 2: Jika Kunci hilang -> Menggunakan 2 Pertanyaan Keamanan Kustom
class ForgotCredentialsScreen extends StatefulWidget {
  const ForgotCredentialsScreen({super.key});

  @override
  State<ForgotCredentialsScreen> createState() =>
      _ForgotCredentialsScreenState();
}

class _ForgotCredentialsScreenState extends State<ForgotCredentialsScreen> {
  // Mode verifikasi: 'key' | 'questions'
  String _mode = 'key';

  // Input Jalur 1: Master Recovery Key
  final _keyCtrl = TextEditingController();

  // Input Jalur 2: Jawaban Pertanyaan
  final _a1Ctrl = TextEditingController();
  final _a2Ctrl = TextEditingController();

  // Input Reset Password Baru setelah Terverifikasi
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _obscureConfirm = true;

  bool _isVerified = false;
  String _discoveredUsername = '';
  String _newGeneratedKey = '';
  bool _copiedNewKey = false;

  bool _loading = false;
  String? _errorMsg;

  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _startLockoutCountdownIfNeeded();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _keyCtrl.dispose();
    _a1Ctrl.dispose();
    _a2Ctrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  void _startLockoutCountdownIfNeeded() {
    _countdownTimer?.cancel();
    final rec = LocalDbService.instance.securityRecovery;
    if (rec != null && rec.isLockedOut) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {});
        if (!LocalDbService.instance.securityRecovery!.isLockedOut) {
          timer.cancel();
        }
      });
    }
  }

  Future<void> _verifyRecovery() async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });

    try {
      final db = LocalDbService.instance;
      String username;

      if (_mode == 'key') {
        final key = _keyCtrl.text.trim();
        if (key.isEmpty) throw Exception('Masukkan Kunci Darurat terlebih dahulu.');
        username = await db.verifyRecoveryKeyOnly(key);
      } else {
        final a1 = _a1Ctrl.text.trim();
        final a2 = _a2Ctrl.text.trim();
        if (a1.isEmpty || a2.isEmpty) {
          throw Exception('Wajib mengisi kedua jawaban pertanyaan keamanan.');
        }
        username = await db.verifyRecoveryAnswers(a1, a2);
      }

      // Berhasil diverifikasi: terbitkan Master Recovery Key baru (kunci lama hangus)
      final newKey = await db.rotateRecoveryKey();

      setState(() {
        _isVerified = true;
        _discoveredUsername = username;
        _newGeneratedKey = newKey;
      });
    } catch (e) {
      _startLockoutCountdownIfNeeded();
      setState(() => _errorMsg = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitNewPassword() async {
    final p = _newPassCtrl.text;
    final c = _confirmPassCtrl.text;

    if (p.length < 8) {
      setState(() => _errorMsg = 'Password baru minimal 8 karakter.');
      return;
    }
    if (p != c) {
      setState(() => _errorMsg = 'Konfirmasi password tidak cocok.');
      return;
    }
    if (!_copiedNewKey) {
      setState(() => _errorMsg =
          'Wajib menyalin Kunci Darurat Baru Anda sebelum menyimpan.');
      return;
    }

    setState(() {
      _loading = true;
      _errorMsg = null;
    });

    try {
      await LocalDbService.instance.resetOwnerPasswordAfterRecovery(p);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF16A34A),
          content: Text(
            'Password berhasil diperbarui! Silakan login dengan password baru.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _errorMsg = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    final rec = LocalDbService.instance.securityRecovery;
    final isLocked = rec?.isLockedOut ?? false;
    final remainingSeconds = rec?.remainingLockoutSeconds ?? 0;

    return Scaffold(
      backgroundColor: t.background,
      appBar: AppBar(
        title: const Text('Bantuan Akses Akun Owner'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isLocked) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7F1D1D),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFEF4444)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.lock_clock_rounded,
                            color: Colors.white, size: 36),
                        const SizedBox(height: 8),
                        const Text(
                          'Akses Pemulihan Terkunci Sementara',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(AppText.trf(context, 'Terlalu banyak percobaan salah ({0}x). Tunggu {1}:{2} menit lagi demi keamanan toko.', [rec!.failedAttempts, remainingSeconds ~/ 60, (remainingSeconds % 60).toString().padLeft(2, '0')]),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                if (_errorMsg != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: t.dangerSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.danger.withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      _errorMsg!,
                      style: TextStyle(
                        color: t.dangerText,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                if (!_isVerified)
                  _buildVerificationCard(rec, isLocked)
                else
                  _buildResetPasswordCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVerificationCard(SecurityRecoveryModel? rec, bool isLocked) {
    final t = context.appTokens;
    if (rec == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 40, color: t.textLight),
              const SizedBox(height: 12),
              Text(
                'Belum Ada Kunci Darurat / Pertanyaan',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: t.textDark),
              ),
              const SizedBox(height: 6),
              Text(
                'Perangkat ini masih dalam status default atau belum mengaktifkan pemulihan. Silakan hubungi admin toko atau import file backup.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: t.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Verifikasi Identitas Pemilik Toko',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: t.textDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Pilih salah satu metode pemulihan yang Anda miliki saat ini:',
              style: TextStyle(fontSize: 12, color: t.textMuted),
            ),
            const SizedBox(height: 16),

            // Pilihan Metode
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'key',
                  label: Text('Kunci Darurat'),
                  icon: Icon(Icons.vpn_key_rounded, size: 16),
                ),
                ButtonSegment(
                  value: 'questions',
                  label: Text('2 Pertanyaan'),
                  icon: Icon(Icons.help_center_rounded, size: 16),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (set) => setState(() {
                _mode = set.first;
                _errorMsg = null;
              }),
            ),
            const SizedBox(height: 20),

            if (_mode == 'key') ...[
              Text(
                'Masukkan Kunci Darurat (Master Recovery Key):',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.textDark),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _keyCtrl,
                enabled: !isLocked && !_loading,
                decoration: InputDecoration(
                  hintText: AppText.tr(context, 'DFR-XXXX-XXXX-XXXX-XXXX'),
                  prefixIcon: Icon(Icons.key_rounded),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Kunci 20 digit yang Anda catat saat onboarding akun owner pertama kali.',
                style: TextStyle(fontSize: 11, color: t.textMuted),
              ),
            ] else ...[
              // Jalur Pertanyaan Kustom
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.warningSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.warning.withValues(alpha: 0.45)),
                ),
                child: Text(
                  'Kunci darurat hilang? Anda bisa masuk dengan menjawab 2 pertanyaan rahasia yang pernah Anda buat.',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: t.warningText,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Pertanyaan 1
              Text(AppText.trf(context, 'Pertanyaan 1: {0}', [rec.question1]),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: t.textDark,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _a1Ctrl,
                enabled: !isLocked && !_loading,
                decoration: InputDecoration(
                  labelText: AppText.tr(context, 'Jawaban Pertanyaan 1'),
                  prefixIcon: Icon(Icons.question_answer_rounded),
                ),
              ),
              const SizedBox(height: 16),

              // Pertanyaan 2
              Text(AppText.trf(context, 'Pertanyaan 2: {0}', [rec.question2]),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: t.textDark,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _a2Ctrl,
                enabled: !isLocked && !_loading,
                decoration: InputDecoration(
                  labelText: AppText.tr(context, 'Jawaban Pertanyaan 2'),
                  prefixIcon: Icon(Icons.question_answer_rounded),
                ),
              ),
            ],

            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: isLocked || _loading ? null : _verifyRecovery,
              style: ElevatedButton.styleFrom(
                backgroundColor: t.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: _loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.verified_user_rounded),
              label: Text(_loading ? 'Memverifikasi…' : 'Verifikasi Akses'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- KARTU RESET PASSWORD SETELAH LOLOS ----------------
  Widget _buildResetPasswordCard() {
    final t = context.appTokens;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: t.successSoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.check_circle_rounded,
                      color: t.success, size: 28),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Identitas Terverifikasi!',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800, color: t.textDark),
                      ),
                      Text(
                        'Silakan buat password baru Anda di bawah ini.',
                        style: TextStyle(
                            fontSize: 12, color: t.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),

            // Tampilkan Username asli (mengatasi masalah lupa username)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.surfaceSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.account_circle_rounded,
                      color: t.adaptive(t.primary, t.primaryText), size: 22),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Username Akun Anda:',
                          style: TextStyle(
                              fontSize: 11, color: t.textMuted)),
                      Text(
                        _discoveredUsername,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w900,
                          color: t.textDark,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Form Password Baru
            TextField(
              controller: _newPassCtrl,
              obscureText: _obscurePass,
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Password Baru (min 8 karakter)'),
                prefixIcon: const Icon(Icons.lock_rounded),
                suffixIcon: IconButton(
                  icon: Icon(_obscurePass
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded),
                  onPressed: () =>
                      setState(() => _obscurePass = !_obscurePass),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmPassCtrl,
              obscureText: _obscureConfirm,
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Konfirmasi Password Baru'),
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  icon: Icon(_obscureConfirm
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded),
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Kunci Darurat Baru (karena kunci lama hangus)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  const Text(
                    'KUNCI DARURAT BARU ANDA (Kunci lama sudah hangus):',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    _newGeneratedKey,
                    style: const TextStyle(
                      color: Color(0xFFF59E0B),
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white30),
                    ),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _newGeneratedKey));
                      setState(() => _copiedNewKey = true);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Kunci baru disalin ke clipboard!')),
                      );
                    },
                    icon: Icon(
                        _copiedNewKey
                            ? Icons.check_circle_rounded
                            : Icons.copy_rounded,
                        size: 15),
                    label: Text(
                        _copiedNewKey ? 'Tersalin ✓' : 'Salin Kunci Baru'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: _loading ? null : _submitNewPassword,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'Simpan Password Baru & Selesai',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
