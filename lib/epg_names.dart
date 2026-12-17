/// Lectura de nombres de canal, portada de la app de Roku (epg_config.brs):
/// entiende nombres "disfrazados" muy comunes en listas IPTV (E$PN, HBO F@M1LY,
/// CIⓃECAⓃAL, STⓐRZ, SOUTH€AST, L@L!g@TV, T|N|T SERIES, MTV R0ck...), separa
/// "CINE | A&E HD" y compara tambien nombres abreviados o con letras cambiadas.
/// Se usa en el hilo principal y en el hilo que lee la guia (no depende de Flutter).

const _stop = {
  'hd', 'fhd', 'sd', 'uhd', '4k', 'latino', 'latinoamerica', 'latam', 'mexico',
  'mx', 'usa', 'us', 'hevc', 'raw', 'canal', 'mex', 'arg', 'chi', 'col', 'per',
  'ch', 'dtv', 'dth', 'ott', 'op1', 'op2', 'op3', 'op4', '720p', '1080p',
  'test', 'channel',
};

final _rxBr = RegExp(r'\([^)]*\)|\[[^\]]*\]');
final _rxNon = RegExp(r'[^a-z0-9]+');

/// Codigo Unicode -> letra o digito normal (los del Roku + simbolos extra).
const Map<int, String> _fancy = {
  161: 'i',
  178: '2',
  179: '3',
  185: '1',
  192: 'a',
  193: 'a',
  194: 'a',
  195: 'a',
  196: 'a',
  197: 'a',
  198: 'ae',
  199: 'c',
  200: 'e',
  201: 'e',
  202: 'e',
  203: 'e',
  204: 'i',
  205: 'i',
  206: 'i',
  207: 'i',
  209: 'n',
  210: 'o',
  211: 'o',
  212: 'o',
  213: 'o',
  214: 'o',
  216: 'o',
  217: 'u',
  218: 'u',
  219: 'u',
  220: 'u',
  221: 'y',
  222: 'p',
  223: 'ss',
  224: 'a',
  225: 'a',
  226: 'a',
  227: 'a',
  228: 'a',
  229: 'a',
  230: 'ae',
  231: 'c',
  232: 'e',
  233: 'e',
  234: 'e',
  235: 'e',
  236: 'i',
  237: 'i',
  238: 'i',
  239: 'i',
  240: 'd',
  241: 'n',
  242: 'o',
  243: 'o',
  244: 'o',
  245: 'o',
  246: 'o',
  248: 'o',
  249: 'u',
  250: 'u',
  251: 'u',
  252: 'u',
  253: 'y',
  254: 'p',
  255: 'y',
  272: 'd',
  273: 'd',
  294: 'h',
  295: 'h',
  305: 'i',
  321: 'l',
  322: 'l',
  358: 't',
  359: 't',
  384: 'b',
  390: 'c',
  400: 'e',
  402: 'f',
  427: 't',
  477: 'e',
  579: 'b',
  593: 'a',
  596: 'c',
  609: 'g',
  610: 'g',
  618: 'i',
  628: 'n',
  640: 'r',
  655: 'y',
  665: 'b',
  668: 'h',
  671: 'l',
  913: 'a',
  914: 'b',
  916: 'a',
  917: 'e',
  919: 'h',
  921: 'i',
  922: 'k',
  923: 'a',
  924: 'm',
  925: 'n',
  927: 'o',
  929: 'p',
  931: 'e',
  932: 't',
  933: 'y',
  935: 'x',
  937: 'o',
  945: 'a',
  948: 'd',
  952: 'o',
  953: 'i',
  954: 'k',
  956: 'u',
  957: 'v',
  959: 'o',
  961: 'p',
  962: 's',
  963: 'o',
  964: 't',
  965: 'u',
  967: 'x',
  1029: 's',
  1030: 'i',
  1031: 'i',
  1032: 'j',
  1035: 'h',
  1040: 'a',
  1042: 'b',
  1045: 'e',
  1050: 'k',
  1052: 'm',
  1053: 'h',
  1054: 'o',
  1056: 'p',
  1057: 'c',
  1058: 't',
  1059: 'y',
  1061: 'x',
  1072: 'a',
  1077: 'e',
  1086: 'o',
  1088: 'p',
  1089: 'c',
  1091: 'y',
  1093: 'x',
  1109: 's',
  1110: 'i',
  1111: 'i',
  1112: 'j',
  1115: 'h',
  7424: 'a',
  7427: 'b',
  7428: 'c',
  7429: 'd',
  7431: 'e',
  7434: 'j',
  7435: 'k',
  7437: 'm',
  7439: 'o',
  7448: 'p',
  7451: 't',
  7452: 'u',
  7456: 'v',
  7457: 'w',
  7458: 'z',
  7468: 'a',
  7470: 'b',
  7472: 'd',
  7473: 'e',
  7475: 'g',
  7476: 'h',
  7477: 'i',
  7478: 'j',
  7479: 'k',
  7480: 'l',
  7481: 'm',
  7482: 'n',
  7484: 'o',
  7486: 'p',
  7487: 'r',
  7488: 't',
  7489: 'u',
  7490: 'w',
  8304: '0',
  8305: 'i',
  8308: '4',
  8309: '5',
  8310: '6',
  8311: '7',
  8312: '8',
  8313: '9',
  8319: 'n',
  8320: '0',
  8321: '1',
  8322: '2',
  8323: '3',
  8324: '4',
  8325: '5',
  8326: '6',
  8327: '7',
  8328: '8',
  8329: '9',
  8450: 'c',
  8458: 'g',
  8459: 'h',
  8460: 'h',
  8461: 'h',
  8462: 'h',
  8464: 'i',
  8465: 'i',
  8466: 'l',
  8469: 'n',
  8473: 'p',
  8474: 'q',
  8475: 'r',
  8476: 'r',
  8477: 'r',
  8484: 'z',
  8488: 'z',
  8492: 'b',
  8493: 'c',
  8495: 'e',
  8496: 'e',
  8497: 'f',
  8499: 'm',
  8500: 'o',
  11389: 'v',
  42800: 'f',
  42801: 's',
  65296: '0',
  65297: '1',
  65298: '2',
  65299: '3',
  65300: '4',
  65301: '5',
  65302: '6',
  65303: '7',
  65304: '8',
  65305: '9',
  65312: 'a'
};

String _chr(int c) => String.fromCharCode(c);

/// null = no se conoce (se deja igual); '' = se ignora (marcas combinantes, ancho cero).
String? _foldRune(int c) {
  if (c >= 9398 && c <= 9423) return _chr(c - 9398 + 97); // Ⓐ-Ⓩ
  if (c >= 9424 && c <= 9449) return _chr(c - 9424 + 97); // ⓐ-ⓩ
  if (c == 9450) return 'o'; // ⓪
  if (c >= 9312 && c <= 9320) return _chr(c - 9312 + 49); // ①-⑨
  if (c >= 9372 && c <= 9397) return _chr(c - 9372 + 97); // ⒜-⒵
  if (c >= 65313 && c <= 65338) return _chr(c - 65313 + 97); // Ａ-Ｚ
  if (c >= 65345 && c <= 65370) return _chr(c - 65345 + 97); // ａ-ｚ
  if (c >= 127280 && c <= 127305) return _chr(c - 127280 + 97); // 🄰
  if (c >= 127312 && c <= 127337) return _chr(c - 127312 + 97); // 🅐
  if (c >= 127344 && c <= 127369) return _chr(c - 127344 + 97); // 🅰
  if (c >= 127462 && c <= 127487) return _chr(c - 127462 + 97); // 🇦
  if (c == 8364 || c == 949) return 'e'; // € ε
  if (c == 616) return 'i';
  if ((c >= 768 && c <= 879) ||
      (c >= 8400 && c <= 8447) ||
      (c >= 65056 && c <= 65071) ||
      (c >= 8203 && c <= 8207) ||
      c == 65279 ||
      c == 173) {
    return '';
  }
  final m = _fancy[c];
  if (m != null) return m;
  // letras y numeros matematicos (negrita, cursiva, script, fraktur, doble trazo, sans, mono)
  if (c >= 119808 && c < 120484) {
    var k = (c - 119808) % 52;
    if (k >= 26) k -= 26;
    return _chr(97 + k);
  }
  if (c >= 120782 && c <= 120831) return _chr(48 + (c - 120782) % 10);
  return null;
}

/// Pasa letras "disfrazadas" a normales ANTES de comparar. Si el nombre es
/// ASCII puro y sin "!", se devuelve igual (camino rapido).
String epgFoldFancy(String s) {
  var needs = s.contains('!');
  if (!needs) {
    for (final r in s.runes) {
      if (r > 127) {
        needs = true;
        break;
      }
    }
  }
  if (!needs) return s;
  final runes = s.runes.toList();
  final n = runes.length;
  bool isLet(int c) => (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 64;
  final out = StringBuffer();
  for (var i = 0; i < n; i++) {
    final c = runes[i];
    if (c > 127) {
      final rep = _foldRune(c);
      if (rep == null) {
        out.writeCharCode(c);
      } else {
        out.write(rep);
      }
    } else if (c == 33) {
      if (i > 0 && i < n - 1 && (isLet(runes[i - 1]) || isLet(runes[i + 1]))) {
        out.write('i'); // L@L!g@TV -> lalig...
      } else {
        out.writeCharCode(c);
      }
    } else {
      out.writeCharCode(c);
    }
  }
  return out.toString();
}

/// "T|N|T SERIES DTV" -> "TNT SERIES DTV". Las barras que separan LETRAS
/// SUELTAS son adorno, no separadores de categoria ("CINE | HBO" no se toca).
String _joinBarLetters(String t) {
  if (!t.contains('|')) return t;
  final pieces = t.split('|');
  final n = pieces.length;
  if (n < 3) return t;
  var run = 0;
  var i = n - 2;
  while (i >= 0) {
    if (pieces[i].trim().length == 1) {
      run++;
      i--;
    } else {
      break;
    }
  }
  if (run < 2) return t;
  final glue = StringBuffer();
  for (var j = n - 1 - run; j <= n - 2; j++) {
    glue.write(pieces[j].trim());
  }
  glue.write(pieces[n - 1].trim());
  final prefix = StringBuffer();
  for (var j = 0; j <= n - 2 - run; j++) {
    prefix
      ..write(pieces[j])
      ..write('|');
  }
  return prefix.toString() + glue.toString();
}

/// Numeros metidos ENTRE letras (r0ck, xtr1m3, fam1ly) = letras disfrazadas:
/// 0->o 1->i 3->e 4->a 5->s 7->t 8->b 9->g. Los numeros al final (hbo2) o
/// separados (HBO 2) NO se tocan.
String _deLeet(String w) {
  final n = w.length;
  if (n < 4) return w;
  if (w.startsWith('tv')) return w;
  if (w.contains('4k')) return w;
  var inner = false;
  for (var i = 1; i < n - 1; i++) {
    final c = w.codeUnitAt(i);
    if (c >= 48 && c <= 57) {
      final p = w.codeUnitAt(i - 1);
      final q = w.codeUnitAt(i + 1);
      if (p >= 97 && p <= 122 && q >= 97 && q <= 122) {
        inner = true;
        break;
      }
    }
  }
  if (!inner) return w;
  const map = {'0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't', '8': 'b', '9': 'g'};
  final out = StringBuffer();
  for (var i = 0; i < n; i++) {
    final ch = w[i];
    out.write(map[ch] ?? ch);
  }
  return out.toString();
}

/// Clave "suelta" de un nombre de canal: sin acentos, sin lo que va entre
/// ( ) o [ ], sin signos, sin palabras de calidad/region (HD, FHD, LATINO, MX...)
/// y todo pegado. "A&E (Latin America)" -> "ae". Devuelve '' si queda muy corto.
String epgLooseKey(String s) {
  var t = epgFoldFancy(s.toLowerCase());
  t = t.replaceAll(_rxBr, ' ');
  const from = 'áéíóúüñ';
  const to = 'aeiouun';
  for (var i = 0; i < from.length; i++) {
    t = t.replaceAll(from[i], to[i]);
  }
  t = _joinBarLetters(t);
  t = t.replaceAll(r'$', 's').replaceAll('@', 'a').replaceAll('c1nemax', 'cinemax');
  t = t.replaceAll(_rxNon, ' ');
  final out = StringBuffer();
  for (final piece in t.split(' ')) {
    if (piece.isEmpty) continue;
    final wd = _deLeet(piece);
    if (!_stop.contains(wd)) out.write(wd);
  }
  final r = out.toString();
  return r.length < 2 ? '' : r;
}

/// Parte el nombre por CUALQUIER separador ("|", "/", ":", "-", "»", "•"...)
/// y devuelve los pedazos del ultimo al primero; el PRIMER pedazo
/// (categoria/numero/pais: "CINE", "01", "MX") se descarta.
List<String> epgNameParts(String t) {
  final out = <String>[];
  var x = _joinBarLetters(t);
  const seps = ['¦', '│', '/', '»', '›', '>', '•', '·', ':', ' - ', ' – ', ' — ', '‹', '«', '→', '▶', '►', '∙', '※'];
  for (final sp in seps) {
    x = x.replaceAll(sp, '|');
  }
  if (!x.contains('|')) return out;
  final pieces = x.split('|');
  for (var i = pieces.length - 1; i >= 1; i--) {
    final p = pieces[i].trim();
    if (p.isNotEmpty) out.add(p);
  }
  return out;
}

/// Todas las claves de un nombre: el completo y cada pedazo.
List<String> epgChannelKeys(String name) {
  final keys = <String>[];
  final k0 = epgLooseKey(name);
  if (k0.isNotEmpty) keys.add(k0);
  for (final part in epgNameParts(name)) {
    final k = epgLooseKey(part);
    if (k.isNotEmpty && !keys.contains(k)) keys.add(k);
  }
  return keys;
}

// ---- Coincidencia aproximada (nombres abreviados o con letras cambiadas) ----
// a = clave del canal de la LISTA, b = clave de un canal de la GUIA.
// -1 si no se parecen, o un puntaje (menor = mejor). Nunca mezcla numeros
// distintos: espn2 NO se parece a espn3.
String _numSuffix(String a) {
  var i = a.length;
  while (i >= 1) {
    final c = a.codeUnitAt(i - 1);
    if (c < 48 || c > 57) break;
    i--;
  }
  return a.substring(i);
}

bool _isSubsequence(String s, String l) {
  final ls = s.length;
  var i = 0;
  for (var j = 0; j < l.length; j++) {
    if (l[j] == s[i]) {
      i++;
      if (i >= ls) return true;
    }
  }
  return false;
}

int epgFuzzyScore(String a, String b) {
  if (a == b) return 0;
  final la = a.length;
  final lb = b.length;
  if (la < 4) return -1;
  if (la > lb) return -1;
  if (la * 10 < lb * 6) return -1;
  if (a[0] != b[0]) return -1;
  if (_numSuffix(a) != _numSuffix(b)) return -1;
  if (la == lb) {
    final maxBad = la >= 9 ? 2 : 1;
    var bad = 0;
    for (var i = 0; i < la; i++) {
      final x = a[i];
      if (x != b[i]) {
        if (!'oiaegstb'.contains(x)) return -1;
        bad++;
        if (bad > maxBad) return -1;
      }
    }
    if (la < 5) return -1;
    return bad * 3;
  }
  if (a[la - 1] != b[lb - 1]) {
    if (!b.startsWith(a)) return -1;
  }
  if (!_isSubsequence(a, b)) return -1;
  return 1 + (lb - la);
}

/// Abreviaturas que no se pueden adivinar por letras (nombre muy corto).
String epgFuzzyAlias(String a) {
  if (a == 'ci' || a == 'cl') return 'clan';
  return '';
}

// ---------------- Buscador de canales (tolerante) ----------------

/// Texto para buscar: minusculas, sin acentos ni signos; letras "disfrazadas"
/// (E$PN, SOUTH€AST, ⓃⒾⒸⓀ...) pasan a normales.
String searchNorm(String s) {
  var t = epgFoldFancy(s.toLowerCase());
  const from = 'áéíóúüñ';
  const to = 'aeiouun';
  for (var i = 0; i < from.length; i++) {
    t = t.replaceAll(from[i], to[i]);
  }
  t = t.replaceAll(r'$', 's').replaceAll('@', 'a');
  return t.replaceAll(_rxNon, ' ').trim();
}

int _lev(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    cur[0] = i;
    var rowMin = cur[0];
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var v = prev[j - 1] + cost;
      if (prev[j] + 1 < v) v = prev[j] + 1;
      if (cur[j - 1] + 1 < v) v = cur[j - 1] + 1;
      cur[j] = v;
      if (v < rowMin) rowMin = v;
    }
    if (rowMin > max) return max + 1;
    prev = cur;
  }
  return prev[b.length];
}

class ChannelSearch {
  final String q;
  final List<String> words;
  final String compact;
  final String loose;
  ChannelSearch._(this.q, this.words, this.compact, this.loose);

  factory ChannelSearch(String raw) {
    final q = searchNorm(raw);
    return ChannelSearch._(q, q.isEmpty ? <String>[] : q.split(' '),
        q.replaceAll(' ', ''), epgLooseKey(raw));
  }

  /// Coincide si estan todas las palabras (en cualquier orden y sin importar
  /// mayusculas/acentos), o escrito pegado ("hbofamily"), o por nombre "suelto".
  bool matches(String name, String nameLoose) {
    if (q.isEmpty) return true;
    var all = true;
    for (final w in words) {
      if (!name.contains(w)) {
        all = false;
        break;
      }
    }
    if (all) return true;
    if (compact.length >= 2 && name.replaceAll(' ', '').contains(compact)) {
      return true;
    }
    return loose.length >= 2 && nameLoose.contains(loose);
  }

  /// Si no hubo resultados: tolera una o dos letras mal escritas o faltantes.
  bool fuzzy(String name) {
    if (words.isEmpty) return false;
    final toks = name.split(' ');
    for (final w in words) {
      if (w.length < 3) {
        if (!name.contains(w)) return false;
        continue;
      }
      final max = w.length >= 7 ? 2 : 1;
      var ok = false;
      for (final t in toks) {
        if (t.isEmpty) continue;
        final head = t.length > w.length ? t.substring(0, w.length) : t;
        if (_lev(w, head, max) <= max || _lev(w, t, max) <= max) {
          ok = true;
          break;
        }
      }
      if (!ok) return false;
    }
    return true;
  }

  /// Menor = mejor: primero los nombres que empiezan igual que lo escrito.
  int rank(String name) {
    if (name.startsWith(q)) return 0;
    final i = name.indexOf(words.first);
    return i < 0 ? 999 : 1 + i;
  }
}
