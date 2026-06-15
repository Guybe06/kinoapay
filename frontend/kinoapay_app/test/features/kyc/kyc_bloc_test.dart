import "package:flutter_test/flutter_test.dart";
import "package:kinoapay_app/features/kyc/application/bloc/kyc_bloc.dart";
import "package:kinoapay_app/features/kyc/application/bloc/kyc_event.dart";
import "package:kinoapay_app/features/kyc/application/bloc/kyc_state.dart";
import "package:kinoapay_app/features/kyc/domain/entities/kyc_document_type.dart";
import "package:kinoapay_app/features/kyc/infrastructure/kyc_repository.dart";

class _CapturingKycRepository implements KycRepository {
  String? lastSelfiePath;
  String? lastDocumentPath;

  @override
  Future<void> submitKyc({
    required String documentType,
    required String documentImagePath,
    required String selfieImagePath,
  }) async {
    lastDocumentPath = documentImagePath;
    lastSelfiePath = selfieImagePath;
  }
}

/// Laisse la file d'événements du bloc se vider — chaque `add` planifie un
/// microtask, on en exécute plusieurs pour être sûr que tous les handlers
/// se sont terminés avant l'assertion.
Future<void> _flushBloc() async {
  for (int i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group("KycBloc — selfie retake", () {
    late KycBloc bloc;
    late _CapturingKycRepository repo;

    setUp(() {
      repo = _CapturingKycRepository();
      bloc = KycBloc(repository: repo);
    });

    tearDown(() => bloc.close());

    /// Régression : avant le fix, dispatcher KycSelfiePhotoTaken depuis
    /// KycReadyToSubmit était silencieusement ignoré → l'ancien selfie
    /// restait verrouillé dans l'état et était soumis au backend.
    test(
      "remplace le selfie quand l'utilisateur reprend une photo après "
      "avoir atteint KycReadyToSubmit",
      () async {
        bloc.add(const KycDocumentTypeSelected(KycDocumentType.cni));
        bloc.add(const KycDocumentPhotoTaken("/tmp/document.jpg"));
        bloc.add(const KycSelfiePhotoTaken("/tmp/selfie_blurry.jpg"));
        await _flushBloc();

        expect(bloc.state, isA<KycReadyToSubmit>());
        expect(
          (bloc.state as KycReadyToSubmit).selfieImagePath,
          "/tmp/selfie_blurry.jpg",
        );

        bloc.add(const KycSelfiePhotoTaken("/tmp/selfie_clear.jpg"));
        await _flushBloc();

        expect(bloc.state, isA<KycReadyToSubmit>());
        expect(
          (bloc.state as KycReadyToSubmit).selfieImagePath,
          "/tmp/selfie_clear.jpg",
          reason:
              "Le selfie repris doit écraser celui d'origine, sinon le "
              "backend reçoit une photo périmée.",
        );

        bloc.add(const KycSubmitRequested());
        await _flushBloc();

        expect(repo.lastSelfiePath, "/tmp/selfie_clear.jpg");
        expect(repo.lastDocumentPath, "/tmp/document.jpg");
      },
    );
  });
}
