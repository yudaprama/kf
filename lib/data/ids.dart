import 'dart:math';

/// Client-side primary-key minting for pREST rows.
///
/// Mirrors `web/src/lib/ids.ts` (and LobeHub's idGenerator): `<prefix>_<12 chars>`
/// over the 62-char alphanumeric alphabet. pREST inserts raw SQL and does NOT run
/// Drizzle's `$defaultFn`, so the client must supply the id itself.
const _alphabet =
    '1234567890abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';

const _prefix = <String, String>{
  'sessions': 'ssn',
  'messages': 'msg',
  'topics': 'tpc',
  'agents': 'agt',
  'projects': 'fld',
};

final _rng = Random.secure();

/// Returns a fresh id like `ssn_a1B2c3D4e5F6` for the given table [kind].
String newId(String kind) {
  final prefix = _prefix[kind];
  if (prefix == null) throw ArgumentError('unknown id kind: $kind');
  final buf = StringBuffer(prefix)..write('_');
  for (var i = 0; i < 12; i++) {
    buf.write(_alphabet[_rng.nextInt(_alphabet.length)]);
  }
  return buf.toString();
}
