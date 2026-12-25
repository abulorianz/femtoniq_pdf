import 'dart:typed_data';

import 'fonts/amiri_regular.dart';
import 'fonts/layout_font.dart';
import 'fonts/scheherazade_new_regular.dart';
import 'fonts/vazirmatn_regular.dart';
import 'shaping/harfbuzz_expected.dart';

/// Each font with the lines HarfBuzz drew in it, of Arabic and Latin script.
final List<(Uint8List, List<HarfbuzzLine>, List<HarfbuzzLine>)> testFonts =
    <(Uint8List, List<HarfbuzzLine>, List<HarfbuzzLine>)>[
      (vazirmatnRegular, vazirmatnArabicLines, vazirmatnLatinLines),
      (amiriRegular, amiriArabicLines, amiriLatinLines),
      (scheherazadeNewRegular, scheherazadeArabicLines, scheherazadeLatinLines),
      (layoutTest, layoutTestArabicLines, layoutTestLatinLines),
    ];
