import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/theme_config.dart';

class CustomTextField extends StatelessWidget {
  final TextEditingController controller;
  final String labelText;
  final String? hintText;
  final bool isPassword;
  final bool enabled;
  final TextInputType keyboardType;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final String? Function(String?)? validator;

  const CustomTextField({
    super.key,
    required this.controller,
    required this.labelText,
    this.hintText,
    this.isPassword = false,
    this.enabled = true,
    this.keyboardType = TextInputType.text,
    this.prefixIcon,
    this.suffixIcon,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final isEmail = keyboardType == TextInputType.emailAddress;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: TextFormField(
        enabled: enabled,
        controller: controller,
        obscureText: isPassword,
        keyboardType: keyboardType,
        minLines: 1,
        maxLines: isEmail && !isPassword ? 6 : 1,
        inputFormatters: isEmail
            ? [FilteringTextInputFormatter.singleLineFormatter]
            : null,
        autocorrect: !isEmail && !isPassword,
        enableSuggestions: !isPassword,
        smartQuotesType: isEmail ? SmartQuotesType.disabled : null,
        smartDashesType: isEmail ? SmartDashesType.disabled : null,
        validator: validator,
        style: const TextStyle(
          color: ThemeConfig.textPrimary,
          fontSize: 16.0,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          errorMaxLines: 12,
          labelText: labelText,
          hintText: hintText,
          hintMaxLines: 6,
          labelStyle: const TextStyle(
            color: ThemeConfig.textSecondary,
            fontSize: 14.0,
            fontWeight: FontWeight.w400,
          ),
          hintStyle: const TextStyle(
            color: ThemeConfig.textHint,
            fontSize: 14.0,
          ),
          prefixIcon: prefixIcon != null
              ? Icon(
                  prefixIcon,
                  color: ThemeConfig.textSecondary,
                  size: 20,
                )
              : null,
          suffixIcon: suffixIcon,
          filled: true,
          fillColor: const Color(0xFFFDF6F0), // Soft pinkish cream matching mockup
          contentPadding: const EdgeInsets.symmetric(
            vertical: 18.0,
            horizontal: 16.0,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10.0),
            borderSide: const BorderSide(
              color: Colors.transparent, // No border when unselected
              width: 1.0,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10.0),
            borderSide: const BorderSide(
              color: ThemeConfig.primary, // Orange border when selected
              width: 2.0,
            ),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10.0),
            borderSide: const BorderSide(
              color: ThemeConfig.error,
              width: 1.0,
            ),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10.0),
            borderSide: const BorderSide(
              color: ThemeConfig.error,
              width: 1.5,
            ),
          ),
        ),
      ),
    );
  }
}
