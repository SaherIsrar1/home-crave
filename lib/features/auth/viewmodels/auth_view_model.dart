import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/google_config.dart';
import '../../../core/config/supabase_client.dart';
import '../../../core/services/push_service.dart';
import '../../../core/utils/error_text.dart';
import '../../common/models/models.dart';

enum UserRole { customer, seller, admin, rider }

/// Result of a sign-in / registration attempt, so screens can show the right message.
class AuthResult {
  final bool ok;
  final bool needsEmailConfirmation;
  final String? message;
  const AuthResult({required this.ok, this.needsEmailConfirmation = false, this.message});
}

/// Knows who is signed in (Supabase Auth), their role (read from `profiles`; the app can
/// never change it) and, for sellers, whether the admin has approved the business.
class AuthViewModel extends ChangeNotifier {
  AuthViewModel() {
    _sub = supabase.auth.onAuthStateChange.listen((data) {
      // The password-reset link in the email opens the app and lands here.
      if (data.event == AuthChangeEvent.passwordRecovery) {
        recovering = true;
        notifyListeners();
      }
      _onSession(data.session);
    });
    _onSession(supabase.auth.currentSession);
    // Keep the splash on screen long enough to be seen, even when the login is restored at once.
    _splashTimer = Timer(const Duration(milliseconds: 2000), () {
      _splashHeld = false;
      notifyListeners();
    });
  }

  Timer? _splashTimer;
  bool _splashHeld = true;

  StreamSubscription<AuthState>? _sub;
  Map<String, dynamic>? _profile;
  SellerProfile? _seller;
  RealtimeChannel? _sellerChannel;
  bool _restoring = true;
  bool _isLoading = false;
  String? notice; // shown on the login screen (e.g. "account suspended")
  bool recovering = false; // true while the person is choosing a new password

  bool get isRestoring => _restoring || _splashHeld;
  bool get isLoading => _isLoading;
  bool get isLoggedIn => _profile != null;
  String? get userId => _profile?['id'] as String?;
  SellerProfile? get seller => _seller;

  UserRole get role => switch (_profile?['role']) {
        'admin' => UserRole.admin,
        'seller' => UserRole.seller,
        'rider' => UserRole.rider,
        _ => UserRole.customer,
      };
  bool get isAdmin => role == UserRole.admin;
  bool get isSeller => role == UserRole.seller;
  bool get isCustomer => role == UserRole.customer;
  bool get isRider => role == UserRole.rider;

  /// A seller can only use the selling screens once the admin has approved them.
  bool get sellerApproved => _seller?.status == ApprovalStatus.approved;

  String get homeRoute {
    if (isAdmin) return '/admin/dashboard';
    if (isRider) return '/rider';
    if (isSeller) return _seller == null ? '/seller/apply' : (sellerApproved ? '/seller/dashboard' : '/seller/status');
    return '/home';
  }

  String get name => (_profile?['full_name'] as String?) ?? '';
  String get phone => (_profile?['phone'] as String?) ?? '';
  String get email => (_profile?['email'] as String?) ?? '';

  String get initials {
    final parts = name.trim().split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'H';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  Future<void> _onSession(Session? session) async {
    if (session == null) {
      _sellerChannel?.unsubscribe();
      _sellerChannel = null;
      _profile = null;
      _seller = null;
      _restoring = false;
      notifyListeners();
      return;
    }
    if (_profile != null && _profile!['id'] == session.user.id) return; // just a token refresh
    try {
      final p = await supabase.from('profiles').select().eq('id', session.user.id).single();
      if (p['account_status'] == 'suspended') {
        notice = 'Your account is suspended. Please contact HomeCrave support.';
        _profile = null;
        _seller = null;
        _restoring = false;
        notifyListeners();
        await supabase.auth.signOut();
        return;
      }
      _profile = p;
      _seller = null;
      if (p['role'] == 'seller') await _loadSeller();
    } catch (_) {
      _profile = null;
    }
    _restoring = false;
    notifyListeners();
  }

  Future<void> _loadSeller() async {
    final row = await supabase.from('seller_profiles').select().eq('user_id', userId!).maybeSingle();
    _seller = row == null ? null : SellerProfile.fromMap(row);
    // Approval happens on the admin's phone: follow it live.
    _sellerChannel ??= supabase
        .channel('my-seller-$userId')
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'seller_profiles', callback: (_) => refreshSeller())
        .subscribe();
  }

  /// Re-reads the seller's business record (e.g. after approval or editing).
  Future<void> refreshSeller() async {
    if (!isSeller) return;
    try {
      await _loadSeller();
    } catch (_) {}
    notifyListeners();
  }

  Future<AuthResult> signIn(String email, String password) async {
    _isLoading = true;
    notice = null;
    notifyListeners();
    try {
      await supabase.auth.signInWithPassword(email: email.trim(), password: password);
      await _onSession(supabase.auth.currentSession);
      if (!isLoggedIn) return AuthResult(ok: false, message: notice ?? 'Could not load your account.');
      return const AuthResult(ok: true);
    } catch (e) {
      return AuthResult(ok: false, message: friendlyError(e));
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sign in (or sign up) with a Google account. New people become customers.
  Future<AuthResult> signInWithGoogle() async {
    _isLoading = true;
    notifyListeners();
    try {
      final google = GoogleSignIn.instance;
      await google.initialize(serverClientId: kGoogleWebClientId);
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) return const AuthResult(ok: false, message: 'Google did not return a sign-in token. Please try again.');
      await supabase.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: idToken);
      await _onSession(supabase.auth.currentSession);
      return const AuthResult(ok: true);
    } on GoogleSignInException catch (e) {
      return AuthResult(ok: false, message: e.code == GoogleSignInExceptionCode.canceled ? 'Google sign-in was cancelled.' : 'Google sign-in failed. Please try again.');
    } catch (e) {
      return AuthResult(ok: false, message: friendlyError(e));
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Public registration creates a customer, or a seller account when [asSeller] is true
  /// (a database trigger decides; nobody can register as admin).
  Future<AuthResult> register(String name, String phone, String email, String password, {bool asSeller = false, bool asRider = false, String referral = ''}) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await supabase.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': name.trim(), 'phone': phone.trim(), if (asSeller) 'intended_role': 'seller', if (asRider) 'intended_role': 'rider', if (!asSeller && !asRider && referral.trim().isNotEmpty) 'referral_code': referral.trim()},
      );
      if (res.session == null) return const AuthResult(ok: true, needsEmailConfirmation: true);
      await _onSession(res.session);
      return const AuthResult(ok: true);
    } catch (e) {
      return AuthResult(ok: false, message: friendlyError(e));
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> sendPasswordReset(String email) async {
    try {
      await supabase.auth.resetPasswordForEmail(email.trim(), redirectTo: 'homecrave://reset-password');
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// Saves the new password chosen after opening the reset link. Returns an error or null.
  Future<String?> updatePassword(String newPassword) async {
    try {
      await supabase.auth.updateUser(UserAttributes(password: newPassword));
      recovering = false;
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// Leaves the reset screen without changing the password.
  void cancelRecovery() {
    recovering = false;
    notifyListeners();
  }

  Future<String?> updateProfile(String name, String phone) async {
    try {
      await supabase.from('profiles').update({'full_name': name.trim(), 'phone': phone.trim()}).eq('id', userId!);
      _profile = {...?_profile, 'full_name': name.trim(), 'phone': phone.trim()};
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// Seller step 2: send the business details to the admin. Returns an error or null.
  Future<String?> submitSellerApplication({
    required String businessName,
    required String description,
    required String address,
    required String neighbourhood,
    required List<String> categories,
    String? profilePath,
  }) async {
    try {
      await supabase.rpc('submit_seller_application', params: {
        'p_business_name': businessName,
        'p_description': description,
        'p_address': address,
        'p_neighbourhood': neighbourhood,
        'p_categories': categories,
        'p_profile_path': profilePath,
      });
      await _loadSeller();
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<void> signOut() async {
    await PushService.unregister();
    await supabase.auth.signOut();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _splashTimer?.cancel();
    super.dispose();
  }
}
