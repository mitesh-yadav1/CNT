import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../main.dart' show kBrand;
import '../theme.dart';
import 'forgot_password_screen.dart';
import 'language_settings.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pw = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _pw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    return Scaffold(
      backgroundColor: YptColors.bg,
      appBar: AppBar(
        backgroundColor: YptColors.bg,
        actions: const [LanguageSettingsButton()],
      ),
      body: Center(
        child: SingleChildScrollView(
          child: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      color: kBrand,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                            color: kBrand.withValues(alpha: 0.28),
                            blurRadius: 24,
                            offset: const Offset(0, 8))
                      ],
                    ),
                    child: const Icon(Icons.play_arrow_rounded,
                        color: Color(0xFF111111), size: 50),
                  ),
                ),
                const SizedBox(height: 24),
                const Center(
                  child: Text('CNT',
                      style: TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2)),
                ),
                const SizedBox(height: 36),
                TextField(
                  controller: _email,
                  decoration: InputDecoration(
                      labelText: text('account_email'),
                      prefixIcon: const Icon(Icons.person_outline)),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pw,
                  obscureText: true,
                  onSubmitted: (_) => _submit(st),
                  decoration: InputDecoration(
                      labelText: text('password'),
                      prefixIcon: const Icon(Icons.lock_outline)),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: st.loading
                        ? null
                        : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ForgotPasswordScreen(
                                  initialEmail: _email.text.trim(),
                                ),
                              ),
                            ),
                    child: Text(
                      text('forgot_password'),
                      style: TextStyle(color: Colors.grey[400], fontSize: 12.5),
                    ),
                  ),
                ),
                if (st.errorText != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(st.errorText!,
                        style: const TextStyle(
                            color: Colors.redAccent, fontSize: 13)),
                  ),
                FilledButton(
                  onPressed: st.loading ? null : () => _submit(st),
                  style: FilledButton.styleFrom(
                    backgroundColor: kBrand,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26)),
                  ),
                  child: st.loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text(text('sign_in'),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: st.loading
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const SignupScreen(),
                            ),
                          ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kBrand,
                    side: BorderSide(color: kBrand.withValues(alpha: 0.6)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26)),
                  ),
                  child: Text(
                    text('create_account'),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 24),
                Center(
                  child: Text(
                    text('third_party_disclaimer'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _submit(AppState st) {
    if (_email.text.isEmpty || _pw.text.isEmpty) return;
    st.login(_email.text.trim(), _pw.text);
  }
}
