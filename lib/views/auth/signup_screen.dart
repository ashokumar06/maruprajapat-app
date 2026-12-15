import 'auth_error_text.dart';
import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../config/theme_config.dart';
import '../forms/form_validation.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_text_field.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // Handle Signup Action
  Future<void> _handleSignup() async {
    if (!validateAndRevealError(_formKey.currentState!)) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthService().signUpWithEmailPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      // Registration successful -> Show verification notice
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_label('Account created! Please verify your email.', 'पंजीकरण सफल! कृपया अपना ईमेल सत्यापित करें।')),
          backgroundColor: ThemeConfig.success,
        ),
      );

      // Redirect back to login
      Navigator.of(context).pop();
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

  String _label(String english, String hindi) =>
      Localizations.localeOf(context).languageCode == 'en' ? english : hindi;

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestExit();
      },
      child: _buildScreen(context),
    );
  }

  Future<void> _requestExit() async {
    if (_isLoading || ModalRoute.of(context)?.isCurrent != true) return;
    if (_nameController.text.trim().isNotEmpty ||
        _emailController.text.trim().isNotEmpty ||
        _passwordController.text.isNotEmpty ||
        _confirmPasswordController.text.isNotEmpty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_label('Discard signup details?', 'पंजीकरण की जानकारी छोड़ें?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_label('Keep editing', 'संपादन जारी रखें')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_label('Discard', 'छोड़ें')),
            ),
          ],
        ),
      );
      if (!mounted ||
          discard != true ||
          _isLoading ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
    }
    Navigator.of(context).pop();
  }

  Widget _buildScreen(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: ThemeConfig.textPrimary, size: 20),
          onPressed: _isLoading ? null : _requestExit,
        ),
      ),
      body: Stack(
        children: [
          // Background decorative faint circles (Matching Mockup)
          Positioned(
            top: -120,
            left: -120,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ThemeConfig.primaryLight.withValues(alpha: 0.1),
              ),
            ),
          ),
          
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 32.0, vertical: 16.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Header title
                      Text(
                        _label('Create an account', 'खाता बनाएं'),
                        style: const TextStyle(
                          color: ThemeConfig.primary,
                          fontSize: 32.0,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      
                      // Subtitle
                      Text(
                        _label('Sign up to join the community', 'समुदाय का हिस्सा बनने के लिए रजिस्टर करें'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: ThemeConfig.textPrimary,
                          fontSize: 16.0,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 36),

                      if (_errorMessage != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12.0),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(10.0),
                          ),
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: ThemeConfig.error,
                              fontSize: 14.0,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Input fields (No prefix icons, styled like the mockup)
                      CustomTextField(
                        controller: _nameController,
                        labelText: _label('Full name', 'पूरा नाम'),
                        hintText: _label('Enter your full name', 'अपना पूरा नाम दर्ज करें'),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return _label('Please enter your full name', 'कृपया अपना पूरा नाम दर्ज करें');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),

                      CustomTextField(
                        controller: _emailController,
                        labelText: _label('Email', 'ईमेल'),
                        hintText: _label('Enter your email address', 'ईमेल पता दर्ज करें'),
                        keyboardType: TextInputType.emailAddress,
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return _label('Please enter your email', 'कृपया ईमेल दर्ज करें');
                          }
                          if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$')
                              .hasMatch(value)) {
                            return _label('Please enter a valid email address', 'कृपया सही ईमेल दर्ज करें');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),

                      CustomTextField(
                        controller: _passwordController,
                        labelText: _label('Password', 'पासवर्ड'),
                        hintText: _label('At least 6 characters', 'कम से कम 6 अक्षर का पासवर्ड'),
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
                      const SizedBox(height: 8),

                      CustomTextField(
                        controller: _confirmPasswordController,
                        labelText: _label('Confirm password', 'पासवर्ड की पुष्टि करें'),
                        hintText: _label('Re-enter your password', 'पासवर्ड दोबारा दर्ज करें'),
                        isPassword: true,
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return _label('Please re-enter your password', 'कृपया पासवर्ड दोबारा दर्ज करें');
                          }
                          if (value != _passwordController.text) {
                            return _label('Passwords do not match', 'पासवर्ड मेल नहीं खाते हैं');
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 32),

                      // Solid Primary Sign Up Button
                      CustomButton(
                        text: _label('Sign up', 'रजिस्टर करें'),
                        onPressed: _handleSignup,
                        isLoading: _isLoading,
                        backgroundColor: ThemeConfig.primary,
                      ),

                      const SizedBox(height: 24),

                      // Already have an account link
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _label('Already have an account? ', 'पहले से खाता है? '),
                            style: const TextStyle(
                              color: ThemeConfig.textSecondary,
                              fontSize: 14.0,
                            ),
                          ),
                          GestureDetector(
                            onTap: _isLoading ? null : _requestExit,
                            child: Text(
                              _label('Sign in', 'लॉगिन करें'),
                              style: const TextStyle(
                                color: ThemeConfig.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 14.0,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
