part of 'log_center_panel.dart';

/// Cache of built highlight spans, keyed by base style + line text.
///
/// 滚动时每一行都会重新 build；带高亮的 span 构建是 O(行长)，行一多就是可观的每帧开销。
/// 缓存之后滚动基本只剩文本布局（键里带 style.hashCode，换主题会自动失效）。
final Map<String, List<InlineSpan>> _spanCache = <String, List<InlineSpan>>{};

/// Upper bound for [_spanCache]; the oldest entry is dropped when exceeded.
const int _spanCacheLimit = 512;

/// Builds highlighted spans for one log line without selectable text overhead.
class _LogTextSpanBuilder {
  /// Creates one span builder.
  const _LogTextSpanBuilder(this.source, this.baseStyle);

  /// Raw log text.
  final String source;

  /// Base style inherited by all generated spans.
  final TextStyle baseStyle;

  /// Builds a compact set of spans for common log tokens (cached per text/style).
  List<InlineSpan> build() {
    final value = _trimTrailingBreaks(source);
    final cacheKey = '${baseStyle.hashCode}|$value';
    final cached = _spanCache[cacheKey];
    if (cached != null) {
      return cached;
    }
    final spans = _buildSpans(value);
    if (_spanCache.length >= _spanCacheLimit) {
      _spanCache.remove(_spanCache.keys.first);
    }
    _spanCache[cacheKey] = spans;
    return spans;
  }

  /// Builds the span list for one line.
  List<InlineSpan> _buildSpans(String value) {
    final spans = <InlineSpan>[];
    var plainStart = 0;
    var index = 0;
    while (index < value.length) {
      final token = _matchToken(value, index);
      if (token == null) {
        index++;
        continue;
      }
      if (plainStart < index) {
        spans.add(TextSpan(text: value.substring(plainStart, index)));
      }
      spans.add(token);
      index += token.toPlainText().length;
      plainStart = index;
    }
    if (plainStart < value.length) {
      spans.add(TextSpan(text: value.substring(plainStart)));
    }
    return spans.isEmpty ? [TextSpan(text: value)] : spans;
  }

  /// Finds one token match at the current index.
  TextSpan? _matchToken(String value, int index) {
    final timestampLength = _timestampLength(value, index);
    if (timestampLength > 0) {
      return TextSpan(
        text: value.substring(index, index + timestampLength),
        style: baseStyle.copyWith(color: Colors.cyan),
      );
    }
    final ocrSpan = _matchOcrResult(value, index);
    if (ocrSpan != null) {
      return ocrSpan;
    }
    final battleCountSpan = _matchBattleCount(value, index);
    if (battleCountSpan != null) {
      return battleCountSpan;
    }
    for (final token in _tokens) {
      if (_matchesToken(value, index, token.text)) {
        return TextSpan(text: token.text, style: token.style(baseStyle));
      }
    }
    return null;
  }

  /// Highlights the `[...]` payload in `[OCR_TAG 0.123s] [...]` log lines.
  TextSpan? _matchOcrResult(String value, int index) {
    if (value.codeUnitAt(index) != 91 /* '[' */) {
      if (value.startsWith('No text detected in ROI', index)) {
        return TextSpan(
          text: 'No text detected in ROI',
          style: _styleError(baseStyle),
        );
      }
      return null;
    }
    if (!_isPrecededByOcrTiming(value, index)) {
      return null;
    }
    var depth = 0;
    var end = -1;
    for (var i = index; i < value.length; i++) {
      final code = value.codeUnitAt(i);
      if (code == 91 /* '[' */) {
        depth++;
      } else if (code == 93 /* ']' */) {
        depth--;
        if (depth == 0) {
          end = i;
          break;
        }
      }
    }
    if (end <= index) {
      return null;
    }
    final raw = value.substring(index, end + 1);
    final inner = value.substring(index + 1, end).trim();
    final isEmptyResult =
        inner.isEmpty || inner == "''" || inner == '""';
    return TextSpan(
      text: raw,
      style: isEmptyResult ? _styleError(baseStyle) : _styleSuccess(baseStyle),
    );
  }

  /// Checks whether `[index]` immediately follows `[TAG 0.123s] `.
  bool _isPrecededByOcrTiming(String value, int index) {
    if (index < 7 ||
        value[index - 1] != ' ' ||
        value[index - 2] != ']' ||
        value[index - 3] != 's') {
      return false;
    }
    final openBracket = value.lastIndexOf('[', index - 3);
    if (openBracket < 0) {
      return false;
    }
    final tagBody = value.substring(openBracket + 1, index - 2);
    final spaceIdx = tagBody.indexOf(' ');
    if (spaceIdx <= 0) {
      return false;
    }
    final tag = tagBody.substring(0, spaceIdx);
    final timing = tagBody.substring(spaceIdx + 1);
    if (!timing.endsWith('s') || timing.length < 2) {
      return false;
    }
    final numPart = timing.substring(0, timing.length - 1);
    return double.tryParse(numPart) != null &&
        tag.codeUnits.any((c) => (c >= 65 && c <= 90) || (c >= 97 && c <= 122));
  }

  /// Highlights `win:<n>` and `failure:<n>` counters in battle summary lines.
  TextSpan? _matchBattleCount(String value, int index) {
    final before = index == 0 ? 32 : value.codeUnitAt(index - 1);
    if (_isWordCode(before)) {
      return null;
    }
    String? prefix;
    var isWin = false;
    if (value.startsWith('win:', index)) {
      prefix = 'win:';
      isWin = true;
    } else if (value.startsWith('failure:', index)) {
      prefix = 'failure:';
    } else {
      return null;
    }
    var end = index + prefix.length;
    while (end < value.length &&
        value.codeUnitAt(end) >= 48 &&
        value.codeUnitAt(end) <= 57) {
      end++;
    }
    if (end == index + prefix.length) {
      return null;
    }
    final digits = value.substring(index + prefix.length, end);
    final success = isWin || digits == '0';
    return TextSpan(
      text: value.substring(index, end),
      style: success ? _styleSuccess(baseStyle) : _styleError(baseStyle),
    );
  }

  /// Returns the matched timestamp length at the current index.
  int _timestampLength(String value, int index) {
    const fullLength = 23;
    const timeLength = 12;
    if (_matchesTimestamp(value, index, fullLength, hasDate: true)) {
      return fullLength;
    }
    if (_matchesTimestamp(value, index, timeLength, hasDate: false)) {
      return timeLength;
    }
    return 0;
  }

  /// Checks one timestamp pattern without allocating a regular expression.
  bool _matchesTimestamp(
    String value,
    int index,
    int length, {
    required bool hasDate,
  }) {
    if (index + length > value.length) {
      return false;
    }
    if (!hasDate) {
      return _isTime(value, index);
    }
    return _isDigitRange(value, index, 4) &&
        value[index + 4] == '-' &&
        _isDigitRange(value, index + 5, 2) &&
        value[index + 7] == '-' &&
        _isDigitRange(value, index + 8, 2) &&
        value[index + 10] == ' ' &&
        _isTime(value, index + 11);
  }

  /// Checks one HH:mm:ss.SSS timestamp portion.
  bool _isTime(String value, int index) {
    return _isDigitRange(value, index, 2) &&
        value[index + 2] == ':' &&
        _isDigitRange(value, index + 3, 2) &&
        value[index + 5] == ':' &&
        _isDigitRange(value, index + 6, 2) &&
        value[index + 8] == '.' &&
        _isDigitRange(value, index + 9, 3);
  }

  /// Checks whether a token starts at the current word boundary.
  bool _matchesToken(String value, int index, String token) {
    if (!value.startsWith(token, index)) {
      return false;
    }
    final before = index == 0 ? 32 : value.codeUnitAt(index - 1);
    final afterIndex = index + token.length;
    final after = afterIndex >= value.length
        ? 32
        : value.codeUnitAt(afterIndex);
    return !_isWordCode(before) && !_isWordCode(after);
  }

  /// Checks whether a range contains only digits.
  bool _isDigitRange(String value, int start, int length) {
    for (var offset = 0; offset < length; offset++) {
      final code = value.codeUnitAt(start + offset);
      if (code < 48 || code > 57) {
        return false;
      }
    }
    return true;
  }

  /// Checks whether one code unit is part of an identifier-like word.
  bool _isWordCode(int code) {
    return (code >= 48 && code <= 57) ||
        (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        code == 95;
  }

  /// Removes trailing line breaks without allocating a regular expression.
  String _trimTrailingBreaks(String value) {
    var end = value.length;
    while (end > 0) {
      final codeUnit = value.codeUnitAt(end - 1);
      if (codeUnit != 10 && codeUnit != 13) {
        break;
      }
      end--;
    }
    return end == value.length ? value : value.substring(0, end);
  }

  /// Static token list used for bounded highlighting.
  static const _tokens = <_LogToken>[
    _LogToken('CRITICAL', _styleError),
    _LogToken('WARNING', _styleWarning),
    _LogToken('ERROR', _styleError),
    _LogToken('INFO', _styleInfo),
    _LogToken('True', _styleSuccess),
    _LogToken('true', _styleSuccess),
    _LogToken('胜利', _styleSuccess),
    _LogToken('False', _styleError),
    _LogToken('false', _styleError),
    _LogToken('失败', _styleError),
    _LogToken('timeout', _styleError),
    _LogToken('None', _styleNone),
  ];

  /// Styles the INFO token.
  static TextStyle _styleInfo(TextStyle base) {
    return base.copyWith(color: const Color.fromARGB(255, 55, 109, 136));
  }

  /// Styles the WARNING token.
  static TextStyle _styleWarning(TextStyle base) {
    return base.copyWith(color: Colors.yellow);
  }

  /// Styles error-level tokens.
  static TextStyle _styleError(TextStyle base) {
    return base.copyWith(color: Colors.red);
  }

  /// Styles successful boolean-like and OCR-hit tokens.
  static TextStyle _styleSuccess(TextStyle base) {
    return base.copyWith(
      color: Colors.lightGreen,
      fontWeight: FontWeight.w600,
    );
  }

  /// Styles null-like tokens.
  static TextStyle _styleNone(TextStyle base) {
    return base.copyWith(color: Colors.purple);
  }
}

/// Lightweight token descriptor for log rendering.
class _LogToken {
  const _LogToken(this.text, this.style);

  /// Token text to match.
  final String text;

  /// Style factory applied when the token matches.
  final TextStyle Function(TextStyle base) style;
}
