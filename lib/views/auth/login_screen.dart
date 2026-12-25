import 'auth_error_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../config/theme_config.dart';
import '../forms/form_validation.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_text_field.dart';
import '../main/main_shell.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  bool _isAnonLoading = false;
  bool _isResetting = false;
  bool get _isBusy =>
      _isLoading || _isGoogleLoading || _isAnonLoading || _isResetting;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _resetPassword() async {
    if (_isBusy) return;
    final form = GlobalKey<FormState>();
    var address = _emailController.text.trim();
    final email = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(_label('Reset password', 'पासवर्ड रीसेट करें')),
        content: Form(
          key: form,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          child: TextFormField(
            initialValue: address,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            minLines: 1,
            maxLines: 6,
            inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
            autocorrect: false,
            smartQuotesType: SmartQuotesType.disabled,
            smartDashesType: SmartDashesType.disabled,
            decoration: InputDecoration(
              labelText: _label('Email', 'ईमेल'),
              errorMaxLines: 12,
            ),
            onChanged: (value) => address = value.trim(),
            validator: (value) {
              if (!isValidEmail(value)) {
                return _label('Enter a valid email', 'सही ईमेल दर्ज करें');
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_label('Cancel', 'रद्द करें')),
          ),
          TextButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(dialogContext, address);
              }
            },
            child: Text(_label('Send reset link', 'रीसेट लिंक भेजें')),
          ),
        ],
      ),
    );
    if (!mounted || email == null || _isBusy) return;
    setState(() {
      _isResetting = true;
      _errorMessage = null;
    });
    try {
      await AuthService().sendPasswordResetEmail(email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_label(
          'If this email is registered, check your inbox for a reset link.',
          'अगर यह ईमेल पंजीकृत है, तो रीसेट लिंक के लिए अपना इनबॉक्स देखें।',
        ))),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _label(
          'Could not send reset link. Try again later.',
          'रीसेट लिंक नहीं भेज सके। बाद में फिर कोशिश करें।',
        );
      });
    } finally {
      if (mounted) setState(() => _isResetting = false);
    }
  }

  // Handle Email & Password login
  Future<void> _handleLogin() async {
    if (_isBusy) return;
    if (!validateAndRevealError(_formKey.currentState!)) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthService().signInWithEmailPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      _navigateToHome();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = authErrorText(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Handle Google Sign In
  Future<void> _handleGoogleSignIn() async {
    if (_isBusy) return;
    setState(() {
      _isGoogleLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthService().signInWithGoogle();
      _navigateToHome();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = authErrorText(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isGoogleLoading = false;
        });
      }
    }
  }

  // Handle Anonymous Sign In (Browse as Guest)
  Future<void> _handleAnonymousSignIn() async {
    if (_isBusy) return;
    setState(() {
      _isAnonLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthService().signInAnonymously();
      _navigateToHome();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = authErrorText(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isAnonLoading = false;
        });
      }
    }
  }

  void _navigateToHome() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => const MainShell(),
      ),
    );
  }

  String _label(String english, String hindi) =>
      Localizations.localeOf(context).languageCode == 'en' ? english : hindi;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      body: Stack(
        children: [
          // Background decorative circles (warm clay tones)
          Positioned(
            top: -100,
            right: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ThemeConfig.primaryLight.withValues(alpha: 0.12),
              ),
            ),
          ),
          Positioned(
            top: -40,
            right: -40,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ThemeConfig.primary.withValues(alpha: 0.06),
              ),
            ),
          ),
          Positioned(
            bottom: -60,
            left: -60,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ThemeConfig.accent.withValues(alpha: 0.08),
              ),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              padding:
                  const EdgeInsets.symmetric(horizontal: 28.0, vertical: 24.0),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const SizedBox(height: 32),

                    // App Logo
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color:
                                ThemeConfig.primary.withValues(alpha: 0.12),
                            blurRadius: 20.0,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Padding(
                          padding: const EdgeInsets.all(10.0),
                          child: Image.asset(
                            'assets/images/logo.png',
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) {
                              return const Icon(
                                Icons.palette_outlined,
                                size: 50,
                                color: ThemeConfig.primary,
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Main Heading
                    Text(
                      _label('Sign in', 'यहाँ लॉगिन करें'),
                      style: const TextStyle(
                        color: ThemeConfig.primary,
                        fontSize: 28.0,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Subtitle
                    Text(
                      _label('Welcome to the Maru Prajapat community', 'मारू प्रजापत समुदाय में आपका स्वागत है'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: ThemeConfig.textSecondary,
                        fontSize: 14.0,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 28),

                    if (_errorMessage != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12.0),
                        decoration: BoxDecoration(
                          color: ThemeConfig.error.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10.0),
                          border: Border.all(
                            color: ThemeConfig.error.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline,
                                color: ThemeConfig.error, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: ThemeConfig.error,
                                  fontSize: 13.0,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Email Field
                    CustomTextField(
                      enabled: !_isBusy,
                      controller: _emailController,
                      labelText: _label('Email', 'ईमेल'),
                      hintText: _label('Enter your email', 'ईमेल दर्ज करें'),
                      keyboardType: TextInputType.emailAddress,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return _label('Please enter your email', 'कृपया ईमेल दर्ज करें');
                        }
                        if (!isValidEmail(value)) {
                          return _label('Please enter a valid email address', 'कृपया सही ईमेल दर्ज करें');
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 4),

                    // Password Field
                    CustomTextField(
                      enabled: !_isBusy,
                      controller: _passwordController,
                      labelText: _label('Password', 'पासवर्ड'),
                      hintText: _label('Enter your password', 'पासवर्ड दर्ज करें'),
                      isPassword: true,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return _label('Please enter your password', 'कृपया पासवर्ड दर्ज करें');
                        }
                        if (value.length < 6) {
                          return _label('Password must be at least 6 characters long', 'पासवर्ड कम से कम 6 अक्षरों का होना चाहिए');
                        }
                        return null;
                      },
                    ),

                    // Forgot password link
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _isBusy ? null : _resetPassword,
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                        ),
                        child: Text(
                          _isResetting
                              ? _label('Sending…', 'भेज रहे हैं…')
                              : _label('Forgot password?', 'पासवर्ड भूल गए?'),
                          style: const TextStyle(
                            color: ThemeConfig.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.0,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Login Button
                    CustomButton(
                      text: _label('Sign in', 'लॉगिन करें'),
                      onPressed: _isBusy ? null : _handleLogin,
                      isLoading: _isLoading,
                      backgroundColor: ThemeConfig.primary,
                    ),

                    const SizedBox(height: 20),

                    // Create new account link
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: _isBusy ? null : () {
                        if (_isBusy) return;
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const SignupScreen(),
                          ),
                        );
                      },
                      child: Text.rich(
                        TextSpan(
                          text: _label('Need an account? ', 'नया खाता बनाना है? '),
                          style: const TextStyle(
                            color: ThemeConfig.textSecondary,
                            fontSize: 14.0,
                          ),
                          children: [
                            TextSpan(
                              text: _label('Sign up', 'रजिस्टर करें'),
                              style: const TextStyle(
                                color: ThemeConfig.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 14.0,
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),

                    const SizedBox(height: 28),

                    // Divider with "अथवा" (Or)
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 1,
                            color: ThemeConfig.divider,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: Text(
                            _label('or', 'अथवा'),
                            style: const TextStyle(
                              color: ThemeConfig.textSecondary,
                              fontSize: 13.0,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Container(
                            height: 1,
                            color: ThemeConfig.divider,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Google Sign In Button
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed:
                            _isBusy ? null : _handleGoogleSignIn,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14.0),
                          ),
                          side: BorderSide(
                              color: ThemeConfig.border.withValues(alpha: 0.6)),
                          backgroundColor: Colors.white,
                          elevation: 0,
                        ),
                        child: _isGoogleLoading
                            ? const SizedBox(
                                height: 24,
                                width: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    ThemeConfig.primary,
                                  ),
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  // Google "G" logo using proper colors
                                  SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CustomPaint(
                                      painter: _GoogleGLogoPainter(),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Flexible(
                                    child: Text(
                                      _label('Sign in with Google', 'गूगल से लॉगिन करें'),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: ThemeConfig.textPrimary,
                                        fontSize: 15.0,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Anonymous Browse Button
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed:
                            _isBusy ? null : _handleAnonymousSignIn,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14.0),
                          ),
                          backgroundColor: ThemeConfig.primaryLight
                              .withValues(alpha: 0.12),
                          foregroundColor: ThemeConfig.secondary,
                        ),
                        child: _isAnonLoading
                            ? const SizedBox(
                                height: 24,
                                width: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    ThemeConfig.secondary,
                                  ),
                                ),
                              )
                            : Text(
                                _label('Continue as guest', 'अतिथि के रूप में आगे बढ़ें'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Proper Google "G" logo painter with official brand colors
class _GoogleGLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double cx = w / 2;
    final double cy = h / 2;
    final double r = w * 0.45; // outer radius
    final double thickness = w * 0.2;

    final Paint arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.butt;

    final Rect arcRect =
        Rect.fromCircle(center: Offset(cx, cy), radius: r);

    // Red arc (top-left quadrant area, roughly from 150° to 225°)
    arcPaint.color = const Color(0xFFEA4335);
    canvas.drawArc(arcRect, -2.35, 1.15, false, arcPaint);

    // Yellow arc (bottom-left)
    arcPaint.color = const Color(0xFFFBBC05);
    canvas.drawArc(arcRect, -3.55, 1.2, false, arcPaint);

    // Green arc (bottom-right)
    arcPaint.color = const Color(0xFF34A853);
    canvas.drawArc(arcRect, -4.85, 1.3, false, arcPaint);

    // Blue arc (top-right, partial)
    arcPaint.color = const Color(0xFF4285F4);
    canvas.drawArc(arcRect, -0.55, 0.5, false, arcPaint);

    // Blue horizontal bar (the "G" bar)
    final Paint barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    final double barH = thickness;
    canvas.drawRect(
      Rect.fromLTWH(cx - 1, cy - barH / 2, w * 0.48, barH),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
