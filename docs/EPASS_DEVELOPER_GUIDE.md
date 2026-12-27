# ePass Integration Guide: Architecture, Patterns & AI Handbook

> **Audience**: Flutter Developers & AI Coding Assistants building with the `FlutterEpassPackage`.
> **Core Principle**: `FlutterEpassPackage` is 100% vendor-agnostic. It does **not** know host models, host database schemas, or host authentication tokens.

---

## 1. Architectural Philosophy

### Should You Remove Raw Boilerplate from Your Screens and Services?
**YES, 100%!** Raw boilerplate must be eliminated:
1. **Buttons**: 70 lines of `GestureDetector`, linear gradient styling, and route memory are replaced by `EpassAuthButton`.
2. **Security Service**: 930+ lines of ePass token exchange, ECDH encryption, public key fetching, and Trip 2 recovery are encapsulated inside `EpassHostSecurityMixin`. Host services just do `class HostSecurityService with EpassHostSecurityMixin {}`.
3. **Cold Boot & Freeze Recovery**: 120 lines of reading secure storage keys, timestamp aging (`> 300,000ms`), and showing progress/outcome snackbars are replaced by `EpassRecoveryMixin` (`recoverEpassFlow(...)`).
4. **Dynamic Dashboard Route**: The default dashboard route is dynamically resolved from the configured model alias (e.g. `'developer'` -> `'/developer/dashboard'`, `'admin'` -> `'/admin/dashboard'`), never hardcoded.

```
┌────────────────────────────────────────────────────────────────────────┐
│                        FlutterEpassPackage                             │
│  - Vendor-agnostic (0 knowledge of host user tables or tokens)        │
│  - Plug & Play Button: `EpassAuthButton`                               │
│  - Full Auth Route: `EpassAuthPage` (/epass tabs: Login/Register/Upd) │
│  - Host Security Engine: `EpassHostSecurityMixin` (100% parameterizable)│
│  - IPC Handshake Engine: ECDH, ML-KEM, Authenticator bridge            │
└────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                         Host Flutter Project                           │
│                                                                        │
│  1. Screens (Login & Register):                                       │
│     - Use `const EpassAuthButton(callbackHostModel: 'user_alias')`     │
│                                                                        │
│  2. Routes (/epass):                                                  │
│     - Mounts `EpassAuthPage` with `dashboardRoute` and `onSuccess`.   │
│     - Exchanges ePass token for Host Bearer token.                     │
│                                                                        │
│  3. HostSecurityService (Extends EpassHostSecurityMixin):             │
│     - `class HostSecurityService with EpassHostSecurityMixin {}`       │
│     - Inherits: token exchange, linking, password verification,       │
│       public key fetching, and background process-death recovery.      │
│     - ONLY defines host-specific endpoints (e.g. profile CRUD).        │
│                                                                        │
│  4. EpassRecoveryMixin (Laravel-Style Trait):                          │
│     - 1-line recovery in any host screen's `initState`                 │
│     - Automated progress & outcome SnackBars                           │
│     - Zero boilerplate on the UI layer                                 │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Pattern 1: Plug-and-Play 1-Line Button

Instead of writing 70 lines of `GestureDetector`, gradients, and route memory management in your screens, simply use `EpassAuthButton`:

### In Login or Register Screen:
```dart
// 1-line plug-and-play button with 🔑 icon and auto-recovery memory:
const EpassAuthButton(
  callbackHostModel: 'user_alias',
),
```

### Optional Customization:
By default, the button label is `'use ePass'`. You can customize label, gradient, or icon:
```dart
const EpassAuthButton(
  callbackHostModel: 'user_alias',
  label: 'Sign in with ePass',
),
```

---

## 3. Pattern 2: Full Auth Pages (`/epass`)

These flows live entirely inside `FlutterEpassPackage` and are rendered at the `/epass` route. When the app returns from Authenticator (even after process death), `EpassAuthPage` automatically consumes the result and calls `onSuccess`.

### Register `/epass` in `MaterialApp`:
```dart
routes: {
  '/epass': (context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map && args['callback_host_model'] is String) {
      FlutterEpassPackageConfig.setCallbackHostModel(
        (args['callback_host_model'] as String).trim(),
      );
    }

    return EpassAuthPage(
      dashboardRoute: HostSecurityService.dashboardRoute,
      onSuccess: (ctx, result) async {
        // Direct gateway authentication - token is already returned in result.token
        return result.token != null && result.token!.isNotEmpty;
      },
    );
  },
}
```

---

## 4. Pattern 3: In-App Sensitive Flows (Change Password, Link Passport)

Custom flows are triggered from arbitrary host screens (e.g. `DashboardScreen`, `SettingsScreen`) and require active Host Bearer authorization.

### Instant 1-Line Drop-in UI: `EpassLinkCard`
Analogous to `<x-epass::qr-panel />` in Laravel Blade, the package provides a ready-made linking card widget with responsive layout, loading states, and customizable or default styling:

```dart
// 1. Default styling (automatically adapts to theme):
if (!isPassportLinked)
  EpassLinkCard(
    hostSecurityService: hostSecurityService,
    onLinked: reloadDashboard,
  ),

// 2. Custom styling (matches backend <x-epass::qr-panel style="border: 2px dashed #2563eb; background: #f0f9ff;" />):
if (!isPassportLinked)
  EpassLinkCard(
    hostSecurityService: hostSecurityService,
    onLinked: reloadDashboard,
    title: 'Link ePass',
    description: 'Link this signed-in package account to a passport through the secure ePass QR flow.',
    buttonText: 'Start Linking',
    buttonIcon: const Icon(Icons.phonelink_lock, size: 18),
    isDashedBorder: true,
    borderWidth: 2.0,
    borderColor: const Color(0xFF2563EB),
    backgroundColor: const Color(0xFFF0F9FF),
    borderRadius: 20.0,
    padding: const EdgeInsets.all(20.0),
    titleStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
    descriptionStyle: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
    buttonStyle: ElevatedButton.styleFrom(
      backgroundColor: const Color(0xFF2563EB),
      foregroundColor: Colors.white,
    ),
  ),
```
*Customization props: `title`, `description`, `buttonText`, `buttonIcon`, `themeMode` (`dark`/`light`), `backgroundColor`, `borderColor`, `borderWidth`, `isDashedBorder`, `borderRadius`, `padding`, `titleStyle`, `descriptionStyle`, and `buttonStyle`.*

### Manual Triggering (Programmatic)
If triggering programmatically from a custom button:
```dart
// Link Passport:
final result = await hostSecurityService.linkWithEpass(context: context);

// Change Password with Biometric Passport:
final result = await hostSecurityService.changePasswordWithEpass(
  newPassword: password,
  newPasswordConfirmation: confirmation,
  context: context,
);
```

### Step 2: Cold-Boot / Process-Death Recovery (Laravel-Style Trait)
Add the `EpassRecoveryMixin` to your State class and add **one line** in `initState`:

```dart
import '../services/epass_recovery_mixin.dart';

class _DashboardScreenState extends State<DashboardScreen> with EpassRecoveryMixin {
  @override
  void initState() {
    super.initState();
    _loadDashboard();

    // ✅ ONE LINE: Handles checking pending state, non-overflowing progress SnackBar,
    // backend submission, outcome toasts, and route memory cleanup automatically!
    recoverEpassFlow(onSuccess: (action) {
      if (action == 'link') {
        _loadDashboard(); // Refresh UI after successful link
      }
    });
  }
}
```

---

## 5. Handling Multiple Local Dashboards & Screens

`recoveryRoute` is **strictly a Flutter client-side route string** (e.g. `'/admin/dashboard'`). It tells Flutter which local screen to restore on cold boot if Android terminates the app during biometric scanning.

`HostSecurityService.resolveRecoveryRoute()` automatically resolves the correct route using 4 priority tiers:

1. **Explicit Route**:
   ```dart
   await hostSecurityService.linkWithEpass(recoveryRoute: '/admin/dashboard');
   ```
2. **Context-Aware (Zero-Config)**:
   ```dart
   await hostSecurityService.linkWithEpass(context: context);
   // Automatically grabs ModalRoute.of(context)?.settings.name!
   ```
3. **Configured Callback Model Route**:
   Declare each callback model and its dashboard route in `assets/epass_config.json`:
   ```json
   {
     "host_url": "https://your-backend.example.com",
     "package_name": "com.example.your_app",
     "callback_host_models": ["user_alias"],
     "dashboard_routes": {
       "user_alias": "/developer/dashboard"
     }
   }
   ```

---

## 6. How `EpassHostSecurityMixin` Works

Instead of writing 1,300+ lines of security service boilerplate, any host app can simply mix in `EpassHostSecurityMixin`:

```dart
class HostSecurityService with EpassHostSecurityMixin {
  // ✅ All of the following are 100% built-in and parameterizable:
  // - storeToken(), getToken(), clearToken(), isLoggedIn()
  // - linkWithEpass(context: context)
  // - changePasswordWithEpass(...)
  // - autoRecoverPendingFlow(...)
  // - fetchHostPublicKey(), encryptPayloadForHost(...)
  
  // 👉 You ONLY write your host app's custom endpoints:
  Future<Map<String, dynamic>> fetchProducts() async { ... }
}
```

---

## 7. Summary Comparison: Before vs. After

| Task | Before (Manual Boilerplate) | After (Modular Architecture) |
| :--- | :--- | :--- |
| **ePass Button** | 71 lines of `GestureDetector`, gradient, route memory check | `const EpassAuthButton()` (1 line) |
| **Security Service** | 1,337 lines of repetitive crypto, IPC, and storage code | `with EpassHostSecurityMixin` (~250 lines app logic) |
| **Process Death Recovery** | 124 lines of storage checking, timer validation, SnackBars | `recoverEpassFlow(onSuccess: ...)` (1 line) |
| **Route Memory** | Manual `markActiveRoute` & `clear` scattered in screens | Automated via `HostSecurityService` & `context` |
| **Multi-Dashboard Support** | Hardcoded `'/developer/dashboard'` string | Dynamic model alias resolution (`'/$alias/dashboard'`) |
