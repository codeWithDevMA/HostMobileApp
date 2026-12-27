import 'package:flutter/material.dart';

import '../models/host_portal.dart';
import '../services/host_security_service.dart';
import '../widgets/debug_log_modal.dart';

class PortalSelectionScreen extends StatelessWidget {
  const PortalSelectionScreen({super.key});

  void _openPortal(BuildContext context, HostPortal portal) {
    HostSecurityService.activatePortal(portal.alias);
    Navigator.pushNamed(context, portal.loginRoute);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.terminal, color: Color(0xFF64748B)),
            tooltip: 'View Debug Logs',
            onPressed: () => DebugLogModal.show(context),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 64,
                    color: Color(0xFF38BDF8),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'ePass Identity Gateway',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Select the portal you want to access.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF94A3B8)),
                  ),
                  const SizedBox(height: 36),
                  for (final portal in HostPortal.all) ...[
                    _PortalButton(
                      portal: portal,
                      onPressed: () => _openPortal(context, portal),
                    ),
                    if (portal != HostPortal.all.last) const SizedBox(height: 14),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PortalButton extends StatelessWidget {
  const _PortalButton({required this.portal, required this.onPressed});

  final HostPortal portal;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(portal.icon),
      label: Text(portal.label),
      style: ElevatedButton.styleFrom(
        backgroundColor: portal.accentColor,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(58),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
