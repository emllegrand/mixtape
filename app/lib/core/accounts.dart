/// Connected accounts (`full` flavor): when to offer to sign in for a failed
/// video. Pure Dart. The sign-in itself is on the Android side
/// (`android/app/src/full/kotlin/.../Accounts.kt`).
library;

import 'models.dart';

/// The sites one can sign in to, by the name stored in `Item.source`.
/// Keep in sync with the list in `Accounts.kt`.
const accountSites = {'instagram', 'tiktok', 'vimeo'};

/// The failures an account can clear: the site asks for an account (`login`),
/// the session has expired (`session`), or it refused without saying why
/// (`blocked`, what TikTok answers for a members-only video).
const _accountCodes = {'login', 'session', 'blocked'};

/// The site whose sign-in could unblock [item], or null.
String? accountSiteOf(Item item) =>
    item.isFailed && accountSites.contains(item.source) && _accountCodes.contains(item.errorCode)
        ? item.source
        : null;

/// Should the menu of [item] offer "Sign in"? Yes as long as the site's
/// account is not connected, or when its session has expired. Once
/// connected, "Retry the download" is enough.
bool offersSignIn(Item item, {required bool connected}) =>
    accountSiteOf(item) != null && (!connected || item.errorCode == 'session');
