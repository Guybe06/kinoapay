import "package:flutter_test/flutter_test.dart";
import "package:kinoapay_app/features/kyc/application/bloc/kyc_bloc.dart";
import "package:kinoapay_app/features/kyc/application/bloc/kyc_event.dart";
import "package:kinoapay_app/features/kyc/application/bloc/kyc_state.dart";
import "package:kinoapay_app/features/kyc/domain/entities/kyc_document_type.dart";
import "package:kinoapay_app/features/kyc/infrastructure/kyc_repository.dart";

class _RecordingKycRepository implements KycRepository {
  String? lastDocumentType;
  String? lastDocumentImagePath;
  String? lastSelfieImagePath;
  int submitCalls = 0;

  @override
  Future<void> submitKyc({
    required String documentType,
    required String documentImagePath,
    required String selfieImagePath,
  }) async {
    submitCalls++;
    lastDocumentType = documentType;
    lastDocumentImagePath = documentImagePath;
    lastSelfieImagePath = selfieImagePath;
  }
}

void main() {
  group("KycBloc selfie retake", () {
    late _RecordingKycRepository repo;
    late KycBloc bloc;

    setUp(() {
      repo = _RecordingKycRepository();
      bloc = KycBloc(repository: repo);
    });

    tearDown(() async {
      await bloc.close();
    });

    test(
      "reprendre le selfie depuis KycReadyToSubmit met à jour le chemin "
      "et soumet le bon fichier",
      () async {
        bloc.add(const KycDocumentTypeSelected(KycDocumentType.idCard));
        bloc.add(const KycDocumentPhotoTaken("/tmp/doc.jpg"));
        bloc.add(const KycSelfiePhotoTaken("/tmp/selfie_a.jpg"));

        await Future<void>.delayed(Duration.zero);

        expect(bloc.state, isA<KycReadyToSubmit>());
        expect(
          (bloc.state as KycReadyToSubmit).selfieImagePath,
          "/tmp/selfie_a.jpg",
        );

        bloc.add(const KycSelfiePhotoTaken("/tmp/selfie_b.jpg"));
        await Future<void>.delayed(Duration.zero);

        final ready = bloc.state as KycReadyToSubmit;
        expect(ready.selfieImagePath, "/tmp/selfie_b.jpg");
        expect(ready.documentImagePath, "/tmp/doc.jpg");
        expect(ready.documentType, KycDocumentType.idCard);

        bloc.add(const KycSubmitRequested());
        await Future<void>.delayed(const Duration(milliseconds: 10));

        expect(repo.submitCalls, 1);
        expect(repo.lastSelfieImagePath, "/tmp/selfie_b.jpg");
        expect(repo.lastDocumentImagePath, "/tmp/doc.jpg");
      },
    );

    test(
      "le premier selfie est ignoré si l'état n'est pas KycDocumentPhotoCaptured",
      () async {
        bloc.add(const KycSelfiePhotoTaken("/tmp/selfie.jpg"));
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state, isA<KycInitial>());
      },
    );
  });
}
