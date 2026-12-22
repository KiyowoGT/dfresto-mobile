import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../core/theme/app_theme_extension.dart';
import '../services/invitation_service.dart';
import '../l10n/app_text.dart';
import '../theme/app_theme.dart';

/// Layar Scanner QR Code khusus Undangan Akses Toko / Karyawan
class InviteScanScreen extends StatefulWidget {
  const InviteScanScreen({super.key});

  @override
  State<InviteScanScreen> createState() => _InviteScanScreenState();
}

class _InviteScanScreenState extends State<InviteScanScreen> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
    torchEnabled: false,
  );

  bool _isProcessing = false;
  bool _isTorchOn = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_isProcessing) return;

    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue;
      if (code != null && code.trim().isNotEmpty) {
        final parsed = InvitationService.parseToken(code.trim());
        if (parsed != null) {
          _isProcessing = true;
          Navigator.pop(context, code.trim());
          return;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    // Pada Linux/Desktop tanpa kamera fisik, beri pesan bantuan langsung
    final isDesktop = !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Scan QR Undangan Toko'),
        actions: [
          IconButton(
            tooltip: AppText.tr(context, 'Nyalakan Senter'),
            icon: Icon(
              _isTorchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
              color: _isTorchOn ? Colors.amber : Colors.white,
            ),
            onPressed: () async {
              await _controller.toggleTorch();
              setState(() => _isTorchOn = !_isTorchOn);
            },
          ),
          IconButton(
            tooltip: AppText.tr(context, 'Ganti Kamera'),
            icon: const Icon(Icons.cameraswitch_rounded, color: Colors.white),
            onPressed: () => _controller.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (isDesktop)
            Center(
              child: Container(
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.videocam_off_rounded,
                        size: 48, color: t.textMuted),
                    const SizedBox(height: 12),
                    Text(
                      'Kamera Tidak Tersedia di Mode Desktop',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: t.textDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Fitur kamera scan QR aktif di HP Android fisik (Infinix). Untuk desktop Linux, silakan tempel kode token / tautan teks secara langsung.',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 13, color: t.textMuted),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Kembali ke Input Teks'),
                    ),
                  ],
                ),
              ),
            )
          else
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) {
                return Center(
                  child: Container(
                    margin: const EdgeInsets.all(24),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.no_photography_rounded,
                            size: 48, color: t.danger),
                        const SizedBox(height: 12),
                        Text(
                          'Izin Kamera Belum Diberikan',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800, color: t.textDark),
                        ),
                        const SizedBox(height: 8),
                        Text(AppText.trf(context, 'Berikan izin kamera untuk memindai QR code toko.\n({0})', [error.errorDetails?.message ?? error.errorCode.name]),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 12.5, color: t.textMuted),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Tutup'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

          // Bingkai Bidik / Overlay Viewfinder
          if (!isDesktop)
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 250,
                    height: 250,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.primary, width: 3),
                      borderRadius: BorderRadius.circular(20),
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Arahkan kamera ke QR Code Undangan Toko',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
