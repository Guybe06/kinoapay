import "package:flutter_test/flutter_test.dart";
import "package:kinoapay_app/features/kyc/application/bloc/kyc_bloc.dart";
import "package:kinoapay_app/features/kyc/application/bloc/kyc_event.dart";
import "package:kinoapay_app/features/kyc/application/bloc/kyc_state.dart";
import "package:kinoapay_app/features/kyc/domain/entities/kyc_document_type.dart";
import "package:kinoapay_app/features/kyc/infrastructure/kyc_repository.dart";

/// Stub minimaliste : succès immédiat, capture les paramètres soumis.
class _StubKycRepository implements KycRepository {
  String? lastDocumentType;
  String? lastDocumentImagePath;
  String? lastSelfieImagePath;
  int callCount = 0;

  @override
  Future<void> submitKyc({
    required String documentType,
    required String documentImagePath,
    required String selfieImagePath,
  }) async {
    callCount++;
    lastDocumentType = documentType;
    lastDocumentImagePath = documentImagePath;
    lastSelfieImagePath = selfieImagePath;
  }
}

void main() {
  group("KycBloc", () {
    test(
      "selfie retake après KycReadyToSubmit remplace l'image soumise",
      () async {
        final repo = _StubKycRepository();
        final bloc = KycBloc(repository: repo);
        final states = <KycState>[];
        final sub = bloc.stream.listen(states.add);

        bloc.add(const KycDocumentTypeSelected(KycDocumentType.cni));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const KycDocumentPhotoTaken("/tmp/doc.jpg"));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const KycSelfiePhotoTaken("/tmp/selfie_old.jpg"));
        await Future<void>.delayed(Duration.zero);

        expect(bloc.state, isA<KycReadyToSubmit>());
        expect(
          (bloc.state as KycReadyToSubmit).selfieImagePath,
          "/tmp/selfie_old.jpg",
        );

        // Re-capture du selfie : l'utilisateur tape "Reprendre" et prend une
        // nouvelle photo. La nouvelle image doit remplacer l'ancienne dans le
        // state, sinon la soumission part avec la mauvaise photo.
        bloc.add(const KycSelfiePhotoTaken("/tmp/selfie_new.jpg"));
        await Future<void>.delayed(Duration.zero);

        expect(bloc.state, isA<KycReadyToSubmit>());
        expect(
          (bloc.state as KycReadyToSubmit).selfieImagePath,
          "/tmp/selfie_new.jpg",
          reason:
              "le selfie repris doit écraser l'ancien dans KycReadyToSubmit",
        );

        bloc.add(const KycSubmitRequested());
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(repo.callCount, 1);
        expect(
          repo.lastSelfieImagePath,
          "/tmp/selfie_new.jpg",
          reason: "la soumission doit utiliser le selfie le plus récent",
        );
        expect(repo.lastDocumentImagePath, "/tmp/doc.jpg");

        await sub.cancel();
        await bloc.close();
      },
    );

    test(
      "first selfie après KycDocumentPhotoCaptured transitionne vers KycReadyToSubmit",
      () async {
        final repo = _StubKycRepository();
        final bloc = KycBloc(repository: repo);

        bloc.add(const KycDocumentTypeSelected(KycDocumentType.passport));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const KycDocumentPhotoTaken("/tmp/passport.jpg"));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const KycSelfiePhotoTaken("/tmp/selfie.jpg"));
        await Future<void>.delayed(Duration.zero);

        expect(bloc.state, isA<KycReadyToSubmit>());
        final ready = bloc.state as KycReadyToSubmit;
        expect(ready.documentImagePath, "/tmp/passport.jpg");
        expect(ready.selfieImagePath, "/tmp/selfie.jpg");
        expect(ready.documentType, KycDocumentType.passport);

        await bloc.close();
      },
    );
  });
}
