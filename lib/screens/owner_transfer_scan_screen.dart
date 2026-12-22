import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/owner_transfer_service.dart';

/// HP baru: pindai QR pindah-owner. Mengembalikan daftar chunk terkumpul.
class OwnerTransferScanScreen extends StatefulWidget {
  const OwnerTransferScanScreen({super.key});

  @override
  State<OwnerTransferScanScreen> createState() =>
      _OwnerTransferScanScreenState();
}

class _OwnerTransferScanScreenState extends State<OwnerTransferScanScreen> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.unrestricted,
    facing: CameraFacing.back,
  );
  final Map<int, String> _chunks = {};
  String? _sid;
  int _total = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final f = OwnerTransferService.parseFrame(raw);
      if (f == null) continue;
      if (_sid != f.sid) {
        _sid = f.sid;
        _total = f.total;
        _chunks.clear();
      }
      if (_chunks.containsKey(f.index)) continue;
      _chunks[f.index] = OwnerTransferService.frameChunk(raw);
      setState(() {});
      if (_chunks.length == _total) {
        _finish();
        return;
      }
    }
  }

  void _finish() {
    final ordered = [for (var i = 0; i < _total; i++) _chunks[i]!];
    Navigator.pop(context, ordered);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop =
        !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);
    final pct = _total == 0 ? 0.0 : _chunks.length / _total;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Pindai QR Owner'),
      ),
      body: isDesktop
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Kamera hanya aktif di HP Android.',
                  style: TextStyle(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(controller: _controller, onDetect: _onDetect),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                    color: Colors.black.withValues(alpha: 0.7),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LinearProgressIndicator(
                          value: pct,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _total == 0
                              ? 'Arahkan kamera ke QR di HP Owner'
                              : '${_chunks.length} dari $_total bagian terbaca',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'QR berganti cepat. Tahan HP tetap mengarah ke layar.',
                          style: TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
