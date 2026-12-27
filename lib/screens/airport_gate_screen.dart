import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_epass_package/flutter_epass_package.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/host_portal.dart';
import '../services/epass_recovery_mixin.dart';
import '../services/host_security_service.dart';
import '../widgets/debug_log_modal.dart';

enum _GateStep { scan, claimed, linked }

class AirportGateScreen extends StatefulWidget {
  const AirportGateScreen({super.key});

  static final RegExp _gateQrPattern = RegExp(r'^EPGATE:([0-9a-fA-F]{48})$');

  /// Extracts the 48-hex Gate token only from `EPGATE:<hex>` QRs (no fallback).
  static String? parseGateToken(String rawPayload) {
    final match = _gateQrPattern.firstMatch(rawPayload.trim());
    return match?.group(1)?.toLowerCase();
  }

  @override
  State<AirportGateScreen> createState() => _AirportGateScreenState();
}

class _AirportGateScreenState extends State<AirportGateScreen>
    with EpassRecoveryMixin {
  final _hostSecurityService = HostSecurityService();
  MobileScannerController? _scanner;

  _GateStep _step = _GateStep.scan;
  bool _restoring = true;
  bool _claiming = false;
  bool _torchOn = false;
  String? _error;
  Map<String, dynamic> _traveler = const <String, dynamic>{};

  @override
  void initState() {
    super.initState();
    HostSecurityService.activatePortal(HostPortal.airport.alias);
    _initScreen();
  }

  @override
  void dispose() {
    _scanner?.dispose();
    _scanner = null;
    super.dispose();
  }

  Future<void> _initScreen() async {
    try {
      final token = await _hostSecurityService.getToken();
      final ctx = await _hostSecurityService.readAirportGateClaimContext();
      if (!mounted) return;
      if (token != null && token.trim().isNotEmpty && ctx != null) {
        setState(() {
          _traveler = ctx['traveler'] is Map
              ? Map<String, dynamic>.from(ctx['traveler'] as Map)
              : const <String, dynamic>{};
          _step = _GateStep.claimed;
          _restoring = false;
        });
      } else {
        if (token != null && token.trim().isNotEmpty) {
          await _hostSecurityService.clearAirportGateClaimSession();
        }
        _ensureScanner();
        if (mounted) setState(() => _restoring = false);
      }
    } catch (_) {
      _ensureScanner();
      if (mounted) setState(() => _restoring = false);
    }

    recoverEpassFlow(
      onSuccess: (action) {
        if (action == 'link') _handlePassportLinked();
      },
      onError: (action, message) {
        if (action == 'link' && mounted) setState(() => _error = message);
      },
    );
  }

  MobileScannerController _ensureScanner() =>
      _scanner ??= MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        detectionTimeoutMs: 500,
        formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
      );

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (!mounted || _claiming || _step != _GateStep.scan) return;
    final raw = capture.barcodes
        .map((b) => b.rawValue?.trim() ?? '')
        .firstWhere((v) => v.isNotEmpty, orElse: () => '');
    if (raw.isEmpty) return;

    final gateToken = AirportGateScreen.parseGateToken(raw);
    if (gateToken == null) {
      setState(() => _error = 'Unrecognized QR. Scan the EPGATE counter QR.');
      return;
    }

    setState(() {
      _claiming = true;
      _error = null;
    });
    await _scanner?.stop().catchError((_) {});

    final res = await _hostSecurityService.claimAirportGateToken(gateToken);
    if (!mounted) return;

    if (res['success'] == true) {
      unawaited(_scanner?.dispose());
      _scanner = null;
      setState(() {
        _claiming = false;
        _torchOn = false;
        _traveler = res['traveler'] is Map
            ? Map<String, dynamic>.from(res['traveler'] as Map)
            : const <String, dynamic>{};
        _step = _GateStep.claimed;
      });
      return;
    }

    await _scanner?.start().catchError((_) {});
    if (!mounted) return;
    setState(() {
      _claiming = false;
      _error = res['message']?.toString() ?? 'Could not claim Airport Gate QR.';
    });
  }

  Future<void> _handlePassportLinked() async {
    await _hostSecurityService.clearAirportGateClaimSession();
    if (!mounted) return;
    setState(() {
      _error = null;
      _step = _GateStep.linked;
    });
  }

  Future<void> _resetToScanner() async {
    await _hostSecurityService.clearAirportGateClaimSession();
    if (!mounted) return;
    _ensureScanner();
    setState(() {
      _step = _GateStep.scan;
      _claiming = false;
      _torchOn = false;
      _error = null;
      _traveler = const <String, dynamic>{};
    });
    unawaited(_scanner?.start().catchError((_) {}));
  }

  @override
  Widget build(BuildContext context) {
    final flight = _traveler['flight_number']?.toString() ?? '';
    final gate = _traveler['gate']?.toString() ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text('Airport Gate Portal'),
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () =>
              Navigator.pushNamedAndRemoveUntil(context, '/', (r) => false),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.terminal, color: Color(0xFF38BDF8)),
            onPressed: () => DebugLogModal.show(context),
          ),
        ],
      ),
      body: SafeArea(
        child: _restoring
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (flight.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Flight $flight${gate.isNotEmpty ? " • $gate" : ""}',
                          style: const TextStyle(
                            color: Color(0xFF93C5FD),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    if (_step == _GateStep.scan) _buildScanner(),
                    if (_step == _GateStep.claimed) _buildClaimedCard(),
                    if (_step == _GateStep.linked) _buildLinkedCard(),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(color: Color(0xFFFDA4AF)),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildScanner() {
    final ctrl = _ensureScanner();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Scan the Airport Gate QR (EPGATE) to unlock Start Linking.',
          style: TextStyle(color: Color(0xFFCBD5E1)),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(controller: ctrl, onDetect: _onDetect),
                if (_claiming)
                  const ColoredBox(
                    color: Colors.black54,
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _claiming
              ? null
              : () async {
                  await ctrl.toggleTorch();
                  if (mounted) setState(() => _torchOn = !_torchOn);
                },
          icon: Icon(_torchOn ? Icons.flash_on : Icons.flash_off),
          label: Text(_torchOn ? 'Flash On' : 'Flash Off'),
        ),
      ],
    );
  }

  Widget _buildClaimedCard() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EpassLinkCard(
            hostSecurityService: _hostSecurityService,
            recoveryRoute: HostPortal.airport.dashboardRoute,
            onLinked: _handlePassportLinked,
            onError: (e) {
              if (mounted) setState(() => _error = e);
            },
            title: 'Link ePass',
            description:
                'Gate QR claimed. Tap Start Linking to verify your passport biometrics for the gate counter.',
            buttonText: 'Start Linking',
            buttonIcon: const Icon(Icons.phonelink_lock, size: 18),
            themeMode: ThemeMode.light,
            isDashedBorder: true,
            borderWidth: 2.0,
            borderColor: const Color(0xFF2563EB),
            backgroundColor: const Color(0xFFF0F9FF),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _resetToScanner,
            child: const Text('Scan a Different Gate QR'),
          ),
        ],
      );

  Widget _buildLinkedCard() => Card(
        color: const Color(0xFF1E293B),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Icon(Icons.check_circle, color: Color(0xFF34D399), size: 48),
              const SizedBox(height: 12),
              const Text(
                'Passport Delivered to Airport Gate',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _resetToScanner,
                child: const Text('Scan Another Gate QR'),
              ),
            ],
          ),
        ),
      );
}
