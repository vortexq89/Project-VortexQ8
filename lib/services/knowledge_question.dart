import 'dart:convert';
import 'dart:math';

import 'knowledge_words.dart';

/// A word of a question that is looked up.
class QuestionWord {
  /// How it is written, in lower case.
  final String text;
  final int hash;

  /// Whether it is written like a name in code, such as `CreateFile`.
  final bool isCode;

  /// Its place in the question, counted in words.
  final int position;

  /// Words about the request, such as `example`, and numbers do not make a
  /// passage fit. They only help to choose between passages.
  final bool isSubject;

  /// The words of its long form, such as `world of warcraft` for `wow`. A
  /// passage with all of them also has this word.
  final List<int> longForm;

  /// The word that it makes with the word before or after it, or 0. Some write
  /// `web socket` and others `websocket`.
  final int joined;

  const QuestionWord(
    this.text,
    this.hash,
    this.position, {
    this.isSubject = true,
    this.isCode = false,
    this.longForm = const [],
    this.joined = 0,
  });

  bool matches(int hash) =>
      hash == this.hash || hash == joined || longForm.contains(hash);

  QuestionWord _with({int? hash, int? joined}) => QuestionWord(
    text,
    hash ?? this.hash,
    position,
    isSubject: isSubject,
    isCode: isCode,
    longForm: longForm,
    joined: joined ?? this.joined,
  );

  /// The same word with another spelling.
  QuestionWord writtenAs(int hash) => _with(hash: hash);
}

/// What a question is about.
class KnowledgeQuestion {
  final List<QuestionWord> words;

  /// Whether it asks what something is, so that the start of a page about it
  /// is a good answer.
  final bool asksWhatItIs;

  /// The two things that it compares, or empty.
  final List<KnowledgeQuestion> compared;

  const KnowledgeQuestion(
    this.words, {
    this.asksWhatItIs = false,
    this.compared = const [],
  });

  /// What someone types to find a page, such as `photosynthesis`.
  factory KnowledgeQuestion.forWords(String words) {
    final reader = _Reader(hasFiles: false)..read(words);
    return KnowledgeQuestion(reader.words, asksWhatItIs: true);
  }

  /// Whether [question] has no subject of its own, as in "Make it shorter", and
  /// goes on with the one before it.
  static bool goesOn(String question) {
    final reader = _Reader(hasFiles: true)..read(question);
    return reader.subjects == 0 ||
        reader.subjects < _fewWords && (reader.pointsBack || reader.links);
  }

  /// Whether [question] asks for something made up, or is only small talk.
  static bool needsNoFacts(String question) => question.contains(_makesUp);

  /// The ways to understand [question], the most likely one first.
  ///
  /// "How do I remove it?" is only understood with the questions [earlier] in
  /// the chat, and "When was he born?" with the last [answer]. When the chat
  /// [hasFiles], "What is the main point?" is about them.
  static List<KnowledgeQuestion> readings(
    String question, {
    List<String> earlier = const [],
    String answer = '',
    bool hasFiles = false,
  }) {
    if (question.contains(_makesUp)) return const [];
    final own = _Reader(hasFiles: hasFiles)..read(question);
    final subjects = own.subjects;
    if (subjects == 0) return const [];
    // One word is rarely a subject in a chat about a file, as in "Is it safe?"
    final fewest = hasFiles && !question.contains(_nameInCode) ? 2 : 1;
    final asksWhatItIs = question.trimLeft().contains(_asksWhatItIs);

    final (asked, background) = _split(question);
    final main = _Reader(hasFiles: hasFiles)
      ..knowsPerson = own.knowsPerson
      ..read(asked);
    final hasMain =
        background.isNotEmpty && main.subjects >= _fewWords && !main.needsMore;
    if (hasMain) main.readBackground(background);

    final all = _Reader(hasFiles: hasFiles)..read(question);
    for (final text in earlier.reversed) {
      if (all.subjects >= _fewWords) break;
      all.read(text);
    }
    if (subjects < _fewWords || own.needsMore) {
      if (all.subjects == subjects) {
        all.readBackground(earlier.lastOrNull ?? '');
      }
      all.readBackground(_namesIn(answer));
    }

    final match = _compares.firstMatch(question);
    final compared = [
      if (match != null)
        for (final group in match.groups([1, 2, 3, 4, 5, 6]).nonNulls)
          _Reader(hasFiles: hasFiles, isPart: true)..read(group),
    ];
    final alone = KnowledgeQuestion(
      own.words,
      asksWhatItIs: asksWhatItIs,
      compared: [
        if (compared.every((part) => part.subjects > 0))
          for (final part in compared)
            KnowledgeQuestion(part.words, asksWhatItIs: true),
      ],
    );
    final together = KnowledgeQuestion(all.words);
    final mayPointBack = own.pointsBack || own.links;
    return [
      if (hasMain)
        KnowledgeQuestion(
          main.words,
          asksWhatItIs: asked.contains(_asksWhatItIs),
        ),
      if (!mayPointBack && subjects >= fewest) alone,
      if (all.words.length > own.words.length) together,
      if (mayPointBack &&
          subjects >= fewest &&
          (!own.pointsBack || all.subjects == subjects))
        alone,
    ];
  }
}

/// Takes a message apart into what is asked and what is only told, as in "I got
/// an old laptop. Which Linux runs well on old computers?".
(String asked, String background) _split(String message) {
  final asked = <String>[];
  final told = <String>[];
  for (final sentence
      in message.replaceAll(_code, ' ').trim().split(_endOfSentence)) {
    (sentence.contains(_asks) ? asked : told).add(sentence);
  }
  return asked.isEmpty ? (message, '') : (asked.join(' '), told.join(' '));
}

/// The names at the start of an answer, such as `Canberra`. The next question is
/// often about one of them.
String _namesIn(String answer) {
  final text = answer.replaceAll(_code, ' ');
  return _name
      .allMatches(text.substring(0, min(text.length, 300)))
      .map((match) => match[0])
      .join(' ');
}

final _name = RegExp(r'\b\p{Lu}[\p{L}\d]{2,}', unicode: true);
final _endOfSentence = RegExp(r'(?<=[.!?])\s+|\n+');
final _asks = RegExp(
  r'\?\W*$|^\W*(?:(?:please|can you|could you) )?(?:compare|describe|explain|'
  r'find|fix|give|help|how|list|make|show|tell|what|which|who|why|write)\b',
  caseSensitive: false,
);

/// A question with fewer words about its subject is looked up together with the
/// question before it.
const _fewWords = 3;

/// More words than this are not looked up. They would take a lot of memory.
const _maxWords = 32;

/// People write what they want at the start or at the end of a long message.
const _longestPart = 400;

class _Reader {
  final bool hasFiles;

  /// Whether it only reads the name of something, such as `Go`.
  final bool isPart;
  final words = <QuestionWord>[];
  var subjects = 0;

  /// Whether it has words such as `it`, which was named earlier.
  var pointsBack = false;

  /// The same without `that`, which mostly begins a new part in a longer
  /// question.
  var needsMore = false;

  /// Whether it says who `he` or `she` is, as in "My son wants to know …".
  var knowsPerson = false;

  /// Whether it has words such as `also`, which often go on with a subject.
  var links = false;
  var _position = 0;

  var _isBackground = false;

  _Reader({required this.hasFiles, this.isPart = false});

  /// Reads what is told around a question. It only helps to choose between the
  /// pages that fit.
  void readBackground(String text) {
    _isBackground = true;
    read(text);
    _isBackground = false;
  }

  void read(String text) {
    var question = text.replaceAll(_code, ' ');
    if (question.trim().length < 12) question = text;
    if (question.length > 2 * _longestPart) {
      question =
          '${question.substring(0, _longestPart)} \n '
          '${question.substring(question.length - _longestPart)}';
    }
    question = question.replaceAll(_aboutTheAnswer, ' ');
    if (!_isBackground && question.contains(_pointsToPlace)) {
      pointsBack = true;
      needsMore = true;
    }
    if (question.contains(_whatAbout)) links = true;

    final bytes = utf8.encode(question);
    final known = {for (final word in words) word.hash};
    var lastText = '';
    var lastPosition = -1;
    var isMine = false;
    void look(int hash, int start, int end) {
      _position++;
      if (commonWords.contains(hash)) {
        if (_pointers.contains(hash) ||
            !knowsPerson && _pointersToPerson.contains(hash)) {
          pointsBack = true;
          needsMore |= hash != _that;
        }
        links |= _links.contains(hash);
        return;
      }
      final isMyPerson = isMine && _people.contains(hash);
      knowsPerson |= isMyPerson;
      if (words.length >= _maxWords || !known.add(hash)) return;
      final written = utf8.decode(
        bytes.sublist(start, end),
        allowMalformed: true,
      );
      final text = written.toLowerCase();
      final isSubject =
          // Go is also a language.
          (!_aboutRequests.contains(hash) ||
              text == 'go' &&
                  bytes[start] == 0x47 &&
                  (isPart || _position > 1)) &&
          !_isBackground &&
          !isMyPerson &&
          !(hasFiles && _aboutFiles.contains(hash)) &&
          !text.contains(_smallNumber) &&
          (text.length > 1 || text == 'c' || text == 'r');
      if (isSubject) subjects++;

      var joined = 0;
      if (lastPosition == _position - 1) {
        joined = hashWord('$lastText$text');
        final last = words.removeLast();
        words.add(last.joined == 0 ? last._with(joined: joined) : last);
      }
      words.add(
        QuestionWord(
          text,
          hash,
          _position,
          isSubject: isSubject,
          isCode: written.contains(_nameInCode),
          longForm: _longForms[hash] ?? const [],
          joined: joined,
        ),
      );
      lastText = text;
      lastPosition = _position;
    }

    forEachWord(bytes, (hash, start, end) {
      look(hash, start, end);
      isMine = _mine.contains(hash);
    });
    _shorten();
    _position += 100;
  }

  /// Takes the words of a long form, such as `World of Warcraft`, as one, so
  /// that they are also found where only the short form is used.
  void _shorten() {
    for (final (:short, :other, :long) in _shortForms) {
      final start = words.indexWhere((word) => word.hash == long.first);
      if (start < 0 || start + long.length > words.length) continue;
      final found = words.sublist(start, start + long.length);
      var fits = true;
      for (var i = 1; i < long.length; i++) {
        final gap = found[i].position - found[i - 1].position;
        fits &= found[i].hash == long[i] && gap <= 2;
      }
      if (!fits) continue;
      subjects -= found.where((word) => word.isSubject).length - 1;
      words.replaceRange(start, start + long.length, [
        QuestionWord(
          found.map((word) => word.text).join(' '),
          short,
          found.last.position,
          longForm: long,
          joined: other,
        ),
      ]);
    }
  }
}

/// As in `difference between TCP and UDP`, `TCP vs UDP`, or `Which is faster,
/// TCP or UDP?`.
final _compares = RegExp(
  r'(?:\bdifferences? between |\bcompar(?:e|ed|ing|ison of|ison between) )'
  r'(?:an? |the )?([^?.,;:]{1,60}?) (?:and|or|to|vs\.?|versus|with) '
  r'(?:an? |the )?([^?.,;:]{1,40}?)(?= (?:for|in|on|when|with)\b|[?.,;:]|\s*$)|'
  r'(?:^|[?.,;:] ?)(?:what is better,? |which is better,? )?'
  r'([^?.,;:]{1,40}?) (?:vs\.?|versus) ([^?.,;:]{1,40}?)'
  r'(?= (?:for|in|on|when|with)\b|[?.,;:]|\s*$)|'
  r'\b(?:best|better|cheaper|choose|easier|faster|healthier|learn|pick|'
  r'prefer|safer|stronger|take|use)\b(?:[^?.;:]{0,60}[,:])? '
  r'([^?.,;:]{1,40}?) or ([^?.,;:]{1,40}?)'
  r'(?= (?:for|in|on|when|with)\b|[?.,;:]|\s*$)',
  caseSensitive: false,
);

final _code = RegExp(r'```.*?(?:```|$)', dotAll: true);
final _smallNumber = RegExp(r'^\d{1,2}$|^\d+[a-z]?$(?<!^(?:1\d|20)\d\d)');

/// How names in code are often written, such as `CreateFile` or `ntdll_32`.
final _nameInCode = RegExp(r'[a-z][A-Z]|[A-Za-z]\d|\w_\w');

final _asksWhatItIs = RegExp(
  r"^(?:(?:and|but|hello|hey|hi|ok|okay|please|so|well)\W+)*"
  r"(?:what(?:'s|’s| is| are| was| were| does \S+(?: \S+)? mean)|"
  r"who(?:'s|’s| is| are| was| were)|"
  r"(?:can you |could you )?(?:please )?"
  r'(?:define|describe|explain|introduce|teach me|tell me)|'
  r'(?:meaning|definition|overview) of)\b',
  caseSensitive: false,
);

/// Requests for something made up, for which facts are of no use.
final _makesUp = RegExp(
  r'\b(?:compose|create|give|imagine|invent|make|suggest|tell|write)\b'
  r'(?:\W+\w+){0,6}?\W+(?:birthday|caption|dialogue|fairy ?tale|fanfic\w*|'
  r'greetings?|haikus?|jokes?|limericks?|love letters?|lyrics|nicknames?|'
  r'novels?|poems?|poetry|puns?|rap|rhymes?|role.?play|short story|slogans?|'
  r'songs?|sonnets?|stor(?:y|ies)|tales?|toasts?|wedding speech|wish)\b|'
  r'\b(?:names|ideas) for (?:a|an|my|our)\b|'
  r'\b(?:write|draft)\b(?:\W+\w+){0,3}?\W+(?:e-?mail|letter|message|sms|text)\b'
  r'(?:\W+\w+){0,2}?\W+(?:to|for) (?:a|an|my|our|the)\b|'
  r"^\W*(?:i(?:'m|’m| am| feel)(?:\W+\w+){1,4}\W*$|"
  r'good (?:afternoon|evening|morning|night)\b)',
  caseSensitive: false,
);

/// How the answer should be, as in `in two sentences`.
final _aboutTheAnswer = RegExp(
  r'\b(?:'
  r'(?:in|into|to) (?:(?:easy|good|plain|proper|simple) )?'
  r'(?:arabic|chinese|dutch|english|french|german|greek|hebrew|hindi|'
  r'indonesian|italian|japanese|korean|latin|persian|polish|portuguese|'
  r'russian|spanish|swedish|turkish|ukrainian|urdu|vietnamese)|'
  r'(?:(?:about|around|at least|at most|exactly|in|less than|max|maximum|'
  r'under|up to|within) )?'
  r'(?:\d+|one|two|three|four|five|six|seven|eight|nine|ten|a few) '
  r'(?:short |simple )?(?:bullets?|bullet points?|examples?|lines?|pages?|'
  r'paragraphs?|points?|sentences?|steps?|words?)|'
  r'(?:as|in|into) (?:an? )(?:short |simple )?(?:essay|list|paragraph|table)|'
  r"like i(?:'m|’m| am) .{1,20}|eli5|step by step|in (?:short|detail|depth)|"
  r'(?:for|as) (?:a |an )?(?:absolute |complete |total )?'
  r'(?:beginners?|child|dummies|kids?|newbies?|noobs?)'
  r')\b',
  caseSensitive: false,
);

Set<int> _hashes(String words) => {
  for (final word in words.split(' ')) hashWord(word),
};

/// Words that point to something said before.
final _pointers = _hashes('it its one ones that them these they this those');
final _pointersToPerson = _hashes('he her him his she');
final _that = hashWord('that');

/// As in "How many people live there?", but not "How many moons are there?"
final _pointsToPlace = RegExp(
  r"(?<!\b(?:am|are|be|been|is|isn't|aren't|was|were)) there\b\W*$",
  caseSensitive: false,
);

final _whatAbout = RegExp(
  r'^\W*(?:and |but |so )?(?:how|what) about\b',
  caseSensitive: false,
);

/// "My son asks why the seasons change" is not about sons.
final _mine = _hashes('my our');
final _people = _hashes(
  'aunt boss boyfriend brother child children client colleague cousin customer '
  'dad daughter father friend girlfriend grandfather grandma grandmother '
  'grandpa husband kid manager mom mother mum neighbor neighbour parent '
  'partner sister son student teacher uncle wife',
);

/// Words that often do, as in "And in Python?" or "Explain the last step".
final _links = _hashes('also and but instead so the then');

/// Words about what to do or how to answer, rather than what about.
final _aboutRequests = _hashes(
  'across actually after again against along already always among another '
  'answer around away back basic because before behind beside besides best '
  'better between beyond both bought brief briefly bullet come compare '
  'comparison complete continue correct describe description detail '
  'detailed difference different during easy eight entire ever exactly '
  'example except explain explanation five formal formally four fully give '
  'go going good great guide happen help helpful idea information intro '
  'introduction keep kind know later learn least less long longer look '
  'looked main make mean meaning name near nearby never next nice nine '
  'often old once onto overview paragraph part per perhaps please point '
  'possible probably problem question quick quickly reason recently '
  'recommend reply rewrite right sentence seven several short shorter '
  'shortly simple simpler simply since six soon started step still stopped '
  'suggest summarise summarize summary sure take talk teach ten think three '
  'through throughout time tip today together told tomorrow tonight toward '
  'towards translate translation tried trying turn tutorial two type under '
  'understand until upon usually various versus via vs want wanted way '
  'whole within without word work wrong yesterday',
);

/// Words about a file that the user attached and what to do with it, as in
/// "What is the main point of this text?". They only look like a subject.
final _aboutFiles = _hashes(
  'abstract article attached attachment author book bug change chapter check '
  'code comment conclusion content convert correct correctly date describe '
  'description document edit email error extract fact feedback file find '
  'finding first fix formal friendly function gist grammar headline identify '
  'image important improve improvement issue language last letter line list '
  'mention mentioned message method mistake note number opinion optimise '
  'optimize outline page paper pdf phrase picture polite professional program '
  'quote read refactor report review script second section source spelling '
  'statement story style subject suggestion summarise summarize table takeaway '
  'test text third title tldr tone topic typo unit version wording written '
  'wrote',
);

/// The short forms of names with several words. Some have two.
final _shortForms = () {
  final result = <({int short, int other, List<int> long})>[];
  final known = <String, int>{};
  for (final MapEntry(key: short, value: long) in _longForms.entries) {
    if (long.length < 2) continue;
    final at = known['$long'];
    if (at == null) {
      known['$long'] = result.length;
      result.add((short: short, other: 0, long: long));
    } else {
      result[at] = (short: result[at].short, other: short, long: long);
    }
  }
  return result;
}();

/// What short forms stand for. Pages often only have the long one.
final _longForms = {
  for (final entry in const {
    'ad': 'active directory',
    'ai': 'artificial intelligence',
    'algo': 'algorithm',
    'app': 'application',
    'av': 'antivirus',
    'aws': 'amazon web services',
    'bof': 'buffer overflow',
    'calc': 'calculus',
    'cmd': 'command prompt',
    'config': 'configuration',
    'covid': 'coronavirus',
    'cpp': 'c++',
    'cpu': 'central processing unit',
    'cs': 'computer science',
    'csharp': 'c#',
    'csrf': 'cross site request forgery',
    'db': 'database',
    'ddos': 'denial of service',
    'dll': 'dynamic link library',
    'dna': 'deoxyribonucleic acid',
    'docs': 'documentation',
    'dos': 'denial of service',
    'edr': 'endpoint detection response',
    'env': 'environment',
    'eu': 'european union',
    'exe': 'executable',
    'exam': 'examination',
    'gdp': 'gross domestic product',
    'gpu': 'graphics processing unit',
    'gta': 'grand theft auto',
    'gui': 'graphical user interface',
    'gym': 'exercise',
    'iat': 'import address table',
    'ide': 'integrated development environment',
    'info': 'information',
    'iot': 'internet of things',
    'js': 'javascript',
    'k8s': 'kubernetes',
    'lab': 'laboratory',
    'lan': 'local area network',
    'math': 'mathematics',
    'mc': 'minecraft',
    'mitm': 'man in the middle',
    'ml': 'machine learning',
    'mri': 'magnetic resonance imaging',
    'nyc': 'new york city',
    'oop': 'object oriented programming',
    'os': 'operating system',
    'pc': 'personal computer',
    'phone': 'telephone',
    'photo': 'photograph',
    'pi': 'raspberry pi',
    'plane': 'airplane',
    'privesc': 'privilege escalation',
    'ps': 'powershell',
    'py': 'python',
    'ram': 'random access memory',
    'rce': 'remote code execution',
    'reg': 'registry',
    'regex': 'regular expression',
    'regexp': 'regular expression',
    'repo': 'repository',
    'rev': 'reverse engineering',
    'rng': 'random number generator',
    'saas': 'software as a service',
    'sqli': 'sql injection',
    'ssrf': 'server side request forgery',
    'tcp': 'transmission control protocol',
    'ts': 'typescript',
    'tv': 'television',
    'uae': 'united arab emirates',
    'udp': 'user datagram protocol',
    'uk': 'united kingdom',
    'un': 'united nations',
    'usa': 'united states',
    'vm': 'virtual machine',
    'vr': 'virtual reality',
    'wow': 'world of warcraft',
    'ww1': 'world war i',
    'ww2': 'world war ii',
    'wwi': 'world war i',
    'wwii': 'world war ii',
    'xss': 'cross site scripting',
  }.entries)
    hashWord(entry.key): [
      for (final word in entry.value.split(' '))
        if (!commonWords.contains(hashWord(word))) hashWord(word),
    ],
};
