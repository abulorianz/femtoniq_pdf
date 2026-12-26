import 'dart:convert' show utf8;
import 'dart:typed_data';

import '../crypto/ciphers.dart';
import '../crypto/hashes.dart';
import '../objects/pdf_object.dart';
import 'pdf_read_result.dart';

/// Unlocks the strings and streams of a locked file (ISO 32000-1, section 7.6,
/// and ISO 32000-2 for AES-256).
///
/// A file has two passwords. Many have an empty one for reading, and open
/// without asking.
final class Unlocking {
  /// [encrypt] has no references in it. Throws a [ReadStopped] when neither the
  /// [password] nor an empty one opens the file.
  factory Unlocking(PdfDictionary encrypt, Uint8List id, String? password) {
    final lock = _Lock(encrypt, id);
    for (final tried in <String>[?password, '']) {
      final key = lock.keyFor(tried);
      if (key == null) continue;
      return Unlocking._(
        key,
        strings: lock.methodOf('StrF'),
        streams: lock.methodOf('StmF'),
        locksDetails: lock.locksDetails,
      );
    }
    throw password == null
        ? const ReadStopped(PdfReadError.passwordNeeded, 'locked')
        : const ReadStopped(PdfReadError.wrongPassword, 'locked');
  }

  Unlocking._(
    this._key, {
    required _Method strings,
    required _Method streams,
    required bool locksDetails,
  }) : _strings = strings,
       _streams = streams,
       _locksDetails = locksDetails;

  final Uint8List _key;
  final _Method _strings;
  final _Method _streams;
  final bool _locksDetails;

  /// [object] with its strings unlocked. Its [number] and [generation] are part
  /// of the key.
  PdfObject object(PdfObject object, int number, int generation) {
    PdfObject open(PdfObject object) => switch (object) {
      PdfString(:final bytes) => PdfString(
        _open(bytes, _strings, number, generation),
      ),
      PdfArray(:final items) => PdfArray(<PdfObject>[
        for (final item in items) open(item),
      ]),
      PdfDictionary(:final entries) => PdfDictionary(<String, PdfObject>{
        for (final MapEntry(:key, :value) in entries.entries) key: open(value),
      }),
      PdfStream(:final dictionary, :final data) => PdfStream(
        open(dictionary) as PdfDictionary,
        _isLocked(dictionary)
            ? _open(data, _streams, number, generation)
            : data,
      ),
      _ => object,
    };
    return open(object);
  }

  bool _isLocked(PdfDictionary stream) {
    final filter = stream['Filter'];
    final first = filter is PdfArray ? filter.items.firstOrNull : filter;
    // A stream that names its own lock names none, in all files that are known.
    if (first case PdfName(value: 'Crypt')) return false;
    return switch (stream['Type']) {
      PdfName(value: 'XRef') => false,
      PdfName(value: 'Metadata') => _locksDetails,
      _ => true,
    };
  }

  Uint8List _open(Uint8List data, _Method method, int number, int generation) {
    if (method == _Method.none) return data;
    final key = method == _Method.aes256
        ? _key
        : _keyOf(number, generation, isAes: method == _Method.aes128);
    if (method == _Method.rc4) return rc4(key, data);
    if (data.length < 32) return Uint8List(0);
    final start = Uint8List.sublistView(data, 0, 16);
    final opened = Aes(key).open(Uint8List.sublistView(data, 16), start);
    // The last byte says how many bytes only fill the last block.
    final fill = opened.last;
    return fill < 1 || fill > 16
        ? opened
        : Uint8List.sublistView(opened, 0, opened.length - fill);
  }

  Uint8List _keyOf(int number, int generation, {required bool isAes}) {
    final hash = md5Of(<int>[
      ..._key,
      number & 0xFF,
      number >> 8 & 0xFF,
      number >> 16 & 0xFF,
      generation & 0xFF,
      generation >> 8 & 0xFF,
      if (isAes) ...'sAlT'.codeUnits,
    ]);
    final length = _key.length + 5;
    return length < 16 ? Uint8List.sublistView(hash, 0, length) : hash;
  }
}

enum _Method { none, rc4, aes128, aes256 }

/// What a locked file says of its lock.
final class _Lock {
  _Lock(this._encrypt, this._id) {
    if (_encrypt['Filter'] case PdfName(value: 'Standard')) {
      if (_revision < 2 || _revision > 6 || _version < 1 || _version > 5) {
        throw const ReadStopped.unsupported('a lock of another version');
      }
      return;
    }
    throw const ReadStopped.unsupported('a lock that is no password');
  }

  /// What fills up a short password.
  static const List<int> _fill = <int>[
    0x28, 0xBF, 0x4E, 0x5E, 0x4E, 0x75, 0x8A, 0x41, 0x64, 0x00, 0x4E, 0x56, //
    0xFF, 0xFA, 0x01, 0x08, 0x2E, 0x2E, 0x00, 0xB6, 0xD0, 0x68, 0x3E, 0x80,
    0x2F, 0x0C, 0xA9, 0xFE, 0x64, 0x53, 0x69, 0x7A,
  ];

  final PdfDictionary _encrypt;
  final Uint8List _id;

  late final int _version = _whole('V', 0);
  late final int _revision = _whole('R', 0);
  late final bool locksDetails = switch (_encrypt['EncryptMetadata']) {
    PdfBool(:final value) => value,
    _ => true,
  };

  int _whole(String key, int otherwise) => switch (_encrypt[key]) {
    null => otherwise,
    PdfNumber(:final int value) => value,
    _ => throw const ReadStopped.damaged('the lock'),
  };

  Uint8List _bytes(String key, int length) {
    if (_encrypt[key] case PdfString(
      :final bytes,
    ) when bytes.length >= length) {
      return Uint8List.sublistView(bytes, 0, length);
    }
    throw const ReadStopped.damaged('the lock');
  }

  /// In bytes.
  int get _keyLength {
    if (_version == 1) return 5;
    if (_version == 4) return 16;
    final bits = _whole('Length', 40);
    if (bits < 40 || bits > 128 || bits % 8 != 0) {
      throw const ReadStopped.damaged('the length of the key');
    }
    return bits ~/ 8;
  }

  /// How strings (`StrF`) or streams (`StmF`) are locked.
  _Method methodOf(String key) {
    if (_version < 4) return _Method.rc4;
    final name = _encrypt[key];
    if (name is! PdfName || name.value == 'Identity') return _Method.none;
    final filters = _encrypt['CF'];
    final filter = filters is PdfDictionary ? filters[name.value] : null;
    final method = filter is PdfDictionary ? filter['CFM'] : null;
    return switch (method) {
      PdfName(value: 'V2') => _Method.rc4,
      PdfName(value: 'AESV2') => _Method.aes128,
      PdfName(value: 'AESV3') => _Method.aes256,
      PdfName(value: 'None') => _Method.none,
      _ => throw const ReadStopped.unsupported('the method of the lock'),
    };
  }

  /// The key of the file, or `null` when [password] is neither of the two.
  Uint8List? keyFor(String password) {
    if (_revision >= 5) return _newKeyFor(password);
    final bytes = Uint8List.fromList(
      password.codeUnits.every((unit) => unit < 256)
          ? password.codeUnits
          : utf8.encode(password),
    );
    return _oldKeyFor(bytes) ?? _oldKeyFor(_userPasswordFor(bytes));
  }

  static List<int> _filled(List<int> password) =>
      <int>[...password.take(32), ..._fill].sublist(0, 32);

  Uint8List? _oldKeyFor(List<int> password) {
    final permissions = _whole('P', 0);
    var hash = md5Of(<int>[
      ..._filled(password),
      ..._bytes('O', 32),
      permissions & 0xFF,
      permissions >> 8 & 0xFF,
      permissions >> 16 & 0xFF,
      permissions >> 24 & 0xFF,
      ..._id,
      if (_revision >= 4 && !locksDetails) ...<int>[255, 255, 255, 255],
    ]);
    final length = _keyLength;
    if (_revision >= 3) {
      for (var i = 0; i < 50; i++) {
        hash = md5Of(Uint8List.sublistView(hash, 0, length));
      }
    }
    final key = Uint8List.sublistView(hash, 0, length);

    var check = Uint8List.fromList(_fill);
    var wanted = 32;
    if (_revision == 2) {
      check = rc4(key, check);
    } else {
      check = md5Of(<int>[..._fill, ..._id]);
      wanted = 16;
      for (var i = 0; i < 20; i++) {
        check = rc4(<int>[for (final byte in key) byte ^ i], check);
      }
    }
    return _isSame(check, _bytes('U', wanted)) ? key : null;
  }

  /// The owner's password gives that of the user.
  Uint8List _userPasswordFor(List<int> owner) {
    var hash = md5Of(_filled(owner));
    final length = _keyLength;
    if (_revision >= 3) {
      for (var i = 0; i < 50; i++) {
        hash = md5Of(hash);
      }
    }
    final key = Uint8List.sublistView(hash, 0, length);
    var password = _bytes('O', 32);
    for (var i = _revision == 2 ? 0 : 19; i >= 0; i--) {
      password = rc4(<int>[for (final byte in key) byte ^ i], password);
    }
    return password;
  }

  Uint8List? _newKeyFor(String password) {
    final bytes = utf8.encode(password).take(127).toList();
    final user = _bytes('U', 48);
    final owner = _bytes('O', 48);
    for (final (check, more, locked) in <(Uint8List, List<int>, String)>[
      (user, const <int>[], 'UE'),
      (owner, user, 'OE'),
    ]) {
      // 32 bytes to compare, then 8 that go into the first hash, then 8 that
      // go into the key.
      final hash = _newHash(bytes, check.sublist(32, 40), more);
      if (!_isSame(hash, check.sublist(0, 32))) continue;
      final key = _newHash(bytes, check.sublist(40, 48), more);
      return Aes(key).open(_bytes(locked, 32), Uint8List(16));
    }
    return null;
  }

  Uint8List _newHash(List<int> password, List<int> salt, List<int> more) {
    var key = sha256Of(<int>[...password, ...salt, ...more]);
    if (_revision == 5) return key;
    for (var round = 0, last = 0; round < 64 || last > round - 32; round++) {
      final once = <int>[...password, ...key, ...more];
      final data = Uint8List(once.length * 64);
      for (var i = 0; i < 64; i++) {
        data.setAll(i * once.length, once);
      }
      final locked = Aes(key.sublist(0, 16)).lock(data, key.sublist(16, 32));
      // The first 16 bytes as one number, by 3. 256 leaves 1.
      final kind = locked.take(16).fold(0, (sum, byte) => sum + byte) % 3;
      key = switch (kind) {
        0 => sha256Of(locked),
        1 => sha384Of(locked),
        _ => sha512Of(locked),
      };
      last = locked.last;
    }
    return key.sublist(0, 32);
  }

  static bool _isSame(List<int> a, List<int> b) {
    for (var i = 0; i < b.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return a.length >= b.length;
  }
}
