import 'dart:convert';
import 'dart:typed_data';

/// Letters of a word after this many bytes are not looked at.
const _longestWord = 64;

/// Calls [onWord] with a hash of each word in UTF-8 text, and where the word
/// starts and ends.
///
/// Words with the same meaning mostly get the same hash: the case, accents and
/// endings such as `-s`, `-ed` and `-ing` of Latin letters do not count.
void forEachWord(
  List<int> bytes,
  void Function(int hash, int start, int end) onWord, [
  int start = 0,
  int? end,
]) {
  final stop = end ?? bytes.length;
  final word = Uint8List(_longestWord + 8);
  var length = 0;
  var isPlain = true; // Only letters from a to z
  var wordStart = start;

  void add(int byte) {
    if (length < _longestWord) word[length++] = byte;
  }

  var i = start;
  while (i <= stop) {
    final byte = i < stop ? bytes[i] : 0x20;
    var size = 1;
    var isLetter = true;
    if (byte >= 0x61 && byte <= 0x7A) {
      if (length == 0) wordStart = i;
      add(byte);
    } else if (byte >= 0x41 && byte <= 0x5A) {
      if (length == 0) wordStart = i;
      add(byte | 0x20);
    } else if (byte >= 0x30 && byte <= 0x39 || byte == 0x5F) {
      if (length == 0) wordStart = i;
      add(byte);
      isPlain = false;
    } else if (byte < 0x80 || byte == 0xC2) {
      // Signs such as « and ° begin with C2.
      isLetter = false;
      if (byte == 0xC2) size = 2;
    } else if (byte == 0xE2 && i + 2 < stop && bytes[i + 1] == 0x80) {
      // Dashes, quotes and bullets begin with E2 80.
      isLetter = false;
      size = 3;
    } else {
      if (length == 0) wordStart = i;
      final base = byte >= 0xC3 && byte <= 0xC5 && i + 1 < stop
          ? _withoutAccent[(byte - 0xC3) * 64 + (bytes[i + 1] & 0x3F)]
          : null;
      if (base == null) {
        add(byte);
        isPlain = false;
      } else {
        base.codeUnits.forEach(add);
        size = 2;
      }
    }
    if (!isLetter && length > 0) {
      var wordEnd = i;
      if (length == 1 && isPlain) {
        // C++, C# and F# are words of their own.
        if (byte == 0x23) {
          add(0x23);
          wordEnd = i + 1;
        } else if (byte == 0x2B && i + 1 < stop && bytes[i + 1] == 0x2B) {
          add(0x2B);
          wordEnd = i + 2;
          size = 2;
        }
      }
      final hash = _hash(word, isPlain ? _stem(word, length) : length);
      onWord(_forms[hash] ?? hash, wordStart, wordEnd);
      length = 0;
      isPlain = true;
    }
    i += size;
  }
}

/// Calls [onWord] for the parts of the names in code between [start] and
/// [end], such as `create`, `remote` and `thread` for `CreateRemoteThread`.
void forEachPartOfNames(
  List<int> bytes,
  void Function(int hash) onWord, [
  int start = 0,
  int? end,
]) {
  final stop = end ?? bytes.length;
  bool isLower(int i) => bytes[i] >= 0x61 && bytes[i] <= 0x7A;
  bool isUpper(int i) => bytes[i] >= 0x41 && bytes[i] <= 0x5A;
  bool isPart(int i) => isLower(i) || isUpper(i);

  var i = start;
  while (i < stop) {
    if (!isPart(i)) {
      i++;
      continue;
    }
    final from = i++;
    // HTTPServer is made of HTTP and Server.
    if (isUpper(from) && i < stop && isUpper(i)) {
      while (i < stop && isUpper(i) && !(i + 1 < stop && isLower(i + 1))) {
        i++;
      }
    } else {
      while (i < stop && isLower(i)) {
        i++;
      }
    }
    bool joins(int at) =>
        at >= start && at < stop && (isPart(at) || bytes[at] == 0x5F);
    if (i - from > 1 && (joins(from - 1) || joins(i))) {
      forEachWord(bytes, (hash, _, _) => onWord(hash), from, i);
    }
  }
}

/// Words that say nothing about the subject of a text. They are in almost every
/// passage, so an index leaves them out.
final commonWords = {
  for (final word
      in 'a about all also am an and any anything are as at be been being but '
              'by can cannot could d did do does doing don done each either else '
              'even every everything for from get gets getting got had has have '
              'having he hello her here hers hey hi him his how however i if in '
              'into is isn it its itself just let like ll lot m many me more '
              'most much my myself need neither no nor not now of off ok okay on '
              'one only or other others our ours out over please quite rather re '
              'really s same say see she should show so some something such t '
              'tell than thank thanks that the their them then there these they '
              'thing things this those though to too up us use used uses using '
              've very want wants was way we well were what when where whether '
              'which while who whom whose why will with won would yes yet you '
              'your yours yourself'
          .split(' '))
    hashWord(word),
};

/// The hash that [forEachWord] gives to a word.
int hashWord(String word) {
  var result = 0;
  forEachWord(utf8.encode(word), (hash, _, _) => result = hash);
  return result;
}

int _hash(Uint8List word, int length) {
  var hash = 0x811C9DC5;
  for (var i = 0; i < length; i++) {
    hash = ((hash ^ word[i]) * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// Words with a form of their own, and other spellings.
final _forms = {
  for (final MapEntry(key: other, value: word) in const {
    'aluminium': 'aluminum',
    'analyses': 'analysis',
    'bacterium': 'bacteria',
    'children': 'child',
    'criteria': 'criterion',
    'defence': 'defense',
    'feet': 'foot',
    'fungi': 'fungus',
    'geese': 'goose',
    'grey': 'gray',
    'indices': 'index',
    'knives': 'knife',
    'leaves': 'leaf',
    'licence': 'license',
    'lives': 'life',
    'matrices': 'matrix',
    'men': 'man',
    'mice': 'mouse',
    'nuclei': 'nucleus',
    'offence': 'offense',
    'phenomena': 'phenomenon',
    'programme': 'program',
    'teeth': 'tooth',
    'vertices': 'vertex',
    'wives': 'wife',
    'wolves': 'wolf',
    'women': 'woman',
  }.entries)
    _hashOf(other): _hashOf(word),
};

int _hashOf(String text) {
  final word = Uint8List(text.length)..setAll(0, text.codeUnits);
  return _hash(word, _stem(word, word.length));
}

/// Words that only look as if they had an ending, and names that would become
/// another word without it.
final _complete = {
  for (final word
      in 'aids aws bios cors embed evening hundred lens mars morning news '
              'united windows'
          .split(' '))
    _hash(utf8.encode(word), word.length),
};

/// The length of [word] without endings. Changes the last letters if needed.
int _stem(Uint8List word, int length) {
  var n = length;
  bool endsWith(String ending) {
    if (n < ending.length) return false;
    for (var i = 0; i < ending.length; i++) {
      if (word[n - ending.length + i] != ending.codeUnitAt(i)) return false;
    }
    return true;
  }

  bool hasVowel(int end) {
    for (var i = 0; i < end; i++) {
      if (_isVowel(word[i]) || i > 0 && word[i] == 0x79) return true;
    }
    return false;
  }

  if (n < 4 || _complete.contains(_hash(word, n))) return n;
  if (endsWith('sses')) {
    n -= 2;
  } else if (n > 4 && (endsWith('ies') || endsWith('ied'))) {
    n -= 2;
    word[n - 1] = 0x79;
  } else if (endsWith('s') && !const [0x73, 0x75, 0x69].contains(word[n - 2])) {
    // Not for class, status and analysis
    n--;
  }

  final ending = endsWith('ing')
      ? 3
      : endsWith('ed') && !endsWith('eed')
      ? 2
      : 0;
  if (ending > 0 && n - ending >= 3 && hasVowel(n - ending)) {
    n -= ending;
    final last = word[n - 1];
    // Debugging is about to debug, but filling is about to fill.
    if (n > 3 &&
        last == word[n - 2] &&
        !_isVowel(last) &&
        !const [0x6C, 0x73, 0x7A].contains(last)) {
      n--;
    }
  } else if (n > 5 && (endsWith('tion') || endsWith('sion'))) {
    n -= 3;
  } else if (n > 5 && endsWith('ly')) {
    n -= 2;
  }

  // Centre and center, colour and color, travelled and traveled, organisation
  // and organization
  if (n > 4 && (endsWith('tre') || endsWith('bre'))) {
    word[n - 2] = 0x65;
    word[n - 1] = 0x72;
  }
  if (n > 3 && word[n - 1] == 0x65) n--;
  if (n > 5 && endsWith('our')) {
    n--;
    word[n - 1] = 0x72;
  } else if (n > 5 && endsWith('ll')) {
    n--;
  } else if (n > 5 && (endsWith('iz') || endsWith('yz'))) {
    word[n - 1] = 0x73;
  } else if (n > 6 && endsWith('izat')) {
    word[n - 3] = 0x73;
  }
  return n;
}

bool _isVowel(int letter) =>
    const [0x61, 0x65, 0x69, 0x6F, 0x75].contains(letter);

/// What the letters from À to ſ are without their accents, in lower case.
final List<String?> _withoutAccent = () {
  const letters = {
    'a': 'ÀÁÂÃÄÅàáâãäåĀāĂăĄą',
    'ae': 'Ææ',
    'c': 'ÇçĆćĈĉĊċČč',
    'd': 'ĎďĐđÐð',
    'e': 'ÈÉÊËèéêëĒēĔĕĖėĘęĚě',
    'g': 'ĜĝĞğĠġĢģ',
    'h': 'ĤĥĦħ',
    'i': 'ÌÍÎÏìíîïĨĩĪīĬĭĮįİı',
    'j': 'Ĵĵ',
    'k': 'Ķķĸ',
    'l': 'ĹĺĻļĽľĿŀŁł',
    'n': 'ÑñŃńŅņŇňŉŊŋ',
    'o': 'ÒÓÔÕÖØòóôõöøŌōŎŏŐő',
    'oe': 'Œœ',
    'r': 'ŔŕŖŗŘř',
    's': 'ŚśŜŝŞşŠšſ',
    'ss': 'ß',
    't': 'ŢţŤťŦŧ',
    'th': 'Þþ',
    'u': 'ÙÚÛÜùúûüŨũŪūŬŭŮůŰűŲų',
    'w': 'Ŵŵ',
    'y': 'ÝýÿŶŷŸ',
    'z': 'ŹźŻżŽž',
  };
  // UTF-8 writes them as C3 80 to C5 BF.
  final result = List<String?>.filled(3 * 64, null);
  letters.forEach((base, accented) {
    for (final letter in accented.runes) {
      result[letter - 0xC0] = base;
    }
  });
  return result;
}();
