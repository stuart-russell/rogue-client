import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Stable identity for one panel account. Favourites, progress and recents are
/// only meaningful inside one panel, so every local store is scoped by this
/// string.
String accountScope(String origin, String username) =>
    '${origin.trim().toLowerCase()}|${username.trim().toLowerCase()}';

/// Short, filename-safe digest of [scope].
String scopeHash(String scope) =>
    sha256.convert(utf8.encode(scope)).toString().substring(0, 16);
