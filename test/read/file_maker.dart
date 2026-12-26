import 'dart:convert' show latin1;
import 'dart:typed_data';

/// A file of [objects], numbered from 1, with a table that fits them.
Uint8List fileOf(List<String> objects, {String trailer = ''}) {
  final out = StringBuffer('%PDF-1.7\n');
  final offsets = <int>[];
  for (final (i, object) in objects.indexed) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n$object\nendobj\n');
  }
  final start = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    out.write('${'$offset'.padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<</Size ${objects.length + 1} /Root 1 0 R $trailer>>\n'
    'startxref\n$start\n%%EOF\n',
  );
  return latin1.encode(out.toString());
}

String streamOf(List<int> data, [String entries = '']) =>
    '<</Length ${data.length} $entries>>\nstream\n'
    '${latin1.decode(data)}\nendstream';

/// A file with one page of 200 by 100 points that has this [content]. The
/// objects [more] are numbered from 5, and [resources] can name them.
Uint8List pageOf(
  String content, {
  String resources = '',
  String page = '',
  List<String> more = const <String>[],
}) => fileOf(<String>[
  '<</Pages 2 0 R>>',
  '<</Kids [3 0 R] /MediaBox [0 0 200 100]>>',
  '<</Type /Page /Contents 4 0 R /Resources <<$resources>> $page>>',
  streamOf(latin1.encode(content)),
  ...more,
]);
