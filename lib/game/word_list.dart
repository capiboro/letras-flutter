import 'dart:typed_data';

/// Lista de palabras ordenada (una por línea, ya normalizadas con
/// `normalizeWord`), como la que genera `tool/build_dictionary.py`.
///
/// Guarda el texto tal cual y solo un índice de dónde empieza cada línea, y
/// busca con búsqueda binaria comparando caracteres: con ~500 000 palabras usa
/// unos pocos MB, en vez de crear medio millón de objetos.
class WordList {
  WordList(String content)
      : _text = content,
        _starts = _lineStarts(content);

  final String _text;
  final Int32List _starts;

  int get length => _starts.length;

  bool contains(String word) {
    var lo = 0, hi = _starts.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final c = _compare(word, mid);
      if (c == 0) return true;
      if (c < 0) {
        hi = mid - 1;
      } else {
        lo = mid + 1;
      }
    }
    return false;
  }

  /// Compara [word] con la línea [line] por código de carácter (mismo orden
  /// que `sorted()` de Python al generar el archivo).
  int _compare(String word, int line) {
    final start = _starts[line];
    final end = _lineEnd(line);
    final len = end - start;
    final n = word.length < len ? word.length : len;
    for (var i = 0; i < n; i++) {
      final d = word.codeUnitAt(i) - _text.codeUnitAt(start + i);
      if (d != 0) return d;
    }
    return word.length - len;
  }

  int _lineEnd(int line) {
    var end = line + 1 < _starts.length ? _starts[line + 1] - 1 : _text.length;
    // Tolera fin de línea de Windows y un salto final.
    while (end > _starts[line] && (_text.codeUnitAt(end - 1) == 13 || _text.codeUnitAt(end - 1) == 10)) {
      end--;
    }
    return end;
  }

  static Int32List _lineStarts(String text) {
    final starts = <int>[];
    var lineStart = 0;
    for (var i = 0; i <= text.length; i++) {
      if (i == text.length || text.codeUnitAt(i) == 10) {
        // Salta líneas vacías (por ejemplo, la del salto final).
        final hasText = i > lineStart && !(i == lineStart + 1 && text.codeUnitAt(lineStart) == 13);
        if (hasText) starts.add(lineStart);
        lineStart = i + 1;
      }
    }
    return Int32List.fromList(starts);
  }
}
