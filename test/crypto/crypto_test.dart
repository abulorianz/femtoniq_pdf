import 'dart:typed_data';

import 'package:femtoniq_pdf/src/crypto/ciphers.dart';
import 'package:femtoniq_pdf/src/crypto/hashes.dart';
import 'package:test/test.dart';

String _hex(List<int> bytes) => <String>[
  for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
].join();

void main() {
  final data = Uint8List.fromList(<int>[
    for (var i = 0; i < 1000; i++) (i * 7 + 3) % 256,
  ]);

  test('hashes of every length around a block are those of Python', () {
    const wanted = <(int, String, String, String, String)>[
      (
        0,
        'd41d8cd98f00b204',
        'e3b0c44298fc1c14',
        '38b060a751ac9638',
        'cf83e1357eefb8bd',
      ),
      (
        1,
        '8666683506aacd90',
        '084fed08b978af4d',
        '8a6c69af6fb62476',
        'e45bf5817ddf94aa',
      ),
      (
        55,
        '52c0e574e1198de5',
        'e7313d333c272e63',
        'fc2728f452750d08',
        '14fd424b1fcadee6',
      ),
      (
        56,
        '46c9907fc908ee68',
        '4324d65f3c103567',
        '6c969a865f38d2ea',
        '480fa85be41ef55a',
      ),
      (
        63,
        'a62f6d59e8378676',
        '81c80242132f230c',
        'be67a9a1162c1d97',
        'ecd42a703a4e93e1',
      ),
      (
        64,
        '7160b8fb5e9e4023',
        '39e3d7b6b5d075d3',
        '99d26430f561864c',
        '8f3cc30b3fb5bf96',
      ),
      (
        111,
        '13f00cb15f0c3fe5',
        '67d9492e628fd376',
        '341388a9dc227507',
        '68cffa6d0d76f309',
      ),
      (
        112,
        '5fe6a9f76b541ec6',
        '96b928cff8528dbb',
        '619cc5d06138526d',
        'd0865c524d1dddf7',
      ),
      (
        119,
        'e84905d4214f4d1c',
        '9ce7368e4daf3234',
        '9c284d266fc91c33',
        '236bdd7f38a611b5',
      ),
      (
        120,
        'e3eb5a6c8669ea01',
        '7836b787757e95e5',
        '96faef865acb7c55',
        '4bd16fefaa35cc2d',
      ),
      (
        127,
        'acce2474d6cc8302',
        'a8d23e75d936f303',
        'f8234ab81f5f9641',
        'e0b6a20f1c0c8897',
      ),
      (
        128,
        '10b2da1a82f16d99',
        'd2742f1f4ac6bb7c',
        'e8480e9c4dd90f88',
        '99b16f17aa0b969a',
      ),
      (
        1000,
        '10046f077f2082ac',
        '1e9bc38cbf860b9e',
        '94c38db521ca733b',
        '00e36fccf193e596',
      ),
    ];
    for (final (length, md5, sha256, sha384, sha512) in wanted) {
      final part = data.sublist(0, length);
      expect(_hex(md5Of(part)), startsWith(md5), reason: '$length');
      expect(_hex(sha256Of(part)), startsWith(sha256), reason: '$length');
      expect(_hex(sha384Of(part)), startsWith(sha384), reason: '$length');
      expect(_hex(sha512Of(part)), startsWith(sha512), reason: '$length');
    }
    expect(
      <int>[
        md5Of(data).length,
        sha256Of(data).length,
        sha384Of(data).length,
        sha512Of(data).length,
      ],
      <int>[16, 32, 48, 64],
    );
  });

  test('AES locks as OpenSSL does, and unlocks again', () {
    const wanted = <int, String>{
      16:
          '2ecf463e2623bf9f9d7e405c8d4c6d4a8dddb3e80f90327e4c91f8330f6f4c7f'
          'a236827378c88f891cbe8bd7b08b5fb85971add26d69388cf33b367f01a503cd'
          '684e78b483b9973ee8c475a4b9aa2f48',
      32:
          '6da2b6a8917639a474f95ce55b7e155685cb7f8a50b7c6d02aca8a7226e568ac'
          '9eb9d86c3577a81ff1be8c59d45f16b6fbc0f286c26b96a3be76dce452b9de14'
          'd28745a35ddab71d69c9bcc2d0212275',
    };
    wanted.forEach((length, text) {
      final aes = Aes(data.sublist(0, length));
      final start = data.sublist(100, 116);
      final locked = aes.lock(data.sublist(200, 280), start);
      expect(_hex(locked), text);
      expect(aes.open(locked, start), data.sublist(200, 280));
    });
  });

  test('RC4, with a known example', () {
    expect(
      _hex(rc4('Key'.codeUnits, Uint8List.fromList('Plaintext'.codeUnits))),
      'bbf316e8d940af0ad3',
    );
  });
}
