import 'dart:async';

import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/app/routing/app_router.dart';
import 'package:pdfapp/core/logging/app_logger.dart';
import 'package:pdfapp/core/platform/open_document_channel.dart';
import 'package:pdfapp/features/nearby_transfer/domain/pairing_code.dart';
import 'package:pdfapp/features/nearby_transfer/presentation/sync_texts.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// Scans a Device sync QR code with the camera.
///
/// The camera permission is asked the first time this screen opens (by the
/// camera plugin). If the camera cannot start — permission refused, no
/// camera, or another app holds it — the screen says so and offers the app
/// settings, instead of a black box (Hard Rule 6).
///
/// The scanner is used without a template, and its starting and error
/// views are our own, so none of the package's built-in (six-language)
/// texts are ever shown: every word here comes from our ARB files.
class ScanCodeScreen extends StatefulWidget {
  const ScanCodeScreen({super.key});

  @override
  State<ScanCodeScreen> createState() => _ScanCodeScreenState();
}

class _ScanCodeScreenState extends State<ScanCodeScreen> {
  /// How long to wait for the camera before saying it is not available.
  /// Long enough for the first-time permission prompt to be answered.
  static const _cameraStartLimit = Duration(seconds: 30);

  /// QR codes only. The camera preset turns inverted (light-on-dark) codes
  /// off; a code shown on a phone in dark mode can be inverted, so keep it on.
  final ScannerController _scanner = ScannerController(
    formats: const {BarcodeFormat.qrCode},
    options: const ReaderOptions.camera().copyWith(tryInvert: true),
  );

  bool _cameraReady = false;
  bool _cameraFailed = false;
  bool _handled = false;
  Timer? _startTimer;

  @override
  void initState() {
    super.initState();
    _scanner.addListener(_onScannerState);
    _armStartTimer();
  }

  void _armStartTimer() {
    _startTimer?.cancel();
    _startTimer = Timer(_cameraStartLimit, () {
      if (mounted && !_cameraReady) setState(() => _cameraFailed = true);
    });
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    _scanner
      ..removeListener(_onScannerState)
      ..dispose();
    super.dispose();
  }

  void _onScannerState() {
    if (!mounted) return;
    final state = _scanner.value;
    switch (state.status) {
      case ScannerStatus.running:
        _startTimer?.cancel();
        if (!_cameraReady) setState(() => _cameraReady = true);
      case ScannerStatus.error:
        _startTimer?.cancel();
        if (_cameraFailed) return;
        AppLogger.warning(
          'Device sync: camera did not start.',
          error: state.error,
        );
        setState(() => _cameraFailed = true);
      case ScannerStatus.idle || ScannerStatus.starting || ScannerStatus.paused:
        break;
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled || !mounted || capture.barcodes.isEmpty) return;
    final text = capture.barcodes.first.text;
    if (text.isEmpty) return;
    final scanned = ScannedCode.parse(text);
    if (scanned is RejectedCode) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(rejectReasonMessage(l10n, scanned.reason))),
        );
      return;
    }
    _handled = true;
    context.pushReplacementNamed(AppRoute.receive.name, extra: scanned);
  }

  Future<void> _retry() async {
    setState(() {
      _cameraFailed = false;
      _cameraReady = false;
    });
    _armStartTimer();
    // Stop first: after the start limit the camera may still be "starting",
    // and start() does nothing in that state.
    await _scanner.stop();
    if (!mounted) return;
    await _scanner.start();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.titleScanCode)),
      body: SafeArea(
        top: false,
        child: _cameraFailed
            ? _CameraProblem(onRetry: () => unawaited(_retry()))
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      l10n.descScanCodeHelp,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    // Only the camera, with no template: no gallery picker,
                    // camera switch or flash buttons, and no package texts.
                    child: BarcodeScanner(
                      controller: _scanner,
                      onDetect: _onDetect,
                      placeholderBuilder: (_) =>
                          const Center(child: CircularProgressIndicator()),
                      errorBuilder: (_, _) =>
                          _CameraProblem(onRetry: () => unawaited(_retry())),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _CameraProblem extends StatelessWidget {
  const _CameraProblem({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(
          Icons.no_photography_outlined,
          size: 48,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(l10n.errorCameraUnavailable, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => unawaited(OpenDocumentChannel().openAppSettings()),
          child: Text(l10n.labelPermissionsOpenSettings),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: onRetry, child: Text(l10n.actionTryAgain)),
      ],
    );
  }
}
