import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

/// Returns a user-facing message for [error]: the server `detail`/`message`
/// when the API sent one, otherwise a generic localized retry text.
String apiErrorMessage(BuildContext context, Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      for (final key in const ['detail', 'message']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) return value;
      }
    }
  }
  return Localizations.localeOf(context).languageCode == 'en'
      ? 'Something went wrong. Please try again.'
      : 'कुछ गलत हो गया। कृपया पुनः प्रयास करें।';
}

/// Context-free Hindi message for providers: no-internet text for
/// connection/timeout failures, server `detail`/`message` when present,
/// otherwise a generic retry text.
String apiErrorText(Object error) {
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'इंटरनेट कनेक्शन नहीं है। कृपया पुनः प्रयास करें।';
      default:
        break;
    }
    final data = error.response?.data;
    if (data is Map) {
      for (final key in const ['detail', 'message']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) return value;
      }
    }
  }
  return 'कुछ गलत हो गया। कृपया पुनः प्रयास करें।';
}
