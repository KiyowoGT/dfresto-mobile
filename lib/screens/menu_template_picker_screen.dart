import 'package:flutter/material.dart' hide Text;
import '../l10n/app_text.dart';

import '../shared/text.dart';
import '../core/theme/app_theme_extension.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/business_preset_service.dart';

class MenuTemplatePickerScreen extends StatefulWidget {
  final BusinessType businessType;
  final bool isSettingsMode;

  const MenuTemplatePickerScreen({
    super.key,
    required this.businessType,
    this.isSettingsMode = false,
  });

  @override
  State<MenuTemplatePickerScreen> createState() =>
      _MenuTemplatePickerScreenState();
}

class _MenuTemplatePickerScreenState extends State<MenuTemplatePickerScreen> {
  MenuTemplate _selectedTemplate = MenuTemplate.warungAyam;
  late bool _includeRetail;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _includeRetail = widget.businessType == BusinessType.campuran;
  }

  Future<void> _applyAndContinue() async {
    setState(() => _saving = true);
    try {
      final service = BusinessPresetService.instance;
      // 1. Simpan jenis usaha (config & label)
      await service.applyBusinessType(widget.businessType);

      // 2. Terapkan template menu yang dipilih (seeding)
      await service.applyMenuTemplate(
        _selectedTemplate,
        includeCampuranRetail: _includeRetail,
      );

      if (!mounted) return;

      if (widget.isSettingsMode) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Pengaturan jenis usaha dan menu berhasil diperbarui.'),
            backgroundColor: context.appTokens.success,
          ),
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        // Segarkan root listener di main.dart dan bersihkan stack route picker
        // sehingga OnboardingCredentialsScreen tampil di root (bukan bertumpuk).
        AuthService.instance.refreshCurrentUser();
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e, st) {
      // ignore: avoid_print
      print('DEBUG ERROR: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppText.trf(context, 'Gagal menerapkan template: {0}', [e])),
          backgroundColor: context.appTokens.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pilih Template Menu Awal'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Mulai Lebih Cepat dengan Contoh',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: t.adaptive(t.primary, t.primaryText),
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                'Pilih contoh menu awal sesuai bidang Anda. Data ini bisa Anda edit atau hapus kapan saja.',
                style: TextStyle(color: t.textMuted, fontSize: 14),
              ),
              const SizedBox(height: 20),
              _buildTemplateCard(
                template: MenuTemplate.warungAyam,
                title: 'Warung Ayam (Porsi Bersama)',
                desc: '3 Menu (Geprek, Bakar, Penyet) terhubung ke 1 dompet stok potong ayam.',
                icon: Icons.set_meal_rounded,
              ),
              const SizedBox(height: 12),
              _buildTemplateCard(
                template: MenuTemplate.warungNasi,
                title: 'Warung Nasi & Minuman',
                desc: 'Nasi Goreng, Mie Goreng, dan Es Teh dengan stok mandiri.',
                icon: Icons.rice_bowl_rounded,
              ),
              const SizedBox(height: 12),
              _buildTemplateCard(
                template: MenuTemplate.kedaiMinuman,
                title: 'Kedai Minuman / Kopi',
                desc: 'Es Teh, Es Jeruk, Kopi Hitam dengan pelacakan stok porsi per cup/gelas.',
                icon: Icons.local_cafe_rounded,
              ),
              const SizedBox(height: 12),
              _buildTemplateCard(
                template: MenuTemplate.kosong,
                title: 'Mulai dari Nol (Kosong)',
                desc: 'Tidak menambahkan contoh menu apa pun. Anda akan mengisi menu manual sendiri.',
                icon: Icons.playlist_add_rounded,
              ),
              const SizedBox(height: 16),
              if (widget.businessType == BusinessType.campuran)
                Material(
                  color: t.warningSoft,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.warning.withValues(alpha: 0.4)),
                    ),
                    child: CheckboxListTile(
                      value: _includeRetail,
                      onChanged: (v) => setState(() => _includeRetail = v ?? false),
                      title: Text(
                        'Sertakan Contoh Barang Retail Toko',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: t.textDark),
                      ),
                      subtitle: Text(
                        'Menambahkan produk contoh: Bensin 1L, Rokok, dan Air Galon.',
                        style: TextStyle(fontSize: 12, color: t.textMuted),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              const SizedBox(height: 28),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _saving ? null : _applyAndContinue,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        widget.isSettingsMode ? 'Simpan Perubahan' : 'Terapkan & Lanjutkan',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTemplateCard({
    required MenuTemplate template,
    required String title,
    required String desc,
    required IconData icon,
  }) {
    final t = context.appTokens;
    final isSelected = _selectedTemplate == template;
    return InkWell(
      key: Key('template_${template.name}'),
      onTap: () => setState(() => _selectedTemplate = template),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? t.primary.withValues(alpha: t.isDark ? 0.16 : 0.08) : t.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? t.primary : t.border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? t.adaptive(t.primary, t.primaryText) : t.textMuted,
              size: 26,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? t.adaptive(t.primary, t.primaryText) : t.textDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    desc,
                    style: TextStyle(
                      fontSize: 12,
                      color: t.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(
                Icons.check_circle_rounded,
                color: t.adaptive(t.primary, t.primaryText),
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}
