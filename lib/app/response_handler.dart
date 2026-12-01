import '../module/component/app_banner.dart';

/// Shared helpers for presenting API responses without owning navigation.
class ResponseHandler {
  const ResponseHandler._();

  static String messageOrFallback(
    String? message, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    final value = message?.trim();
    return value == null || value.isEmpty ? fallback : value;
  }

  static void showSuccess(String message) =>
      showAppBanner(message, tone: AppBannerTone.success);

  static void showError(String message) =>
      showAppBanner(message, tone: AppBannerTone.error);

  static void showInfo(String message) =>
      showAppBanner(message, tone: AppBannerTone.info);
}
