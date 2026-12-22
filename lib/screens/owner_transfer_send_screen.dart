import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/theme/app_theme_extension.dart';
import '../services/owner_transfer_service.dart';

/// Owner: tampilkan QR pindah-perangkat (berputar, dikunci dari screenshot).
class OwnerTransferSendScreen extends StatefulWidget {
  final String recoveryKey;

  const OwnerTransferSendScreen({super.key, required this.recoveryKey});

  @override
  State<OwnerTransferSendScreen> createState() =>
      _OwnerTransferSendScreenState();
}

class _OwnerTransferSendScreenState extends State<OwnerTransferSendScreen> {
  static const _channel = MethodChannel('dfresto/file_picker');

  List<String> _frames = [];
  int _idx = 0;
  Timer? _roll;
  Timer? _ttl;
  int _secondsLeft = 180;
  String? _error;

  @override
  void initState() {
    super.initState();
    _lockScreen();
    _prepare();
  }

  Future<void> _lockScreen() async {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        await _channel.invokeMethod('setSecure', {'on': true});
      } catch (_) {}
    }
  }

  Future<void> _prepare() async {
    try {
      final frames = OwnerTransferService.buildFrames(
        recoveryKey: widget.recoveryKey,
      );
      if (!mounted) return;
      setState(() => _frames = frames);
      _roll = Timer.periodic(
        const Duration(milliseconds: 380),
        (_) => setState(() => _idx = (_idx + 1) % _frames.length),
      );
      _ttl = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _secondsLeft--);
        if (_secondsLeft <= 0) {
          t.cancel();
          _roll?.cancel();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    }
  }

  @override
  void dispose() {
    _roll?.cancel();
    _ttl?.cancel();
    if (Platform.isAndroid || Platform.isIOS) {
      _channel.invokeMethod('setSecure', {'on': false}).catchError((_) => null);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    final expired = _secondsLeft <= 0;
    final mmss =
        '${(_secondsLeft ~/ 60).toString().padLeft(2, '0')}:${(_secondsLeft % 60).toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: t.background,
      appBar: AppBar(title: const Text('Pindahkan Owner ke HP Baru')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.infoSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.info.withValues(alpha: 0.3)),
                ),
                child: Text(
                  'QR ini berganti cepat dan terkunci dari screenshot. Arahkan HP '
                  'baru ke layar ini sampai semua bagian terbaca — jangan pakai '
                  'foto/screenshot.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: t.textDark),
                ),
              ),
              const SizedBox(height: 16),
              const Spacer(),
              if (_error != null)
                Center(child: Text(_error!, textAlign: TextAlign.center))
              else if (_frames.isEmpty)
                const Center(child: CircularProgressIndicator())
              else
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: t.border),
                    ),
                    child: QrImageView(
                      data: _frames[_idx],
                      version: QrVersions.auto,
                      size: 300,
                      errorCorrectionLevel: QrErrorCorrectLevel.L,
                      gapless: true,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              if (_frames.isNotEmpty)
                Column(
                  children: [
                    LinearProgressIndicator(
                      value: (_idx + 1) / _frames.length,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      expired
                          ? 'QR kedaluwarsa. Kembali lalu ulangi.'
                          : 'Bagian ${_idx + 1} dari ${_frames.length} • sisa $mmss',
                      style: TextStyle(
                        fontSize: 12,
                        color: t.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              const Spacer(),
              if (expired)
                ElevatedButton.icon(
                  onPressed: () {
                    setState(() {
                      _secondsLeft = 180;
                      _idx = 0;
                    });
                    _prepare();
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Tampilkan Ulang QR'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
