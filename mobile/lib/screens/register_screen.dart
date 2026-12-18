import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../view_models/auth_view_model.dart';
import '../widgets/auth_form.dart';
import 'login_screen.dart';

/// Create an account. On success the user is signed in straight away and
/// goes back to the screen this one was opened from.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.fromLogin = false});

  /// Whether this screen was opened from the login screen, which "Log in"
  /// then goes back to.
  final bool fromLogin;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Errors from an earlier attempt belong to that attempt. Cleared after
    // the first frame, since listeners cannot be notified during a build.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<AuthViewModel>().clearErrors(),
    );
  }

  @override
  void dispose() {
    _displayName.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final auth = context.read<AuthViewModel>();
    if (auth.busy || !_formKey.currentState!.validate()) return;
    final ok = await auth.register(
      displayName: _displayName.text,
      email: _email.text,
      password: _password.text,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: AuthForm(
        formKey: _formKey,
        onChanged: auth.clearErrors,
        children: [
          TextFormField(
            controller: _displayName,
            decoration: const InputDecoration(
              labelText: 'Display name',
              helperText:
                  'Anyone can see it on walks you organise, even without an '
                  'account. A nickname is fine.',
              helperMaxLines: 3,
            ),
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.nickname],
            maxLength: 50,
            forceErrorText: auth.fieldErrors['displayName'],
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Display name is required'
                : null,
          ),
          EmailField(
            controller: _email,
            helperText: 'Only used to log in. Other users never see it.',
            serverError: auth.fieldErrors['email'],
          ),
          PasswordField(
            controller: _password,
            serverError: auth.fieldErrors['password'],
            autofillHint: AutofillHints.newPassword,
            helperText: 'At least 8 characters',
            validator: (value) => (value ?? '').length < 8
                ? 'Password must be at least 8 characters'
                : null,
            onSubmitted: _submit,
          ),
          SubmitButton(
            label: 'Create account',
            busy: auth.busy,
            onPressed: _submit,
          ),
          if (auth.error != null && auth.fieldErrors.isEmpty)
            FormError(auth.error!),
          TextButton(
            onPressed: widget.fromLogin
                ? () => Navigator.of(context).pop()
                : () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<bool>(
                      builder: (_) => const LoginScreen(),
                    ),
                  ),
            child: const Text('Already have an account? Log in'),
          ),
        ],
      ),
    );
  }
}
