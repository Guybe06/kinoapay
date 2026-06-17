import "dart:convert";

import "package:kinoapay_app/core/errors/app_exception.dart";
import "package:kinoapay_app/core/storage/secure_storage_service.dart";
import "package:kinoapay_app/features/accounts/domain/auth_error_codes.dart";
import "package:kinoapay_app/features/accounts/domain/auth_strings.dart";
import "package:kinoapay_app/features/accounts/domain/entities/user_account.dart";
import "package:kinoapay_app/features/accounts/domain/repositories/auth_repository.dart";

/// Implémentation mock du dépôt d'authentification.
/// Simule un backend réel avec stockage en mémoire, mêmes contrats et mêmes erreurs typées.
class MockAuthRepository implements AuthRepository {
  static final Map<String, _MockCredentials> _store = {
    "test@kinoapay.com": _MockCredentials(
      password: "password123",
      account: const UserAccount(
        id: "seed_1",
        email: "test@kinoapay.com",
        fullName: "Jean Dupont",
        firstName: "Jean",
        lastName: "Dupont",
        kycVerified: true,
        publicHandle: "jean.dupont",
      ),
    ),
    "delphy@kinoapay.com": _MockCredentials(
      password: "password123",
      account: const UserAccount(
        id: "seed_2",
        email: "delphy@kinoapay.com",
        fullName: "Delphy Banzouzi",
        firstName: "Delphy",
        lastName: "Banzouzi",
        kycVerified: true,
        publicHandle: "delphy.banzouzi",
      ),
    ),
  };

  static const String _mockAccessPrefix = "mock_access_";
  static const String _mockRefreshPrefix = "mock_refresh_";

  static UserAccount? _session;

  final SecureStorageService _storage;

  MockAuthRepository({required SecureStorageService storage})
    : _storage = storage;

  Map<String, dynamic> _userToMap(UserAccount u) => {
    "id": u.id,
    "email": u.email,
    "fullName": u.fullName,
    "firstName": u.firstName,
    "lastName": u.lastName,
    "phone": u.phone,
    "countryCode": u.countryCode,
    "birthDate": u.birthDate,
    "kycVerified": u.kycVerified,
    "publicHandle": u.publicHandle,
  };

  UserAccount _userFromMap(Map<String, dynamic> d) => UserAccount(
    id: d["id"].toString(),
    email: d["email"] as String,
    fullName: d["fullName"] as String?,
    firstName: d["firstName"] as String?,
    lastName: d["lastName"] as String?,
    phone: d["phone"] as String?,
    countryCode: d["countryCode"] as String?,
    birthDate: d["birthDate"] as String?,
    kycVerified: (d["kycVerified"] as bool?) ?? false,
    publicHandle: d["publicHandle"] as String?,
  );

  /// Persiste toujours access + refresh tokens et le profil utilisateur.
  Future<void> _persistSession(UserAccount account) async {
    await _storage.saveTokens(
      accessToken: "$_mockAccessPrefix${account.id}",
      refreshToken:
          "$_mockRefreshPrefix${account.id}_${DateTime.now().millisecondsSinceEpoch}",
    );
    await _storage.saveUserData(jsonEncode(_userToMap(account)));
  }

  @override
  Future<UserAccount> signIn(String email, String password) async {
    await Future.delayed(const Duration(milliseconds: 1200));

    final entry = _store[email.trim().toLowerCase()];

    if (entry == null || entry.password != password) {
      throw AppException(
        message: AuthStrings.errorInvalidCredentials,
        code: AuthErrorCodes.invalidCredentials,
        statusCode: 401,
      );
    }

    _session = entry.account;
    await _persistSession(entry.account);
    return entry.account;
  }

  @override
  Future<UserAccount> signUp({
    required String email,
    required String password,
    required String firstName,
    required String lastName,
    required String phone,
    required String countryCode,
    required String birthDate,
  }) async {
    await Future.delayed(const Duration(milliseconds: 1200));

    final key = email.trim().toLowerCase();

    if (_store.containsKey(key)) {
      throw AppException(
        message: AuthStrings.errorEmailAlreadyExists,
        code: AuthErrorCodes.emailAlreadyExists,
        statusCode: 409,
      );
    }

    final account = UserAccount(
      id: "mock_${DateTime.now().millisecondsSinceEpoch}",
      email: key,
      fullName: "$firstName $lastName",
      firstName: firstName,
      lastName: lastName,
      phone: phone,
      countryCode: countryCode,
      birthDate: birthDate,
      publicHandle: "${firstName.toLowerCase()}.${lastName.toLowerCase()}",
    );

    _store[key] = _MockCredentials(password: password, account: account);
    return account;
  }

  static const String _mockOtpCode = "123456";

  @override
  Future<void> sendOtp(String phone, String countryCode) async {
    await Future.delayed(const Duration(milliseconds: 1200));
  }

  @override
  Future<void> verifyOtp(String phone, String countryCode, String code) async {
    await Future.delayed(const Duration(milliseconds: 900));
    if (code != _mockOtpCode) {
      throw AppException(
        message: AuthStrings.otpInvalid,
        code: AuthErrorCodes.otpInvalid,
        statusCode: 422,
      );
    }
  }

  @override
  Future<void> signOut() async {
    await Future.delayed(const Duration(milliseconds: 300));
    _session = null;
    await _storage.clearSession();
  }

  @override
  Future<UserAccount?> getCurrentUser() async {
    final token = await _storage.getToken();
    final raw = await _storage.getUserData();
    if (token == null || token.isEmpty || raw == null) return _session;
    try {
      return _userFromMap(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return _session;
    }
  }

  /// Préfixe des tokens de réinitialisation. Le suffixe encode la clé du
  /// `_store` du compte qui a démarré le flow, afin que [resetPassword]
  /// mette à jour le bon compte. Avant ce préfixage, le reset s'appliquait
  /// systématiquement au premier compte du store, ce qui écrasait
  /// silencieusement le mot de passe d'un autre utilisateur (lockout +
  /// perte d'accès du compte seedé en première position).
  static const String _mockResetTokenPrefix = "mock_reset_token_";

  @override
  Future<void> requestPasswordReset(
    String contact, {
    required bool isEmail,
  }) async {
    await Future.delayed(const Duration(milliseconds: 1200));
    if (_resolveAccountKey(contact, isEmail: isEmail) == null) {
      throw AppException(
        message: AuthStrings.noAccountLinked,
        code: AuthErrorCodes.invalidCredentials,
        statusCode: 404,
      );
    }
  }

  @override
  Future<String> verifyResetOtp(String contact, String code) async {
    await Future.delayed(const Duration(milliseconds: 900));
    if (code != _mockOtpCode) {
      throw AppException(
        message: AuthStrings.otpInvalid,
        code: AuthErrorCodes.otpInvalid,
        statusCode: 422,
      );
    }
    final key = _resolveAccountKey(contact, isEmail: contact.contains("@"));
    if (key == null) {
      throw AppException(
        message: AuthStrings.noAccountLinked,
        code: AuthErrorCodes.invalidCredentials,
        statusCode: 404,
      );
    }
    return "$_mockResetTokenPrefix$key";
  }

  @override
  Future<void> resetPassword(String resetToken, String newPassword) async {
    await Future.delayed(const Duration(milliseconds: 1200));
    if (!resetToken.startsWith(_mockResetTokenPrefix)) {
      throw AppException.unauthorized();
    }
    final key = resetToken.substring(_mockResetTokenPrefix.length);
    final old = _store[key];
    if (old == null) {
      throw AppException.unauthorized();
    }
    _store[key] = _MockCredentials(
      password: newPassword,
      account: old.account,
    );
  }

  /// Retourne la clé `_store` correspondant au contact (email ou téléphone),
  /// ou `null` si aucun compte n'est lié.
  String? _resolveAccountKey(String contact, {required bool isEmail}) {
    if (isEmail) {
      final key = contact.trim().toLowerCase();
      return _store.containsKey(key) ? key : null;
    }
    final normalized = contact.replaceAll(RegExp(r"\s"), "");
    for (final entry in _store.entries) {
      final acc = entry.value.account;
      final phone = acc.phone;
      if (phone == null || phone.isEmpty) continue;
      final acctPhone =
          "${acc.countryCode ?? ''}$phone".replaceAll(RegExp(r"\s"), "");
      if (acctPhone == normalized) return entry.key;
    }
    return null;
  }
}

class _MockCredentials {
  final String password;
  final UserAccount account;
  const _MockCredentials({required this.password, required this.account});
}
