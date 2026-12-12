import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/features/nearby_transfer/domain/synced_setting.dart';

void main() {
  test('the default page layout accepts every choice Settings offers', () {
    const setting = SyncedSetting.defaultPageLayout;
    expect(setting.accepts('auto'), isTrue);
    expect(setting.accepts('continuous'), isTrue);
    expect(setting.accepts('single_page'), isTrue);
    expect(setting.accepts('book'), isFalse);
  });
}
