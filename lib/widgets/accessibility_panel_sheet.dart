import 'package:flutter/material.dart' hide Text;

import '../core/theme/app_theme_extension.dart';
import '../l10n/app_text.dart';
import '../services/accessibility_service.dart';
import '../shared/text.dart';

/// Bottom sheet pengaturan fitur aksesibilitas disabilitas.
class AccessibilityPanelSheet extends StatefulWidget {
  final String screenSummary;

  const AccessibilityPanelSheet({
    super.key,
    required this.screenSummary,
  });

  static Future<void> show(
    BuildContext context, {
    BuildContext? summaryContext,
  }) {
    final summary = AccessibilityService.collectScreenSummary(
      summaryContext ?? context,
    );
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AccessibilityPanelSheet(screenSummary: summary),
    );
  }

  @override
  State<AccessibilityPanelSheet> createState() =>
      _AccessibilityPanelSheetState();
}

class _AccessibilityPanelSheetState extends State<AccessibilityPanelSheet> {
  String? _statusMessage;

  Future<void> _announceChange(String message) async {
    setState(() => _statusMessage = message);
    await AccessibilityService.instance.announceIfEnabled(
      message,
      context: context,
    );
  }

  Future<void> _toggleSetting(
    Future<void> Function() action,
    String announcement,
  ) async {
    await action();
    if (!mounted) return;
    await _announceChange(announcement);
  }

  Future<void> _speakScreen() async {
    final text = widget.screenSummary.isNotEmpty
        ? widget.screenSummary
        : AppText.tr(context, 'Tidak ada ringkasan teks pada layar ini.');
    final spoken = await AccessibilityService.instance.speak(
      text,
      context: context,
    );
    if (!mounted) return;
    setState(() {
      _statusMessage = spoken
          ? AppText.tr(context, 'Membacakan ringkasan layar aktif.')
          : AppText.tr(
              context,
              'Ringkasan diumumkan ke layanan pembaca layar perangkat.',
            );
    });
  }

  Future<void> _stopSpeech() async {
    await AccessibilityService.instance.stopSpeaking();
    if (!mounted) return;
    setState(() {
      _statusMessage = AppText.tr(context, 'Pembacaan suara dihentikan.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final a11yService = AccessibilityService.instance;
    return ListenableBuilder(
      listenable: a11yService,
      builder: (context, _) {
        final state = a11yService.state;
        final t = context.appTokens;
        final maxH = MediaQuery.of(context).size.height * 0.85;

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: t.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.accessibility_new_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppText.tr(context, 'Menu Aksesibilitas'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: t.textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            state.hasAnyActive
                                ? AppText.trf(
                                    context,
                                    '{0} fitur disabilitas aktif',
                                    [state.activeCount],
                                  )
                                : AppText.tr(
                                    context,
                                    'Sesuaikan tampilan, sentuhan, dan pembaca layar',
                                  ),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: t.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (state.hasAnyActive)
                      TextButton(
                        onPressed: () async {
                          await a11yService.resetAll();
                          if (mounted) {
                            setState(() {
                              _statusMessage = AppText.tr(
                                context,
                                'Semua pengaturan disabilitas dikembalikan ke normal.',
                              );
                            });
                          }
                        },
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 44),
                        ),
                        child: Text(AppText.tr(context, 'Reset')),
                      ),
                    IconButton(
                      tooltip: AppText.tr(context, 'Tutup'),
                      onPressed: () => Navigator.of(context).pop(),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: Icon(Icons.close_rounded, color: t.textDark),
                    ),
                  ],
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: t.surfaceSoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: t.border),
                      ),
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: t.textDark,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  AppText.tr(context, 'Ukuran Teks'),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: t.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _scaleButton(
                      context,
                      label: AppText.tr(context, 'Normal'),
                      sub: '100%',
                      selected: (state.textScale - 1.0).abs() < 0.05,
                      onTap: () {
                        final msg = AppText.tr(
                          context,
                          'Ukuran teks diatur ke normal 100 persen.',
                        );
                        _toggleSetting(() => a11yService.setTextScale(1.0), msg);
                      },
                    ),
                    const SizedBox(width: 8),
                    _scaleButton(
                      context,
                      label: AppText.tr(context, 'Besar'),
                      sub: '120%',
                      selected: (state.textScale - 1.2).abs() < 0.05,
                      onTap: () {
                        final msg = AppText.tr(
                          context,
                          'Ukuran teks diperbesar ke 120 persen.',
                        );
                        _toggleSetting(() => a11yService.setTextScale(1.2), msg);
                      },
                    ),
                    const SizedBox(width: 8),
                    _scaleButton(
                      context,
                      label: AppText.tr(context, 'Ekstra'),
                      sub: '140%',
                      selected: (state.textScale - 1.4).abs() < 0.05,
                      onTap: () {
                        final msg = AppText.tr(
                          context,
                          'Ukuran teks diperbesar ke 140 persen.',
                        );
                        _toggleSetting(() => a11yService.setTextScale(1.4), msg);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  AppText.tr(context, 'Pembaca Suara & Layar'),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: t.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.record_voice_over_rounded, color: t.primaryText),
                  title: Text(
                    AppText.tr(context, 'Pembaca Suara (TTS)'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    AppText.tr(
                      context,
                      'Bacakan perubahan pengaturan dan bantu navigasi TalkBack',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: state.voiceReader,
                  onChanged: (v) async {
                    final msg = AppText.tr(context, 'Pembaca suara diaktifkan.');
                    await a11yService.setVoiceReader(v);
                    if (!mounted) return;
                    if (v) {
                      await _announceChange(msg);
                    } else {
                      await _stopSpeech();
                    }
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: ElevatedButton.icon(
                        onPressed: _speakScreen,
                        icon: const Icon(Icons.volume_up_rounded, size: 18),
                        label: Text(AppText.tr(context, 'Bacakan Layar Ini')),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: _stopSpeech,
                        icon: const Icon(Icons.stop_circle_outlined, size: 18),
                        label: Text(AppText.tr(context, 'Hentikan')),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.contrast_rounded, color: t.textDark),
                  title: Text(
                    AppText.tr(context, 'Kontras Tinggi'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    AppText.tr(
                      context,
                      'Warna hitam-putih tegas dan garis batas lebih jelas',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: state.highContrast,
                  onChanged: (v) {
                    final msg = v
                        ? AppText.tr(context, 'Mode kontras tinggi aktif.')
                        : AppText.tr(context, 'Mode kontras tinggi dimatikan.');
                    _toggleSetting(() => a11yService.setHighContrast(v), msg);
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.format_bold_rounded, color: t.textDark),
                  title: Text(
                    AppText.tr(context, 'Teks Tebal'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    AppText.tr(context, 'Tebalkan huruf agar lebih mudah dibaca'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: state.boldText,
                  onChanged: (v) {
                    final msg = v
                        ? AppText.tr(context, 'Teks tebal diaktifkan.')
                        : AppText.tr(context, 'Teks tebal dimatikan.');
                    _toggleSetting(() => a11yService.setBoldText(v), msg);
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.filter_b_and_w_rounded, color: t.textDark),
                  title: Text(
                    AppText.tr(context, 'Mode Monokrom (Buta Warna)'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    AppText.tr(
                      context,
                      'Ubah tampilan ke skala abu-abu untuk sensitivitas warna',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: state.monochrome,
                  onChanged: (v) {
                    final msg = v
                        ? AppText.tr(context, 'Mode monokrom diaktifkan.')
                        : AppText.tr(context, 'Mode monokrom dimatikan.');
                    _toggleSetting(() => a11yService.setMonochrome(v), msg);
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.touch_app_rounded, color: t.textDark),
                  title: Text(
                    AppText.tr(context, 'Target Sentuh Besar'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    AppText.tr(
                      context,
                      'Perbesar bidang ketuk tombol agar mudah ditekan',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: state.largeTouchTargets,
                  onChanged: (v) {
                    final msg = v
                        ? AppText.tr(context, 'Target sentuh besar diaktifkan.')
                        : AppText.tr(context, 'Target sentuh besar dimatikan.');
                    _toggleSetting(() => a11yService.setLargeTouchTargets(v), msg);
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.motion_photos_off_rounded, color: t.textDark),
                  title: Text(
                    AppText.tr(context, 'Kurangi Animasi'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    AppText.tr(
                      context,
                      'Matikan transisi bergerak untuk mengurangi pusing visual',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: state.reduceMotion,
                  onChanged: (v) {
                    final msg = v
                        ? AppText.tr(context, 'Pengurangan animasi diaktifkan.')
                        : AppText.tr(context, 'Pengurangan animasi dimatikan.');
                    _toggleSetting(() => a11yService.setReduceMotion(v), msg);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _scaleButton(
    BuildContext context, {
    required String label,
    required String sub,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final t = context.appTokens;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: '$label $sub',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            decoration: BoxDecoration(
              color: selected ? t.primary : t.surfaceSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? t.primaryDark : t.border,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : t.textDark,
                  ),
                ),
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? Colors.white.withValues(alpha: 0.9)
                        : t.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
