import 'package:flutter/material.dart' hide Text;

import '../services/accessibility_service.dart';
import '../shared/text.dart';
import '../theme/app_theme.dart';
import 'accessibility_panel_sheet.dart';

/// Tombol mengambang di tepi kanan layar untuk membuka Menu Aksesibilitas.
/// Mengikuti bentuk referensi tab vertikal dengan warna merah brand D'Fresto (#D62828)
/// dan dapat digeser vertikal agar tidak menutupi kontrol di belakangnya.
class AccessibilityFloatingTab extends StatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;

  const AccessibilityFloatingTab({
    super.key,
    required this.navigatorKey,
  });

  @override
  State<AccessibilityFloatingTab> createState() =>
      _AccessibilityFloatingTabState();
}

class _AccessibilityFloatingTabState extends State<AccessibilityFloatingTab> {
  double? _dragTopPx;

  void _openPanel() {
    final navCtx = widget.navigatorKey.currentContext;
    if (navCtx == null) return;
    AccessibilityPanelSheet.show(navCtx, summaryContext: navCtx);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screenH = media.size.height;
    final safeTop = media.padding.top + 8;
    final safeBottom = media.padding.bottom + 8;
    const estimatedTabHeight = 186.0;
    const foldHeight = 10.0;
    final maxTop = (screenH - safeBottom - estimatedTabHeight - foldHeight)
        .clamp(safeTop, double.infinity);

    return ListenableBuilder(
      listenable: AccessibilityService.instance,
      builder: (context, _) {
        final state = AccessibilityService.instance.state;
        final computedTop = (_dragTopPx ?? (screenH * state.tabTopFraction))
            .clamp(safeTop, maxTop);

        return Positioned(
          right: 0,
          top: computedTop,
          child: MediaQuery.withNoTextScaling(
            child: Semantics(
              button: true,
              label: state.hasAnyActive
                  ? 'Menu Aksesibilitas Disabilitas (${state.activeCount} aktif)'
                  : 'Menu Aksesibilitas Disabilitas',
              hint:
                  'Ketuk untuk membuka pengaturan disabilitas, atau geser naik turun untuk memindahkan posisi.',
              child: GestureDetector(
                key: const Key('accessibility_floating_tab'),
                behavior: HitTestBehavior.opaque,
                onTap: _openPanel,
                onVerticalDragStart: (_) {
                  setState(() => _dragTopPx = computedTop);
                },
                onVerticalDragUpdate: (details) {
                  setState(() {
                    final base = _dragTopPx ?? computedTop;
                    _dragTopPx = (base + details.delta.dy).clamp(safeTop, maxTop);
                  });
                },
                onVerticalDragEnd: (_) {
                  final topPx = _dragTopPx;
                  _dragTopPx = null;
                  if (topPx != null && screenH > 0) {
                    AccessibilityService.instance
                        .setTabTopFraction(topPx / screenH);
                  }
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      color: Colors.transparent,
                      elevation: 6,
                      shadowColor: Colors.black.withValues(alpha: 0.35),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(18),
                        bottomLeft: Radius.circular(18),
                      ),
                      child: Ink(
                        width: 46,
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 6,
                        ),
                        decoration: BoxDecoration(
                          color: state.highContrast
                              ? AppColors.primaryDark
                              : AppColors.primary,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(18),
                            bottomLeft: Radius.circular(18),
                          ),
                          border: Border.all(
                            color: state.highContrast
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.25),
                            width: state.highContrast ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.22),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.accessibility_new_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                                if (state.hasAnyActive)
                                  Positioned(
                                    right: -3,
                                    top: -3,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.accent,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        state.activeCount.toString(),
                                        style: const TextStyle(
                                          color: Colors.black,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const RotatedBox(
                              quarterTurns: 3,
                              child: Text(
                                'DISABILITAS',
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Sudut lipatan pita di bagian kanan bawah tab seperti referensi
                    CustomPaint(
                      size: const Size(10, foldHeight),
                      painter: _FoldCornerPainter(
                        color: state.highContrast
                            ? Colors.black
                            : AppColors.primaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FoldCornerPainter extends CustomPainter {
  final Color color;
  const _FoldCornerPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _FoldCornerPainter oldDelegate) =>
      oldDelegate.color != color;
}
