import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

/// Prefer server messages, then localized network or generic retry text.
String apiErrorMessage(BuildContext context, Object error) {
  return apiServerErrorText(error) ??
      apiErrorText(
        error,
        isEnglish: Localizations.localeOf(context).languageCode == 'en',
      );
}

/// Returns the first nonblank server error string, if present.
String? apiServerErrorText(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      for (final key in const ['detail', 'message']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) return value;
      }
    }
  }
  return null;
}

/// Context-free message (Hindi by default) for providers: distinct messages for
/// connection/timeout failures, server `detail`/`message` when present,
/// otherwise a generic retry text.
String apiErrorText(Object error, {bool isEnglish = false}) {
  return apiFailureReason(error, isEnglish) ??
      (isEnglish
          ? 'Something went wrong. Please try again.'
          : 'कुछ गलत हो गया। कृपया पुनः प्रयास करें।');
}

/// Network or server message, leaving action-specific fallback to the caller.
String? apiFailureText(BuildContext context, Object error) =>
    apiFailureReason(error, Localizations.localeOf(context).languageCode == 'en');

String? apiFailureReason(Object error, bool isEnglish) {
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionError:
        return isEnglish
            ? 'No internet connection. Please try again.'
            : 'इंटरनेट कनेक्शन नहीं है। कृपया पुनः प्रयास करें।';
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return isEnglish
            ? 'The request timed out.'
            : 'अनुरोध की समय सीमा समाप्त हो गई।';
      default:
        break;
    }
  }
  return apiServerErrorText(error);
}
