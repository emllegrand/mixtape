import 'package:mixtape/core/accounts.dart';
import 'package:mixtape/core/models.dart';
import 'package:test/test.dart';

Item item(String source, {String status = ItemStatus.failed, String? code}) => Item(
      id: 'i',
      collectionId: 'c',
      source: source,
      sourceUrl: 'https://example.com/v',
      status: status,
      errorCode: code,
    );

void main() {
  group('offering to sign in', () {
    test('an Instagram video for signed-in accounts, while not signed in', () {
      final failed = item('instagram', code: 'login');
      expect(accountSiteOf(failed), 'instagram');
      expect(offersSignIn(failed, connected: false), isTrue);
      // Already signed in: "Retry" is enough.
      expect(offersSignIn(failed, connected: true), isFalse);
    });

    test('an expired session, even when signed in', () {
      expect(offersSignIn(item('tiktok', code: 'session'), connected: true), isTrue);
    });

    test('TikTok refuses without saying why: an account may help', () {
      expect(offersSignIn(item('tiktok', code: 'blocked'), connected: false), isTrue);
    });

    test('Vimeo, which refuses every video without an account', () {
      expect(accountSiteOf(item('vimeo', code: 'login')), 'vimeo');
      expect(offersSignIn(item('vimeo', code: 'login'), connected: false), isTrue);
    });

    test('not for another site, another failure, or a video that hasn\'t failed', () {
      expect(accountSiteOf(item('youtube', code: 'login')), isNull);
      expect(accountSiteOf(item('instagram', code: 'network')), isNull);
      expect(accountSiteOf(item('instagram', code: 'unavailable')), isNull);
      expect(accountSiteOf(item('instagram', status: ItemStatus.ready, code: 'login')), isNull);
      expect(offersSignIn(item('youtube', code: 'login'), connected: false), isFalse);
    });

    test('the expired session has its label', () {
      expect(errorLabel('session'), contains('Comptes connectés'));
    });
  });
}
