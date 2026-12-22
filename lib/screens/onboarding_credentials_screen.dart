import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme_extension.dart';
import '../services/auth_service.dart';
import '../services/local_db_service.dart';
import '../l10n/app_text.dart';

/// Layar Onboarding Wajib:
/// Mengunci seluruh aplikasi jika akun default "owner" belum diganti kredensialnya.
/// Tidak ada tombol kembali, tidak ada akses menu lain sebelum selesai.
class OnboardingCredentialsScreen extends StatefulWidget {
  final VoidCallback? onCompleted;
  const OnboardingCredentialsScreen({super.key, this.onCompleted});

  @override
  State<OnboardingCredentialsScreen> createState() =>
      _OnboardingCredentialsScreenState();
}

class _OnboardingCredentialsScreenState
    extends State<OnboardingCredentialsScreen> {
  int _currentStep = 0;

  // Step 1: Kredensial
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _obscureConfirm = true;

  // Step 2: Dua Pertanyaan Kustom
  static const List<String> defaultSecurityQuestions = [
    'Di kota mana orang tua Anda pertama kali bertemu?',
    'Apa nama jalan tempat tinggal masa kecil Anda?',
    'Siapa nama guru sekolah dasar yang paling Anda ingat?',
    'Apa nama hewan peliharaan pertama Anda?',
    'Apa judul buku atau film masa kecil yang paling berkesan?',
    'Apa merek kendaraan atau sepeda pertama Anda?',
    'Apa nama makanan favorit masa kecil buatan ibu/keluarga?',
    'Di kota mana liburan keluarga paling berkesan bagi Anda?',
    'Siapa nama sahabat karib Anda di masa sekolah?',
    'Apa nama tempat kerja atau magang pertama Anda?',
  ];
  static const String _customOption = '__custom__';

  late String _selectedQ1;
  bool _isCustomQ1 = false;
  late String _selectedQ2;
  bool _isCustomQ2 = false;

  final _q1Ctrl = TextEditingController();
  final _a1Ctrl = TextEditingController();
  final _q2Ctrl = TextEditingController();
  final _a2Ctrl = TextEditingController();

  // Step 3: Master Recovery Key
  String _generatedRecoveryKey = '';
  bool _hasSavedKeyChecked = false;
  bool _saving = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _selectedQ1 = defaultSecurityQuestions[0];
    _q1Ctrl.text = _selectedQ1;
    _selectedQ2 = defaultSecurityQuestions[1];
    _q2Ctrl.text = _selectedQ2;
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _q1Ctrl.dispose();
    _a1Ctrl.dispose();
    _q2Ctrl.dispose();
    _a2Ctrl.dispose();
    super.dispose();
  }

  void _goToStep2() {
    final u = _usernameCtrl.text.trim().toLowerCase();
    final p = _passwordCtrl.text;
    final c = _confirmCtrl.text;

    if (u.length < 4) {
      setState(() => _errorMsg = 'Username minimal 4 karakter.');
      return;
    }
    if (u == 'owner') {
      setState(() => _errorMsg = 'Username tidak boleh "owner".');
      return;
    }
    if (RegExp(r'[^a-zA-Z0-9_]').hasMatch(u)) {
      setState(() => _errorMsg = 'Username hanya huruf, angka, atau underscore.');
      return;
    }
    if (p.length < 8) {
      setState(() => _errorMsg = 'Password minimal 8 karakter.');
      return;
    }
    if (p != c) {
      setState(() => _errorMsg = 'Konfirmasi password tidak cocok.');
      return;
    }

    setState(() {
      _errorMsg = null;
      _currentStep = 1;
    });
  }

  void _goToStep3() {
    final q1 = (_isCustomQ1 ? _q1Ctrl.text : _selectedQ1).trim();
    final a1 = _a1Ctrl.text.trim();
    final q2 = (_isCustomQ2 ? _q2Ctrl.text : _selectedQ2).trim();
    final a2 = _a2Ctrl.text.trim();

    if (q1.length < 5 || q2.length < 5) {
      setState(() => _errorMsg = 'Kedua pertanyaan minimal 5 karakter.');
      return;
    }
    if (q1.toLowerCase() == q2.toLowerCase()) {
      setState(() => _errorMsg = 'Pertanyaan 1 dan 2 tidak boleh sama.');
      return;
    }
    if (a1.length < 4 || a2.length < 4) {
      setState(() => _errorMsg =
          'Kedua jawaban minimal 4 karakter (lebih panjang lebih aman).');
      return;
    }

    setState(() {
      _errorMsg = null;
      _currentStep = 2;
    });
  }

  /// Fase simpan: tulis kredensial + pertanyaan, lalu terbitkan kunci ASLI.
  /// Layar belum ditutup supaya user sempat mencatat kunci tersebut.
  Future<void> _submitAll() async {
    setState(() {
      _saving = true;
      _errorMsg = null;
    });

    try {
      final user = AuthService.instance.currentUser;
      if (user == null) throw Exception('Sesi login hilang.');

      // 1. Simpan username & password baru
      await LocalDbService.instance.updateOwnCredentialsAndUnlock(
        id: user.id,
        newUsername: _usernameCtrl.text.trim(),
        newPassword: _passwordCtrl.text,
      );

      // 2. Simpan 2 pertanyaan keamanan (pilihan dropdown / kustom) & terbitkan kunci darurat asli
      final finalQ1 = (_isCustomQ1 ? _q1Ctrl.text : _selectedQ1).trim();
      final finalQ2 = (_isCustomQ2 ? _q2Ctrl.text : _selectedQ2).trim();
      final realKey = await LocalDbService.instance.setupSecurityRecovery(
        question1: finalQ1,
        answer1: _a1Ctrl.text.trim(),
        question2: finalQ2,
        answer2: _a2Ctrl.text.trim(),
      );

      setState(() {
        _generatedRecoveryKey = realKey;
        _hasSavedKeyChecked = false;
      });
    } catch (e) {
      setState(() => _errorMsg = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Fase akhir: buka aplikasi setelah kunci dicatat.
  void _finish() {
    if (!_hasSavedKeyChecked) {
      setState(() => _errorMsg =
          'Wajib mencentang konfirmasi bahwa Anda sudah mencatat Kunci Darurat.');
      return;
    }
    AuthService.instance.refreshCurrentUser();
    widget.onCompleted?.call();
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Brand
                    const Center(
                      child: Icon(
                        Icons.shield_rounded,
                        size: 56,
                        color: Color(0xFFF59E0B),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Amankan Akun Owner Resto',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppText.trf(context, 'Langkah 0{0} dari 03 • {1}', [
                        _currentStep + 1,
                        _currentStep == 0
                            ? "Ganti Kredensial"
                            : (_currentStep == 1
                                ? "Pertanyaan Keamanan"
                                : "Simpan Kunci Darurat"),
                      ]),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF94A3B8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Progress Bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: (_currentStep + 1) / 3,
                        backgroundColor: Colors.white12,
                        valueColor: const AlwaysStoppedAnimation(Color(0xFFF59E0B)),
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (_errorMsg != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7F1D1D),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFEF4444)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                color: Colors.white, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMsg!,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Step Card
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: context.appTokens.surface,
                        borderRadius: BorderRadius.circular(22),
                        border: context.appTokens.isDark
                            ? Border.all(color: context.appTokens.border)
                            : null,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 30,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: _buildCurrentStepContent(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Baris "Kembali + Lanjut". Di layar sempit tombol ditumpuk penuh agar
  /// label tidak terpotong (dulu meluber 28 px di lebar 360).
  Widget _navRow({required VoidCallback onBack, required Widget next}) {
    final t = context.appTokens;
    return LayoutBuilder(
      builder: (context, c) {
        final back = OutlinedButton(
          onPressed: onBack,
          style: OutlinedButton.styleFrom(
            foregroundColor: t.primaryText,
            side: BorderSide(color: t.primary.withValues(alpha: 0.4)),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          child: const Text('← Kembali',
              style: TextStyle(fontWeight: FontWeight.w700)),
        );
        if (c.maxWidth < 420) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [next, const SizedBox(height: 8), back],
          );
        }
        return Row(
          children: [
            back,
            const SizedBox(width: 10),
            Expanded(child: next),
          ],
        );
      },
    );
  }

  Widget _buildCurrentStepContent() {
    switch (_currentStep) {
      case 0:
        return _buildStep1Credentials();
      case 1:
        return _buildStep2SecurityQuestions();
      case 2:
      default:
        return _buildStep3RecoveryKey();
    }
  }

  // ---------------- STEP 1: KREDENSIAL BARU ----------------
  Widget _buildStep1Credentials() {
    final t = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '1. Buat Username & Password Baru',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: t.textDark,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Akun default "owner/owner" harus diganti sebelum toko dapat diakses oleh siapa pun.',
          style: TextStyle(fontSize: 12, color: t.textMuted),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _usernameCtrl,
          decoration: InputDecoration(
            labelText: AppText.tr(context, 'Username Owner Baru'),
            hintText: AppText.tr(context, 'contoh: bos_syahid'),
            prefixIcon: Icon(Icons.person_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _passwordCtrl,
          obscureText: _obscurePass,
          decoration: InputDecoration(
            labelText: AppText.tr(context, 'Password Baru (min 8 karakter)'),
            prefixIcon: const Icon(Icons.lock_rounded),
            suffixIcon: IconButton(
              icon: Icon(_obscurePass
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded),
              onPressed: () => setState(() => _obscurePass = !_obscurePass),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirmCtrl,
          obscureText: _obscureConfirm,
          decoration: InputDecoration(
            labelText: AppText.tr(context, 'Ulangi Password Baru'),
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
        const SizedBox(height: 22),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton(
            onPressed: _goToStep2,
            style: ElevatedButton.styleFrom(
              backgroundColor: t.primary,
              foregroundColor: Colors.white,
              padding:
                  const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
            ),
            child: const Text('Lanjut →',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }

  // ---------------- STEP 2: DUA PERTANYAAN KUSTOM ----------------
  Widget _buildStep2SecurityQuestions() {
    final t = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '2. Pertanyaan Pemulihan Kustom',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: t.textDark,
          ),
        ),
        const SizedBox(height: 10),

        // Kotak Peringatan Keras (Permintaan User)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: t.warningSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: t.warning),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded,
                      color: t.warningText, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'PERINGATAN PENTING',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: t.warningText,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '• Wajib mengingat baik-baik pertanyaan dan jawaban ini.\n'
                '• Pertanyaan & jawaban tidak boleh yang gampang ditebak karyawan atau orang luar.\n'
                '• Jangan membocorkan jawaban ke siapa pun.\n'
                '• Jawaban minimal 4 karakter, lebih panjang jauh lebih aman.',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: t.warningText,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Pertanyaan 1
        Text(
          'Pertanyaan Rahasia 1',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: t.textDark,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _isCustomQ1 ? _customOption : _selectedQ1,
          isExpanded: true,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.help_outline_rounded),
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
          items: [
            ...defaultSecurityQuestions.map((q) => DropdownMenuItem(
                  value: q,
                  child: Text(q, overflow: TextOverflow.ellipsis),
                )),
            DropdownMenuItem(
              value: _customOption,
              child: Text(
                '+ Buat Pertanyaan Baru (Kustom)...',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: t.adaptive(t.primary, t.primaryText),
                ),
              ),
            ),
          ],
          onChanged: (val) {
            if (val == null) return;
            setState(() {
              if (val == _customOption) {
                _isCustomQ1 = true;
                _selectedQ1 = _customOption;
                _q1Ctrl.text = '';
              } else {
                _isCustomQ1 = false;
                _selectedQ1 = val;
                _q1Ctrl.text = val;
              }
            });
          },
        ),
        if (_isCustomQ1) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _q1Ctrl,
            decoration: InputDecoration(
              labelText: AppText.tr(context, 'Tulis Pertanyaan Baru 1'),
              hintText: AppText.tr(context, 'contoh: Siapa nama dokter pertama Anda?'),
              prefixIcon: Icon(Icons.edit_note_rounded),
            ),
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          controller: _a1Ctrl,
          decoration: InputDecoration(
            labelText: AppText.tr(context, 'Jawaban Pertanyaan 1 (Rahasia)'),
            hintText: AppText.tr(context, 'Masukkan jawaban rahasia...'),
            prefixIcon: Icon(Icons.key_rounded),
          ),
        ),
        const SizedBox(height: 18),

        // Pertanyaan 2
        Text(
          'Pertanyaan Rahasia 2',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: t.textDark,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _isCustomQ2 ? _customOption : _selectedQ2,
          isExpanded: true,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.help_outline_rounded),
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
          items: [
            ...defaultSecurityQuestions.map((q) => DropdownMenuItem(
                  value: q,
                  child: Text(q, overflow: TextOverflow.ellipsis),
                )),
            DropdownMenuItem(
              value: _customOption,
              child: Text(
                '+ Buat Pertanyaan Baru (Kustom)...',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: t.adaptive(t.primary, t.primaryText),
                ),
              ),
            ),
          ],
          onChanged: (val) {
            if (val == null) return;
            setState(() {
              if (val == _customOption) {
                _isCustomQ2 = true;
                _selectedQ2 = _customOption;
                _q2Ctrl.text = '';
              } else {
                _isCustomQ2 = false;
                _selectedQ2 = val;
                _q2Ctrl.text = val;
              }
            });
          },
        ),
        if (_isCustomQ2) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _q2Ctrl,
            decoration: InputDecoration(
              labelText: AppText.tr(context, 'Tulis Pertanyaan Baru 2'),
              hintText: AppText.tr(context, 'contoh: Apa merek sepeda pertama ayah?'),
              prefixIcon: Icon(Icons.edit_note_rounded),
            ),
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          controller: _a2Ctrl,
          decoration: InputDecoration(
            labelText: AppText.tr(context, 'Jawaban Pertanyaan 2 (Rahasia)'),
            hintText: AppText.tr(context, 'Masukkan jawaban rahasia...'),
            prefixIcon: Icon(Icons.key_rounded),
          ),
        ),
        const SizedBox(height: 22),

        _navRow(
          onBack: () => setState(() => _currentStep = 0),
          next: ElevatedButton(
            onPressed: _goToStep3,
            style: ElevatedButton.styleFrom(
              backgroundColor: t.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: const Text('Lanjut Buat Kunci Darurat',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }

  // ---------------- STEP 3: MASTER RECOVERY KEY ----------------
  Widget _buildStep3RecoveryKey() {
    final t = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '3. Master Recovery Key (Kunci Darurat)',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: t.textDark,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Kunci darurat 20-digit ini dipakai untuk membuka akun jika Anda lupa password.',
          style: TextStyle(fontSize: 12, color: t.textMuted),
        ),
        const SizedBox(height: 14),

        if (_generatedRecoveryKey.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: t.surfaceSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: t.border),
            ),
            child: Column(
              children: [
                Icon(Icons.vpn_key_rounded, size: 40, color: t.adaptive(t.primary, t.primaryText)),
                const SizedBox(height: 10),
                Text(
                  'Kredensial dan 2 Pertanyaan Sudah Siap',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: t.textDark),
                ),
                const SizedBox(height: 4),
                Text(
                  'Klik tombol di bawah untuk membuat Kunci Darurat resmi akun Anda.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: t.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _navRow(
            onBack: () => setState(() => _currentStep = 1),
            next: ElevatedButton(
              onPressed: _saving ? null : _submitAll,
              style: ElevatedButton.styleFrom(
                backgroundColor: t.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'Terbitkan Kunci Darurat',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
            ),
          ),
        ] else ...[
          // Kunci Resmi yang sudah dibuat
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF59E0B), width: 1.5),
            ),
            child: Column(
              children: [
                const Text(
                  'KUNCI DARURAT RESMI ANDA (SIMPAN SEKARANG):',
                  style: TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  _generatedRecoveryKey,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFF59E0B),
                    fontSize: 17.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white12,
                    side: const BorderSide(color: Colors.white38),
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _generatedRecoveryKey));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Kunci darurat resmi disalin ke clipboard!')),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Salin Kunci Darurat'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Checkbox Konfirmasi Wajib
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _hasSavedKeyChecked,
            onChanged: (v) => setState(() => _hasSavedKeyChecked = v ?? false),
            title: Text(
              'Saya telah mencatat & menyimpan Kunci Darurat dan Pertanyaan Keamanan di tempat yang aman.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: t.textDark,
              ),
            ),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          const SizedBox(height: 16),

          ElevatedButton(
            onPressed: _finish,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF16A34A),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: const Text(
              'Selesai & Buka Aplikasi Toko ✓',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ],
    );
  }
}
