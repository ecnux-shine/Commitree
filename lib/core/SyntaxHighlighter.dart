library;

enum TokenKind {
  plain,
  comment,
  string,
  number,
  keyword,
  type,
  function,
  annotation,
  tag,
  attribute,
  property,
  selector,
  builtin,
  macro,
  operator,
  punctuation,
}

class HighlightSpan {
  final String text;
  final TokenKind kind;

  const HighlightSpan(this.text, this.kind);

  @override
  String toString() => '${kind.name}(${text.length})';
}

enum CodeLanguage {
  plain,
  markup,
  yaml,
  css,
  json,
  toml,
  ini,
  gitignore,
  cmake,
  makefile,
  assembly,
  c,
  cpp,
  python,
  java,
  javascript,
  typescript,
  dart,
  generic,
}

class SyntaxHighlighter {
  const SyntaxHighlighter._();


  static const Map<String, CodeLanguage> _byExtension = <String, CodeLanguage>{
    'xml': CodeLanguage.markup,
    'html': CodeLanguage.markup,
    'htm': CodeLanguage.markup,
    'xhtml': CodeLanguage.markup,
    'svg': CodeLanguage.markup,
    'xsd': CodeLanguage.markup,
    'xsl': CodeLanguage.markup,
    'xslt': CodeLanguage.markup,
    'dtd': CodeLanguage.markup,
    'rss': CodeLanguage.markup,
    'atom': CodeLanguage.markup,
    'wsdl': CodeLanguage.markup,
    'xaml': CodeLanguage.markup,
    'plist': CodeLanguage.markup,
    'vue': CodeLanguage.markup,
    'svelte': CodeLanguage.markup,
    'astro': CodeLanguage.markup,
    'mdx': CodeLanguage.markup,
    'yaml': CodeLanguage.yaml,
    'yml': CodeLanguage.yaml,
    'css': CodeLanguage.css,
    'scss': CodeLanguage.css,
    'sass': CodeLanguage.css,
    'less': CodeLanguage.css,
    'styl': CodeLanguage.css,
    'json': CodeLanguage.json,
    'jsonc': CodeLanguage.json,
    'json5': CodeLanguage.json,
    'webmanifest': CodeLanguage.json,
    'toml': CodeLanguage.toml,
    'ini': CodeLanguage.ini,
    'cfg': CodeLanguage.ini,
    'conf': CodeLanguage.ini,
    'properties': CodeLanguage.ini,
    'editorconfig': CodeLanguage.ini,
    'gitconfig': CodeLanguage.ini,
    'env': CodeLanguage.ini,
    'cmake': CodeLanguage.cmake,
    'mk': CodeLanguage.makefile,
    'make': CodeLanguage.makefile,
    'asm': CodeLanguage.assembly,
    's': CodeLanguage.assembly,
    'nasm': CodeLanguage.assembly,
    'masm': CodeLanguage.assembly,
    'c': CodeLanguage.c,
    'h': CodeLanguage.c,
    'cpp': CodeLanguage.cpp,
    'cc': CodeLanguage.cpp,
    'cxx': CodeLanguage.cpp,
    'hpp': CodeLanguage.cpp,
    'hxx': CodeLanguage.cpp,
    'hh': CodeLanguage.cpp,
    'ino': CodeLanguage.cpp,
    'py': CodeLanguage.python,
    'pyw': CodeLanguage.python,
    'pyi': CodeLanguage.python,
    'java': CodeLanguage.java,
    'js': CodeLanguage.javascript,
    'mjs': CodeLanguage.javascript,
    'cjs': CodeLanguage.javascript,
    'jsx': CodeLanguage.javascript,
    'ts': CodeLanguage.typescript,
    'tsx': CodeLanguage.typescript,
    'dart': CodeLanguage.dart,
  };

  static CodeLanguage languageOf(String name) {
    final String lower = name.toLowerCase();

    if (lower == 'cmakelists.txt' || lower.startsWith('cmakelists.')) {
      return CodeLanguage.cmake;
    }
    if (lower == 'makefile' ||
        lower == 'gnumakefile' ||
        lower.startsWith('makefile.') ||
        lower.startsWith('gnumakefile.')) {
      return CodeLanguage.makefile;
    }
    if (lower == 'dockerfile' || lower.startsWith('dockerfile.')) {
      return CodeLanguage.generic;
    }
    if (lower == '.gitignore' ||
        lower == '.dockerignore' ||
        lower == '.npmignore' ||
        lower == '.eslintignore' ||
        lower == '.prettierignore') {
      return CodeLanguage.gitignore;
    }
    if (lower == '.gitattributes' ||
        lower == '.env' ||
        lower.startsWith('.env.')) {
      return CodeLanguage.ini;
    }
    if (lower == '.editorconfig' || lower == '.gitconfig') {
      return CodeLanguage.ini;
    }

    final int dot = lower.lastIndexOf('.');
    if (dot <= 0 || dot == lower.length - 1) return CodeLanguage.plain;
    final String extension = lower.substring(dot + 1);

    final CodeLanguage? known = _byExtension[extension];
    if (known != null) return known;

    if (_genericExtensions.contains(extension)) return CodeLanguage.generic;
    return CodeLanguage.plain;
  }

  static const Set<String> _genericExtensions = <String>{
    'go',
    'rs',
    'rb',
    'php',
    'pl',
    'pm',
    'lua',
    'r',
    'jl',
    'swift',
    'kt',
    'kts',
    'scala',
    'groovy',
    'gradle',
    'cs',
    'fs',
    'vb',
    'sh',
    'bash',
    'zsh',
    'fish',
    'bat',
    'cmd',
    'ps1',
    'psm1',
    'sql',
    'graphql',
    'gql',
    'proto',
    'tf',
    'hcl',
    'ex',
    'exs',
    'erl',
    'hrl',
    'd',
    'zig',
    'nim',
    'sol',
    'v',
    'sv',
    'vhd',
    'vhdl',
    'clj',
    'cljs',
    'edn',
    'hs',
    'ml',
    'mli',
    'elm',
    'pas',
    'tex',
    'cls',
    'sty',
    'gradlew',
    'mvnw',
    'tcl',
    'awk',
    'sed',
  };


  static List<HighlightSpan> highlight(String source, CodeLanguage language) {
    if (source.isEmpty) return const <HighlightSpan>[];
    switch (language) {
      case CodeLanguage.plain:
        return <HighlightSpan>[HighlightSpan(source, TokenKind.plain)];
      case CodeLanguage.markup:
        return _scanMarkup(source);
      case CodeLanguage.yaml:
        return _scanYaml(source);
      case CodeLanguage.css:
        return _scanCss(source);
      case CodeLanguage.json:
        return _scanJson(source);
      case CodeLanguage.toml:
        return _scanConfig(source, hashComment: true);
      case CodeLanguage.ini:
        return _scanConfig(source, hashComment: false);
      case CodeLanguage.gitignore:
        return _scanGitignore(source);
      case CodeLanguage.cmake:
        return _scanCmake(source);
      case CodeLanguage.makefile:
        return _scanMake(source);
      case CodeLanguage.assembly:
        return _scanCode(source, _profiles[CodeLanguage.assembly]!);
      case CodeLanguage.generic:
        return _scanCode(source, _profiles[CodeLanguage.generic]!);
      case CodeLanguage.c:
      case CodeLanguage.cpp:
      case CodeLanguage.python:
      case CodeLanguage.java:
      case CodeLanguage.javascript:
      case CodeLanguage.typescript:
      case CodeLanguage.dart:
        return _scanCode(source, _profiles[language]!);
    }
  }


  static bool _isDigit(int c) => c >= 48 && c <= 57;

  static bool _isHex(int c) =>
      _isDigit(c) || (c >= 65 && c <= 70) || (c >= 97 && c <= 102);

  static bool _isAlpha(int c) =>
      (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c == 36;

  static bool _isIdentPart(int c) => _isAlpha(c) || _isDigit(c);

  static bool _isSpace(int c) => c == 32 || c == 9 || c == 13;

  static void _add(_Buf buf, String text, TokenKind kind) {
    if (text.isEmpty) return;
    buf.add(text, kind);
  }

  static final RegExp _entityPattern = RegExp(r'^&[#A-Za-z0-9]+;');


  static List<HighlightSpan> _scanMarkup(String src) {
    final _Buf buf = _Buf();
    final int n = src.length;
    int i = 0;

    while (i < n) {
      if (src.startsWith('<!--', i)) {
        int end = src.indexOf('-->', i + 4);
        end = end < 0 ? n : end + 3;
        _add(buf, src.substring(i, end), TokenKind.comment);
        i = end;
        continue;
      }
      if (src.startsWith('<![CDATA[', i)) {
        int end = src.indexOf(']]>', i + 9);
        end = end < 0 ? n : end + 3;
        _add(buf, src.substring(i, end), TokenKind.string);
        i = end;
        continue;
      }
      if (src.startsWith('<!', i) || src.startsWith('<?', i)) {
        int end = src.indexOf('>', i);
        end = end < 0 ? n : end + 1;
        _add(buf, src.substring(i, end), TokenKind.annotation);
        i = end;
        continue;
      }

      final bool isTag =
          src[i] == '<' &&
          i + 1 < n &&
          (src[i + 1] == '/' || _isAlpha(src.codeUnitAt(i + 1)));
      if (isTag) {
        i = _scanTag(src, i, buf);
        continue;
      }

      if (src[i] == '&') {
        final RegExpMatch? entity = _entityPattern.firstMatch(
          src.substring(i, i + 16 > n ? n : i + 16),
        );
        if (entity != null) {
          _add(buf, entity.group(0)!, TokenKind.builtin);
          i += entity.group(0)!.length;
          continue;
        }
      }

      int k = i;
      while (k < n && src[k] != '<' && src[k] != '&') {
        k++;
      }
      _add(buf, src.substring(i, k), TokenKind.plain);
      i = k;
    }
    return buf.take();
  }

  static int _scanTag(String src, int start, _Buf buf) {
    final int n = src.length;
    final bool closing = src.startsWith('</', start);
    final String open = closing ? '</' : '<';
    _add(buf, open, TokenKind.punctuation);
    int i = start + open.length;

    int j = i;
    while (j < n &&
        (_isIdentPart(src.codeUnitAt(j)) ||
            src[j] == ':' ||
            src[j] == '-' ||
            src[j] == '.')) {
      j++;
    }
    _add(buf, src.substring(i, j), TokenKind.tag);
    i = j;

    while (i < n) {
      if (src.startsWith('/>', i)) {
        _add(buf, '/>', TokenKind.punctuation);
        return i + 2;
      }
      final String c = src[i];
      if (c == '>') {
        _add(buf, '>', TokenKind.punctuation);
        return i + 1;
      }
      if (c == '"' || c == "'") {
        int q = src.indexOf(c, i + 1);
        q = q < 0 ? n : q + 1;
        _add(buf, src.substring(i, q), TokenKind.string);
        i = q;
        continue;
      }
      if (_isAlpha(src.codeUnitAt(i))) {
        int a = i;
        while (a < n &&
            (_isIdentPart(src.codeUnitAt(a)) ||
                src[a] == ':' ||
                src[a] == '-' ||
                src[a] == '.')) {
          a++;
        }
        _add(buf, src.substring(i, a), TokenKind.attribute);
        i = a;
        continue;
      }
      if (c == '=') {
        _add(buf, '=', TokenKind.operator);
      } else {
        _add(buf, c, TokenKind.plain);
      }
      i++;
    }
    return i;
  }


  static List<HighlightSpan> _scanYaml(String src) {
    final _Buf buf = _Buf();
    final List<String> lines = src.split('\n');
    int blockIndent = -1;

    for (int li = 0; li < lines.length; li++) {
      final String line = lines[li];
      if (li > 0) _add(buf, '\n', TokenKind.plain);
      if (line.trim().isEmpty) {
        _add(buf, line, TokenKind.plain);
        continue;
      }

      final int indent = line.length - line.trimLeft().length;
      if (blockIndent >= 0) {
        if (indent > blockIndent) {
          _add(buf, line, TokenKind.string);
          continue;
        }
        blockIndent = -1;
      }

      final String trimmed = line.trimLeft();
      if (trimmed.startsWith('#')) {
        _add(buf, line, TokenKind.comment);
        continue;
      }
      _add(buf, line.substring(0, indent), TokenKind.plain);

      int i = indent;
      while (i < line.length &&
          (line[i] == '-' || line[i] == '?') &&
          (i + 1 >= line.length || line[i + 1] == ' ')) {
        _add(buf, line[i], TokenKind.punctuation);
        i++;
        while (i < line.length && line[i] == ' ') {
          _add(buf, ' ', TokenKind.plain);
          i++;
        }
      }

      final String rest = line.substring(i);
      final int colon = _yamlKeyColon(rest);
      if (colon > 0) {
        _add(buf, rest.substring(0, colon), TokenKind.property);
        _add(buf, ':', TokenKind.punctuation);
        final int valueStart = i + colon + 1;
        final bool blockScalar = _scanYamlValue(src, line, valueStart, buf);
        if (blockScalar) blockIndent = indent;
        continue;
      }
      _scanYamlValue(src, line, i, buf);
    }
    return buf.take();
  }

  static int _yamlKeyColon(String text) {
    String? quote;
    for (int i = 0; i < text.length; i++) {
      final String c = text[i];
      if (quote != null) {
        if (c == quote) quote = null;
        continue;
      }
      if (c == '"' || c == "'") {
        quote = c;
        continue;
      }
      if (c == ':' && (i + 1 >= text.length || text[i + 1] == ' ')) return i;
      if (c == '#' && i > 0 && text[i - 1] == ' ') return -1;
    }
    return -1;
  }

  static bool _scanYamlValue(String src, String line, int start, _Buf buf) {
    bool blockScalar = false;
    int i = start;
    while (i < line.length) {
      final String c = line[i];
      if (c == '#' && (i == 0 || line[i - 1] == ' ')) {
        _add(buf, line.substring(i), TokenKind.comment);
        return blockScalar;
      }
      if (c == '"' || c == "'") {
        int q = line.indexOf(c, i + 1);
        q = q < 0 ? line.length : q + 1;
        _add(buf, line.substring(i, q), TokenKind.string);
        i = q;
        continue;
      }
      if ((c == '|' || c == '>') && !blockScalar) {
        blockScalar = true;
        _add(buf, c, TokenKind.operator);
        i++;
        continue;
      }
      if (c == '&' || c == '*') {
        int j = i + 1;
        while (j < line.length &&
            (_isIdentPart(line.codeUnitAt(j)) || line[j] == '-')) {
          j++;
        }
        _add(buf, line.substring(i, j), TokenKind.builtin);
        i = j;
        continue;
      }
      if (c == '!') {
        int j = i + 1;
        while (j < line.length && line[j] != ' ') {
          j++;
        }
        _add(buf, line.substring(i, j), TokenKind.type);
        i = j;
        continue;
      }
      if (_isDigit(line.codeUnitAt(i)) ||
          (c == '-' &&
              i + 1 < line.length &&
              _isDigit(line.codeUnitAt(i + 1)))) {
        int j = c == '-' ? i + 1 : i;
        while (j < line.length &&
            (_isDigit(line.codeUnitAt(j)) ||
                line[j] == '.' ||
                line[j] == 'x' ||
                line[j] == 'e' ||
                line[j] == ':')) {
          j++;
        }
        _add(buf, line.substring(i, j), TokenKind.number);
        i = j;
        continue;
      }
      if (_isAlpha(line.codeUnitAt(i))) {
        int j = i;
        while (j < line.length && _isIdentPart(line.codeUnitAt(j))) {
          j++;
        }
        final String word = line.substring(i, j);
        final String lower = word.toLowerCase();
        if (_yamlLiterals.contains(lower)) {
          _add(buf, word, TokenKind.keyword);
        } else {
          _add(buf, word, TokenKind.plain);
        }
        i = j;
        continue;
      }
      if ('[]{},'.contains(c)) {
        _add(buf, c, TokenKind.punctuation);
      } else {
        _add(buf, c, TokenKind.plain);
      }
      i++;
    }
    return blockScalar;
  }

  static const Set<String> _yamlLiterals = <String>{
    'true',
    'false',
    'null',
    'yes',
    'no',
    'on',
    'off',
    '~',
  };


  static List<HighlightSpan> _scanJson(String src) {
    final _Buf buf = _Buf();
    final int n = src.length;
    int i = 0;
    while (i < n) {
      final String c = src[i];
      if (c == '"') {
        int j = i + 1;
        while (j < n) {
          if (src[j] == '\\') {
            j += 2;
            continue;
          }
          if (src[j] == '"') {
            j++;
            break;
          }
          j++;
        }
        int k = j;
        while (k < n && _isSpace(src.codeUnitAt(k))) {
          k++;
        }
        final bool isKey = k < n && src[k] == ':';
        _add(
          buf,
          src.substring(i, j),
          isKey ? TokenKind.property : TokenKind.string,
        );
        i = j;
        continue;
      }
      if (c == '/' && i + 1 < n && src[i + 1] == '/') {
        int end = src.indexOf('\n', i);
        end = end < 0 ? n : end;
        _add(buf, src.substring(i, end), TokenKind.comment);
        i = end;
        continue;
      }
      if (_isDigit(src.codeUnitAt(i)) || c == '-') {
        int j = i + 1;
        while (j < n &&
            (_isDigit(src.codeUnitAt(j)) ||
                src[j] == '.' ||
                src[j] == 'e' ||
                src[j] == 'E' ||
                src[j] == '+' ||
                src[j] == '-')) {
          j++;
        }
        _add(buf, src.substring(i, j), TokenKind.number);
        i = j;
        continue;
      }
      if (_isAlpha(src.codeUnitAt(i))) {
        int j = i;
        while (j < n && _isIdentPart(src.codeUnitAt(j))) {
          j++;
        }
        final String word = src.substring(i, j);
        _add(
          buf,
          word,
          (word == 'true' || word == 'false' || word == 'null')
              ? TokenKind.keyword
              : TokenKind.plain,
        );
        i = j;
        continue;
      }
      if ('{}[],:'.contains(c)) {
        _add(buf, c, TokenKind.punctuation);
      } else {
        _add(buf, c, TokenKind.plain);
      }
      i++;
    }
    return buf.take();
  }


  static List<HighlightSpan> _scanCss(String src) {
    final _Buf buf = _Buf();
    final int n = src.length;
    int i = 0;
    int depth = 0;
    bool inValue = false;

    while (i < n) {
      if (src.startsWith('/*', i)) {
        int end = src.indexOf('*/', i + 2);
        end = end < 0 ? n : end + 2;
        _add(buf, src.substring(i, end), TokenKind.comment);
        i = end;
        continue;
      }
      final String c = src[i];

      if (c == '\n') {
        _add(buf, c, TokenKind.plain);
        if (depth == 0) inValue = false;
        i++;
        continue;
      }
      if (c == ' ' || c == '\t' || c == '\r') {
        _add(buf, c, TokenKind.plain);
        i++;
        continue;
      }
      if (c == '{') {
        depth++;
        inValue = false;
        _add(buf, c, TokenKind.punctuation);
        i++;
        continue;
      }
      if (c == '}') {
        depth = depth > 0 ? depth - 1 : 0;
        inValue = false;
        _add(buf, c, TokenKind.punctuation);
        i++;
        continue;
      }
      if (c == ';') {
        inValue = false;
        _add(buf, c, TokenKind.punctuation);
        i++;
        continue;
      }
      if (c == ':' && depth > 0 && !inValue) {
        inValue = true;
        _add(buf, c, TokenKind.punctuation);
        i++;
        continue;
      }
      if (c == '@') {
        int j = i + 1;
        while (j < n && (_isIdentPart(src.codeUnitAt(j)) || src[j] == '-')) {
          j++;
        }
        _add(buf, src.substring(i, j), TokenKind.keyword);
        i = j;
        continue;
      }

      if (!inValue && depth > 0 && (_isAlpha(src.codeUnitAt(i)) || c == '-')) {
        int j = i;
        while (j < n && (_isIdentPart(src.codeUnitAt(j)) || src[j] == '-')) {
          j++;
        }
        int k = j;
        while (k < n && _isSpace(src.codeUnitAt(k))) {
          k++;
        }
        if (k < n && src[k] == ':') {
          _add(buf, src.substring(i, j), TokenKind.property);
          i = j;
          continue;
        }
      }

      if (inValue) {
        if (c == '"' || c == "'") {
          int q = src.indexOf(c, i + 1);
          q = q < 0 ? n : q + 1;
          _add(buf, src.substring(i, q), TokenKind.string);
          i = q;
          continue;
        }
        if (c == '#') {
          int j = i + 1;
          while (j < n && _isHex(src.codeUnitAt(j))) {
            j++;
          }
          if (j > i + 1 && (j >= n || !_isIdentPart(src.codeUnitAt(j)))) {
            _add(buf, src.substring(i, j), TokenKind.number);
            i = j;
            continue;
          }
        }
        if (_isDigit(src.codeUnitAt(i)) ||
            (c == '.' && i + 1 < n && _isDigit(src.codeUnitAt(i + 1))) ||
            (c == '-' &&
                i + 1 < n &&
                (_isDigit(src.codeUnitAt(i + 1)) || src[i + 1] == '.'))) {
          int j = i + 1;
          while (j < n &&
              (_isDigit(src.codeUnitAt(j)) ||
                  src[j] == '.' ||
                  src[j] == '%' ||
                  _isAlpha(src.codeUnitAt(j)))) {
            j++;
          }
          _add(buf, src.substring(i, j), TokenKind.number);
          i = j;
          continue;
        }
        if (c == '!' && src.startsWith('!important', i)) {
          _add(buf, '!important', TokenKind.keyword);
          i += '!important'.length;
          continue;
        }
        if (_isAlpha(src.codeUnitAt(i)) || c == '-') {
          int j = i;
          while (j < n && (_isIdentPart(src.codeUnitAt(j)) || src[j] == '-')) {
            j++;
          }
          final String word = src.substring(i, j);
          int k = j;
          while (k < n && _isSpace(src.codeUnitAt(k))) {
            k++;
          }
          final bool call = k < n && src[k] == '(';
          _add(
            buf,
            word,
            call
                ? TokenKind.function
                : (_cssValueKeywords.contains(word.toLowerCase())
                      ? TokenKind.keyword
                      : TokenKind.plain),
          );
          i = j;
          continue;
        }
        _add(
          buf,
          c,
          '(),'.contains(c) ? TokenKind.punctuation : TokenKind.plain,
        );
        i++;
        continue;
      }

      int j = i;
      while (j < n && src[j] != '{' && src[j] != '\n' && src[j] != '}') {
        if (src.startsWith('/*', j)) break;
        j++;
      }
      if (j == i) {
        _add(buf, c, TokenKind.plain);
        i++;
        continue;
      }
      _add(buf, src.substring(i, j), TokenKind.selector);
      i = j;
    }
    return buf.take();
  }

  static const Set<String> _cssValueKeywords = <String>{
    'inherit',
    'initial',
    'unset',
    'revert',
    'auto',
    'none',
    'normal',
    'block',
    'inline',
    'inline-block',
    'flex',
    'grid',
    'table',
    'contents',
    'absolute',
    'relative',
    'fixed',
    'sticky',
    'static',
    'transparent',
    'bold',
    'italic',
    'underline',
    'center',
    'left',
    'right',
    'top',
    'bottom',
    'solid',
    'dashed',
    'dotted',
    'hidden',
    'visible',
    'pointer',
    'nowrap',
    'wrap',
    'column',
    'row',
    'space-between',
    'space-around',
    'stretch',
    'border-box',
    'content-box',
    'currentcolor',
  };


  static List<HighlightSpan> _scanGitignore(String src) {
    final _Buf buf = _Buf();
    final List<String> lines = src.split('\n');
    for (int li = 0; li < lines.length; li++) {
      if (li > 0) _add(buf, '\n', TokenKind.plain);
      final String line = lines[li];
      final String trimmed = line.trimLeft();
      if (trimmed.startsWith('#')) {
        _add(buf, line, TokenKind.comment);
        continue;
      }
      if (line.isEmpty) {
        _add(buf, line, TokenKind.plain);
        continue;
      }
      final StringBuffer plain = StringBuffer();
      for (int i = 0; i < line.length; i++) {
        final String c = line[i];
        final bool isMarker =
            (i == 0 && (c == '!' || c == '/')) || c == '*' || c == '?';
        if (isMarker) {
          _add(buf, plain.toString(), TokenKind.property);
          plain.clear();
          _add(buf, c, TokenKind.operator);
        } else {
          plain.write(c);
        }
      }
      _add(buf, plain.toString(), TokenKind.property);
    }
    return buf.take();
  }

  static List<HighlightSpan> _scanConfig(
    String src, {
    required bool hashComment,
  }) {
    final _Buf buf = _Buf();
    final List<String> lines = src.split('\n');

    for (int li = 0; li < lines.length; li++) {
      final String line = lines[li];
      if (li > 0) _add(buf, '\n', TokenKind.plain);
      if (line.trim().isEmpty) {
        _add(buf, line, TokenKind.plain);
        continue;
      }

      final String trimmed = line.trimLeft();
      if (trimmed.startsWith('#')) {
        _add(buf, line, TokenKind.comment);
        continue;
      }
      if (!hashComment &&
          (trimmed.startsWith(';') || trimmed.startsWith('//'))) {
        _add(buf, line, TokenKind.comment);
        continue;
      }

      final int indent = line.length - trimmed.length;
      _add(buf, line.substring(0, indent), TokenKind.plain);

      if (trimmed.startsWith('[')) {
        final int close = line.indexOf(']');
        final int end = close < 0 ? line.length : close + 1;
        _add(buf, line.substring(indent, end), TokenKind.tag);
        _add(buf, line.substring(end), TokenKind.plain);
        continue;
      }

      final int eq = _indexOutsideQuotes(line, '=');
      if (eq < 0) {
        _scanConfigValue(line, indent, buf, hashComment: hashComment);
        continue;
      }
      _add(buf, line.substring(indent, eq), TokenKind.property);
      _add(buf, '=', TokenKind.operator);
      _scanConfigValue(line, eq + 1, buf, hashComment: hashComment);
    }
    return buf.take();
  }

  static void _scanConfigValue(
    String line,
    int start,
    _Buf buf, {
    required bool hashComment,
  }) {
    int i = start;
    while (i < line.length) {
      final String c = line[i];
      if (c == '#' ||
          (!hashComment && c == ';') ||
          (c == '/' && i + 1 < line.length && line[i + 1] == '/')) {
        _add(buf, line.substring(i), TokenKind.comment);
        return;
      }
      if (c == '"' || c == "'") {
        int q = line.indexOf(c, i + 1);
        q = q < 0 ? line.length : q + 1;
        _add(buf, line.substring(i, q), TokenKind.string);
        i = q;
        continue;
      }
      if (_isDigit(line.codeUnitAt(i)) ||
          (c == '-' &&
              i + 1 < line.length &&
              _isDigit(line.codeUnitAt(i + 1)))) {
        int j = i + 1;
        while (j < line.length &&
            (_isDigit(line.codeUnitAt(j)) ||
                line[j] == '.' ||
                line[j] == '_' ||
                line[j] == ':' ||
                line[j] == '-' ||
                line[j] == '+')) {
          j++;
        }
        _add(buf, line.substring(i, j), TokenKind.number);
        i = j;
        continue;
      }
      if (_isAlpha(line.codeUnitAt(i))) {
        int j = i;
        while (j < line.length && _isIdentPart(line.codeUnitAt(j))) {
          j++;
        }
        final String word = line.substring(i, j);
        _add(
          buf,
          word,
          _configLiterals.contains(word) ? TokenKind.keyword : TokenKind.plain,
        );
        i = j;
        continue;
      }
      _add(buf, c, TokenKind.plain);
      i++;
    }
  }

  static const Set<String> _configLiterals = <String>{
    'true',
    'false',
    'yes',
    'no',
    'on',
    'off',
    'null',
    'nil',
    'undefined',
  };

  static int _indexOutsideQuotes(String line, String target) {
    String? quote;
    for (int i = 0; i < line.length; i++) {
      final String c = line[i];
      if (quote != null) {
        if (c == quote) quote = null;
        continue;
      }
      if (c == '"' || c == "'") {
        quote = c;
        continue;
      }
      if (c == target) return i;
    }
    return -1;
  }


  static List<HighlightSpan> _scanCmake(String src) {
    final _Buf buf = _Buf();
    final int n = src.length;
    int i = 0;

    while (i < n) {
      final String c = src[i];
      if (c == '#') {
        int end = src.indexOf('\n', i);
        end = end < 0 ? n : end;
        _add(buf, src.substring(i, end), TokenKind.comment);
        i = end;
        continue;
      }
      if (c == '"') {
        int j = i + 1;
        while (j < n) {
          if (src[j] == '\\') {
            j += 2;
            continue;
          }
          if (src[j] == '"') {
            j++;
            break;
          }
          j++;
        }
        _add(buf, src.substring(i, j), TokenKind.string);
        i = j > n ? n : j;
        continue;
      }
      if (c == r'$' && i + 1 < n && src[i + 1] == '{') {
        int end = src.indexOf('}', i);
        end = end < 0 ? n : end + 1;
        _add(buf, src.substring(i, end), TokenKind.builtin);
        i = end;
        continue;
      }
      if (_isAlpha(src.codeUnitAt(i))) {
        int j = i;
        while (j < n && (_isIdentPart(src.codeUnitAt(j)) || src[j] == '-')) {
          j++;
        }
        final String word = src.substring(i, j);
        final String lower = word.toLowerCase();
        int k = j;
        while (k < n && _isSpace(src.codeUnitAt(k))) {
          k++;
        }
        if (_cmakeControlKeywords.contains(lower)) {
          _add(buf, word, TokenKind.keyword);
        } else if (_cmakeCommands.contains(lower) || (k < n && src[k] == '(')) {
          _add(buf, word, TokenKind.function);
        } else {
          _add(buf, word, TokenKind.plain);
        }
        i = j;
        continue;
      }
      if (_isDigit(src.codeUnitAt(i))) {
        int j = i;
        while (j < n && (_isDigit(src.codeUnitAt(j)) || src[j] == '.')) {
          j++;
        }
        _add(buf, src.substring(i, j), TokenKind.number);
        i = j;
        continue;
      }
      _add(buf, c, '()'.contains(c) ? TokenKind.punctuation : TokenKind.plain);
      i++;
    }
    return buf.take();
  }

  static const Set<String> _cmakeControlKeywords = <String>{
    'if',
    'elseif',
    'else',
    'endif',
    'foreach',
    'endforeach',
    'while',
    'endwhile',
    'function',
    'endfunction',
    'macro',
    'endmacro',
    'return',
    'break',
    'continue',
    'true',
    'false',
    'on',
    'off',
    'and',
    'or',
    'not',
  };

  static const Set<String> _cmakeCommands = <String>{
    'include',
    'set',
    'unset',
    'option',
    'list',
    'string',
    'file',
    'message',
    'project',
    'cmake_minimum_required',
    'add_executable',
    'add_library',
    'add_subdirectory',
    'target_link_libraries',
    'target_include_directories',
    'target_compile_options',
    'target_compile_definitions',
    'target_sources',
    'find_package',
    'find_library',
    'find_path',
    'find_program',
    'install',
    'configure_file',
    'enable_testing',
    'add_test',
    'include_directories',
    'link_directories',
    'aux_source_directory',
    'set_target_properties',
    'add_custom_command',
    'add_custom_target',
    'add_definitions',
    'mark_as_advanced',
    'get_filename_component',
  };


  static List<HighlightSpan> _scanMake(String src) {
    final _Buf buf = _Buf();
    final List<String> lines = src.split('\n');

    for (int li = 0; li < lines.length; li++) {
      final String line = lines[li];
      if (li > 0) _add(buf, '\n', TokenKind.plain);
      if (line.isEmpty) continue;

      if (line.trimLeft().startsWith('#')) {
        _add(buf, line, TokenKind.comment);
        continue;
      }

      int i = 0;
      final bool recipe = line.startsWith('\t');
      if (recipe) {
        _add(buf, '\t', TokenKind.plain);
        i = 1;
      }

      while (i < line.length) {
        final String c = line[i];
        if (c == '#') {
          _add(buf, line.substring(i), TokenKind.comment);
          i = line.length;
          break;
        }
        if ((c == r'$' &&
            i + 1 < line.length &&
            (line[i + 1] == '(' || line[i + 1] == '{'))) {
          final String close = line[i + 1] == '(' ? ')' : '}';
          int end = line.indexOf(close, i + 2);
          end = end < 0 ? line.length : end + 1;
          _add(buf, line.substring(i, end), TokenKind.builtin);
          i = end;
          continue;
        }
        if (c == '"' || c == "'") {
          int q = line.indexOf(c, i + 1);
          q = q < 0 ? line.length : q + 1;
          _add(buf, line.substring(i, q), TokenKind.string);
          i = q;
          continue;
        }
        if (!recipe && _isAlpha(line.codeUnitAt(i))) {
          int j = i;
          while (j < line.length &&
              (_isIdentPart(line.codeUnitAt(j)) ||
                  line[j] == '-' ||
                  line[j] == '.' ||
                  line[j] == '/')) {
            j++;
          }
          final String word = line.substring(i, j);
          int k = j;
          while (k < line.length && line[k] == ' ') {
            k++;
          }
          final bool isTarget =
              k < line.length && (line[k] == ':' || line.startsWith('::', k));
          final bool isAssign =
              k < line.length &&
              (line[k] == '=' ||
                  line.startsWith(':=', k) ||
                  line.startsWith('?=', k) ||
                  line.startsWith('+=', k));
          if (isTarget) {
            _add(buf, word, TokenKind.function);
          } else if (isAssign) {
            _add(buf, word, TokenKind.property);
          } else if (_makeKeywords.contains(word)) {
            _add(buf, word, TokenKind.keyword);
          } else {
            _add(buf, word, TokenKind.plain);
          }
          i = j;
          continue;
        }
        if (line.startsWith(':=', i) ||
            line.startsWith('?=', i) ||
            line.startsWith('+=', i) ||
            line.startsWith('::', i)) {
          _add(buf, line.substring(i, i + 2), TokenKind.operator);
          i += 2;
          continue;
        }
        if (c == '=' || c == ':') {
          _add(buf, c, TokenKind.operator);
          i++;
          continue;
        }
        i++;
        _add(buf, c, TokenKind.plain);
      }
    }
    return buf.take();
  }

  static const Set<String> _makeKeywords = <String>{
    'include',
    '-include',
    'sinclude',
    'define',
    'endef',
    'ifeq',
    'ifneq',
    'ifdef',
    'ifndef',
    'else',
    'endif',
    'export',
    'unexport',
    'override',
    'vpath',
    'PHONY',
    'subst',
    'patsubst',
    'wildcard',
    'foreach',
    'call',
    'addprefix',
    'addsuffix',
    'filter',
    'filter-out',
    'shell',
    'abspath',
  };


  static final Map<CodeLanguage, _CodeProfile> _profiles =
      <CodeLanguage, _CodeProfile>{
        CodeLanguage.c: _CodeProfile(
          keywords: _cKeywords,
          types: _cTypes,
          lineComments: const <String>['//'],
          blockComments: true,
          preprocessor: true,
        ),
        CodeLanguage.cpp: _CodeProfile(
          keywords: _cKeywords.union(_cppKeywords),
          types: _cTypes.union(_cppTypes),
          lineComments: const <String>['//'],
          blockComments: true,
          preprocessor: true,
          annotations: true,
        ),
        CodeLanguage.python: _CodeProfile(
          keywords: _pythonKeywords,
          types: const <String>{
            'int',
            'float',
            'str',
            'bool',
            'bytes',
            'list',
            'dict',
            'set',
            'tuple',
            'object',
            'type',
            'complex',
          },
          builtins: _pythonBuiltins,
          lineComments: const <String>['#'],
          tripleQuotes: true,
          annotations: true,
        ),
        CodeLanguage.java: _CodeProfile(
          keywords: _javaKeywords,
          types: _javaTypes,
          lineComments: const <String>['//'],
          blockComments: true,
          annotations: true,
          tripleQuotes: true,
        ),
        CodeLanguage.javascript: _CodeProfile(
          keywords: _jsKeywords,
          types: _jsTypes,
          builtins: _jsBuiltins,
          lineComments: const <String>['//'],
          blockComments: true,
          backtick: true,
        ),
        CodeLanguage.typescript: _CodeProfile(
          keywords: _jsKeywords.union(_tsKeywords),
          types: _jsTypes.union(_tsTypes),
          builtins: _jsBuiltins,
          lineComments: const <String>['//'],
          blockComments: true,
          backtick: true,
          annotations: true,
        ),
        CodeLanguage.dart: _CodeProfile(
          keywords: _dartKeywords,
          types: _dartTypes,
          lineComments: const <String>['//'],
          blockComments: true,
          backtick: false,
          annotations: true,
        ),
        CodeLanguage.assembly: _CodeProfile(
          keywords: _asmKeywords,
          types: _asmRegisters,
          lineComments: const <String>[';'],
          labelAtLineStart: true,
        ),
        CodeLanguage.generic: _CodeProfile(
          keywords: const <String>{},
          types: const <String>{},
          lineComments: const <String>['//', '#'],
          blockComments: true,
          backtick: true,
        ),
      };

  static List<HighlightSpan> _scanCode(String src, _CodeProfile p) {
    final _Buf buf = _Buf();
    final int n = src.length;
    int i = 0;
    bool lineStart = true;

    while (i < n) {
      final String ch = src[i];
      final int code = src.codeUnitAt(i);

      if (ch == '\n') {
        _add(buf, ch, TokenKind.plain);
        i++;
        lineStart = true;
        continue;
      }

      bool commentHit = false;
      for (final String token in p.lineComments) {
        if (src.startsWith(token, i)) {
          int end = src.indexOf('\n', i);
          end = end < 0 ? n : end;
          _add(buf, src.substring(i, end), TokenKind.comment);
          i = end;
          commentHit = true;
          break;
        }
      }
      if (commentHit) continue;

      if (p.blockComments && src.startsWith('/*', i)) {
        int end = src.indexOf('*/', i + 2);
        end = end < 0 ? n : end + 2;
        _add(buf, src.substring(i, end), TokenKind.comment);
        i = end;
        continue;
      }

      if (p.preprocessor && ch == '#' && lineStart) {
        int end = src.indexOf('\n', i);
        end = end < 0 ? n : end;
        _add(buf, src.substring(i, end), TokenKind.macro);
        i = end;
        continue;
      }

      if (ch == '"' || ch == "'" || (p.backtick && ch == '`')) {
        final bool triple = p.tripleQuotes && src.startsWith(ch * 3, i);
        final String delimiter = triple ? ch * 3 : ch;
        int j = i + delimiter.length;
        while (j < n) {
          if (src[j] == '\\') {
            j += 2;
            continue;
          }
          if (src.startsWith(delimiter, j)) {
            j += delimiter.length;
            break;
          }
          if (!triple && src[j] == '\n') break;
          j++;
        }
        if (j > n) j = n;
        _add(buf, src.substring(i, j), TokenKind.string);
        i = j;
        lineStart = false;
        continue;
      }

      if (p.annotations &&
          ch == '@' &&
          i + 1 < n &&
          _isAlpha(src.codeUnitAt(i + 1))) {
        int j = i + 1;
        while (j < n && (_isIdentPart(src.codeUnitAt(j)) || src[j] == '.')) {
          j++;
        }
        _add(buf, src.substring(i, j), TokenKind.annotation);
        i = j;
        lineStart = false;
        continue;
      }

      if (_isDigit(code) ||
          (ch == '.' && i + 1 < n && _isDigit(src.codeUnitAt(i + 1)))) {
        int j = i;
        if (ch == '0' &&
            i + 1 < n &&
            (src[i + 1] == 'x' || src[i + 1] == 'X')) {
          j = i + 2;
          while (j < n && _isHex(src.codeUnitAt(j))) {
            j++;
          }
        } else if (ch == '0' &&
            i + 1 < n &&
            (src[i + 1] == 'b' || src[i + 1] == 'B')) {
          j = i + 2;
          while (j < n && (src[j] == '0' || src[j] == '1')) {
            j++;
          }
        } else {
          while (j < n && _isDigit(src.codeUnitAt(j))) {
            j++;
          }
          if (j < n && src[j] == '.') {
            j++;
            while (j < n && _isDigit(src.codeUnitAt(j))) {
              j++;
            }
          }
          if (j < n && (src[j] == 'e' || src[j] == 'E')) {
            j++;
            if (j < n && (src[j] == '+' || src[j] == '-')) j++;
            while (j < n && _isDigit(src.codeUnitAt(j))) {
              j++;
            }
          }
        }
        if (j < n &&
            'fFlLuU'.contains(src[j]) &&
            (j + 1 >= n || !_isIdentPart(src.codeUnitAt(j + 1)))) {
          j++;
        }
        _add(buf, src.substring(i, j), TokenKind.number);
        i = j;
        lineStart = false;
        continue;
      }

      if (_isAlpha(code)) {
        int j = i + 1;
        while (j < n && _isIdentPart(src.codeUnitAt(j))) {
          j++;
        }
        final String word = src.substring(i, j);
        TokenKind kind;
        if (p.keywords.contains(word)) {
          kind = TokenKind.keyword;
        } else if (p.types.contains(word)) {
          kind = TokenKind.type;
        } else if (p.builtins.contains(word)) {
          kind = TokenKind.builtin;
        } else if (p.labelAtLineStart && lineStart && j < n && src[j] == ':') {
          kind = TokenKind.function;
        } else {
          int k = j;
          while (k < n && _isSpace(src.codeUnitAt(k))) {
            k++;
          }
          kind = k < n && src[k] == '(' ? TokenKind.function : TokenKind.plain;
        }
        _add(buf, word, kind);
        i = j;
        lineStart = false;
        continue;
      }

      if ('(){}[],;:'.contains(ch)) {
        _add(buf, ch, TokenKind.punctuation);
      } else {
        _add(buf, ch, TokenKind.plain);
      }
      if (!_isSpace(code)) lineStart = false;
      i++;
    }
    return buf.take();
  }


  static const Set<String> _cKeywords = <String>{
    'auto',
    'break',
    'case',
    'const',
    'continue',
    'default',
    'do',
    'else',
    'enum',
    'extern',
    'for',
    'goto',
    'if',
    'inline',
    'register',
    'restrict',
    'return',
    'sizeof',
    'static',
    'struct',
    'switch',
    'typedef',
    'union',
    'volatile',
    'while',
    'define',
    'include',
    'ifdef',
    'ifndef',
    'endif',
    'pragma',
    '_Atomic',
    '_Bool',
    '_Complex',
    '_Static_assert',
    '_Thread_local',
    'alignas',
    'alignof',
    'static_assert',
    'thread_local',
  };

  static const Set<String> _cTypes = <String>{
    'void',
    'char',
    'short',
    'int',
    'long',
    'float',
    'double',
    'signed',
    'unsigned',
    'bool',
    'size_t',
    'ssize_t',
    'ptrdiff_t',
    'wchar_t',
    'int8_t',
    'int16_t',
    'int32_t',
    'int64_t',
    'uint8_t',
    'uint16_t',
    'uint32_t',
    'uint64_t',
    'intptr_t',
    'uintptr_t',
    'FILE',
    'va_list',
  };

  static const Set<String> _cppKeywords = <String>{
    'class',
    'namespace',
    'template',
    'typename',
    'public',
    'private',
    'protected',
    'virtual',
    'override',
    'final',
    'new',
    'delete',
    'this',
    'using',
    'friend',
    'operator',
    'explicit',
    'constexpr',
    'consteval',
    'constinit',
    'noexcept',
    'static_cast',
    'dynamic_cast',
    'reinterpret_cast',
    'const_cast',
    'try',
    'catch',
    'throw',
    'nullptr',
    'true',
    'false',
    'auto',
    'decltype',
    'co_await',
    'co_return',
    'co_yield',
    'concept',
    'requires',
    'module',
    'import',
    'export',
    'mutable',
    'and',
    'or',
    'not',
    'char8_t',
    'char16_t',
    'char32_t',
    'static_assert',
    'thread_local',
  };

  static const Set<String> _cppTypes = <String>{
    'string',
    'wstring',
    'vector',
    'array',
    'deque',
    'list',
    'forward_list',
    'map',
    'multimap',
    'set',
    'multiset',
    'unordered_map',
    'unordered_set',
    'stack',
    'queue',
    'priority_queue',
    'pair',
    'tuple',
    'optional',
    'variant',
    'any',
    'unique_ptr',
    'shared_ptr',
    'weak_ptr',
    'function',
    'string_view',
    'span',
    'filesystem',
    'ostream',
    'istream',
    'stringstream',
    'thread',
    'mutex',
    'atomic',
    'size_t',
    'int8_t',
    'int16_t',
    'int32_t',
    'int64_t',
    'uint8_t',
    'uint16_t',
    'uint32_t',
    'uint64_t',
  };

  static const Set<String> _pythonKeywords = <String>{
    'def',
    'class',
    'return',
    'if',
    'elif',
    'else',
    'for',
    'while',
    'in',
    'not',
    'and',
    'or',
    'is',
    'None',
    'True',
    'False',
    'import',
    'from',
    'as',
    'with',
    'try',
    'except',
    'finally',
    'raise',
    'lambda',
    'global',
    'nonlocal',
    'pass',
    'break',
    'continue',
    'yield',
    'async',
    'await',
    'assert',
    'del',
    'match',
    'case',
    'self',
    'cls',
  };

  static const Set<String> _pythonBuiltins = <String>{
    'print',
    'len',
    'range',
    'str',
    'int',
    'float',
    'bool',
    'list',
    'dict',
    'set',
    'tuple',
    'type',
    'isinstance',
    'issubclass',
    'open',
    'super',
    'enumerate',
    'zip',
    'map',
    'filter',
    'sum',
    'min',
    'max',
    'abs',
    'sorted',
    'reversed',
    'any',
    'all',
    'getattr',
    'setattr',
    'hasattr',
    'repr',
    'format',
    'input',
    'iter',
    'next',
    'id',
    'hash',
    'round',
    'divmod',
    'pow',
    'chr',
    'ord',
    'hex',
    'oct',
    'bin',
    'vars',
    'dir',
    '__init__',
    '__name__',
    '__main__',
    '__file__',
    '__str__',
    '__repr__',
  };

  static const Set<String> _javaKeywords = <String>{
    'abstract',
    'assert',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'default',
    'do',
    'else',
    'enum',
    'extends',
    'final',
    'finally',
    'for',
    'goto',
    'if',
    'implements',
    'import',
    'instanceof',
    'interface',
    'native',
    'new',
    'package',
    'private',
    'protected',
    'public',
    'return',
    'static',
    'strictfp',
    'super',
    'switch',
    'synchronized',
    'this',
    'throw',
    'throws',
    'transient',
    'try',
    'var',
    'volatile',
    'while',
    'record',
    'sealed',
    'permits',
    'yield',
    'true',
    'false',
    'null',
  };

  static const Set<String> _javaTypes = <String>{
    'boolean',
    'byte',
    'char',
    'double',
    'float',
    'int',
    'long',
    'short',
    'void',
    'String',
    'Integer',
    'Long',
    'Double',
    'Float',
    'Boolean',
    'Character',
    'Byte',
    'Short',
    'Object',
    'Class',
    'Number',
    'List',
    'Map',
    'Set',
    'Collection',
    'ArrayList',
    'LinkedList',
    'HashMap',
    'TreeMap',
    'HashSet',
    'TreeSet',
    'Optional',
    'Stream',
    'Arrays',
    'Collections',
    'StringBuilder',
    'System',
    'Math',
    'Thread',
    'Exception',
    'RuntimeException',
    'Override',
    'Deprecated',
    'SuppressWarnings',
  };

  static const Set<String> _jsKeywords = <String>{
    'var',
    'let',
    'const',
    'function',
    'return',
    'if',
    'else',
    'for',
    'while',
    'do',
    'switch',
    'case',
    'break',
    'continue',
    'new',
    'typeof',
    'instanceof',
    'in',
    'of',
    'class',
    'extends',
    'super',
    'this',
    'try',
    'catch',
    'finally',
    'throw',
    'async',
    'await',
    'yield',
    'import',
    'export',
    'from',
    'default',
    'delete',
    'void',
    'null',
    'undefined',
    'true',
    'false',
    'static',
    'get',
    'set',
    'debugger',
    'with',
  };

  static const Set<String> _jsTypes = <String>{
    'Object',
    'Array',
    'String',
    'Number',
    'Boolean',
    'Symbol',
    'BigInt',
    'Function',
    'Promise',
    'Map',
    'Set',
    'WeakMap',
    'WeakSet',
    'Date',
    'RegExp',
    'Error',
    'TypeError',
    'RangeError',
    'JSON',
    'Math',
    'Reflect',
    'Proxy',
    'ArrayBuffer',
    'Uint8Array',
    'Float32Array',
    'Int32Array',
  };

  static const Set<String> _jsBuiltins = <String>{
    'console',
    'window',
    'document',
    'globalThis',
    'process',
    'require',
    'module',
    'exports',
    '__dirname',
    '__filename',
    'setTimeout',
    'setInterval',
    'clearTimeout',
    'clearInterval',
    'fetch',
    'parseInt',
    'parseFloat',
    'isNaN',
    'isFinite',
    'encodeURIComponent',
    'decodeURIComponent',
    'Promise',
    'Symbol',
  };

  static const Set<String> _tsKeywords = <String>{
    'interface',
    'type',
    'enum',
    'implements',
    'namespace',
    'declare',
    'readonly',
    'abstract',
    'public',
    'private',
    'protected',
    'as',
    'satisfies',
    'keyof',
    'infer',
    'is',
    'asserts',
    'unique',
    'override',
    'module',
    'global',
    'require',
  };

  static const Set<String> _tsTypes = <String>{
    'any',
    'unknown',
    'never',
    'string',
    'number',
    'boolean',
    'object',
    'symbol',
    'bigint',
    'void',
    'Record',
    'Partial',
    'Required',
    'Readonly',
    'Pick',
    'Omit',
    'Exclude',
    'Extract',
    'NonNullable',
    'ReturnType',
    'Parameters',
    'Awaited',
    'Iterable',
    'AsyncIterable',
    'Iterator',
  };

  static const Set<String> _dartKeywords = <String>{
    'abstract',
    'as',
    'assert',
    'async',
    'await',
    'base',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'covariant',
    'default',
    'deferred',
    'do',
    'dynamic',
    'else',
    'enum',
    'export',
    'extends',
    'extension',
    'external',
    'factory',
    'false',
    'final',
    'finally',
    'for',
    'get',
    'hide',
    'if',
    'implements',
    'import',
    'in',
    'interface',
    'is',
    'late',
    'library',
    'mixin',
    'new',
    'null',
    'on',
    'operator',
    'part',
    'required',
    'rethrow',
    'return',
    'sealed',
    'set',
    'show',
    'static',
    'super',
    'switch',
    'sync',
    'this',
    'throw',
    'true',
    'try',
    'typedef',
    'var',
    'when',
    'while',
    'with',
    'yield',
  };

  static const Set<String> _dartTypes = <String>{
    'int',
    'double',
    'num',
    'String',
    'bool',
    'List',
    'Map',
    'Set',
    'Future',
    'Stream',
    'Iterable',
    'Object',
    'Function',
    'void',
    'Never',
    'Record',
    'Type',
    'Symbol',
    'Duration',
    'DateTime',
    'Uri',
    'RegExp',
    'Widget',
    'BuildContext',
    'State',
    'StatelessWidget',
    'StatefulWidget',
  };

  static const Set<String> _asmKeywords = <String>{
    'mov',
    'movzx',
    'movsx',
    'add',
    'sub',
    'mul',
    'imul',
    'div',
    'idiv',
    'inc',
    'dec',
    'cmp',
    'test',
    'jmp',
    'je',
    'jne',
    'jz',
    'jnz',
    'jg',
    'jge',
    'jl',
    'jle',
    'ja',
    'jae',
    'jb',
    'jbe',
    'call',
    'ret',
    'leave',
    'push',
    'pop',
    'pushad',
    'popad',
    'lea',
    'and',
    'or',
    'xor',
    'not',
    'neg',
    'shl',
    'shr',
    'sal',
    'sar',
    'rol',
    'ror',
    'nop',
    'int',
    'syscall',
    'sysenter',
    'enter',
    'loop',
    'xchg',
    'cwd',
    'cdq',
    'cqo',
    'rep',
    'movsb',
    'stosb',
    'lodsb',
    'section',
    'segment',
    'global',
    'globl',
    'extern',
    'db',
    'dw',
    'dd',
    'dq',
    'equ',
    'org',
    'bits',
    'default',
    'proc',
    'endp',
    'macro',
    'endm',
    'include',
    'align',
    'times',
    'byte',
    'word',
    'dword',
    'qword',
    'ptr',
    'offset',
    'near',
    'far',
  };

  static const Set<String> _asmRegisters = <String>{
    'eax',
    'ebx',
    'ecx',
    'edx',
    'esi',
    'edi',
    'ebp',
    'esp',
    'rax',
    'rbx',
    'rcx',
    'rdx',
    'rsi',
    'rdi',
    'rbp',
    'rsp',
    'rip',
    'eip',
    'ax',
    'bx',
    'cx',
    'dx',
    'al',
    'ah',
    'bl',
    'bh',
    'cl',
    'ch',
    'dl',
    'dh',
    'cs',
    'ds',
    'es',
    'fs',
    'gs',
    'ss',
    'r8',
    'r9',
    'r10',
    'r11',
    'r12',
    'r13',
    'r14',
    'r15',
    'xmm0',
    'xmm1',
    'xmm2',
    'xmm3',
    'ymm0',
    'ymm1',
    'zmm0',
  };
}

class _CodeProfile {
  final Set<String> keywords;
  final Set<String> types;
  final Set<String> builtins;
  final List<String> lineComments;
  final bool blockComments;
  final bool preprocessor;
  final bool annotations;
  final bool tripleQuotes;
  final bool backtick;
  final bool labelAtLineStart;

  const _CodeProfile({
    required this.keywords,
    required this.types,
    this.builtins = const <String>{},
    this.lineComments = const <String>[],
    this.blockComments = false,
    this.preprocessor = false,
    this.annotations = false,
    this.tripleQuotes = false,
    this.backtick = false,
    this.labelAtLineStart = false,
  });
}

class _Buf {
  final List<HighlightSpan> _items = <HighlightSpan>[];

  void add(String text, TokenKind kind) {
    if (text.isEmpty) return;
    if (_items.isNotEmpty && _items.last.kind == kind) {
      final HighlightSpan last = _items.removeLast();
      _items.add(HighlightSpan('${last.text}$text', kind));
      return;
    }
    _items.add(HighlightSpan(text, kind));
  }

  List<HighlightSpan> take() => _items;
}
