import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../ai/services/ai_assistant_service.dart';
import '../claims/claims_repository.dart';
import '../policies/policies_repository.dart';
import '../profile/profile_model.dart';
import '../profile/profile_repository.dart';
import '../scanner/services/scanner_image_service.dart';

// Enumerates the authentication lifecycle states.
enum AuthStatus { loading, unauthenticated, authenticated }

// Holds the current authentication status and optional user profile.
class AuthState {
  const AuthState({
    required this.status,
    this.session,
    this.profile,
  });

  final AuthStatus status;
  final Session? session;
  final UserProfile? profile;

  // Returns true when a staff account is signed into the mobile app.
  bool get isStaffBlocked => profile?.isStaff ?? false;
}

// Provides the reactive authentication controller for the application.
final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

// Manages supabase auth sessions, profile loading, and sign-out cleanup.
class AuthController extends Notifier<AuthState> {
  StreamSubscription<dynamic>? _authSubscription;

  @override
  AuthState build() {
    final client = Supabase.instance.client;
    final initialSession = client.auth.currentSession;

    _authSubscription?.cancel();
    _authSubscription = client.auth.onAuthStateChange.listen((data) {
      _handleSessionChange(data.session);
    });

    ref.onDispose(() {
      _authSubscription?.cancel();
    });

    if (initialSession == null) {
      return const AuthState(status: AuthStatus.unauthenticated);
    }

    Future.microtask(() => _handleSessionChange(initialSession));
    return AuthState(status: AuthStatus.loading, session: initialSession);
  }

  // Updates auth state and loads the user profile when a session is active.
  Future<void> _handleSessionChange(Session? session) async {
    if (session == null) {
      ref.invalidate(currentProfileProvider);
      ref.invalidate(activeVehiclesProvider);
      ref.invalidate(homePolicyAlertsProvider);
      ref.invalidate(homeClaimsSummaryProvider);
    ref.invalidate(aiQuotaProvider);
      ref.invalidate(aiQuotaProvider);
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }

    try {
      final profile = await ref
          .read(profileRepositoryProvider)
          .fetchOrCreateProfile(session.user);
      state = AuthState(
        status: AuthStatus.authenticated,
        session: session,
        profile: profile,
      );
    } catch (_) {
      state = AuthState(
        status: AuthStatus.authenticated,
        session: session,
        profile: null,
      );
    }
  }

  // Signs out the current user and clears cached user providers.
  Future<void> signOut() async {
    await ref.read(scannerImageServiceProvider).cleanupTempFiles();
    await Supabase.instance.client.auth.signOut();
    ref.invalidate(currentProfileProvider);
    ref.invalidate(activeVehiclesProvider);
    ref.invalidate(homePolicyAlertsProvider);
    ref.invalidate(homeClaimsSummaryProvider);
    ref.invalidate(aiQuotaProvider);
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  // Maps supabase auth exceptions to clear french error messages.
  static String mapAuthError(Object error) {
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        return 'E-mail ou mot de passe incorrect.';
      }
      if (msg.contains('email not confirmed')) {
        return 'Veuillez confirmer votre adresse e-mail avant de vous connecter.';
      }
      if (msg.contains('user already registered')) {
        return 'Un compte existe déjà avec cette adresse e-mail.';
      }
      if (msg.contains('rate limit')) {
        return 'Trop de tentatives. Veuillez patienter quelques instants.';
      }
      return error.message;
    }
    return 'Erreur réseau. Vérifiez votre connexion et réessayez.';
  }
}
