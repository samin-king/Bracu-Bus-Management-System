import 'package:flutter/foundation.dart';
// Retain compatibility with Flutter 3.47 hosts during the Material package transition.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:bracu_student_booking/student_booking.dart';

import '../transport_app.dart';
import '../services/api_client.dart';
import 'session_controller.dart';

class DebugBookingApp extends StatefulWidget {
  const DebugBookingApp({super.key, this.controller});
  final SessionController? controller;
  @override
  State<DebugBookingApp> createState() => _DebugBookingAppState();
}

class _DebugBookingAppState extends State<DebugBookingApp> {
  late final session = widget.controller ?? SessionController();
  @override
  void dispose() {
    if (widget.controller == null) session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => MaterialApp(
      key: ValueKey('${session.user?['id']}:${session.revision}'),
      title: 'BRACU Student Transport',
      theme: studentTheme(),
      home: session.user == null
          ? LoginScreen(session: session)
          : SignedInHome(session: session),
    ),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.session});
  final SessionController session;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final server = TextEditingController(
    text: const String.fromEnvironment(
      'SERVER_URL',
      defaultValue: 'http://10.0.2.2:5173',
    ),
  );
  final origin = TextEditingController(
    text: const String.fromEnvironment('FRONTEND_ORIGIN'),
  );
  final email = TextEditingController(),
      password = TextEditingController(),
      token = TextEditingController();
  bool demo = kDebugMode, linkSent = false;
  String? error;
  @override
  void dispose() {
    for (final c in [server, origin, email, password, token]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    setState(() => error = null);
    try {
      widget.session.configure(
        server.text,
        origin.text.trim().isEmpty ? server.text : origin.text,
      );
      await widget.session.login(email.text, password.text, localDemo: demo);
      if (mounted && !demo) setState(() => linkSent = true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) password.clear();
    }
  }

  Future<void> verify() async {
    setState(() => error = null);
    try {
      var value = token.text.trim();
      final uri = Uri.tryParse(value);
      if (uri != null && uri.hasFragment) {
        value = Uri.splitQueryString(uri.fragment)['email_token'] ?? value;
      }
      await widget.session.verifyEmail(value);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) token.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.session.busy;
    return Scaffold(
      appBar: AppBar(title: const Text('BRACU Transport')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  'Welcome to BRACU',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Use the same server and account as the transport website. Your role is verified by the server.',
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: server,
                  enabled: !busy,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Server URL',
                    helperText: 'Phone: Mac Wi-Fi address and port 5173. Emulator: 10.0.2.2.',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: origin,
                  enabled: !busy,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Frontend origin (optional)',
                    helperText:
                        'Leave blank when it is the same as Server URL.',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: email,
                  enabled: !busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'BRACU email'),
                ),
                if (kDebugMode)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Local demo password login'),
                    subtitle: const Text(
                      'Local debug server only. No password is embedded in this APK.',
                    ),
                    value: demo,
                    onChanged: busy
                        ? null
                        : (v) => setState(() {
                            demo = v;
                            linkSent = false;
                            error = null;
                          }),
                  ),
                if (demo)
                  TextField(
                    controller: password,
                    enabled: !busy,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    decoration: const InputDecoration(
                      labelText: 'Local demo password',
                    ),
                    onSubmitted: busy ? null : (_) => submit(),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: busy ? null : submit,
                  child: Text(
                    busy
                        ? 'Signing in…'
                        : demo
                        ? 'Login'
                        : 'Send sign-in email',
                  ),
                ),
                if (linkSent) ...[
                  const SizedBox(height: 20),
                  const Text(
                    'Check your inbox, copy the sign-in link or its email_token into this app, then verify. The link expires after 10 minutes.',
                  ),
                  TextField(
                    controller: token,
                    enabled: !busy,
                    decoration: const InputDecoration(
                      labelText: 'Sign-in link or email token',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : verify,
                    child: const Text('Verify and sign in'),
                  ),
                ],
                const SizedBox(height: 16),
                const Text(
                  'For local preview the Mac backend, web proxy and database must stay running. HTTP demo traffic requires trusted Wi-Fi.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SignedInHome extends StatefulWidget {
  const SignedInHome({super.key, required this.session});
  final SessionController session;
  @override
  State<SignedInHome> createState() => _SignedInHomeState();
}

class _SignedInHomeState extends State<SignedInHome>
    with WidgetsBindingObserver {
  late final studentApi = HttpStudentApi(
    baseUrl: widget.session.server!,
    frontendOrigin: widget.session.origin!,
    sessionCookie: () async => widget.session.cookie,
  );
  late final booking = BookingState(studentApi);
  late final staffClient = http.Client();
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    booking.dispose();
    studentApi.close();
    staffClient.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.session.refresh().catchError((Object e) {
        if (mounted) setState(() => error = e.toString());
      });
    }
  }

  Future<void> logout() async {
    try {
      await widget.session.logout();
    } catch (_) {
      /* Local session has been cleared even if offline. */
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.session.user!;
    final role = user['role'];
    return Scaffold(
      appBar: role == 'student'
          ? null
          : AppBar(
              title: Text(user['name']?.toString() ?? 'BRACU Transport'),
              actions: [
                TextButton(onPressed: logout, child: const Text('Logout')),
              ],
            ),
      body: Column(
        children: [
          if (error != null)
            MaterialBanner(
              content: Text(error!),
              actions: [
                TextButton(
                  onPressed: () => setState(() => error = null),
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          Expanded(
            child: role == 'student'
                ? StudentBookingScreen(
                    state: booking,
                    displayName: user['name']?.toString(),
                    onLogout: logout,
                    featuresApi: StudentFeaturesApi(studentApi),
                  )
                : TransportApp(
                    client: staffClient,
                    baseUrl: widget.session.server!.resolve('/api').toString(),
                    session: TransportSession(
                      role: role == 'driver'
                          ? TransportRole.driver
                          : TransportRole.authority,
                      headers: () async => {
                        'Cookie': widget.session.cookie,
                        'Origin': widget.session.origin!,
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
