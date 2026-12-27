import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_epass_package/flutter_epass_package.dart';
import '../services/epass_recovery_mixin.dart';
import '../services/host_security_service.dart';
import '../models/host_portal.dart';
import '../widgets/debug_log_modal.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.portal});

  final HostPortal portal;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with EpassRecoveryMixin {
  final _hostSecurityService = HostSecurityService();

  // ── State ──────────────────────────────────────────────────────────────────
  bool _loading = true;
  String? _errorMessage;

  Map<String, dynamic> _user = {};
  Map<String, dynamic> _profile = {};
  Map<String, dynamic> _visibility = {};

  bool _passportLinked = false;

  // Settings menu
  bool _settingsOpen = false;

  // Profile edit
  bool _editingProfile = false;
  bool _savingProfile = false;
  String? _profileToast;
  bool _profileToastSuccess = false;

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _postalCtrl = TextEditingController();
  final _countryCtrl = TextEditingController();
  final _occupationCtrl = TextEditingController();
  final _timezoneCtrl = TextEditingController();
  final _langPrefCtrl = TextEditingController();
  final _emergNameCtrl = TextEditingController();
  final _emergRelCtrl = TextEditingController();
  final _emergPhoneCtrl = TextEditingController();
  final _langSpokenCtrl = TextEditingController();
  final _commPrefsCtrl = TextEditingController();
  final _changePasswordCtrl = TextEditingController();
  final _changePasswordConfirmCtrl = TextEditingController();
  String _maritalStatus = '';

  // Delete account modal
  final _deleteConfirmCtrl = TextEditingController();
  bool _deletingAccount = false;
  String? _deleteMessage;

  @override
  void initState() {
    super.initState();
    HostSecurityService.activatePortal(widget.portal.alias);
    _loadDashboard();
    recoverEpassFlow(
      onSuccess: (action) {
        if (action == 'link') _loadDashboard();
      },
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _postalCtrl.dispose();
    _countryCtrl.dispose();
    _occupationCtrl.dispose();
    _timezoneCtrl.dispose();
    _langPrefCtrl.dispose();
    _emergNameCtrl.dispose();
    _emergRelCtrl.dispose();
    _emergPhoneCtrl.dispose();
    _langSpokenCtrl.dispose();
    _commPrefsCtrl.dispose();
    _changePasswordCtrl.dispose();
    _changePasswordConfirmCtrl.dispose();
    _deleteConfirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    if (_user.isEmpty) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    } else {
      setState(() {
        _errorMessage = null;
      });
    }
    try {
      final profileResult = await _hostSecurityService.fetchProfile();
      if (!mounted) return;

      if (profileResult['success'] != true) {
        final token = await _hostSecurityService.getToken();
        if (token == null || token.trim().isEmpty) {
          // Auth state is gone completely.
          if (!mounted) return;
          Navigator.pushNamedAndRemoveUntil(context, '/', (r) => false);
          return;
        }
      }

      setState(() {
        if (profileResult['success'] == true) {
          _profile = (profileResult['profile'] as Map<String, dynamic>?) ?? {};
          _user = Map<String, dynamic>.from(_profile);
          _visibility =
              (profileResult['visibility'] as Map<String, dynamic>?) ?? {};
        } else if (profileResult['redirect'] == '/') {
          if (!mounted) return;
          Navigator.pushNamedAndRemoveUntil(context, '/', (r) => false);
          return;
        } else if (profileResult['message'] != null &&
            profileResult['message'].toString().isNotEmpty) {
          _errorMessage = profileResult['message'].toString();
        }
        final epassUuid = _user['epass_uuid'] ?? _profile['epass_uuid'];
        final epassRegAt =
            _user['epass_registered_at'] ?? _profile['epass_registered_at'];
        _passportLinked =
            (epassUuid != null && epassUuid.toString().trim().isNotEmpty) ||
            (epassRegAt != null);
        _loading = false;
      });

      _populateProfileControllers();
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _populateProfileControllers() {
    final source = _mergedUserData();

    _nameCtrl.text = source['name']?.toString() ?? '';
    _emailCtrl.text = source['email']?.toString() ?? '';
    _phoneCtrl.text = source['phone_number']?.toString() ?? '';
    _addressCtrl.text = source['address_line']?.toString() ?? '';
    _cityCtrl.text = source['address_city']?.toString() ?? '';
    _postalCtrl.text = source['address_postal_code']?.toString() ?? '';
    _countryCtrl.text = source['address_country']?.toString() ?? '';
    _occupationCtrl.text = source['occupation']?.toString() ?? '';
    _timezoneCtrl.text = source['timezone']?.toString() ?? '';
    _langPrefCtrl.text = source['preferred_language']?.toString() ?? '';
    _emergNameCtrl.text = source['emergency_contact_name']?.toString() ?? '';
    _emergRelCtrl.text =
        source['emergency_contact_relationship']?.toString() ?? '';
    _emergPhoneCtrl.text = source['emergency_contact_phone']?.toString() ?? '';
    final ls = source['languages_spoken'];
    _langSpokenCtrl.text = ls is List ? ls.join(', ') : (ls?.toString() ?? '');
    final cp = source['communication_preferences'];
    _commPrefsCtrl.text = cp is List ? cp.join(', ') : (cp?.toString() ?? '');
    _maritalStatus = source['marital_status']?.toString() ?? '';
  }

  Future<void> _logout() async {
    try {
      await _hostSecurityService.logout();
    } catch (_) {}
    await _hostSecurityService.clearToken();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/', (r) => false);
  }

  Future<void> _saveProfile() async {
    setState(() => _savingProfile = true);
    try {
      final data = <String, dynamic>{
        'name': _nameCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'phone_number': _phoneCtrl.text.trim(),
        'address_line': _addressCtrl.text.trim(),
        'address_city': _cityCtrl.text.trim(),
        'address_postal_code': _postalCtrl.text.trim(),
        'address_country': _countryCtrl.text.trim(),
        'occupation': _occupationCtrl.text.trim(),
        'timezone': _timezoneCtrl.text.trim(),
        'preferred_language': _langPrefCtrl.text.trim(),
        'emergency_contact_name': _emergNameCtrl.text.trim(),
        'emergency_contact_relationship': _emergRelCtrl.text.trim(),
        'emergency_contact_phone': _emergPhoneCtrl.text.trim(),
        'languages_spoken': _langSpokenCtrl.text.trim(),
        'communication_preferences': _commPrefsCtrl.text.trim(),
        if (_maritalStatus.isNotEmpty) 'marital_status': _maritalStatus,
      };
      final result = await _hostSecurityService.updateProfile(
        profileData: data,
      );
      if (!mounted) return;
      setState(() {
        _profileToast = result['success'] == true
            ? (result['message']?.toString() ?? 'Profile updated successfully.')
            : (result['message']?.toString() ?? 'Failed to update profile.');
        _profileToastSuccess = result['success'] == true;
        if (result['success'] == true) {
          _editingProfile = false;
          if (result['profile'] is Map<String, dynamic>) {
            _profile = Map<String, dynamic>.from(result['profile']);
            _user = {..._user, ..._profile};
          } else {
            _user['name'] = _nameCtrl.text.trim();
            _user['email'] = _emailCtrl.text.trim();
            _user['phone_number'] = _phoneCtrl.text.trim();
            _user['address_line'] = _addressCtrl.text.trim();
            _user['address_city'] = _cityCtrl.text.trim();
            _user['address_postal_code'] = _postalCtrl.text.trim();
            _user['address_country'] = _countryCtrl.text.trim();
            _user['occupation'] = _occupationCtrl.text.trim();
            _user['timezone'] = _timezoneCtrl.text.trim();
            _user['preferred_language'] = _langPrefCtrl.text.trim();
            _user['emergency_contact_name'] = _emergNameCtrl.text.trim();
            _user['emergency_contact_relationship'] = _emergRelCtrl.text.trim();
            _user['emergency_contact_phone'] = _emergPhoneCtrl.text.trim();
            _user['languages_spoken'] = _langSpokenCtrl.text.trim();
            _user['communication_preferences'] = _commPrefsCtrl.text.trim();
            _user['marital_status'] = _maritalStatus;
          }
          _populateProfileControllers();
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _profileToast = 'Error: $e';
          _profileToastSuccess = false;
        });
      }
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _toggleVisibility(String key, bool value) async {
    setState(() => _visibility[key] = value);
    await _hostSecurityService.toggleVisibility(key, value);
  }

  Future<void> _togglePasswordLogin(bool enabled) async {
    final previous = _user['password_login_enabled'];
    setState(() => _user['password_login_enabled'] = enabled);

    final result = await _hostSecurityService.togglePasswordLogin(enabled);
    if (!mounted) return;

    if (result['success'] == true) {
      setState(() {
        _user['password_login_enabled'] =
            result['password_login_enabled'] == true;
      });
      return;
    }

    setState(() {
      if (previous == null) {
        _user.remove('password_login_enabled');
      } else {
        _user['password_login_enabled'] = previous;
      }
      _profileToast =
          result['message']?.toString() ??
          'Failed to update password login setting.';
      _profileToastSuccess = false;
    });
  }

  bool _meetsPasswordPolicy(String password) {
    return password.length >= 8 &&
        RegExp(r'[a-z]').hasMatch(password) &&
        RegExp(r'[A-Z]').hasMatch(password) &&
        RegExp(r'\d').hasMatch(password) &&
        RegExp(r'[^A-Za-z\d]').hasMatch(password);
  }

  String _passwordPolicyMessage() {
    return 'Use at least 8 characters with uppercase, lowercase, number, and symbol.';
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────
  String _val(String key, [String fallback = 'Not available']) {
    final v = _mergedUserData()[key]?.toString().trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  Map<String, dynamic> _mergedUserData() {
    final merged = <String, dynamic>{..._profile};
    for (final entry in _user.entries) {
      final value = entry.value;
      if (value == null) continue;
      if (value is String && value.trim().isEmpty) continue;
      if (value is Iterable && value.isEmpty) continue;
      merged[entry.key] = value;
    }
    return merged;
  }

  String? _profileImageUrl() {
    final raw = _mergedUserData()['face_image_path']?.toString().trim();
    if (raw == null || raw.isEmpty) {
      return null;
    }

    final parsed = Uri.tryParse(raw);
    if (parsed != null && parsed.hasScheme) {
      return raw;
    }

    final base = Uri.parse(_hostSecurityService.baseUrl);
    final origin = base.replace(path: '', query: '', fragment: '');
    final normalized = raw.startsWith('/') ? raw : '/$raw';
    final storagePath = normalized.startsWith('/storage/')
        ? normalized
        : normalized.startsWith('/profiles/')
        ? '/storage$normalized'
        : '/storage/$raw';

    return origin.resolve(storagePath).toString();
  }

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F172A),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
        ),
      );
    }
    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── Restriction Card ─────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: const Color(0xFF334155),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.4),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFF43F5E,
                              ).withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.gpp_maybe_rounded,
                              color: Color(0xFFF43F5E),
                              size: 44,
                            ),
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'Access Restricted',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SelectableText(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 28),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _loadDashboard,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Retry'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0EA5E9),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final name = _val('name', 'Authorized User');
    final email = _val('email', 'Not set');
    final profileImageUrl = _profileImageUrl();
    final initials = name.trim().isNotEmpty
        ? name
              .trim()
              .split(' ')
              .map((w) => w.isNotEmpty ? w[0].toUpperCase() : '')
              .take(2)
              .join()
        : '?';

    return GestureDetector(
      onTap: () {
        if (_settingsOpen) setState(() => _settingsOpen = false);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          title: Text(
            '${widget.portal.label} Dashboard',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          backgroundColor: const Color(0xFF1E293B),
          foregroundColor: Colors.white,
          elevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.terminal, color: Color(0xFF38BDF8)),
              tooltip: 'Debug Logs',
              onPressed: () => DebugLogModal.show(context),
            ),
            // Settings gear
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _SettingsMenu(
                isOpen: _settingsOpen,
                passportLinked: _passportLinked,
                onToggle: () => setState(() => _settingsOpen = !_settingsOpen),
                onChangePassword: () {
                  setState(() => _settingsOpen = false);
                  _showChangePasswordModal();
                },
                onDeleteAccount: () {
                  setState(() => _settingsOpen = false);
                  _showDeleteAccountModal();
                },
                onLogout: _logout,
              ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _loadDashboard,
          color: const Color(0xFF38BDF8),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Hero ─────────────────────────────────────────────────────
                _HeroCard(
                  initials: initials,
                  name: name,
                  email: email,
                  imageUrl: profileImageUrl,
                  passportLinked: _passportLinked,
                ),
                const SizedBox(height: 16),

                // ── Account Details + Security ────────────────────────────────
                LayoutBuilder(
                  builder: (ctx, constraints) {
                    final wide = constraints.maxWidth > 600;
                    final children = [
                      _AccountDetailsCard(user: _user),
                      _AccountSecurityCard(
                        user: _mergedUserData(),
                        passportLinked: _passportLinked,
                        visibility: _visibility,
                        onTogglePasswordLogin: _togglePasswordLogin,
                        onToggleVisibility: _toggleVisibility,
                      ),
                    ];
                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: children[0]),
                          const SizedBox(width: 16),
                          Expanded(child: children[1]),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        children[0],
                        const SizedBox(height: 16),
                        children[1],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),

                // ── Link ePass (if not linked) ────────────────────────────────
                // Custom styling example: You can pass custom props (isDashedBorder,
                // backgroundColor, borderColor, buttonText, etc.), or omit them to use default styling
                // matching backend <x-epass::qr-panel style="border: 2px dashed #2563eb; background: #f0f9ff;" />
                if (!_passportLinked) ...[
                  EpassLinkCard(
                    hostSecurityService: _hostSecurityService,
                    onLinked: _loadDashboard,
                    title: 'Link ePass',
                    description:
                        'Link this signed-in package account to a passport through the secure ePass QR flow. The passport payload stays encrypted until the server decrypts it.',
                    buttonText: 'Start Linking',
                    buttonIcon: const Icon(Icons.phonelink_lock, size: 18),
                    themeMode: ThemeMode.light,
                    isDashedBorder: true,
                    borderWidth: 2.0,
                    borderColor: const Color(0xFF2563EB),
                    backgroundColor: const Color(0xFFF0F9FF),
                    borderRadius: 20.0,
                    padding: const EdgeInsets.all(20.0),
                    titleStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                    descriptionStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF475569),
                      height: 1.4,
                    ),
                    buttonStyle: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // ── Passport Personal Details (read-only) ────────────────────
                _PassportDetailsCard(profile: _profile, user: _user),
                const SizedBox(height: 16),

                // ── My Profile (editable) ─────────────────────────────────────
                _EditableProfileCard(
                  user: _mergedUserData(),
                  visibility: _visibility,
                  editingProfile: _editingProfile,
                  savingProfile: _savingProfile,
                  profileToast: _profileToast,
                  profileToastSuccess: _profileToastSuccess,
                  profileActionsEnabled: _passportLinked,
                  nameCtrl: _nameCtrl,
                  emailCtrl: _emailCtrl,
                  phoneCtrl: _phoneCtrl,
                  addressCtrl: _addressCtrl,
                  cityCtrl: _cityCtrl,
                  postalCtrl: _postalCtrl,
                  countryCtrl: _countryCtrl,
                  occupationCtrl: _occupationCtrl,
                  timezoneCtrl: _timezoneCtrl,
                  langPrefCtrl: _langPrefCtrl,
                  emergNameCtrl: _emergNameCtrl,
                  emergRelCtrl: _emergRelCtrl,
                  emergPhoneCtrl: _emergPhoneCtrl,
                  langSpokenCtrl: _langSpokenCtrl,
                  commPrefsCtrl: _commPrefsCtrl,
                  maritalStatus: _maritalStatus,
                  onMaritalStatusChanged: (v) =>
                      setState(() => _maritalStatus = v),
                  onToggleEdit: () => setState(() {
                    if (_editingProfile) {
                      _populateProfileControllers(); // cancel — restore
                    }
                    _editingProfile = !_editingProfile;
                    _profileToast = null;
                  }),
                  onSave: _saveProfile,
                  onToggleVisibility: _toggleVisibility,
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Modals ──────────────────────────────────────────────────────────────────
  void _showChangePasswordModal() {
    if (!_passportLinked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Link ePass first before changing the password with ePass.',
          ),
        ),
      );
      return;
    }

    _changePasswordCtrl.clear();
    _changePasswordConfirmCtrl.clear();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        var submitting = false;
        String? errorMessage;

        return StatefulBuilder(
          builder: (ctx2, setModal) {
            final password = _changePasswordCtrl.text;
            final confirmation = _changePasswordConfirmCtrl.text;
            final mismatch =
                confirmation.isNotEmpty &&
                password.isNotEmpty &&
                password != confirmation;
            final strongEnough =
                password.isEmpty || _meetsPasswordPolicy(password);

            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx2).viewInsets.bottom,
                ),
                child: _Modal(
                  title: 'Change Password',
                  subtitle:
                      'Enter a new password, then verify ownership in ePass on your phone.',
                  onClose: () => Navigator.pop(ctx2),
                  children: [
                    if (errorMessage != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFFF43F5E,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFF43F5E)),
                        ),
                        child: Text(
                          errorMessage!,
                          style: const TextStyle(
                            color: Color(0xFFF43F5E),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    _ModalField(
                      label: 'NEW PASSWORD',
                      child: TextField(
                        controller: _changePasswordCtrl,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: const TextStyle(color: Colors.white),
                        decoration: _inputDecoration(
                          'Choose a strong password',
                        ),
                        onChanged: (_) {
                          setModal(() {
                            errorMessage = null;
                          });
                        },
                      ),
                    ),
                    _ModalField(
                      label: 'CONFIRM PASSWORD',
                      child: TextField(
                        controller: _changePasswordConfirmCtrl,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: const TextStyle(color: Colors.white),
                        decoration: _inputDecoration('Retype the password'),
                        onChanged: (_) {
                          setModal(() {
                            errorMessage = null;
                          });
                        },
                      ),
                    ),
                    if (password.isNotEmpty && !strongEnough)
                      const Text(
                        'Use at least 8 characters with uppercase, lowercase, number, and symbol.',
                        style: TextStyle(
                          color: Color(0xFFF43F5E),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (mismatch)
                      const Text(
                        'Passwords do not match.',
                        style: TextStyle(
                          color: Color(0xFFF43F5E),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    const Text(
                      'The ePass Authenticator will open for biometric verification. No QR code is used.',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton(
                            onPressed: submitting
                                ? null
                                : () {
                                    _changePasswordCtrl.clear();
                                    _changePasswordConfirmCtrl.clear();
                                    Navigator.pop(ctx2);
                                  },
                            child: const Text(
                              'Cancel',
                              style: TextStyle(color: Color(0xFF94A3B8)),
                            ),
                          ),
                          ElevatedButton(
                            onPressed: submitting
                                ? null
                                : () async {
                                    final newPassword =
                                        _changePasswordCtrl.text;
                                    final confirmation =
                                        _changePasswordConfirmCtrl.text;

                                    if (newPassword != confirmation) {
                                      setModal(() {
                                        errorMessage =
                                            'Passwords do not match.';
                                      });
                                      return;
                                    }

                                    if (!_meetsPasswordPolicy(newPassword)) {
                                      setModal(() {
                                        errorMessage = _passwordPolicyMessage();
                                      });
                                      return;
                                    }

                                    setModal(() {
                                      submitting = true;
                                      errorMessage = null;
                                    });

                                    final result = await _hostSecurityService
                                        .changePasswordWithEpass(
                                          newPassword: newPassword,
                                          newPasswordConfirmation: confirmation,
                                        );

                                    if (!ctx2.mounted) return;

                                    if (result['success'] == true) {
                                      _changePasswordCtrl.clear();
                                      _changePasswordConfirmCtrl.clear();
                                      Navigator.pop(ctx2);
                                      if (!mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            result['message']?.toString() ??
                                                'Password changed successfully.',
                                          ),
                                          backgroundColor: const Color(
                                            0xFF16A34A,
                                          ),
                                        ),
                                      );
                                      return;
                                    }

                                    setModal(() {
                                      submitting = false;
                                      errorMessage =
                                          result['message']?.toString() ??
                                          'Failed to change password.';
                                    });
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: submitting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Verify & Save Password'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showDeleteAccountModal() {
    _deleteConfirmCtrl.clear();
    _deleteMessage = null;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setModal) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx2).viewInsets.bottom,
            ),
            child: _Modal(
              title: 'Delete Account',
              subtitle:
                  'This will permanently remove your ePass package account. This action cannot be undone.',
              onClose: () => Navigator.pop(ctx2),
              children: [
                if (_deleteMessage != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF43F5E).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFF43F5E)),
                    ),
                    child: Text(
                      _deleteMessage!,
                      style: const TextStyle(
                        color: Color(0xFFF43F5E),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF43F5E).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFF43F5E).withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.warning_amber_outlined,
                        color: Color(0xFFF43F5E),
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Type DELETE exactly to confirm account deletion.',
                          style: TextStyle(
                            color: Color(0xFFF43F5E),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _ModalField(
                  label: 'TYPE DELETE TO CONFIRM',
                  child: TextField(
                    controller: _deleteConfirmCtrl,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecoration('DELETE'),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () {
                        _deleteConfirmCtrl.clear();
                        Navigator.pop(ctx2);
                      },
                      child: const Text(
                        'Cancel',
                        style: TextStyle(color: Color(0xFF94A3B8)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _deletingAccount
                          ? null
                          : () async {
                              final confirmation = _deleteConfirmCtrl.text;
                              if (confirmation != 'DELETE') {
                                setModal(() {
                                  _deleteMessage =
                                      'Type DELETE exactly to confirm account deletion.';
                                });
                                return;
                              }

                              setModal(() {
                                _deletingAccount = true;
                                _deleteMessage = null;
                              });

                              final result = await _hostSecurityService
                                  .deleteAccount(
                                    deleteConfirmation: confirmation,
                                  );
                              if (!ctx2.mounted) return;

                              if (result['success'] == true) {
                                _deleteConfirmCtrl.clear();
                                Navigator.pop(ctx2);
                                if (!mounted) return;
                                Navigator.pushNamedAndRemoveUntil(
                                  context,
                                  '/',
                                  (r) => false,
                                );
                                return;
                              }

                              setModal(() {
                                _deletingAccount = false;
                                _deleteMessage =
                                    result['message']?.toString() ??
                                    'Failed to delete account.';
                              });
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFDC2626),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: _deletingAccount
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Delete Account'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF475569)),
    filled: true,
    fillColor: const Color(0xFF1E293B),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: Color(0xFF334155)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: Color(0xFF38BDF8)),
    ),
  );
}

// ════════════════════════════════════════════════════════════════════════════
// Sub-widgets
// ════════════════════════════════════════════════════════════════════════════

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.initials,
    required this.name,
    required this.email,
    required this.imageUrl,
    required this.passportLinked,
  });

  final String initials;
  final String name;
  final String email;
  final String? imageUrl;
  final bool passportLinked;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Row(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: const Color(0xFF38BDF8),
            backgroundImage: imageUrl != null ? NetworkImage(imageUrl!) : null,
            onBackgroundImageError: imageUrl != null ? (_, __) {} : null,
            child: imageUrl == null
                ? Text(
                    initials,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFF34D399).withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Text(
                    'Authenticated Session',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF34D399),
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Welcome, $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _StatusPill(label: 'Session Active', ok: true),
              const SizedBox(height: 6),
              _StatusPill(
                label: passportLinked ? 'Linked' : 'Not Linked',
                ok: passportLinked,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountDetailsCard extends StatelessWidget {
  const _AccountDetailsCard({required this.user});
  final Map<String, dynamic> user;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(title: 'Account Details'),
          const SizedBox(height: 12),
          _InfoRow(
            label: 'Name',
            value: user['name']?.toString() ?? 'Not available',
          ),
          _InfoRow(
            label: 'Email',
            value: user['email']?.toString() ?? 'Not set',
          ),
          _InfoRow(
            label: 'ePass Record ID',
            value: user['id']?.toString() ?? 'Not available',
            muted: true,
          ),
          _InfoRow(
            label: 'Account Created',
            value: user['created_at']?.toString() ?? 'Not available',
            muted: true,
          ),
        ],
      ),
    );
  }
}

class _AccountSecurityCard extends StatelessWidget {
  const _AccountSecurityCard({
    required this.user,
    required this.passportLinked,
    required this.visibility,
    required this.onTogglePasswordLogin,
    required this.onToggleVisibility,
  });

  final Map<String, dynamic> user;
  final bool passportLinked;
  final Map<String, dynamic> visibility;
  final ValueChanged<bool> onTogglePasswordLogin;
  final void Function(String key, bool value) onToggleVisibility;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(title: 'Account Security'),
          const SizedBox(height: 12),
          _InfoRow(
            label: 'Passport Link',
            value: '',
            trailing: _StatusPill(
              label: passportLinked ? 'Linked' : 'Not Linked',
              ok: passportLinked,
            ),
          ),
          _InfoRow(
            label: 'Password Login',
            value: '',
            trailing: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Switch(
                  value: user['password_login_enabled'] == true,
                  onChanged: passportLinked ? onTogglePasswordLogin : null,
                  activeThumbColor: const Color(0xFF2563EB),
                ),
                const SizedBox(width: 8),
                _StatusPill(
                  label: user['password_login_enabled'] == true
                      ? 'Enabled'
                      : 'ePass Only',
                  ok: user['password_login_enabled'] == true,
                ),
              ],
            ),
          ),
          _InfoRow(
            label: 'Show Photo on Profile',
            value: '',
            trailing: Switch(
              value: visibility['profile_photo_visible'] == true,
              onChanged: passportLinked
                  ? (v) => onToggleVisibility('profile_photo_visible', v)
                  : null,
              activeThumbColor: const Color(0xFF2563EB),
            ),
          ),
          _InfoRow(
            label: 'ePass UUID',
            value: user['epass_uuid']?.toString() ?? 'Not linked yet',
            muted: true,
          ),
          _InfoRow(
            label: 'ePass Registered',
            value: user['epass_registered_at']?.toString() ?? 'Not available',
            muted: true,
          ),
          _InfoRow(
            label: 'Email Verified',
            value: '',
            trailing: _StatusPill(
              label: user['email_verified_at'] != null
                  ? 'Verified'
                  : 'Not Verified',
              ok: user['email_verified_at'] != null,
            ),
          ),
        ],
      ),
    );
  }
}

class _PassportDetailsCard extends StatelessWidget {
  const _PassportDetailsCard({required this.profile, required this.user});
  final Map<String, dynamic> profile;
  final Map<String, dynamic> user;

  String _val(String key) {
    final v = profile[key]?.toString().trim() ?? user[key]?.toString().trim();
    return (v == null || v.isEmpty) ? 'Not available' : v;
  }

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(title: 'Passport Personal Details'),
          const SizedBox(height: 4),
          const Text(
            'Personal passport profile linked to the authenticated account.',
            style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 12),
          _InfoRow(
            label: 'Full Passport Name',
            value: _val('passport_full_name'),
          ),
          _InfoRow(
            label: 'Surname',
            value: _val('passport_surname'),
            muted: true,
          ),
          _InfoRow(
            label: 'Given Names',
            value: _val('passport_given_names'),
            muted: true,
          ),
          _InfoRow(
            label: 'Gender',
            value: _val('passport_gender'),
            muted: true,
          ),
          _InfoRow(
            label: 'Birth Date',
            value: _val('passport_birth_date'),
            muted: true,
          ),
          _InfoRow(
            label: 'Nationality',
            value: _val('passport_nationality'),
            muted: true,
          ),
          _InfoRow(
            label: 'Place Of Birth',
            value: _val('passport_place_of_birth'),
            muted: true,
          ),
          _InfoRow(
            label: 'Passport Expiry',
            value: _val('passport_current_expiry_date'),
            muted: true,
          ),
        ],
      ),
    );
  }
}

class _EditableProfileCard extends StatelessWidget {
  const _EditableProfileCard({
    required this.user,
    required this.visibility,
    required this.editingProfile,
    required this.savingProfile,
    required this.profileToast,
    required this.profileToastSuccess,
    required this.profileActionsEnabled,
    required this.nameCtrl,
    required this.emailCtrl,
    required this.phoneCtrl,
    required this.addressCtrl,
    required this.cityCtrl,
    required this.postalCtrl,
    required this.countryCtrl,
    required this.occupationCtrl,
    required this.timezoneCtrl,
    required this.langPrefCtrl,
    required this.emergNameCtrl,
    required this.emergRelCtrl,
    required this.emergPhoneCtrl,
    required this.langSpokenCtrl,
    required this.commPrefsCtrl,
    required this.maritalStatus,
    required this.onMaritalStatusChanged,
    required this.onToggleEdit,
    required this.onSave,
    required this.onToggleVisibility,
  });

  final Map<String, dynamic> user;
  final Map<String, dynamic> visibility;
  final bool editingProfile;
  final bool savingProfile;
  final String? profileToast;
  final bool profileToastSuccess;
  final bool profileActionsEnabled;
  final TextEditingController nameCtrl,
      emailCtrl,
      phoneCtrl,
      addressCtrl,
      cityCtrl,
      postalCtrl,
      countryCtrl,
      occupationCtrl,
      timezoneCtrl,
      langPrefCtrl,
      emergNameCtrl,
      emergRelCtrl,
      emergPhoneCtrl,
      langSpokenCtrl,
      commPrefsCtrl;
  final String maritalStatus;
  final ValueChanged<String> onMaritalStatusChanged;
  final VoidCallback onToggleEdit;
  final VoidCallback onSave;
  final void Function(String key, bool value) onToggleVisibility;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'My Profile',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              if (profileActionsEnabled)
                TextButton.icon(
                  onPressed: onToggleEdit,
                  icon: Icon(
                    editingProfile ? Icons.close : Icons.edit_outlined,
                    size: 16,
                    color: const Color(0xFF38BDF8),
                  ),
                  label: Text(
                    editingProfile ? 'Cancel' : 'Edit Profile',
                    style: const TextStyle(color: Color(0xFF38BDF8)),
                  ),
                )
              else
                const _StatusPill(label: 'Link ePass To Edit', ok: false),
            ],
          ),

          if (profileToast != null) ...[
            // Inline debug print (returns an empty list so it doesn't affect the layout)
            ...() {
              debugPrint(
                'Rendering profile toast: $profileToast (Success: $profileToastSuccess)',
              );
              return <Widget>[];
            }(),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: profileToastSuccess
                    ? const Color(0xFF34D399).withValues(alpha: 0.15)
                    : const Color(0xFFF43F5E).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: profileToastSuccess
                      ? const Color(0xFF34D399)
                      : const Color(0xFFF43F5E),
                ),
              ),
              child: Text(
                profileToast!,
                style: TextStyle(
                  color: profileToastSuccess
                      ? const Color(0xFF34D399)
                      : const Color(0xFFF43F5E),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],

          const SizedBox(height: 16),

          // ── Passport Identity (Read-Only) ──────────────────────────────────
          _SubSectionLabel(
            label: 'PASSPORT IDENTITY (READ-ONLY)',
            color: const Color(0xFF38BDF8),
          ),
          const SizedBox(height: 8),
          ...([
            ['Passport Full Name', 'passport_full_name'],
            ['Gender', 'passport_gender'],
            ['Nationality', 'passport_nationality'],
            ['Place of Birth', 'passport_place_of_birth'],
            ['Passport Expiry', 'passport_current_expiry_date'],
          ].map(
            (f) => _InfoRow(
              label: f[0],
              value: user[f[1]]?.toString() ?? 'Not set',
              muted: true,
            ),
          )),

          const SizedBox(height: 16),

          // ── Personal Information (Editable) ────────────────────────────────
          _SubSectionLabel(
            label: 'PERSONAL INFORMATION (EDITABLE)',
            color: const Color(0xFF34D399),
          ),
          const SizedBox(height: 8),

          _ProfileFieldRow(
            label: 'Display Name',
            value: user['name']?.toString() ?? '',
            controller: nameCtrl,
            editing: editingProfile,
            visibilityKey: null,
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Email',
            value: user['email']?.toString() ?? '',
            controller: emailCtrl,
            editing: editingProfile,
            visibilityKey: 'email_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Phone Number',
            value: user['phone_number']?.toString() ?? '',
            controller: phoneCtrl,
            editing: editingProfile,
            visibilityKey: 'phone_number_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Street Address',
            value: user['address_line']?.toString() ?? '',
            controller: addressCtrl,
            editing: editingProfile,
            visibilityKey: 'address_line_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'City',
            value: user['address_city']?.toString() ?? '',
            controller: cityCtrl,
            editing: editingProfile,
            visibilityKey: 'address_city_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Postal Code',
            value: user['address_postal_code']?.toString() ?? '',
            controller: postalCtrl,
            editing: editingProfile,
            visibilityKey: 'address_postal_code_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Country',
            value: user['address_country']?.toString() ?? '',
            controller: countryCtrl,
            editing: editingProfile,
            visibilityKey: 'address_country_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Occupation',
            value: user['occupation']?.toString() ?? '',
            controller: occupationCtrl,
            editing: editingProfile,
            visibilityKey: 'occupation_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Time Zone',
            value: user['timezone']?.toString() ?? '',
            controller: timezoneCtrl,
            editing: editingProfile,
            visibilityKey: 'timezone_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
            hint: 'e.g. Europe/London',
          ),
          _ProfileFieldRow(
            label: 'Preferred Language',
            value: user['preferred_language']?.toString() ?? '',
            controller: langPrefCtrl,
            editing: editingProfile,
            visibilityKey: 'preferred_language_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Emergency Name',
            value: user['emergency_contact_name']?.toString() ?? '',
            controller: emergNameCtrl,
            editing: editingProfile,
            visibilityKey: 'emergency_contact_name_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Emergency Relationship',
            value: user['emergency_contact_relationship']?.toString() ?? '',
            controller: emergRelCtrl,
            editing: editingProfile,
            visibilityKey: 'emergency_contact_relationship_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Emergency Phone',
            value: user['emergency_contact_phone']?.toString() ?? '',
            controller: emergPhoneCtrl,
            editing: editingProfile,
            visibilityKey: 'emergency_contact_phone_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Languages Spoken',
            value: () {
              final v = user['languages_spoken'];
              return v is List ? v.join(', ') : (v?.toString() ?? '');
            }(),
            controller: langSpokenCtrl,
            editing: editingProfile,
            visibilityKey: 'languages_spoken_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),
          _ProfileFieldRow(
            label: 'Communication Prefs',
            value: () {
              final v = user['communication_preferences'];
              return v is List ? v.join(', ') : (v?.toString() ?? '');
            }(),
            controller: commPrefsCtrl,
            editing: editingProfile,
            visibilityKey: 'communication_preferences_visible',
            visibility: visibility,
            onToggleVisibility: onToggleVisibility,
          ),

          // Marital Status
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Marital Status',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF64748B),
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (!editingProfile)
                        Text(
                          maritalStatus.isNotEmpty ? maritalStatus : 'Not set',
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 14,
                          ),
                        )
                      else
                        DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: maritalStatus.isNotEmpty
                                ? maritalStatus
                                : null,
                            hint: const Text(
                              'Select',
                              style: TextStyle(
                                color: Color(0xFF475569),
                                fontSize: 14,
                              ),
                            ),
                            isExpanded: true,
                            dropdownColor: const Color(0xFF1E293B),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                            items:
                                const [
                                      'Single',
                                      'Married',
                                      'Divorced',
                                      'Widowed',
                                      'Separated',
                                      'Other',
                                    ]
                                    .map(
                                      (s) => DropdownMenuItem(
                                        value: s,
                                        child: Text(s),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (v) {
                              if (v != null) onMaritalStatusChanged(v);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                if (profileActionsEnabled)
                  Switch(
                    value: visibility['marital_status_visible'] == true,
                    onChanged: (v) =>
                        onToggleVisibility('marital_status_visible', v),
                    activeThumbColor: const Color(0xFF2563EB),
                  ),
              ],
            ),
          ),

          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Show Photo on Profile',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF64748B),
                          letterSpacing: 0.8,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Control whether your profile photo is visible.',
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                if (profileActionsEnabled)
                  Switch(
                    value: visibility['profile_photo_visible'] == true,
                    onChanged: (v) =>
                        onToggleVisibility('profile_photo_visible', v),
                    activeThumbColor: const Color(0xFF2563EB),
                  ),
              ],
            ),
          ),

          // Save / Cancel row
          if (editingProfile) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: savingProfile ? null : onSave,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: savingProfile
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Save Changes',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: onToggleEdit,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF94A3B8),
                    side: const BorderSide(color: Color(0xFF334155)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ProfileFieldRow extends StatelessWidget {
  const _ProfileFieldRow({
    required this.label,
    required this.value,
    required this.controller,
    required this.editing,
    required this.visibilityKey,
    required this.visibility,
    required this.onToggleVisibility,
    this.hint,
  });

  final String label;
  final String value;
  final TextEditingController controller;
  final bool editing;
  final String? visibilityKey;
  final Map<String, dynamic> visibility;
  final void Function(String key, bool value) onToggleVisibility;
  final String? hint;

  InputDecoration _inputDec() => InputDecoration(
    hintText: hint ?? '',
    hintStyle: const TextStyle(color: Color(0xFF475569)),
    filled: true,
    fillColor: const Color(0xFF0F172A),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: Color(0xFF334155)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: Color(0xFF334155)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: Color(0xFF38BDF8)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visValue = visibilityKey != null
        ? (visibility[visibilityKey] == true)
        : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF64748B),
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                if (!editing)
                  Text(
                    value.isNotEmpty ? value : 'Not set',
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 14,
                    ),
                  )
                else
                  TextField(
                    controller: controller,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: _inputDec(),
                  ),
              ],
            ),
          ),
          if (visibilityKey != null && visValue != null) ...[
            const SizedBox(width: 8),
            Switch(
              value: visValue,
              onChanged: (v) => onToggleVisibility(visibilityKey!, v),
              activeThumbColor: const Color(0xFF2563EB),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Settings Menu ────────────────────────────────────────────────────────────

class _SettingsMenu extends StatefulWidget {
  const _SettingsMenu({
    required this.isOpen,
    required this.passportLinked,
    required this.onToggle,
    required this.onChangePassword,
    required this.onDeleteAccount,
    required this.onLogout,
  });

  final bool isOpen;
  final bool passportLinked;
  final VoidCallback onToggle;
  final VoidCallback onChangePassword;
  final VoidCallback onDeleteAccount;
  final VoidCallback onLogout;

  @override
  State<_SettingsMenu> createState() => _SettingsMenuState();
}

class _SettingsMenuState extends State<_SettingsMenu> {
  OverlayEntry? _overlayEntry;
  final _iconKey = GlobalKey();

  @override
  void didUpdateWidget(_SettingsMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      // Defer until after the current build frame to avoid calling setState
      // on the Overlay while the framework is still building widgets.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.isOpen) _showOverlay();
      });
    } else if (!widget.isOpen && oldWidget.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _removeOverlay();
      });
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _showOverlay() {
    final renderBox = _iconKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;

    final offset = renderBox.localToGlobal(Offset.zero);
    final size = renderBox.size;

    _overlayEntry = OverlayEntry(
      builder: (context) {
        return Stack(
          children: [
            // Transparent barrier to close menu on outside tap
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: widget.onToggle,
              ),
            ),
            Positioned(
              top: offset.dy + size.height + 4,
              right:
                  MediaQuery.of(context).size.width - (offset.dx + size.width),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: 260,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF334155)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MenuButton(
                        title: 'Change Password',
                        subtitle: widget.passportLinked
                            ? 'Verify with ePass and save a new password without leaving the app.'
                            : 'Link ePass first to enable password changes.',
                        onTap: widget.passportLinked
                            ? widget.onChangePassword
                            : null,
                      ),
                      _MenuButton(
                        title: 'View Debug Logs',
                        subtitle:
                            'Inspect and export on-device ePass exchange logs.',
                        onTap: () {
                          _removeOverlay();
                          DebugLogModal.show(context);
                        },
                      ),
                      _MenuButton(
                        title: 'Delete Account',
                        subtitle:
                            'Permanently remove this package account after one final confirmation.',
                        onTap: () {
                          _removeOverlay();
                          widget.onDeleteAccount();
                        },
                        isDestructive: true,
                      ),
                      _MenuButton(
                        title: 'Logout',
                        subtitle: 'End the current authenticated session.',
                        onTap: () {
                          _removeOverlay();
                          widget.onLogout();
                        },
                        isDestructive: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: _iconKey,
      icon: const Icon(Icons.settings_outlined),
      onPressed: widget.onToggle,
      tooltip: 'Settings',
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.title,
    required this.subtitle,
    this.onTap,
    this.isDestructive = false,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDestructive
                          ? const Color(0xFFF43F5E)
                          : (enabled ? Colors.white : const Color(0xFF64748B)),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            if (!enabled)
              const Icon(
                Icons.lock_outline,
                size: 14,
                color: Color(0xFF475569),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Shared Widgets ────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF334155).withValues(alpha: 0.6),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    );
  }
}

class _SubSectionLabel extends StatelessWidget {
  const _SubSectionLabel({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w900,
        color: color,
        letterSpacing: 1.0,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.muted = false,
    this.trailing,
  });

  final String label;
  final String value;
  final bool muted;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Color(0xFF64748B),
                letterSpacing: 0.6,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child:
                trailing ??
                Text(
                  value.isEmpty ? 'Not available' : value,
                  style: TextStyle(
                    color: muted ? const Color(0xFF94A3B8) : Colors.white,
                    fontWeight: muted ? FontWeight.w500 : FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.ok});
  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: ok
            ? const Color(0xFF059669).withValues(alpha: 0.15)
            : const Color(0xFF475569).withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: ok
              ? const Color(0xFF34D399).withValues(alpha: 0.6)
              : const Color(0xFF64748B).withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: ok ? const Color(0xFF34D399) : const Color(0xFF94A3B8),
        ),
      ),
    );
  }
}

class _Modal extends StatelessWidget {
  const _Modal({
    required this.title,
    required this.subtitle,
    required this.onClose,
    required this.children,
  });

  final String title;
  final String subtitle;
  final VoidCallback onClose;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          const Divider(color: Color(0xFF334155), height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children:
                    children
                        .expand((w) => [w, const SizedBox(height: 12)])
                        .toList()
                      ..removeLast(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModalField extends StatelessWidget {
  const _ModalField({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: Color(0xFF64748B),
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}
