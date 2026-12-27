import 'package:flutter/widgets.dart';
import 'host_security_service.dart';

/// Laravel-style trait for Flutter State classes.
///
/// Automatically recovers any pending ePass flows (e.g. password change, passport linking)
/// on screen initialization or app resume after cold boot / process death.
///
/// Usage:
/// ```dart
/// class _DashboardScreenState extends State<DashboardScreen> with EpassRecoveryMixin {
///   @override
///   void initState() {
///     super.initState();
///     recoverEpassFlow(onSuccess: (action) {
///       if (action == 'link') _loadDashboard();
///     });
///   }
/// }
/// ```
mixin EpassRecoveryMixin<T extends StatefulWidget> on State<T> {
  final _recoverySecurityService = HostSecurityService();

  /// Call this once in [initState] to automatically recover any pending host ePass flow.
  ///
  /// - Automatically presents the non-blocking progress banner.
  /// - Completes the Trip 2 backend verification.
  /// - Dismisses progress and shows the success/error toast.
  /// - Calls [onSuccess] on successful verification so the host screen can refresh.
  void recoverEpassFlow({
    void Function(String action)? onSuccess,
    void Function(String action, String error)? onError,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _recoverySecurityService.autoRecoverPendingFlow(
        onSuccess: (action, result) {
          if (mounted) onSuccess?.call(action);
        },
        onError: (action, message) {
          if (mounted) onError?.call(action, message);
        },
      );
    });
  }
}
