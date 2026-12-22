import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import '../core/theme/app_theme_extension.dart';
import '../models/models.dart';
import '../services/business_preset_service.dart';
import 'menu_template_picker_screen.dart';

class BusinessTypePickerScreen extends StatefulWidget {
  final bool isSettingsMode;

  const BusinessTypePickerScreen({
    super.key,
    this.isSettingsMode = false,
  });

  @override
  State<BusinessTypePickerScreen> createState() =>
      _BusinessTypePickerScreenState();
}

class _BusinessTypePickerScreenState extends State<BusinessTypePickerScreen> {
  late BusinessType _selected;

  @override
  void initState() {
    super.initState();
    _selected = BusinessPresetService.instance.getBusinessType();
  }

  void _onNext() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MenuTemplatePickerScreen(
          businessType: _selected,
          isSettingsMode: widget.isSettingsMode,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSettingsMode ? 'Ubah Jenis Usaha' : 'Pilih Jenis Usaha'),
        automaticallyImplyLeading: widget.isSettingsMode,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Text(
                'Selamat Datang di POS dfresto',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: t.adaptive(t.primary, t.primaryText),
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                'Pilih jenis operasional usaha Anda agar tampilan aplikasi dan sistem stok disesuaikan secara otomatis.',
                style: TextStyle(color: t.textMuted, fontSize: 14),
              ),
              const SizedBox(height: 24),
              _buildTypeCard(
                type: BusinessType.fnb,
                title: 'Resto / Kafe / Warung Makan (F&B)',
                desc: 'Khusus makanan & minuman. Pelacakan porsi hidangan, dompet stok daging/ayam potong, dan menu siap saji.',
                icon: Icons.restaurant_rounded,
              ),
              const SizedBox(height: 16),
              _buildTypeCard(
                type: BusinessType.campuran,
                title: 'Usaha Campuran (Resto + Toko)',
                desc: 'Warung makan yang juga menjual barang retail eceran (bensin, rokok, pulsa, air galon, sembako).',
                icon: Icons.storefront_rounded,
              ),
              const Spacer(),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _onNext,
                child: const Text(
                  'Lanjutkan ke Pilihan Template',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypeCard({
    required BusinessType type,
    required String title,
    required String desc,
    required IconData icon,
  }) {
    final t = context.appTokens;
    final isSelected = _selected == type;
    return InkWell(
      key: Key('type_${type.name}'),
      onTap: () => setState(() => _selected = type),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: isSelected ? t.primary.withValues(alpha: t.isDark ? 0.16 : 0.08) : t.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? t.primary : t.border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isSelected ? t.primary : t.surfaceSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: isSelected ? Colors.white : t.textMuted,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isSelected ? t.adaptive(t.primary, t.primaryText) : t.textDark,
                          ),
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
                  const SizedBox(height: 6),
                  Text(
                    desc,
                    style: TextStyle(
                      fontSize: 13,
                      color: t.textMuted,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
