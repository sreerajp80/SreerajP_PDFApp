import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/app/config/providers.dart';
import 'package:pdfapp/core/constants/app_constants.dart';
import 'package:pdfapp/features/viewer/data/pdf_repository.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only [recents] is used by the provider.
class _FakeRepository implements PdfRepository {
  _FakeRepository(this.files);

  final List<RecentFile> files;

  @override
  Future<List<RecentFile>> recents() async => files;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _file = RecentFile(
  fingerprint: 'abc',
  uri: 'content://x',
  displayName: 'Book.pdf',
  sizeBytes: 10,
  lastOpenedAt: DateTime(2026),
  pageCount: 20,
  lastPage: 7,
);

Future<ProviderContainer> _container({required bool remember}) async {
  SharedPreferences.setMockInitialValues({
    AppConstants.prefRememberReadingPosition: remember,
  });
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      pdfRepositoryProvider.overrideWithValue(_FakeRepository([_file])),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('with Remember position on, the saved page and progress show', () async {
    final container = await _container(remember: true);
    final files = await container.read(recentFilesProvider.future);
    expect(files.single.lastPage, 7);
    expect(files.single.progressPercent, 35);
  });

  test('with Remember position off, no saved page or progress', () async {
    final container = await _container(remember: false);
    final files = await container.read(recentFilesProvider.future);
    expect(files.single.lastPage, isNull);
    expect(files.single.progress, isNull);
    // Everything else about the file stays.
    expect(files.single.displayName, 'Book.pdf');
    expect(files.single.pageCount, 20);
  });

  test('turning the setting on again brings the saved page back', () async {
    final container = await _container(remember: false);
    expect(
      (await container.read(recentFilesProvider.future)).single.lastPage,
      isNull,
    );
    await container.read(rememberReadingPositionProvider.notifier).set(true);
    expect(
      (await container.read(recentFilesProvider.future)).single.lastPage,
      7,
    );
  });

  test('withoutPosition keeps the file details', () {
    final bare = _file.withoutPosition();
    expect(bare.lastPage, isNull);
    expect(bare.fingerprint, _file.fingerprint);
    expect(bare.uri, _file.uri);
    expect(bare.sizeBytes, _file.sizeBytes);
    expect(bare.lastOpenedAt, _file.lastOpenedAt);
  });
}
