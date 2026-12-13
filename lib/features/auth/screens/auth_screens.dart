import 'package:home_crave/core/i18n/language_button.dart';
import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/config/google_config.dart';
import '../viewmodels/auth_view_model.dart';

String? requiredRule(String? v, String what) => (v == null || v.trim().isEmpty) ? 'Please enter $what' : null;
String? emailRule(String? v) {
  if (v == null || v.trim().isEmpty) return 'Please enter your email';
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : 'That email does not look right';
}

String? passwordRule(String? v) => (v == null || v.length < 8) ? 'Use at least 8 characters' : null;

/// Shown for a moment at start-up while the saved login is restored: the matki, name and slogan.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFFFF9F0),
      body: SafeArea(
        child: Stack(children: [
          Center(
            child: Padding(
              padding: EdgeInsets.only(bottom: 40),
              child: Image(image: AssetImage('assets/brand/splash-lockup.png'), width: 340, semanticLabel: 'HomeCrave. Ghar ka khana, dil se'),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(bottom: 28),
              child: Text('PIR MAHAL', style: TextStyle(color: Color(0xFF9A8A7E), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 5)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Login for everyone. `admin: true` shows the private admin version (no sign-up links).
class LoginScreen extends StatefulWidget {
  final bool admin;
  const LoginScreen({super.key, this.admin = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _google() async {
    final result = await context.read<AuthViewModel>().signInWithGoogle();
    if (mounted && !result.ok) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message ?? 'Google sign-in failed')));
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final auth = context.read<AuthViewModel>();
    final result = await auth.signIn(_email.text, _password.text);
    if (!mounted) return;
    if (!result.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message ?? 'Could not sign in')));
    } else if (widget.admin && !auth.isAdmin) {
      await auth.signOut();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This account is not an administrator.')));
    }
    // On success the router sends each person to their own home screen.
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [HomeCraveLogo(size: 56), Spacer(), LanguageButton()]),
                const SizedBox(height: 18),
                Text(widget.admin ? 'Admin console' : 'Welcome back', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(
                  widget.admin
                      ? 'Sign in with the administrator account provided by the HomeCrave developer.'
                      : 'Log in to order fresh homemade food from home chefs in Pir Mahal.',
                  style: const TextStyle(color: AppColors.muted, height: 1.5),
                ),
                if (auth.notice != null) ...[
                  const SizedBox(height: 14),
                  AppCard(color: AppColors.errorTint, borderColor: AppColors.errorTint, child: Text(auth.notice!, style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w700))),
                ],
                const SizedBox(height: 22),
                AppTextField(label: 'Email', hint: 'you@example.com', icon: Icons.mail_outline, controller: _email, keyboardType: TextInputType.emailAddress, validator: emailRule),
                const SizedBox(height: 16),
                AppTextField(label: 'Password', hint: 'Enter your password', icon: Icons.lock_outline, controller: _password, password: true, validator: (v) => requiredRule(v, 'your password'), onSubmitted: (_) => _submit()),
                if (!widget.admin)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(onPressed: () => context.push('/forgot'), child: const Text('Forgot password?', style: TextStyle(fontWeight: FontWeight.w800))),
                  ),
                const SizedBox(height: 10),
                SizedBox(width: double.infinity, child: AppButton(label: widget.admin ? 'Sign in' : 'Log in', onPressed: _submit, loading: auth.isLoading)),
                if (!widget.admin && googleSignInEnabled) ...[
                  const SizedBox(height: 14),
                  const Row(children: [Expanded(child: Divider()), Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('or', style: TextStyle(color: AppColors.muted))), Expanded(child: Divider())]),
                  const SizedBox(height: 14),
                  SizedBox(width: double.infinity, child: AppButton(label: 'Continue with Google', icon: Icons.g_mobiledata, kind: AppButtonKind.secondary, onPressed: auth.isLoading ? null : _google)),
                ],
                if (!widget.admin) ...[
                  const SizedBox(height: 14),
                  SizedBox(width: double.infinity, child: AppButton(label: 'Create a customer account', kind: AppButtonKind.secondary, onPressed: () => context.push('/register'))),
                  const SizedBox(height: 28),
                  AppCard(
                    onTap: () => context.push('/register?seller=1'),
                    child: const Row(
                      children: [
                        Icon(Icons.storefront_outlined, color: AppColors.herbGreen, size: 26),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Want to sell your food?', style: TextStyle(fontWeight: FontWeight.w800)),
                              Text('Register as a home chef', style: TextStyle(color: AppColors.herbGreen, fontWeight: FontWeight.w700, fontSize: 13)),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: AppColors.muted),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(child: TextButton(onPressed: () => context.push('/admin-login'), child: const Text('Admin sign-in', style: TextStyle(color: AppColors.muted, fontSize: 12)))),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: AppCard(color: AppColors.sand, borderColor: AppColors.sand, child: Row(children: [Icon(Icons.lock_outline, size: 18, color: AppColors.muted), SizedBox(width: 8), Expanded(child: Text('There is no public sign-up for admins.', style: TextStyle(color: AppColors.muted, fontSize: 12)))])),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

}

/// Register as a customer, or start a home-chef (seller) account.
class RegisterScreen extends StatefulWidget {
  final bool startAsSeller;
  const RegisterScreen({super.key, this.startAsSeller = false});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _referral = TextEditingController();
  late int _kind = widget.startAsSeller ? 1 : 0; // 0 order, 1 sell, 2 deliver
  bool get _seller => _kind == 1;
  bool get _rider => _kind == 2;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _referral.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final result = await context.read<AuthViewModel>().register(_name.text, _phone.text, _email.text, _password.text, asSeller: _seller, asRider: _rider, referral: _referral.text);
    if (!mounted) return;
    if (!result.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message ?? 'Could not register')));
    } else if (result.needsEmailConfirmation) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Check your email'),
          content: Text('We sent a confirmation link to ${_email.text.trim()}. Open it, then log in${_seller ? ' to finish your seller application' : ''}.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
      if (mounted) context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final loading = context.watch<AuthViewModel>().isLoading;
    return Scaffold(
      appBar: AppTopBar(_seller ? 'Become a home chef' : (_rider ? 'Join as a rider' : 'Create account')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentTabs(labels: const ['Order', 'Sell', 'Deliver'], index: _kind, onChanged: (i) => setState(() => _kind = i)),
              const SizedBox(height: 18),
              AppTextField(label: 'Full name', hint: 'Your full name', icon: Icons.person_outline, controller: _name, validator: (v) => requiredRule(v, 'your name')),
              const SizedBox(height: 14),
              AppTextField(label: 'Email address', hint: 'you@example.com', icon: Icons.mail_outline, controller: _email, keyboardType: TextInputType.emailAddress, validator: emailRule),
              const SizedBox(height: 14),
              AppTextField(label: 'Phone number', hint: '03XX XXXXXXX', icon: Icons.phone_outlined, controller: _phone, keyboardType: TextInputType.phone, validator: (v) => (v == null || v.trim().length < 10) ? 'Please enter a valid phone number' : null),
              const SizedBox(height: 14),
              AppTextField(label: 'Password', hint: 'At least 8 characters', icon: Icons.lock_outline, controller: _password, password: true, validator: passwordRule),
              const SizedBox(height: 14),
              if (_rider) const AppCard(color: AppColors.greenTint, borderColor: AppColors.greenTint, child: Text('After signing up, give your e-mail to the chef you deliver for. They add you and send you the orders.', style: TextStyle(color: AppColors.herbGreen, fontWeight: FontWeight.w700, fontSize: 12, height: 1.4))),
              if (!_seller && !_rider) ...[
                AppTextField(label: 'Invite code (optional)', hint: 'From a friend, for a discount', icon: Icons.card_giftcard_outlined, controller: _referral, maxLength: 12),
                const SizedBox(height: 14),
              ],
              if (_seller)
                const AppCard(
                  color: AppColors.greenTint,
                  borderColor: AppColors.greenTint,
                  child: Row(children: [
                    Icon(Icons.verified_user_outlined, size: 20, color: AppColors.herbGreen),
                    SizedBox(width: 10),
                    Expanded(child: Text('Every home chef is reviewed by HomeCrave before selling. Next you will add your business details.', style: TextStyle(color: AppColors.herbGreen, fontWeight: FontWeight.w700, fontSize: 12, height: 1.4))),
                  ]),
                ),
              const SizedBox(height: 18),
              SizedBox(width: double.infinity, child: AppButton(label: _seller ? 'Continue' : 'Create account', onPressed: _submit, loading: loading)),
              const SizedBox(height: 14),
              Center(
                child: GestureDetector(
                  onTap: () => context.go('/login'),
                  child: const Text.rich(TextSpan(children: [
                    TextSpan(text: 'Already have an account? ', style: TextStyle(color: AppColors.muted)),
                    TextSpan(text: 'Log in', style: TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800)),
                  ])),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (emailRule(_email.text) != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(emailRule(_email.text)!)));
      return;
    }
    setState(() => _busy = true);
    final error = await context.read<AuthViewModel>().sendPasswordReset(_email.text);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? 'If that email is registered, a reset link is on its way.')));
    if (error == null) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppTopBar(''),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(width: 88, height: 88, decoration: const BoxDecoration(color: AppColors.terracottaTint, shape: BoxShape.circle), child: const Icon(Icons.lock_outline, size: 40, color: AppColors.terracotta)),
            const SizedBox(height: 18),
            const Text('Forgot your password?', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('Enter the email you registered with. We will send you a link to choose a new password.', style: TextStyle(color: AppColors.muted, height: 1.5)),
            const SizedBox(height: 20),
            AppTextField(label: 'Email', hint: 'you@example.com', icon: Icons.mail_outline, controller: _email, keyboardType: TextInputType.emailAddress),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: AppButton(label: 'Send reset link', onPressed: _send, loading: _busy)),
          ],
        ),
      ),
    );
  }

}

/// Opened by the link in the password-reset email: choose a new password.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final error = await context.read<AuthViewModel>().updatePassword(_password.text);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? 'Password changed. You are signed in.')));
    // On success the router sends the person to their home screen.
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 88, height: 88, decoration: const BoxDecoration(color: AppColors.terracottaTint, shape: BoxShape.circle), child: const Icon(Icons.lock_reset, size: 42, color: AppColors.terracotta)),
              const SizedBox(height: 18),
              const Text('Choose a new password', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('Pick something at least 8 characters long that you have not used before.', style: TextStyle(color: AppColors.muted, height: 1.5)),
              const SizedBox(height: 20),
              AppTextField(label: 'New password', hint: 'At least 8 characters', icon: Icons.lock_outline, controller: _password, password: true, validator: passwordRule),
              const SizedBox(height: 14),
              AppTextField(label: 'Repeat the password', hint: 'Type it again', icon: Icons.lock_outline, controller: _confirm, password: true, validator: (v) => v == _password.text ? null : 'The passwords do not match'),
              const SizedBox(height: 20),
              SizedBox(width: double.infinity, child: AppButton(label: 'Save new password', onPressed: _save, loading: _busy)),
              const SizedBox(height: 8),
              Center(child: TextButton(onPressed: () => context.read<AuthViewModel>().cancelRecovery(), child: const Text('Cancel', style: TextStyle(color: AppColors.muted)))),
            ]),
          ),
        ),
      ),
    );
  }
}