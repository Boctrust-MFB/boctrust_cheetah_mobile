import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The wait used when the server rate-limits sign-up without a readable
/// `Retry-After`, and between two sign-up codes.
const kSignupFallbackDelay = Duration(seconds: 60);

final signupCooldownProvider =
    NotifierProvider<SignupCooldownNotifier, SignupCooldownState>(
      SignupCooldownNotifier.new,
    );

class SignupCooldownState extends Equatable {
  const SignupCooldownState({this.blockedUntil, this.resendAvailableAt});

  /// When the server said sign-up requests may resume.
  final DateTime? blockedUntil;

  /// When a new sign-up code may be requested after one was sent.
  final DateTime? resendAvailableAt;

  @override
  List<Object?> get props => [blockedUntil, resendAvailableAt];
}

/// Holds the server's sign-up rate-limit deadline and the resend cooldown.
///
/// Guards the sign-up flow only, and outlives it: leaving the screen or
/// switching between phone and email never clears a deadline the server set.
/// Nothing here sends a request when a deadline passes, and the server's
/// quotas are never counted locally.
class SignupCooldownNotifier extends Notifier<SignupCooldownState> {
  @override
  SignupCooldownState build() => const SignupCooldownState();

  DateTime? get blockedUntil => state.blockedUntil;
  DateTime? get resendAvailableAt => state.resendAvailableAt;

  /// Whether a sign-up request may be sent now.
  bool get canStart => !_isFuture(state.blockedUntil);

  /// Whether a new sign-up code may be requested now.
  bool get canResend => canStart && !_isFuture(state.resendAvailableAt);

  /// Records a rate limit; the later of two deadlines is kept.
  void recordRateLimit(Duration delay) {
    final until = DateTime.now().add(delay);
    final current = state.blockedUntil;
    if (current != null && current.isAfter(until)) return;
    state = SignupCooldownState(
      blockedUntil: until,
      resendAvailableAt: state.resendAvailableAt,
    );
  }

  /// Starts the wait before another code may be requested.
  void recordOtpSent() {
    state = SignupCooldownState(
      blockedUntil: state.blockedUntil,
      resendAvailableAt: DateTime.now().add(kSignupFallbackDelay),
    );
  }

  static bool _isFuture(DateTime? value) =>
      value != null && DateTime.now().isBefore(value);
}
