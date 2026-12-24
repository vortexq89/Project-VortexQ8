#!/usr/bin/env python3
"""Builds knowledge packs: one Markdown file for each subject.

SOURCES holds a git clone of every source, at owner/name in lower case.
The guides folder next to this script holds the pages written for this
collection.
fetch_wiki.py downloads the one source that is not a git repository.
Every page keeps the name of its source, and each pack starts with the
licenses. The text is only changed to fit in one file: headings move down a
level, and pictures, page settings and comments are left out.

The encyclopedia packs read one file of the dataset wikimedia/wikipedia on
Hugging Face (see _simple_wikipedia) and need pyarrow. Packs added after
the first sixteen have their long sections split, so that no section is
much over 3000 characters.

Usage: build_packs.py SOURCES OUTPUT [PACK...]
       build_packs.py SOURCES OUTPUT --sources   (list the sources as JSON)

An optional file leave_out.txt beside this script holds regular expressions, one a line. In the packs
after the first sixteen, a line, a command example or a section whose heading matches one is left out.
"""
import collections, datetime, functools, html.parser, itertools, json, pathlib, re, subprocess, sys, textwrap, urllib.parse

import yaml

ROOT, OUT = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
Page = collections.namedtuple('Page', 'title text changed', defaults=[None])
OLD = 3  # Years without a change before a page is marked


def markdown(text, fallback, tags=True):
    title = None
    front = re.match(r'\ufeff?---\r?\n(.*?)\r?\n---\r?\n', text, re.S)
    if front:
        found = re.search(r'^(?:title|name):\s*(.+)$', front[1], re.M)
        title = found and found[1].strip().strip('"\'')
        text = text[front.end():]
    other = re.search(r'\A\s*<!--\{\s*"Title":\s*"([^"]+)"', text) or re.search(r'\A\s*\[//\]: # \(title: (.+)\)', text)
    if other: title = title or other[1]
    text = re.sub(r'(?m)^\[//\]: # .*$|^\s*<\?code-excerpt.*\?>$', '', text)
    text = re.sub(r'<!--.*?-->', '', text.replace('\r\n', '\n'), flags=re.S)
    text = re.sub(r'!\[[^\]]*\]\([^)]*\)|<img[^>]*>|:::image.*?:::' if tags else r'!\[[^\]]*\]\([^)]*\)|:::image.*?:::', '', text)
    if tags: text = re.sub(r'</?(?:br|div|span|p|a|center|sup|sub)\b[^>]*>', ' ', text)
    text = re.sub(r'\[([^\]]+)\]\((?!http)[^)]*\)', r'\1', text)
    lines, code = [], False
    for line in text.split('\n'):
        if line.lstrip().startswith('```'):
            code = bool(line.strip()[3:].strip('`')) or not code
        heading = None if code else re.match(r'(#{1,6})\s+(.*?)[\s#]*$', line)
        if heading:
            words = re.sub(r'\s*\{\s*[#:][^}]*\}$', '', re.sub(r'[*`]', '', heading[2]))
            if title is None or (words == title and not any(lines)):
                title = title or words
                continue
            line = '#' * min(len(heading[1]) + 1, 6) + ' ' + words
        lines.append(line.rstrip())
    return Page(title or fallback, '\n'.join(lines))


def adoc(text, fallback):
    title = None
    front = re.match(r'^(=) (.+)', text)
    if front: title = front[2].strip()
    out, code = [], False
    for line in text.split('\n'):
        if re.fullmatch(r'\s*(----+|====+|____+|\*\*\*\*+|\+\+\+\++|////+|\|===+|\.\.\.\.+)\s*', line):
            if re.match(r'\s*(----|\.\.\.\.|\+\+\+\+)', line): code = not code
            continue
        if not code:
            h = re.match(r'(={1,6}) (?=\S)', line)
            if h:
                line = '#' * len(h[1]) + ' ' + line[len(h[1]) + 1:].strip()
            elif re.match(r'^(\[.*\]|:[\w-]+!?:|ifn?def::|endif::|ifeval::|include::|//)', line.strip()):
                continue
            line = re.sub(r'<<[^,>]*,([^>]*)>>', r'\1', line)
            line = re.sub(r'<<([^>]*)>>', r'\1', line)
            line = re.sub(r'(?:xref|link|https?):[^\[]*\[([^\]]*)\]', r'\1', line)
            line = re.sub(r'(?:kbd|btn|menu):\[([^\]]*)\]', r'\1', line)
            line = re.sub(r'`\+([^`]*)\+`', r'`\1`', line)
        out.append(line)
    return markdown('\n'.join(out), title or fallback)


def rst(text, fallback):
    lines, out, levels, i = text.split('\n'), [], [], 0
    mark = lambda s: bool(re.fullmatch(r'([=\-~^"\'#*+`.:_])\1{2,}', s.rstrip()))
    while i < len(lines):
        line = lines[i]
        over = mark(line) and i + 2 < len(lines) and mark(lines[i + 2]) and lines[i + 1].strip()
        under = (not over and re.search(r'\w', line) and not line.startswith((' ', '.. '))
                 and not mark(line) and i + 1 < len(lines) and mark(lines[i + 1])
                 and len(lines[i + 1].rstrip()) >= len(line.rstrip()) - 1)
        if over or under:
            key = (lines[i][0], True) if over else (lines[i + 1][0], False)
            words = (lines[i + 1] if over else line).strip()
            if key not in levels:
                levels.append(key)
            out.append('#' * min(levels.index(key) + 1, 6) + ' ' + words)
            i += 3 if over else 2
            continue
        if not re.match(r'\.\. (SPDX|_|toctree|include|kernel-doc|image|figure|contents|meta)|\s+:(maxdepth|caption|numbered|glob|hidden):', line):
            out.append(re.sub(r':(?:c:)?\w+:`[~!]?([^`<]+?)(?:\s*<[^>]*>)?`', r'\1', line))
        i += 1
    return markdown('\n'.join(out), fallback)


class _Html(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.out, self.skip, self.pre = [], 0, False

    def handle_starttag(self, tag, attrs):
        if tag in ('style', 'script', 'head'): self.skip += 1
        elif re.fullmatch('h[1-6]', tag): self.out.append('\n\n' + '#' * int(tag[1]) + ' ')
        elif tag == 'li': self.out.append('\n- ')
        elif tag == 'pre': self.pre = True; self.out.append('\n```\n')
        elif tag in ('p', 'div', 'tr', 'ul', 'ol', 'br', 'table'): self.out.append('\n')
        elif tag in ('td', 'th'): self.out.append(' | ')

    def handle_endtag(self, tag):
        if tag in ('style', 'script', 'head'): self.skip -= 1
        elif tag == 'pre': self.pre = False; self.out.append('\n```\n')
        elif re.fullmatch('h[1-6]|p', tag): self.out.append('\n')

    def handle_data(self, data):
        if self.skip <= 0:
            self.out.append(data if self.pre else re.sub(r'\s+', ' ', data))


class _Wiki(_Html):
    VOID = set('br img hr input meta link wbr source area col'.split())
    SKIP = set('navbox reference references reflist mw-references-wrap linenos noprint mw-editsection toc ambox catlinks mw-empty-elt mw-cite-backlink magnify'.split())
    hide = 0

    def handle_starttag(self, tag, attrs):
        if self.hide:
            self.hide += tag not in self.VOID
        elif tag not in self.VOID and (self.SKIP & set((dict(attrs).get('class') or '').split()) or tag == 'div' and re.search(r'float:\s*right', dict(attrs).get('style') or '')):
            self.hide = 1
        elif re.fullmatch('h[2-6]', tag): self.out.append('\n\n' + '#' * (int(tag[1]) - 1) + ' ')
        elif tag == 'dt': self.out.append('\n')
        elif tag == 'dd': self.out.append('\n  ')
        else: super().handle_starttag(tag, attrs)

    def handle_endtag(self, tag):
        if self.hide: self.hide -= tag not in self.VOID
        else: super().handle_endtag(tag)

    def handle_data(self, data):
        if not self.hide: super().handle_data(data)


def wiki():
    base = ROOT / 'warcraft.wiki.gg'
    for title, page in sorted(json.loads((base / 'pages.json').read_text())['pages'].items()):
        parser = _Wiki(); parser.feed((base / 'pages' / page['file']).read_text())
        text = re.sub(r'\n[ \t]*\n\s*\n', '\n\n', ''.join(parser.out))
        address = 'https://warcraft.wiki.gg/wiki/' + urllib.parse.quote(title.replace(' ', '_'))
        yield markdown(f'# {title}\n\nSource: {address}\n\n{text}', title)._replace(changed=page.get('changed', ''))


def web(text, fallback):
    parser = _Html(); parser.feed(text)
    return markdown(re.sub(r'\n{3,}', '\n\n', ''.join(parser.out)), fallback)


class _DocBook(html.parser.HTMLParser):
    BLOCKS = 'para simpara listitem row varlistentry refnamediv term screen programlisting synopsis'.split()

    def __init__(self):
        super().__init__()
        self.out, self.depth, self.skip, self.pre = [], 0, 0, 0

    def handle_starttag(self, tag, attrs):
        if tag in ('indexterm', 'refmeta'): self.skip += 1
        elif self.skip: return
        elif re.fullmatch(r'sect\d|refsect\d|chapter|refentry', tag): self.depth += 1
        elif tag in ('heading', 'refentrytitle'): self.out.append('\n\n' + '#' * min(self.depth or 1, 6) + ' ')
        elif tag in ('screen', 'programlisting', 'synopsis'): self.pre += 1; self.out.append('\n```\n')
        elif tag == 'refname': self.out.append('\n\n# ' if not any('# ' in o for o in self.out) else '\n')
        elif tag == 'refpurpose': self.out.append('\n\n')
        elif tag == 'entry': self.out.append(' | ')
        elif tag in self.BLOCKS: self.out.append('\n\n')
        elif tag in ('literal', 'command', 'function', 'varname', 'type') and not self.pre: self.out.append('`')

    def handle_endtag(self, tag):
        if tag in ('indexterm', 'refmeta'): self.skip -= 1
        elif self.skip: return
        elif re.fullmatch(r'sect\d|refsect\d|chapter|refentry', tag): self.depth -= 1
        elif tag in ('screen', 'programlisting', 'synopsis'): self.pre -= 1; self.out.append('\n```\n')
        elif tag in ('heading', 'refname', 'refpurpose'): self.out.append('\n\n')
        elif tag in ('literal', 'command', 'function', 'varname', 'type') and not self.pre: self.out.append('`')

    def handle_data(self, data):
        if not self.skip: self.out.append(data if self.pre else re.sub(r'\s+', ' ', data))


def docbook(text, fallback):
    text = re.sub(r'<!\[CDATA\[(.*?)\]\]>', lambda m: m[1].replace('&', '&amp;').replace('<', '&lt;'), text, flags=re.S)
    # The parser would leave tags inside of a <title> as they are.
    text = re.sub(r'<(/?)title>', r'<\1heading>', text)
    parser = _DocBook(); parser.feed(re.sub(r'<(\w+)([^<>]*)/>', r'<\1\2></\1>', text))
    return markdown(re.sub(r'\n[ \t]*\n\s*\n', '\n\n', ''.join(parser.out)), fallback)


def mdn(text, fallback):
    """MDN uses macros such as {{jsxref("Array")}} for links."""
    def macro(found):
        words = re.findall(r'"([^"]*)"', found[2])
        return f'`{words[0]}`' if words and re.search(r'(?i)xref|glossary|element|htmlattr', found[1]) else ''
    return markdown(re.sub(r'\{\{\s*([\w-]+)\s*(.*?)\}\}', macro, text), fallback)


def rust_book():
    """Puts the code listings into the pages, without the hidden parts."""
    base = ROOT / 'rust-lang/book'
    def listing(found):
        name, _, anchor = found[1].partition(':')
        path = base / 'src' / name
        if not path.is_file(): return ''
        code = path.read_text()
        if anchor and re.fullmatch(r'\w*[A-Za-z]\w*', anchor):
            part = re.search(rf'ANCHOR: {anchor}\n(.*?)\n[^\n]*ANCHOR_END: {anchor}\b', code, re.S)
            code = part[1] if part else code
        return '\n'.join(l for l in code.split('\n') if 'ANCHOR' not in l).strip()
    convert = lambda text, fallback: markdown(re.sub(r'\{\{#(?:rustdoc_)?include ([^}]+)\}\}', listing, text), fallback)
    return files('rust-lang/book', 'src/*.md', convert=convert)


def riscv(text, fallback):
    text = re.sub(r'(?m)^(={1,6}) (?=\S)', lambda m: '#' * len(m[1]) + ' ', text)
    text = re.sub(r'(?m)^(?:\[\[.*\]\]|\[[\w#%.",= ()-]*\]|={4,}|include::.*|\(\(\(.*\)\)\)|image::.*)$', '', text)
    return markdown(re.sub(r'\b(?:insn|csr|ext|norm):([\w.]+)\[[^\]]*\]', r'`\1`', text), fallback)


def capa():
    base = ROOT / 'mandiant/capa-rules'
    for path in sorted(p for p in base.rglob('*.yml') if '.git' not in str(p.relative_to(base))):
        text = path.read_text(errors='replace').strip()
        title = re.search(r'^\s+name: (.+)$', text, re.M)
        yield Page(title[1] if title else path.stem, f'Rule: https://github.com/mandiant/capa-rules/blob/master/{path.relative_to(base)}\n```yaml\n{text}\n```', changed('mandiant/capa-rules', str(path.relative_to(base))))


def computing():
    repo = 'pwncollege/computing-101'
    for module in sorted((ROOT / repo).glob('*/module.yml')):
        info = yaml.safe_load(module.read_text())
        for challenge in info.get('challenges', []):
            for page in files(repo, f"{module.parent.name}/{challenge.get('id')}/DESCRIPTION.md"):
                yield page._replace(title=f"{info['name']}: {challenge['name']}")


def firmware():
    repo = 'emproof-com/workshop_firmware_reverse_engineering'
    for page, path in zip(files(repo, 'tasks/*/*.md'), sorted((ROOT / repo).glob('tasks/*/*.md'))):
        yield page._replace(title=path.parent.name.replace('_', ' ').capitalize())


def macos_rules():
    base = ROOT / 'usnistgov/macos_security/src/mscp/data/rules'
    for path in sorted(base.rglob('*.y*ml')):
        text = path.read_text()
        # Apple's own descriptions are not under the open license.
        if 'vendor description' in text.lower(): continue
        rule = yaml.safe_load(text)
        macos = (rule.get('platforms') or {}).get('macOS')
        if not macos: continue
        fence = lambda s: '```\n' + str(s).strip() + '\n```'
        out = [str(rule.get('discussion', ''))]
        check = (macos.get('enforcement_info') or {}).get('check') or {}
        fix = (macos.get('enforcement_info') or {}).get('fix') or {}
        if check.get('shell'): out.append('## Check\n\n' + fence(check['shell']))
        if fix.get('shell'): out.append('## Fix\n\n' + fence(fix['shell']))
        if rule.get('mobileconfig_info'): out.append('## Configuration profile\n\n' + fence(yaml.safe_dump(rule['mobileconfig_info'])))
        yield Page(str(rule['title']), '\n\n'.join(out))


def pdf(repo, name, title):
    text = subprocess.run(['pdftotext', '-layout', ROOT / repo / name, '-'], capture_output=True, text=True, check=True).stdout
    # Page numbers and the title repeated on every slide only dilute the text.
    text = re.sub(r'(?m)^ {4,}', '  ', re.sub(r'\n\s*\d+ */ *\d+ *(?=\n)', '\n', text).replace('\f', '\n\n'))
    yield Page(title, text)


@functools.cache
def history(repo):
    """The day of the last change to every file, when the clone has its history."""
    git = lambda *a: subprocess.run(['git', '-C', ROOT / repo, '-c', 'core.quotepath=off', *a], capture_output=True, text=True, errors='replace').stdout
    if git('rev-parse', '--is-shallow-repository').strip() != 'false': return {}
    days, day = {}, None
    for line in git('log', '--format=@%cs', '--name-only', '--no-renames', '--no-merges').split('\n'):
        if re.fullmatch(r'@\d{4}-\d\d-\d\d', line): day = line[1:]
        elif line: days.setdefault(line, day)
    return days


def changed(repo, name, text=''):
    # Microsoft writes the day of the last review in the page.
    day = re.search(r'(?m)^ms\.date:\s*["\']?(\d\d?)/(\d\d?)/(\d{4})', text[:3000])
    return f'{day[3]}-{int(day[1]):02}-{int(day[2]):02}' if day else history(repo).get(name)


def notebooks(repo, glob, skip):
    """Notes and code of Jupyter notebooks, without the output and long data."""
    base = ROOT / repo
    for path in sorted(base.glob(glob)):
        if re.search(skip, path.name): continue
        parts = []
        for cell in json.loads(path.read_text())['cells']:
            text = ''.join(cell['source'])
            if cell['cell_type'] == 'code' and text.strip():
                text = '\n'.join(l if len(l) <= 300 else l[:120] + ' ... (shortened)' for l in text.split('\n'))
                parts.append(f'```python\n{text}\n```')
            elif cell['cell_type'] == 'markdown':
                parts.append(re.sub(r'(?m)^- (toc|badges|categories|comments|image|hide):.*$|[A-Za-z0-9+/=]{400,}', '', text))
        page = markdown('\n\n'.join(parts), path.stem)
        yield page._replace(changed=path.name[:10])


def book(repo, name, heading, courses=()):
    """A PDF with a page for every heading that is not in the table of contents."""
    text = subprocess.run(['pdftotext', '-layout', ROOT / repo / name, '-'], capture_output=True, text=True, check=True).stdout
    title, lines, last, course = None, [], 0, 0
    def page():
        body = re.sub(r'\n{3,}', '\n\n', '\n'.join(lines)).strip()
        return Page(title, body, changed(repo, name))
    for line in text.replace('\f', '\n').split('\n'):
        found = re.match(heading, line)
        number = found and int(re.search(r'\d+', line)[0])
        # The first match can be a line of the table of contents.
        if found and (last or number == 1) and not re.search(r'\d\.\d+\.\d+\s*$', line):
            if title and len(' '.join(lines).split()) >= 15: yield page()
            title, lines = line.strip(), []
            course += number < last
            last = number
            if courses: title = f'{courses[course]}, {title[0].lower()}{title[1:]}'
        elif title and title.count('[') > title.count(']') and line.strip() and not lines:
            title += ' ' + line.strip()  # A long heading goes on in the next line.
        elif not re.fullmatch(r'\s*\d+\s*|Part 1: Goals|\s*(For a complete table of contents|you a brief of each lesson|cover\. https://github).*', line):
            lines.append(re.sub(r'^ {4,}', '', line.rstrip()))
    if title: yield page()


def files(repo, *globs, convert=None, skip=r'(?i)(^|/)(readme|contributing|summary|license|changelog|toc|index|cover|metadata|code_of_conduct|security|releases|style_guide)\.'):
    base = ROOT / repo
    for path in sorted({p for g in globs for p in base.glob(g)}):
        name = str(path.relative_to(base))
        if not path.is_file() or re.search(skip, name): continue
        text = path.read_text(errors='replace')
        read = convert or {'.md': markdown, '.mdx': mdx, '.rst': rst, '.adoc': adoc, '.html': web, '.sgml': docbook}[path.suffix]
        if re.search(r'(?m)^status: deprecated', text[:3000]): continue
        yield read(text, path.stem.replace('-', ' ').replace('_', ' '))._replace(changed=changed(repo, name, text))

WIKI_TAIL = re.compile(r'(?i)^(related pages?|references?|other websites?|notes?|sources?|further reading|bibliography|more reading|external links?|citations?|footnotes?|gallery|images|see also|other pages|websites?|reading|books)$')
WIKI_TAGS = re.compile(r'(?is)<ref\b[^>]*/>|<ref\b[^>]*>.*?</ref>|</?(?:ref|nowiki|li|ul|ol|br|small|big|sub|sup|span|div|center|gallery|blockquote|u|s|i|b|font|table|tr|td|th|poem|code|pre|includeonly|noinclude|onlyinclude|references|abbr|cite|del|ins|tt|hr|timeline|math|chem|p)\b[^>]*>')
WIKI_SKIP = re.compile(r'(?i)^(lists? of |timeline of |index of |outline of |deaths in |.*\((?:surname|given name|name)\)$|meanings of minor planet names|\d{1,4}( BC)?$|\d{1,4}s( BC)?$|\d{3,4} in |(january|february|march|april|may|june|july|august|september|october|november|december) \d{1,2}$|.*\(disambiguation\)$|\d+(st|nd|rd|th) (century|millennium))')


WIKI_END = re.compile(r'(?i)^(see also|references?|notes|citations?|footnotes?|further reading|external links?|bibliography|works cited|sources|explanatory notes|general and cited references|notes and references|references and notes|literature cited|general references)$')
WIKI_POINTS = re.compile(r'(?i)\b(may|can|could|might) (also )?(refer to|mean)\b[^.\n]{0,40}:')


WIKI_GAP = re.compile(r'[^\s.!?:] {2,}\S|\S {2,}$|\( | \)| [,;]', re.M)
WIKI_OPEN = re.compile(r'(?:\b(?:is|are|was|by|as|that|if|then|where|and|or|of|to|have|has|gives?|yields?|becomes?|equals?|satisf(?:y|ies)|define[sd]?|written|form|formula|equation|expression|let|with|for|namely|follows|include[sd]?|following)|[:,;=(]|[:,;(]\s*\.)$')
WIKI_NOT_HEAD = re.compile(r'(?i)(then|thus|hence|therefore|where|and|or|proof|so|with|for|if|that is|namely|here|since|but|while|whereas|similarly|also|let|note|example)\b')


def wiki_blocks(text, tail=WIKI_TAIL, levels=False, english=False):
    """The paragraphs of an article of the dataset wikimedia/wikipedia, with its headings as '## ' lines.

    The text has headings as short lines that end in a space. A heading that its text follows on the next
    line is a smaller one: with LEVELS it becomes a '### ' line. The closing sections that TAIL names, the
    tables, the tags and the names of the categories at the end are left out. The dumps of the English
    edition (ENGLISH) also have headings without that space, and gaps where formulas and measures were:
    a paragraph that is mostly gaps is left out.
    """
    out = []
    for block in re.split(r'\n\s*\n', WIKI_TAGS.sub('', text)):
        first, *rest = block.split('\n')
        gaps = len(WIKI_GAP.findall(block)) if english else 0
        lines = [re.sub(r' {2,}', ' ', l).strip() for l in ([first] + rest)]
        lines = [('\\' + l if l[0] in '#>' or l.startswith(('```', '~~~')) else l) for l in lines
                 if l and '||' not in l and not re.match(r'(?i)(thumb\||file:|image:|category:|[|!{}])', l) and re.search(r'\w', l)]
        if out and lines and tail.match(lines[0]): break
        alone = english and len(lines) == 1 and not any(r.strip() for r in rest)
        head = len(first) <= 80 and not re.search(r'[.:;,]\s*$', first) and lines and first.endswith(' ')
        if english:  # a heading stands alone or right above its text, and the levels can not be told apart
            above = bool(rest) and len(rest[0]) >= 60 and re.match(r'["\'(]?[A-Z0-9]', rest[0])
            head = (len(first) <= 80 and not re.search(r'[.:;,!?]\s*$', first) and lines and (alone or above) and not WIKI_GAP.search(first)
                    and re.match(r'[A-Z0-9]', first) and not WIKI_NOT_HEAD.match(first)
                    and not re.search(r'[={};$\\|<>]', first) and not re.search(r'\b(?:is|are|was|were|by|as|that|if|then|where|and|or|of|to|have|has|gives?|yields?|becomes?|equals?)$', first.strip()))  # not a line of code or the start of a formula
        if out and head:
            if tail.match(first.strip()): break
            small = levels and not english and rest and rest[0].strip() and not rest[0].startswith(' ')
            out.append(('### ' if small else '## ') + lines[0].lstrip('\\'))
            lines = lines[1:]
        if english and out and lines:
            size = sum(len(l) for l in lines)
            if gaps >= 2 and (gaps * 150 > size or size < 250): continue   # what is left of a paragraph of formulas
            if (gaps and size < 300) or WIKI_OPEN.search(lines[-1]) or re.match(r'(?i)where\b', lines[0]): continue  # it ends where a formula or a list stood
            if alone and size < 60 and not re.search(r'[.!?]$', lines[0]): continue
        if english:
            lines = [re.sub(r' +([,.;:)])', r'\1', re.sub(r'\( +', '(', l)) for l in lines]
            lines = [re.sub(r'([.!?]),\s+([a-z])', lambda m: m[1] + ' ' + m[2].upper(), l) for l in lines]  # where "As of 2020," stood
            lines = [l[:1].upper() + l[1:] for l in (re.sub(r'^[,;.:]+\s*', '', l) for l in lines) if l]
        if lines: out.append('\n'.join(lines))
    while out and out[-1].startswith('#'): out.pop()
    # The dataset ends an article with the names of its categories, one on a line.
    if len(out) > 1 and not out[-1].startswith('#') and all(len(l) <= 70 and not re.search(r'[.!?:]$', l) for l in out[-1].split('\n')): out.pop()
    while out and out[-1].startswith('#'): out.pop()
    return out


KNOWN_AS = r'(?:also|commonly|better|popularly|widely|otherwise|formerly|informally|colloquially|sometimes|often|usually|generally|simply|more commonly|previously|originally|officially|alternatively)'
KNOWN = re.compile(r'\b' + KNOWN_AS + r'(?: ' + KNOWN_AS + r')*,? (?:and commonly )?(?:known|called|referred to|spelled|spelt|termed|named|written|abbreviated|shortened)(?: simply| just| to| in English)?(?: as| by)?(?: the| an?)? ', re.I)
KNOWN_END = re.compile(r'[,;.()\[\]:]|\s(?:is|are|was|were|which|that|who|in|when|where|occurs?|by|because|due|for|from|among|since|after|before|during|until|although|while|has|have|had|can|may|refers?|means?|to|within|between|with|on|at|of the)\s')
KNOWN_VERB = re.compile(r'\s(?:is|are|was|were|occurs?|refers?|means?|describes?|consists?|has|have|had|can|may|happens?|includes?|comprises?|became|began|lasted|took)\s')
KNOWN_NOT = re.compile(r'(?i)^(the|a|an|its|his|her|their|this|that|these|those|it|such|other|various|many|several|some|one|two|both|simply|just|or|and|uk|us|u\.s\.|ipa|bc|ad|ce|bce|english|latin|greek|arabic)$|^(as|in|by|for|its|his|her|or|and|of|to|from|with|acronym|epithets?|deprecated|synonym|plural|singular|literally|lit\.|pronounced)\b|\b(synonym|acronym|abbreviation|pronounced|language|languages)\b')


def other_names(title, text):
    """Other names of the subject, read from the start of the first sentence of its article: a short form in
    brackets after the name, "X or Y is", and "also known as", "commonly called" and the like before the verb."""
    lead = re.sub(r'\s+', ' ', text[:700])
    bare = title.split(' (')[0]
    verb = KNOWN_VERB.search(lead)
    head, out = lead[:min(verb.start() if verb else 300, 300)] + ' ', []
    start = re.match(r'(?:The |An? )?' + re.escape(bare) + r',?\s*', lead, re.I)
    if start:
        short = re.match(r'\(([^()]{1,60})\)', lead[start.end():])
        if short:
            for piece in re.split(r'[;,]| or ', short[1]):
                piece = re.sub(r'^(?:abbreviated|abbr\.|also|or|commonly|initialism|acronym)\s+(?:as\s+|to\s+)?', '', piece.strip(), flags=re.I).strip(' "\'')
                if re.fullmatch(r'[A-Z][A-Za-z0-9&/-]{1,11}', piece) and sum(c.isupper() for c in piece) >= 2 and piece[0].casefold() == bare[0].casefold(): out.append(piece)
            if bare.isupper() and re.fullmatch(r'[a-z][a-z -]{5,60}', short[1].strip()): out.append(short[1].strip())
        other = re.match(r'(?:\([^()]*\))?,?\s*or (?:the |an? )?([^,;()]{2,40}?)(?:,| \(| (?:is|are|was|were) )', lead[start.end():])
        if other: out.append(other[1])
    elif bare.isupper() and 2 <= len(bare) <= 8:
        long = re.match(r'(?:The |An? )?([A-Z][A-Za-z -]{5,70}?),?\s*\((?:[;,\s]|or|abbreviated|as)*' + re.escape(bare) + r'\b', lead)
        if long: out.append(long[1])
    for found in KNOWN.finditer(head):
        rest = lead[found.end():found.end() + 90]
        cut = KNOWN_END.search(rest + ' ')
        out += re.split(r'\s+or\s+', rest[:cut.start()] if cut else rest)
    for found in re.finditer(r', (?:informally|colloquially|formerly|historically|officially) (?:the )?([A-Z][^,;()]{2,40}),', head): out.append(found[1])
    seen, keep = {title.casefold(), bare.casefold()}, []
    for name in out:
        name = re.sub(r'^(?:the|an?|simply|just|pen name|stage name|nickname)\s+', '', name.strip(' "\'\u201c\u201d\u2018\u2019'))
        if not (2 <= len(name) <= 40 and len(name.split()) <= 4) or KNOWN_NOT.search(name) or not re.search(r'[A-Za-z]', name) or re.search(r'\d{4}|["\u201c\u201d()]', name): continue
        if name.casefold() not in seen and name.casefold().rstrip('s') not in seen:
            seen.add(name.casefold()); keep.append(name)
    return keep[:5]


def also(title, names):
    return f'{title} (also {", ".join(names)})' if names else title


WIKI_SIMPLE_MOST = 6000  # a simple article that is longer gives its lead and the start of its sections


@functools.lru_cache(None)
def _simple_wikipedia(least=1000):
    """Articles of Simple English Wikipedia from the dataset wikimedia/wikipedia on Hugging Face: title to text.

    The file 20231101.simple/train-00000-of-00001.parquet goes to SOURCES/wikimedia/simple/simple.parquet.
    Left out: lists, pages about dates, pages that only point to other pages, short articles, and the
    closing sections with links and references. An article of more than WIKI_SIMPLE_MOST characters gives
    its lead and the start of its sections.
    """
    import pyarrow.parquet as pq
    table = pq.read_table(ROOT / 'wikimedia/simple/simple.parquet', columns=['title', 'text'])
    pages = {}
    for title, text in zip(table.column('title').to_pylist(), table.column('text').to_pylist()):
        if WIKI_SKIP.match(title): continue
        if WIKI_POINTS.search(text[:300]) and sum(len(l) for l in text.split('\n') if len(l) > 200) < 0.3 * len(text): continue
        out = wiki_blocks(text)
        if out and sum(len(o) for o in out) >= least and not out[0].startswith('## '):
            words = '\n\n'.join(out)
            pages[title] = (words if len(words) <= WIKI_SIMPLE_MOST else trimmed(out, WIKI_SIMPLE_MOST), other_names(title, text))
    return pages


WIKI_TOPICS = {
    'mathematics': r'\bmathematic|\balgebra|\bgeometr|\btheorems?\b|\bcalculus\b|\btopolog|\bnumber theory|\bstatistics\b|\bstatistical (?!regions)|\bprobabilit|\bintegers\b|\bcombinatori|\barithmetic|\btrigonom|\bfunctions and mappings|^Means$|\bpolyhedr|\bpolygons\b|\bcurves\b|\bequations\b|\bnumerical analysis|\bset theory|\bgraph theory|\bgame theory|\blogic\b',
    'physics and astronomy': r'\bphysic|\bmechanics\b|\bthermodynam|\bquantum\b|\brelativity\b|\belectromagnet|\boptics\b|\bastronom|\bcosmolog|\bnuclear physics|\bastrophys|\bplanets\b|\bstars\b|\bgalax|\bconstellations\b|\bmoons of|\bSolar System|\bradioactiv|\bwaves\b|\bunits of',
    'chemistry': r'\bchemi|\bcompounds\b|\bchemical elements\b|\bacids\b|\bpolymers?\b|\bminerals\b|\bmetals\b|\balloys\b|\bmolecul|\boxides\b|\bsalts\b|\bhydrocarbons|\balcohols\b|\bsolvents\b|\bgases\b',
    'medicine': r'\bdiseases?\b|\bdisorders\b|\bmedic(?:al|ine)|\bdrugs\b|\bsyndromes?\b|\binfecti|\bvirus(?:es)?\b|\bviral\b|\bbacteri|\bcancers?\b|\boncolog|\bsurg(?:ery|ical)|\bsymptoms\b|\banatomy\b|\bphysiolog|\bpatholog|\bpharmac|\bneurolog|\bneuroscience|\bpsychiatr|\bimmun|\bnutrition|\bvitamins?\b|\bhormones?\b|\bantibiotic|\bvaccin|\bessential medicines|\bmental (?:health|disorders)|\bcardio|\bhuman (?:body|anatomy)',
    'biology': r'\bbiolog|\bgenetics\b|\bproteins\b|\benzymes\b|\borganelles|\bevolutionary\b|\becology\b|\bbotany\b|\bzoology\b|\bmicrobio|\bbiochem|\bmetabolism|\btaxonomy|\bplant (?:anatomy|physiology|morphology)|\banimal (?:anatomy|physiology)',
    'earth science': r'\bgeology\b(?! of)|\bmeteorolog|\bclimatolog|\bclimate (?:change|patterns)|\boceanograph|\bhydrolog|\bseismolog|\bvolcanolog|\bweather (?:hazards|events)|\bgeophys|\bgeomorph|\blandforms\b|\bgeological (?:periods|epochs|ages)|\bearthquakes?\b|\bvolcan(?:oes|ism)|\bplate tectonics|\brocks\b|\bsoil',
    'technology': r'\bcomput(?:er|ing)|\bsoftware\b|\bprogramming\b|\balgorithms?\b|\bengineering\b|\belectronics?\b|\bInternet\b|\bnetwork(?:ing| protocols)|\bcryptograph|\btechnology\b|\bmachines\b|\belectric(?:al|ity)\b|\btelecommunicat|\brobotics?\b|\bdata (?:structures|types|management|compression)|\benergy (?:technology|conversion|storage)|\boperating systems|\bfile formats|\bsemiconductor|\bartificial intelligence|\bmachine learning|\bdatabases?\b|\bWorld Wide Web',
}
WIKI_NOT_TOPIC = re.compile(r'(?i)\b\d{4}s? (?:births|deaths)\b|\bLiving people\b|\bbirths$|\bdeaths$|\b(?:novels|films|albums|songs|singles|video games|television|comics|fictional|described in \d{4}|taxa named by)\b|first appearances$')
WIKI_LEVEL = {}  # title to level, for statistics
WIKI_CAPS = {'L1L2': 14000, 'L3': 10000, 'L4': 5000, 'computing': 3200, 'topic': 2000, 'other': 1000}


def shorten(text, most):
    """TEXT cut to at most MOST characters, after the end of a sentence where there is one."""
    if len(text) <= most: return text
    cut = max(text.rfind('. ', 0, most), text.rfind('.\n', 0, most))
    return text[:cut + 1] if cut > most // 3 else text[:text.rfind(' ', 0, most)] + ' ...'


def trimmed(blocks, most):
    """The lead of an article and the start of its sections, in at most about MOST characters. When not all
    sections fit, the ones taken are spread over the article."""
    lead, sections = [], []
    for block in blocks:
        if block.startswith('## '):
            if sections and not sections[-1][1] and ': ' not in sections[-1][0]: sections[-1][0] += ': ' + block[3:]  # a heading right under a heading
            else: sections.append([block, [], False])
        elif block.startswith('### '):
            if sections and not sections[-1][1]: sections[-1][1].append(block)
            elif sections: sections[-1][2] = True
        elif not sections: lead.append(block)
        elif not sections[-1][2]: sections[-1][1].append(block)
    sections = [s for s in sections if any(not b.startswith('#') for b in s[1])]
    out, used = [], 0
    for block in lead:
        room = (most if not sections else max(most * 2 // 3, 1500)) - used
        if out and len(block) > room:
            if room >= 300: out.append(shorten(block, room)); used += len(out[-1])
            break
        out.append(shorten(block, most - used)); used += len(out[-1])
        if used >= most: break
    left = most - used
    if left >= 400 and sections:
        fit = max(1, left // 600)
        if len(sections) > fit:
            sections = [sections[i] for i in sorted({i * len(sections) // fit for i in range(fit)})]  # spread over the article
        share = max(500, left // len(sections))
        for heading, blocks, _ in sections:
            if left < 300: break
            take, size = [], 0
            for block in blocks:
                if block.startswith('#'): take.append(block); continue
                if size and size + len(block) > share: break
                take.append(shorten(block, share + 300)); size += len(take[-1])
                if size >= share: break
            out += [heading] + take; left -= size
    return '\n\n'.join(out)


@functools.lru_cache(None)
def _english_wikipedia():
    """Articles of the English Wikipedia on the subjects it lists as vital, and which of them go into the packs.

    SOURCES/wikimedia/vital/vital5.parquet is data/train-00000-of-00001.parquet of the Hugging Face dataset
    AMead10/lvl_5_vital_wikipedia_articles (the vital articles of level 5 and above, from the dump of 20 March 2024).
    SOURCES/wikimedia/vital/levels.json gives the title of each vital article of levels 1 to 4 with "L1L2", "L3" or "L4".
    An article of levels 1 to 4 is taken in place of the simple one, with its lead and the start of each main section.
    Of the other articles, those on mathematics, science, medicine and technology give their lead (more of it for
    computing), and so does any whose simple article is missing or shorter than 1,500 characters. Returns title to (text, other names) and the
    titles of the simple articles that these replace.
    """
    import pyarrow.parquet as pq, unicodedata
    table = pq.read_table(ROOT / 'wikimedia/vital/vital5.parquet', columns=['title', 'text'])
    plain_title = lambda t: re.sub(r'[^a-z0-9]', '', unicodedata.normalize('NFKD', t).encode('ascii', 'ignore').decode().lower())
    levels = {plain_title(t): l for t, l in json.loads((ROOT / 'wikimedia/vital/levels.json').read_text()).items()}
    simple, pages, replaced = _simple_wikipedia(), {}, set()
    for title, text in zip(table.column('title').to_pylist(), table.column('text').to_pylist()):
        if WIKI_SKIP.match(title): continue
        level = levels.get(plain_title(title))
        if not level:
            last = text.rstrip().rsplit('\n\n', 1)[-1].split('\n')
            fits = not any(WIKI_NOT_TOPIC.search(l) for l in last)
            if fits and any(len(l) <= 90 and WIKI_CORE.search(l) for l in last): level = 'computing'
            elif fits and any(re.search(p, l, re.I) for p in WIKI_TOPICS.values() for l in last if len(l) <= 90): level = 'topic'
            elif len(simple.get(title, ('',))[0]) < 1500: level = 'other'
            else: continue
        text = re.sub(r' *\((?:[\s;,:/]|or|also|listen|pronounced|IPA)*\)', '', text)
        blocks = wiki_blocks(text, WIKI_END, True, True)
        if not blocks or blocks[0].startswith('#'): continue
        words = trimmed(blocks, WIKI_CAPS[level])
        if len(words) < 400: continue
        pages[title] = (words, other_names(title, text))
        WIKI_LEVEL[title] = level
        if level not in ('topic', 'computing') or len(simple.get(title, ('',))[0]) < 1500: replaced.add(title)
    return pages, replaced


def halves(pages, part, parts):
    """One of PARTS pieces of about the same size, in the order of the titles."""
    pages = sorted(pages, key=lambda p: (p.title.casefold(), p.title))
    total, size = sum(len(p.text) for p in pages), 0
    for p in pages:
        if min(parts - 1, size * parts // total) == part: yield p
        size += len(p.text)


def simple_wikipedia(part, parts):
    english, replaced = _english_wikipedia()
    pages = []
    for title, (text, names) in _simple_wikipedia().items():
        if title in replaced: continue
        more = [n for n in english.get(title, ('', []))[1] if n.casefold() not in {x.casefold() for x in names}]
        pages.append(Page(also(title, (names + more)[:5]), text))
    return halves(pages, part, parts)


def english_wikipedia(part, parts):
    return halves([Page(also(title, names), text) for title, (text, names) in _english_wikipedia()[0].items()], part, parts)


WIKI_CORE = re.compile(r'(?i)\b(?:computer security|security (?:exploits|software|testing|technology|breaches)|exploits?\b|malware|hacking|vulnerabilit|cryptograph|reverse engineering|debugg|disassembl|decompil|operating systems?|kernels?\b|windows (?:nt|api|components|administration|architecture|files|services|technology)|microsoft (?:windows|application programming interfaces)|linux|unix|\bbsd\b|macos|android \(operating system\)|x86|arm architecture|instruction (?:set|processing)|assembly languages?|machine code|memory management|virtual memory|computer memory|executable|file formats|file systems?|system calls?|device drivers|firmware|\bbios\b|uefi|booting|virtualization|hypervisors?|programming languages?|programming (?:constructs|paradigms|language (?:topics|implementation|concepts|design|theory))|compilers?\b|compiler construction|data structures|algorithms|data types|control flow|subroutines|concurren|threads \(computing\)|network(?:ing)? protocols|internet protocols|internet standards|network security|transport layer|application layer|domain name system|web (?:security|development|technology|standards|frameworks)|application programming interfaces|\bapis\b|video game (?:development|engines|cheating)|cheating in video games|anti-cheat|game engines|digital rights management|copy protection|emulat|authentication|access control|password|encryption|firewall|intrusion|rootkits?|botnets?|ransomware|spyware|denial-of-service|injection|software (?:bugs|testing|anomalies|engineering|architecture|design)|computer (?:architecture|errors|networking|networks|programming|libraries|file formats|buses)|central processing unit|microprocessors|interrupts|inter-process|databases?\b|\bsql\b|version control|regular expressions|character encoding|unicode|graphics (?:apis|libraries)|directx|opengl|vulkan|scripting languages|markup languages|\bjson\b|\bxml\b|\bhtml\b|free software programmed in|command-line|(?:unix|command|windows) shells|utility software|system software|system administration)')
WIKI_COMPUTING = 30_500_000  # characters of articles in the pack on computing
WIKI_LAST = re.compile(r'(?i)^(see also|references?|notes|citations?|footnotes?|further reading|external links?|bibliography|sources|works cited)$')
WIKI_FOCUS = re.compile(r'(?i)\b(?:computer security|security (?:exploits|software|testing|breaches)|exploits?\b|malware|rootkits?|ransomware|spyware|botnets?|hacking|vulnerabilit|reverse engineering|debugg|disassembl|decompil|anti-cheat|cheating in video games|video game cheating|digital rights management|copy protection|software cracking|injection|privilege escalation|memory (?:safety|management|protection)|virtual memory|executable|windows (?:nt (?:architecture|kernel)|architecture|kernel|internals)|operating system (?:kernels|security|technology)|kernels?\b|system calls?|device drivers|x86|instruction (?:set|processing)|assembly languages?|machine code|firmware|\bbios\b|uefi|booting|hypervisors?|sandbox|fuzz|cryptographic attacks|side-channel|password|authentication|access control|network security|firewall|intrusion|denial-of-service|linkers|compiler construction|binary (?:analysis|translation)|obfuscation|code (?:injection|signing)|hooking)')  # what this project asks about most
WIKI_LOOSE = re.compile(r'(?i)\bdatabases?\b|android \(operating system\) software|unicode|\bemulat|\bios software')  # category words that say little without the label
WIKI_DEVICE = re.compile(r'(?i)\b(?:smartphones|mobile phones|feature phones|phablets|tablet computers|smartwatches|wearable (?:computers|devices)|laptops|netbooks|subnotebooks|e-readers|digital cameras|foldable)\b')


def computing_choice():
    """The computing articles to choose from, best first: (title, whether its categories are core ones, row).

    SOURCES/neuml/wikipedia/computing.jsonl and views.json are what fetch_english.py picked from the dataset
    NeuML/wikipedia-20260401 (the articles of 1 April 2026). An article is one on computing when the dataset
    labels it so, or when the names of its categories, which close its text, are about the subjects of the
    other packs (security, reverse engineering, operating systems, languages, networks, games). It ranks by
    how often it is read: higher for those subjects, most of all for the ones of WIKI_FOCUS, and lower for a
    company, a film or a model of a phone. The second value is 2 for a subject of WIKI_FOCUS.
    """
    import math
    base = ROOT / 'neuml/wikipedia'
    vital, views, rows = _english_wikipedia()[0], json.loads((base / 'views.json').read_text()), []
    with open(base / 'computing.jsonl') as lines:
        for line in lines:
            row = json.loads(line)
            title, names = row['title'], row['categories']
            if title in vital or WIKI_SKIP.match(title) or WIKI_POINTS.search(row['text'][:300]): continue
            ends = [i for i, n in enumerate(names) if WIKI_LAST.match(n)]
            names = names[ends[-1] + 1:] if ends else names  # the lines above it are links, not categories
            core = sum(1 for n in names if WIKI_CORE.search(n) and (row['label'] or not WIKI_LOOSE.search(n)))
            named = WIKI_CORE.search(title)
            if not (row['label'] or core or (row['hits'] >= 2 and named and not named[0].lower().startswith('kernel'))): continue
            focus = bool(WIKI_FOCUS.search(title)) or any(WIKI_FOCUS.search(n) for n in names if row['label'] or not WIKI_LOOSE.search(n))
            score = (3 * math.log10(views.get(title, 0) + 30) + 0.8 * min(core, 3) + 1.2 * focus + 0.6 * bool(row['label']) + 0.4 * row['lead']
                     - 0.4 * min(row['skips'], 3) - 1.2 * any(WIKI_DEVICE.search(n) for n in names))
            rows.append((-score, title, 2 if focus else core >= 2, row))
    return [r[1:] for r in sorted(rows, key=lambda r: r[:2])]


@functools.lru_cache(None)
def _computing_wikipedia():
    """The computing articles of the English Wikipedia that are read most and are not among the vital ones.

    The best ones of computing_choice() give their lead and the start of some of their sections, the first
    5,000 more of it, until WIKI_COMPUTING characters are reached.
    """
    pages, size = {}, 0
    for title, core, row in computing_choice():
        text = re.sub(r' *\((?:[\s;,:/]|or|also|listen|pronounced|IPA)*\)', '', row['text'])
        blocks = wiki_blocks(text, WIKI_END, True, True)
        if not blocks or blocks[0].startswith('#'): continue
        first = len(pages) < 5000
        words = trimmed(blocks, (3200 if core else 2000) if first else (2400 if core == 2 else 2000 if core else 1500))
        if len(words) < 500: continue
        pages[title] = (words, other_names(title, text))
        size += len(words)
        if size >= WIKI_COMPUTING: break
    return pages


def computing_wikipedia():
    return sorted((Page(also(title, names), text) for title, (text, names) in _computing_wikipedia().items()), key=lambda p: (p.title.casefold(), p.title))


LEAVE = pathlib.Path(__file__).with_name('leave_out.txt')
NAMED = re.compile('|'.join(l for l in LEAVE.read_text().split('\n') if l.strip()) if LEAVE.exists() else r'(?!)', re.I)
ARTICLES = ('encyclopedia', 'wikipedia')


TAGS = re.compile(r'</?(?:strong|em|b|i|kbd|details|summary|div|span|p|a|sup|sub|img|center|dl|dt|dd|u|small|pre|blockquote|h[1-6]|figure|figcaption|picture|source|iframe|video|section|article|nav|footer|header|main|aside|caption|var|samp|mark|abbr|hr|code|font|label|input|button|svg|path|time|tt|nobr|wbr|ins|del|big)\b[^>]*>')


def outside_spans(part, change):
    """Applies `change` to the text of `part` that is not inline code."""
    return ''.join(piece if i % 2 else change(piece) for i, piece in enumerate(re.split(r'(``.+?``|`[^`\n]+`)', part)))


def plain(text):
    """Text for the newer packs: no HTML, template marks, rules or links to other files outside code, and a page that starts with words, not with a heading."""
    def words(part):
        part = re.sub(r':::no-loc text="([^"]*)":::', r'\1', part)
        part = re.sub(r'\{/\*.*?\*/\}|:::\w[^\n]*?:::', '', part)
        part = re.sub(r'<code\b[^>]*>(.*?)</code>', r'`\1`', flat_tables(re.sub(r'</?br\s*/?>', ' ', part)))
        part = TAGS.sub('', part)
        part = re.sub(r'\[\s*\]\([^)]*\)', '', part)
        part = re.sub(r'\[((?:[^\[\]\\]|\\.|\[[^\]]*\])+)\]\((?!https?:|mailto:)[^)\s]*(?:\([^)]*\)[^)\s]*)*\)', r'\1', part)
        part = re.sub(r'\[((?:[^\[\]\\]|\\.)+)\]\[[^\]]*\]', r'\1', part)
        return html.unescape(part).replace('\xa0', ' ')
    def clean(part):
        part = re.sub(r'\{%.*?%\}|<img\b[^>]*>', '', part, flags=re.S)
        part = re.sub(r'\[((?:[^\[\]`]|`[^`\n]*`){1,200}?)\]\[[^\]\n]*\]', r'\1', part)
        part = re.sub(r'\[([^\]\n]+)\]\(xref:\S*?\)(?=[\s.,;:|)]|$)', r'\1', part, flags=re.M)
        part = re.sub(r'<xref:([^>\s?]+)[^>\n]*>', lambda m: re.sub(r'`+\d+|\(.*$|\*$', '', urllib.parse.unquote(m[1])), part)
        part = re.sub(r'(?m)^(#{1,6} .*?)\s*\{[/#][^}]*\}\s*$', r'\1', part)
        kept, last = [], ''
        for line in outside_spans(part, words).split('\n'):
            bare = line.strip()
            if NAMED.search(line) and not line.startswith('#'): continue
            if re.fullmatch(r'toc::\[\]|>?\s*\[!(?:div|VIDEO)\b[^\]]*\]|\[[^\]]+\]:\s+\S+(\s+["(].*)?', bare): continue
            if re.fullmatch(r'([-*_])( ?\1){2,}|#{1,6}', bare) and not last.strip(): continue
            kept.append(line); last = line
        return '\n'.join(kept)
    def listing(found):
        rows = found[0].split('\n')
        return found[0] if len(found[0]) < 15000 else '\n'.join(rows[:60] + [rows[-1], '', 'The rest of this long listing is left out.'])
    text = re.sub(r'(?m)^([ \t]*)```([^`\n]+)```[ \t]*$', r'\1`\2`', text)
    text = re.sub(r'(?ms)^[ \t]*```.*?^[ \t]*```[ \t]*$', listing, outside_code(text, clean))
    # Leave out a section whose heading matches leave_out.txt.
    kept, drop, code = [], None, False
    for line in text.split('\n'):
        if line.lstrip().startswith('```'): code = bool(line.strip()[3:].strip('`')) or not code
        head = None if code or line.lstrip().startswith('```') else re.match(r'(#{1,6}) ', line)
        if head:
            if drop and len(head[1]) > drop: continue
            drop = len(head[1]) if NAMED.search(line) else None
            if drop: continue
        if not drop: kept.append(line)
    text = re.sub(r'\n{3,}', '\n\n', '\n'.join(kept)).strip()
    while re.match(r'#{1,6} [^\n]*(\n|$)', text): text = text.split('\n', 1)[1].strip() if '\n' in text else ''
    return text


def adoc2(text, fallback):
    """AsciiDoc for the newer packs: code blocks get fences, and lists, tables, notes, roles and manual page names become plain Markdown."""
    def words(part):
        part = re.sub(r'\[\.(?:filename|command|program)\]#([^#\n]+)#', r'`\1`', part)
        part = re.sub(r'\[[.#][\w.#-]*\]#([^#\n]+)#', r'\1', part)
        part = re.sub(r'\bman:([\w.+-]+)\[(\w+)\]', r'\1(\2)', part)
        part = re.sub(r'\bimage:\S*\[[^\]]*\]|\[\[[^\]]*\]\]', '', part)
        part = re.sub(r'\bcrossref:[\w-]+\[[^,\]]*,\s*([^\]]*)\]', r'\1', part)
        part = re.sub(r'\bcrossref:[\w-]+\[([^\]]*)\]', lambda m: m[1].replace('-', ' '), part)
        part = re.sub(r'<<[^,>]*,\s*([^>]*)>>', r'\1', part)
        part = re.sub(r'<<([^>]*)>>', lambda m: m[1].lstrip('_#').replace('-', ' ').replace('_', ' '), part)
        part = re.sub(r'\b(?:xref|link|mailto):[^\[\s]*\[([^\]]*)\]', lambda m: m[1].rstrip('^').split(',role=')[0].strip(), part)
        part = re.sub(r'(https?://[^\[\s]*)\[([^\]]*)\]', lambda m: m[2].rstrip('^').strip() or m[1], part)
        part = re.sub(r'\b(?:kbd|btn):\[([^\]]*)\]', r'\1', part)
        part = re.sub(r'\bmenu:([^\[\n]+)\[([^\]]*)\]', r'\1 > \2', part)
        part = re.sub(r'\bfootnote:\[([^\]]*)\]', r' (\1)', part)
        part = re.sub(r'pass:\w*\[([^\]]*)\]|\+\+\+(.*?)\+\+\+', lambda m: m[1] or m[2] or '', part)
        for name, value in (('nbsp', ' '), ('plus', '+'), ('startsb', '['), ('endsb', ']'), ('apos', "'"), ('empty', ''), ('sp', ' '), ('zwsp', ''), ('amp', '&'), ('lt', '<'), ('gt', '>'), ('asterisk', '*'), ('tilde', '~'), ('caret', '^'), ('backtick', '`'), ('vbar', '|')):
            part = part.replace('{' + name + '}', value)
        return part.replace('(R)', '\u00ae').replace('(TM)', '\u2122')
    out, block, lang, table, caption = [], None, '', False, None
    for line in text.replace('\r\n', '\n').split('\n'):
        bare = line.strip()
        if block:
            if bare == block:
                if block[0] in '-.': out += ['```', '']
                block = None
            elif block[0] in '-.': out.append(line)
            continue
        if re.fullmatch(r'-{4,}|\.{4,}|\+{4,}|/{4,}', bare):
            block = bare
            if caption: out += ['', caption + ':']
            if bare[0] in '-.': out += ['', '```' + lang]
            lang, caption = '', None
            continue
        source = re.fullmatch(r'\[(?:source)?,\s*([\w+-]+).*\]', bare)
        if source: lang = source[1]
        if bare.startswith(('image::', 'video::')): caption = None
        note = re.fullmatch(r'\[(NOTE|TIP|WARNING|IMPORTANT|CAUTION)\]', bare)
        if note: out += ['', note[1].capitalize() + ':']
        if re.fullmatch(r'[|!]={3,}', bare): table = not table
        if re.fullmatch(r"\[.*\]|:[\w-]+!?:.*|(?:ifn?def|ifeval|endif|include|toc|image|video)::.*|//.*|={4,}|_{4,}|\*{4,}|--|[|!]={3,}|'{3,}|<{3,}", bare): continue
        if caption and bare:
            out += ['', '**' + caption + '**', '']
        if bare: caption = None
        heading = re.match(r'(={1,6}) (?=\S)(.*)', line)
        title = re.fullmatch(r'\.([^\s.].*)', bare)
        if heading:
            line = '#' * len(heading[1]) + ' ' + outside_spans(heading[2].strip(), words)
        elif title:
            caption = outside_spans(title[1], words).rstrip(':.')
            continue
        else:
            line = outside_spans(re.sub(r'``([^`\n]+)``', r'`\1`', re.sub(r'`\+([^`]*)\+`', r'`\1`', line)), words)
            item = re.match(r'(\s*)(\*{1,5}|\.{1,5})\s+(?=\S)', line)
            term = re.fullmatch(r'(\S.*?)(?::{2,4}|;;)(?:\s+(\S.*))?', line.strip())
            if bare == '+': line = ''
            elif table and bare.startswith('|'):
                line = ' | '.join(c.strip() for c in re.split(r'(?<!\\)(?:\s|^)[\d.+*<^>]*[aehlmsv]?\|', ' ' + line.strip())[1:])
            elif item: line = '  ' * (len(item[2]) - 1) + ('* ' if item[2][0] == '*' else '1. ') + line[item.end():]
            elif term and not table and not re.search(r'https?:$', term[1]): line = '**' + term[1].strip() + '**' + (': ' + term[2] if term[2] else ':')
            line = re.sub(r'\s\+$', '', line)
        out.append(line)
    return markdown('\n'.join(out), fallback, False)


RST_DROP = {'image', 'figure', 'plot', 'raw', 'toctree', 'include', 'currentmodule', 'module', 'autosummary', 'autoclass', 'autofunction', 'automodule', 'highlight', 'role', 'default-role', 'meta', 'contents', 'index', 'testsetup', 'testcleanup', 'title', 'sectionauthor', 'replace', 'unicode', 'themeextlink', 'minigallery', 'bibliography', 'literalinclude', 'youtube'}
RST_CODE = {'code-block', 'sourcecode', 'code', 'prompt', 'ipython', 'parsed-literal', 'doctest', 'testcode', 'testoutput'}
RST_SAYS = {'note': 'Note:', 'warning': 'Warning:', 'tip': 'Tip:', 'important': 'Important:', 'caution': 'Caution:', 'attention': 'Attention:', 'hint': 'Hint:', 'seealso': 'See also:',
            'versionadded': 'Added in version {}.', 'versionchanged': 'Changed in version {}.', 'deprecated': 'Deprecated since version {}.'}


def rst2(text, fallback):
    """reStructuredText as Sphinx projects write it, for the newer packs: roles, maths, notes, and code and doctest blocks become Markdown."""
    lines, out, levels, i = text.replace('\r\n', '\n').replace('\t', '    ').split('\n'), [], [], 0
    mark = lambda s: bool(re.fullmatch(r'([=\-~^"\'#*+`.:_])\1{2,}', s.rstrip()))
    deep = lambda s: len(s) - len(s.lstrip())
    def block(start, indent):
        """Where the lines end that follow `start` and are blank or indented by more than `indent`, and those lines without their indent."""
        j = start
        while j < len(lines) and (not lines[j].strip() or deep(lines[j]) > indent): j += 1
        body = lines[start:j]
        while body and not body[-1].strip(): body.pop()
        return j, textwrap.dedent('\n'.join(body)).split('\n') if body else []
    def fence(pad, name, body):
        out.extend([''] + [pad + l for l in ['```' + name, *body, '```']] + [''])
    while i < len(lines):
        line = lines[i]
        pad = ' ' * deep(line)
        found = re.match(r'\s*\.\. (?:\|[^|]*\| )?([\w-]+)::\s*(.*)$', line)
        if found:
            j, body = block(i + 1, len(pad))
            name, said = found[1], found[2].strip()
            while body and re.match(r':[\w-]+:(?!`)', body[0]): body.pop(0)
            while body and not body[0].strip(): body.pop(0)
            if name in RST_CODE: fence(pad, said if re.fullmatch(r'[\w+-]*', said) else '', body)
            elif name == 'math': fence(pad, 'math', ([said] if said else []) + body)
            elif name not in RST_DROP:
                says = RST_SAYS.get(name, '')
                first = [pad + says.format(said)] if '{}' in says else [pad + says, pad + said] if says else [pad + '**' + said + '**'] if said and name in ('topic', 'dropdown', 'admonition', 'rubric', 'tab-item', 'card', 'grid-item-card') else []
                lines[i:j] = first + [''] + [pad + l for l in body] + ['']
                continue
            i = j
            continue
        cite = re.match(r'(\s*)\.\. \[([^\]]+)\]\s*(.*)', line)
        if cite: out.append(f'{cite[1]}[{cite[2]}] {cite[3]}')
        elif re.match(r'\s*\.\. _[^:]*:', line): pass
        elif re.match(r'\s*\.\.(\s|$)', line):
            i, _ = block(i + 1, len(pad))
            continue
        elif line.lstrip().startswith('>>>'):
            j = i
            while j < len(lines) and lines[j].strip(): j += 1
            fence(pad, 'python', [l[len(pad):] for l in lines[i:j]])
            i = j
            continue
        elif line.rstrip().endswith('::') and i + 1 < len(lines) and not lines[i + 1].strip():
            j, body = block(i + 1, len(pad))
            said = line.rstrip()[:-2].rstrip()
            if body:
                if said: out.append(said + ('' if said.endswith((':', '.')) else ':'))
                fence(pad, 'python' if body[0].startswith('>>>') else '', body)
                i = j
                continue
            out.append(line)
        else:
            over = mark(line) and i + 2 < len(lines) and mark(lines[i + 2]) and lines[i + 1].strip() and not mark(lines[i + 1])
            under = (not over and re.search(r'\w', line) and not line.startswith(' ') and not mark(line) and i + 1 < len(lines) and mark(lines[i + 1])
                     and len(lines[i + 1].rstrip()) >= len(line.rstrip()) - 1)
            if over or under:
                key = (line[0], True) if over else (lines[i + 1][0], False)
                if key not in levels: levels.append(key)
                out.append('#' * min(levels.index(key) + 1, 6) + ' ' + (lines[i + 1] if over else line).strip())
                i += 3 if over else 2
                continue
            if not (mark(line) and not line.startswith(' ') and (i == 0 or not lines[i - 1].strip())): out.append(line)
        i += 1
    def role(found):
        said = ' '.join(found[1].split())
        named = re.fullmatch(r'(.*?)\s*<[^>]*>', said)
        if named: return named[1]
        return said.lstrip('!').rsplit('.', 1)[-1] if said.startswith('~') else said.lstrip('!')
    def words(part):
        part = re.sub(r':math:`([^`]+)`', lambda m: '$' + ' '.join(m[1].split()) + '$', part)
        part = re.sub(r'(?m)^[ \t]*[*-] :ref:`sphx_glr_[^`]*`.*\n(?:[ \t]+\S.*\n)*', '', part)
        part = re.sub(r'(?m)^\*\*Examples\*\*\n(?:\s*\n)*(?![ \t]*[*-] )', '', part)
        part = re.sub(r':ref:`sphx_glr_[^`]*`', 'the scikit-learn example gallery', part)
        part = re.sub(r':(?:[\w+-]+:)*[\w+-]+:`([^`]+)`', role, part)
        part = re.sub(r'(?<!`)`([^`<]+?)\s*<[^`>]+>`__?', lambda m: ' '.join(m[1].split()), part)
        part = re.sub(r'(?<!`)`([^`]+)`__?(?![\w`])', r'\1', part)
        part = re.sub(r'``(.+?)``', r'`\1`', part, flags=re.S)
        part = re.sub(r'\|[A-Za-z][\w-]*\|_?|(?<=\])_(?=\W|$)', '', part)
        return part
    return markdown(outside_code('\n'.join(out), words), fallback, False)


REACT_SAYS = {'Pitfall': 'Pitfall:', 'Note': 'Note:', 'DeepDive': 'Deep dive:', 'Hint': 'Hint:', 'Solution': 'Solution:', 'Wip': 'Work in progress:', 'Canary': 'Canary:', 'Deprecated': 'Deprecated:', 'RSC': 'React Server Components:'}


def mdx2(text, fallback):
    """Markdown with components, for the newer packs: a component that marks a kind of note becomes its name, the others go, inline code stays as it is."""
    def words(part):
        part = re.sub(r'<(' + '|'.join(REACT_SAYS) + r')>', lambda m: '\n' + REACT_SAYS[m[1]] + '\n', part)
        return re.sub(r'</?[A-Z][\w.]*\b[^>]*>|\{/\*.*?\*/\}', '', flat_tables(part), flags=re.S)
    def clean(part):
        part = re.sub(r'(?m)^(?:import|export) .*$|<(?:Diagram|Illustration|Intro|YouTube|Sandpack|InlineToc)\b[^>]*/?>', '', part, flags=0)
        return outside_spans(part, words)
    return markdown(outside_code(text, clean), fallback, False)


def markdown2(text, fallback):
    """Markdown for the newer packs: HTML inside inline code stays, plain() takes the rest out."""
    return markdown(text, fallback, False)


def given(words):
    return dict(re.findall(r'([\w-]+)=["\u201c]([^"\u201d]*)["\u201d]', words))


@functools.lru_cache(None)
def _kubernetes():
    """The version the Kubernetes pages speak of, and the glossary: id to name and text."""
    base, terms = ROOT / 'kubernetes/website', {}
    version = re.search(r'(?m)^latest = "v(\d+)\.(\d+)"', (base / 'hugo.toml').read_text())
    for path in (base / 'content/en/docs/reference/glossary').glob('*.md'):
        front = re.match(r'---\n(.*?)\n---\n', path.read_text(), re.S)
        if not front: continue
        name, title = re.search(r'(?m)^id:\s*(\S+)', front[1]), re.search(r'(?m)^title:\s*(.+)$', front[1])
        terms[name[1] if name else path.stem] = (title[1].strip().strip('"\'') if title else path.stem, path.read_text()[front.end():].replace('<!--more-->', '').strip())
    return base, int(version[1]), int(version[2]), terms


def kubernetes_words(text, depth=0):
    base, major, minor, terms = _kubernetes()
    says = {'prerequisites': 'Before you begin', 'whatsnext': "What's next", 'objectives': 'Objectives', 'cleanup': 'Cleaning up', 'options': 'Options', 'synopsis': 'Synopsis', 'seealso': 'See also'}
    def short(found):
        name, said, has = found[1], found[2].strip(), given(found[2])
        if name == 'glossary_tooltip': return has.get('text') or terms.get(has.get('term_id'), (has.get('term_id', '').replace('-', ' '),))[0]
        if name == 'glossary_definition': return kubernetes_words(terms[has['term_id']][1], depth + 1) if has.get('term_id') in terms and depth < 2 else ''
        if name in ('note', 'caution', 'warning'): return f'\n**{name.capitalize()}:**\n'
        if name == 'alert': return f'\n**{has.get("title", "Note")}:**\n'
        if name == 'heading': return says.get(said.strip('"'), said.strip('"').capitalize())
        if name == 'feature-state':
            if has.get('for_k8s_version'): return f'FEATURE STATE: Kubernetes {has["for_k8s_version"]} [{has.get("state", "")}]'
            return f'FEATURE STATE: feature gate `{has["feature_gate_name"]}`' if has.get('feature_gate_name') else ''
        if name in ('code_sample', 'codenew', 'code'):
            path = base / 'content/en/examples' / has.get('file', '-')
            return f'\n`{has["file"]}`:\n\n```{has.get("language") or path.suffix[1:] or "yaml"}\n{path.read_text().strip()}\n```\n' if path.is_file() else ''
        if name == 'skew':
            words = said.split() or ['']
            if words[0] == 'currentPatchVersion': return f'{major}.{minor}.0'
            if words[0] == 'currentVersionAddMinor' and len(words) > 1: return f'{major}{words[2].strip(chr(34)) if len(words) > 2 else "."}{minor + int(words[1])}'
            return f'{major}.{minor}'
        if name == 'param': return {'version': f'v{major}.{minor}', 'fullversion': f'v{major}.{minor}.0'}.get(said.strip('"'), '')
        if name == 'include':
            path = base / 'content/en/includes' / said.strip('"')
            return kubernetes_words(re.sub(r'\A---\n.*?\n---\n', '', path.read_text(), flags=re.S), depth + 1) if path.is_file() and depth < 2 else ''
        if name == 'version-check': return 'To check the version, enter `kubectl version`.'
        if name == 'tab': return f'\n**{has["name"]}**\n' if has.get('name') else ''
        if name == 'api-reference': return has.get('text') or has.get('page', '').rsplit('/', 1)[-1].replace('-', ' ')
        return ''
    text = re.sub(r'(?s)\{\{< *(mermaid|comment) *>\}\}.*?\{\{< */\1 *>\}\}', '', text)
    text = re.sub(r'(?s)\{\{< *highlight (\w+)[^>]*>\}\}(.*?)\{\{< */highlight *>\}\}', lambda m: f'```{m[1]}\n{m[2].strip()}\n```', text)
    return re.sub(r'\{\{[<%]\s*(/?[\w/-]+)(.*?)/?[>%]\}\}', short, text, flags=re.S)


def kubernetes(text, fallback):
    """Kubernetes pages: glossary words, notes, versions, shared paragraphs and the example files they show are put in place."""
    return markdown(kubernetes_words(text), fallback, False)


@functools.lru_cache(None)
def _docker():
    base = ROOT / 'docker/docs'
    return base, {k: str(v) for k, v in yaml.safe_load((base / 'hugo.yaml').read_text()).get('params', {}).items() if isinstance(v, (str, int, float))}


def docker_words(text, depth=0):
    base, params = _docker()
    def short(found):
        name, said, has = found[1], found[2].strip(), given(found[2])
        if name == 'param': return params.get(said.strip('"'), '')
        if name == 'include':
            path = base / 'content/includes' / said.strip('"')
            return docker_words(re.sub(r'\A---\n.*?\n---\n', '', path.read_text(), flags=re.S), depth + 1) if path.is_file() and depth < 2 else ''
        if name in ('tab', 'accordion') and (has.get('name') or has.get('title')): return f'\n**{has.get("name") or has.get("title")}**\n'
        return ''
    return re.sub(r'\{\{[<%]\s*(/?[\w/-]+)(.*?)/?[>%]\}\}', short, text, flags=re.S)


def docker(text, fallback):
    """Docker pages: version numbers, shared paragraphs and tab names are put in place."""
    return markdown(docker_words(text), fallback, False)


def seconds():
    """30 seconds of code: one page for a snippet, named by its task and its language."""
    base = ROOT / 'chalarangelo/30-seconds-of-code/content/snippets'
    for folder, language in (('js', 'JavaScript'), ('python', 'Python'), ('css', 'CSS'), ('html', 'HTML'), ('git', 'Git'), ('react', 'React')):
        for path in sorted((base / folder / 's').glob('*.md')):
            text = re.sub(r'(?m)^@\[[^\]]*\]\([^)]*\)[ \t]*\n', '', path.read_text())
            pieces = re.split(r'(?ms)(^[ \t]*```.*?^[ \t]*```[ \t]*$)', text)
            for i in range(0, len(pieces), 2):  # the site's own elements, outside code
                pieces[i] = re.sub(r'(?s)<(style|script|step-visualizer|baseline-support)\b.*?</\1>', '', pieces[i])
                pieces[i] = re.sub(r'</?(?:dfn|dnf|latex-expression|code-tabs|baseline-support)\b[^>]*>', '', pieces[i])
            page = markdown(''.join(pieces), path.stem.replace('-', ' '), False)
            yield page._replace(title=page.title if re.search(r'(?i)\b' + re.escape(language) + r'\b', page.title) else f'{page.title} ({language})')


def learnx(text, fallback):
    """Learn X in Y minutes: a tour of a language as one long program with comments. The program is cut into
    sections at its banner comments, and a long part into blocks at empty lines."""
    banner = lambda l: bool(re.fullmatch(r'\s*(?:(?://|#|--|;|%|\*|/\*|\(\*|<!--|"|\')\s*)?([#/\-=*;%~+_])\1{9,}\s*(?:\*/|\*\)|-->)?\s*', l))
    mark = r'^\s*(?://+|#+|--+|;+|%+|\*+|/\*+|\(\*|<!--|"|\')\s*|\s*(?:\*/|\*\)|-->|#+|/+|\*+)\s*$'
    lines, out, i = text.replace('\r\n', '\n').split('\n'), [], 0
    def flush(lang, part):
        groups, chunk, size = [g for g in re.split(r'\n\s*\n', '\n'.join(part)) if g.strip()], [], 0
        for group in groups + [None]:
            if chunk and (group is None or size + len(group) > 2400):
                out.extend(['', '```' + lang, '\n\n'.join(chunk), '```', ''])
                chunk, size = [], 0
            if group is not None: chunk.append(group); size += len(group)
    while i < len(lines):
        if lines[i].startswith('```') and lines[i].strip() != '```':
            lang = lines[i][3:].strip()
            end = next((j for j in range(i + 1, len(lines)) if lines[j].startswith('```')), len(lines))
            code, part, j = lines[i + 1:end], [], 0
            while j < len(code):
                if banner(code[j]):
                    k, title = j + 1, []
                    while k < len(code) and k - j <= 4 and code[k].strip() and not banner(code[k]): title.append(code[k]); k += 1
                    if title and k < len(code) and banner(code[k]):
                        flush(lang, part)
                        name = ' '.join(re.sub(mark, '', re.sub(mark, '', t)).strip() for t in title)
                        out.append('## ' + re.sub(r'^\d+\.\s*', '', name).strip(' :'))
                        part, j = [], k + 1
                        continue
                part.append(code[j]); j += 1
            flush(lang, part)
            i = end + 1
            continue
        out.append(lines[i]); i += 1
    return markdown(re.sub(r'(?m)^```[\w+#-]*\n\s*```\n', '', '\n'.join(out)), fallback, False)


def tidy_readme(text, fallback):
    """A README as a page: without its table of contents, badges and links to translations."""
    text = re.sub(r'(?m)^[ \t]*[*+-] \[[^\]]*\]\(#[^)]*\)[ \t]*\n', '', text)
    text = re.sub(r'(?m)^.*(?:\]\([^)]*\)[^\n]*){3,}[^\x00-\x7f][^\n]*\n|^.*[^\x00-\x7f][^\n]*(?:\]\([^)]*\)[^\n]*){3,}\n', '', text)
    return markdown(re.sub(r'(?m)^#{1,3} (?:Table of Contents|Contents)\s*\n', '', text), fallback, False)


def fit(title, text, most=3000):
    """Splits sections longer than MOST characters between paragraphs, never inside a code block."""
    sections, code = [[None, []]], False
    for block in re.split(r'\n{2,}(?=\S)', text):
        fences = len(re.findall(r'(?m)^\s*(```|~~~)', block))
        if not code and re.match(r'#{1,6} ', block):
            head, _, rest = block.partition('\n')
            sections.append([head, [rest] if rest.strip() else []])
        elif code: sections[-1][1][-1] += '\n\n' + block
        else: sections[-1][1].append(block)
        if fences % 2: code = not code
    out = []
    for head, blocks in sections:
        level, name = (head.split(' ', 1) if head else ('##', title))
        chunk, first = [], True
        def flush():
            nonlocal first
            if not chunk and not (first and head): return
            line = head if first else f'{level} {name} (continued)'
            out.append('\n\n'.join(([line] if line else []) + chunk))
            chunk.clear(); first = False
        for b in blocks:
            pieces = [b]
            if len(b) > most and not re.search(r'(?m)^\s*(```|~~~)', b):  # a long run of lines: cut it between lines
                pieces, size = [[]], 0
                for line in b.split('\n'):
                    if pieces[-1] and size + len(line) > most: pieces.append([]); size = 0
                    pieces[-1].append(line); size += len(line) + 1
                pieces = ['\n'.join(x) for x in pieces]
            for piece in pieces:
                if chunk and sum(len(c) + 2 for c in chunk) + len(piece) > most: flush()
                chunk.append(piece)
        flush()
    return '\n\n'.join(out)


def tldr():
    """One page for a command on a system: what it does, then each example with its command line."""
    systems = {'common': 'any system', 'linux': 'Linux', 'windows': 'Windows', 'osx': 'macOS', 'android': 'Android', 'freebsd': 'FreeBSD'}
    for system, label in systems.items():
        for path in sorted((ROOT / 'tldr-pages/tldr/pages' / system).glob('*.md')):
            first, *lines = path.read_text().split('\n')
            about = ' '.join(l[2:] for l in lines if l.startswith('> ') and not l.startswith(('> More information', '> See also')))
            rest = [l for l in lines if l.strip() and not l.startswith('>')]
            rest = [l for i, l in enumerate(rest) if not NAMED.search(' '.join(rest[i - i % 2:i - i % 2 + 2]))]
            yield Page(f'{first.lstrip("# ").strip()} ({label})', about + '\n\n' + '\n\n'.join(rest))


def d2l(text, fallback):
    """Dive into Deep Learning shows its code for several frameworks: the PyTorch version is kept."""
    out, keep, lines, i = [], True, text.split('\n'), 0
    while i < len(lines):
        line = lines[i]
        if line.startswith('```'):
            end = next((j for j in range(i + 1, len(lines)) if lines[j].startswith('```')), len(lines))
            cell = lines[i + 1:end]
            if line.startswith('```{.python .input'):
                tabs = cell[0][6:].replace(' ', '').split(',') if cell and cell[0].startswith('#@tab') else ['mxnet']
                if 'pytorch' in tabs or 'all' in tabs:
                    out += ['```python', *[re.sub(r'\s*#@save\s*$', '', c) for c in cell if not c.startswith('#@tab')], '```']
            elif not line.startswith('```toc') and keep:
                out += ['```' + (line[3:] if re.fullmatch(r'```\w*', line) else ''), *cell, '```']
            i = end + 1
            continue
        if line.startswith(':begin_tab:'): keep = bool(re.search(r'`(pytorch|all)`|pytorch', line))
        elif line.startswith(':end_tab:'): keep = True
        elif keep and not re.match(r':(label|width|eqlabel):`', line): out.append(line)
        i += 1
    names = {'fig': 'the figure', 'sec': 'that section', 'chap': 'that chapter', 'tab': 'the table', 'eq': 'the equation', 'subsec': 'that section'}
    text = re.sub(r':(?:numref|ref|eqref):`+([a-z]+)[^`]*`+', lambda m: names.get(m[1], 'that part'), '\n'.join(out))
    return markdown(re.sub(r'\s*:(?:cite|citet|citep):`[^`]*`', '', text), fallback, False)


def dotnet(repo, *globs, skip):
    """Microsoft pages that take their code samples from files: the sample, or the named part of it, is put in place."""
    base = ROOT / repo
    for path in sorted({p for g in globs for p in base.glob(g)}):
        name = str(path.relative_to(base))
        if re.search(skip, name): continue
        def sample(found):
            given = dict(re.findall(r'(\w+)="([^"]*)"', found[0]))
            other = (path.parent / given.get('source', '')).resolve() if given.get('source', '').startswith(('.', 'snippets', '~')) or '/' in given.get('source', '') else None
            if given.get('source', '').startswith('~/'): other = (base / given['source'][2:]).resolve()
            if not other or not other.is_file(): return ''
            words = other.read_text(errors='replace')
            if given.get('id'):
                part = re.search(r'(?s)<' + re.escape(given['id']) + r'>[^\n]*\n(.*?)\n[^\n]*</' + re.escape(given['id']) + '>', words)
                if not part: return ''
                words = part[1]
            elif given.get('range'):
                rows, pick = words.split('\n'), []
                for piece in given['range'].split(','):
                    a, dash, b = piece.strip().partition('-')
                    if a.isdigit(): pick += rows[int(a) - 1:(int(b) if b.isdigit() else None) if dash else int(a)]
                words = '\n'.join(pick)
            words = '\n'.join(l for l in words.split('\n') if not re.search(r'(//|#|<!--)\s*</?\w+>\s*(-->)?\s*$', l))
            return f'```{given.get("language", "")}\n{textwrap.dedent(words).strip()}\n```' if words.strip() else ''
        text = path.read_text(errors='replace')
        if re.search(r'(?m)^(redirect_url|ROBOTS: NOINDEX)', text[:2000]): continue
        text = re.sub(r':::code\b[^\n]*?:::', sample, text)
        text = re.sub(r'\[!INCLUDE\s*\[[^\]]*\]\([^)]*\)\]|:::(?:zone|row|column|moniker)[^\n]*:::|:::(?:zone-end|row-end|column-end|moniker-end)', '', text)
        yield markdown(text, path.stem.replace('-', ' '), False)._replace(changed=changed(repo, name, text))


def readme(repo, name='README.md'):
    return files(repo, name, skip='$^')


HOME = 'https://github.com/vortexq89/Uncensored-Local-AI-Multiplatform'
HOME_APP = 'https://github.com/vortexq89/Project-VortexQ8'  # the later guides are published with the app
GUIDES = pathlib.Path(__file__).resolve().parent / 'guides'


def guide(name):
    """Pages written for this collection: the numbered files in guides/NAME next to this script."""
    for path in sorted((GUIDES / name).glob('[0-9]*.md')):
        yield markdown(path.read_text(), path.stem)


def parts(text, level, lead=None):
    """Cuts a Markdown text into pages at its headings of one level. LEAD(title) gives the first sentence
    for a part that starts with a code block."""
    title, lines, code = None, [], False
    def page():
        body = '\n'.join(lines).strip()
        if title and lead and body.startswith(('```', '#')): body = lead(title) + '\n\n' + body
        return Page(title, body)
    for line in text.replace('\r\n', '\n').split('\n'):
        if line.lstrip().startswith('```'): code = not code
        head = None if code else re.match(r'(#{1,6}) +(.*?)(?:\s+#+)?\s*$', line)
        if head and len(head[1]) == level:
            if title: yield page()
            title, lines = re.sub(r'[*`_]', '', head[2]).strip(), []
        elif head and len(head[1]) < level: 
            if title: yield page()
            title, lines = None, []
        elif title is not None: lines.append(line)
    if title: yield page()


def tasks(name):
    """The how-to guides written for this collection: one page for a task."""
    how = lambda title: f'How to {title[0].lower()}{title[1:]}:'
    for path in sorted((GUIDES / name).glob('[0-9]*.md')):
        for page in parts(path.read_text(), 2, how):
            yield markdown(f'# {page.title}\n\n{page.text}', page.title, False)._replace(title=page.title)


def chapters(repo, name, level, convert, skip=r'$^', lead=None):
    """One page for each part of a long README."""
    for page in parts((ROOT / repo / name).read_text(errors='replace'), level, lead):
        if re.search(skip, page.title) or not page.text.strip(): continue
        yield convert(f'# {page.title}\n\n{page.text}', page.title)._replace(title=page.title.capitalize() if page.title.isupper() else page.title)


def setext(text, fallback):
    text = re.sub(r'(?m)^(\S.*)\n=+[ \t]*$', r'# \1', text.replace('\\_', '_'))
    return markdown(re.sub(r'(?m)^(\S.*)\n-{3,}[ \t]*$', r'## \1', text), fallback)


def harmony():
    base = ROOT / 'pardeike/harmony/Documentation'
    def include(found):
        path, _, region = found[1].partition('?name=')
        code = (base / 'articles' / path).resolve().read_text(errors='replace')
        if region:
            part = re.search(r'// <' + re.escape(region) + r'>\n(.*?)\n[ \t]*// </' + re.escape(region) + '>', code, re.S)
            code = part[1] if part else ''
        lines = [l for l in code.split('\n') if not re.match(r'\s*// </?\w+>\s*$', l)]
        indent = min((len(l) - len(l.lstrip()) for l in lines if l.strip()), default=0)
        return '```csharp\n' + '\n'.join(l[indent:] for l in lines) + '\n```'
    for path in sorted((base / 'articles').glob('*.md')):
        if path.stem == 'toc': continue
        text = re.sub(r'\[!code-csharp\[[^\]]*\]\(([^)]*)\)\]', include, path.read_text(errors='replace'))
        name = str(path.relative_to(ROOT / 'pardeike/harmony'))
        page = markdown(text, path.stem)
        if path.stem != 'patching' and 'patching' in path.stem: page = page._replace(title=path.stem.replace('-', ' ').capitalize())
        yield page._replace(changed=changed('pardeike/harmony', name, text))


def luajit():
    base = ROOT / 'luajit/luajit'
    for path in sorted(base.glob('doc/*.html')):
        if path.stem in ('contact', 'install'): continue
        text = path.read_text(errors='replace')
        text = re.sub(r'<div id="(?:nav|site|foot)">.*?</div>', '', text, flags=re.S)
        yield web(text, path.stem)._replace(changed=changed('luajit/luajit', str(path.relative_to(base)), text))


def wow_api():
    base = ROOT / 'ketho/vscode-wow-api/Annotations/Core'
    groups = (('', 'Blizzard_APIDocumentationGenerated/*.lua'), ('', 'Data/Wiki.lua'), ('', 'Data/CVar.lua'), ('', 'Data/Enum.lua'),
              ('Widget ', 'Widget/**/*.lua'), ('Lua ', 'Lua/*.lua'), ('', 'ScriptObject/*.lua'))
    for prefix, pattern in groups:
        for path in sorted(base.glob(pattern)):
            text = path.read_text(errors='replace')
            space = re.search(r'(?m)^(C_\w+) = \{\}', text)
            title = prefix + (space[1] if space else {'Wiki': 'Global functions', 'CVar': 'Console variables', 'Enum': 'Enumerations'}.get(path.stem, re.sub(r'(Shared)?Documentation$', '', path.stem)))
            out = []
            for block in re.split(r'\n\s*\n', text):
                lines = [l for l in block.split('\n') if l.strip() and '---@meta' not in l and not l.startswith('---[Documentation]') and l.strip() != '---']
                if not lines: continue
                joined = '\n'.join(lines)
                named = (re.search(r'(?m)^(?:local )?function ([\w.:]+)\(', joined) or re.search(r'(?m)^---@(?:class|enum|alias) ([\w.]+)', joined))
                if not named and all(re.fullmatch(r'[\w.]+ = \{\}', l) for l in lines): continue
                out.append((f'## {named[1]}\n\n' if named else '') + '```lua\n' + joined + '\n```')
            if out: yield Page(title, '\n\n'.join(out), changed('ketho/vscode-wow-api', str(path.relative_to(ROOT / 'ketho/vscode-wow-api')), text))
    events = {}
    for name, payload in re.findall(r'(?m)^---\|"(\w+)"(?: # `([^`]*)`)?', (base / 'Data/Event.lua').read_text()):
        events.setdefault(name.split('_')[0], []).append(f'- {name}' + (f': {payload}' if payload else ''))
    yield Page('Events', 'Frame events and the values each one passes to its handler.\n\n' + '\n\n'.join(f'## {k} events\n\n' + '\n'.join(v) for k, v in sorted(events.items())), changed('ketho/vscode-wow-api', 'Annotations/Core/Data/Event.lua', ''))

def outside_code(text, change):
    parts = re.split(r'(?ms)(^[ \t]*```.*?^[ \t]*```[ \t]*$)', text)
    return ''.join(part if i % 2 else change(part) for i, part in enumerate(parts))


def docfx(repo, *globs):
    """Pages that take their text and code samples from other files."""
    base = ROOT / repo
    for path in sorted({p for g in globs for p in base.glob(g)}):
        def include(found):
            other = (path.parent / found[2]).resolve()
            if not other.is_file(): return ''
            words = other.read_text(errors='replace')
            return words if found[1] == 'INCLUDE' else f'```{other.suffix[1:]}\n{words.strip()}\n```'
        text = re.sub(r'\[!(INCLUDE|code-\w+)\s*\[[^\]]*\]\(([^)?]*)[^)]*\)\]', include, path.read_text(errors='replace'))
        yield markdown(text, path.stem)._replace(changed=changed(repo, str(path.relative_to(base)), text))


ROBLOX = ('code|img|kbd|AlertTitle|Alert|figure|figcaption|GridContainer|Grid|br|TabItem|Tabs|tbody|table|thead|tr|video|Typography|ul|ol|a|b|BaseAccordion|'
          'AccordionSummary|AccordionDetails|div|Chip|Button|p|strong|h[1-6]|source|CardContent|CardMedia|Card|iframe|center|Translation|ColorSwatch|'
          'LuauPlayground|audio|font|blockquote|span|sup|button|StepLabel|Step|BetaAlert|i|u|em')


def flat_tables(part):
    part = re.sub(r'<li\b[^>]*>', '- ', re.sub(r'</t[dh]>', ' | ', re.sub(r'</tr>', '\n', part)))
    return re.sub(r'</?(?:table|thead|tbody|tfoot|tr|td|th|ul|ol|li|colgroup|col)\b[^>]*>', '', part)


def roblox_clean(part):
    return re.sub(r'</?(?:' + ROBLOX + r')\b[^>]*>', '', flat_tables(part))


def roblox_words(text):
    text = re.sub(r'`(?:Class|Datatype|Library|Global|Enum)\.[^`|]*\|([^`]+)`', r'`\1`', text)
    return re.sub(r'`(?:Class|Datatype|Library|Global)\.([^`]+)`', r'`\1`', text)


def roblox_guides():
    base = ROOT / 'roblox/creator-docs/content/en-us'
    folders = ('luau scripting cloud cloud-services players characters input ui physics workspace parts animation sound effects environment '
               'performance-optimization projects studio tutorials chat matchmaking get-started').split()
    for path in sorted(p for f in folders for p in (base / f).rglob('*.md')):
        if path.name == 'mcp.md': continue
        text = outside_code(roblox_words(path.read_text(errors='replace')), roblox_clean)
        name = str(path.relative_to(ROOT / 'roblox/creator-docs'))
        yield markdown(text, path.stem.replace('-', ' '))._replace(changed=changed('roblox/creator-docs', name, text))


def roblox_api():
    base = ROOT / 'roblox/creator-docs/content/en-us/reference/engine'
    def words(value, deeper=''):
        value = outside_code(roblox_words((value or '').strip()), roblox_clean)
        return outside_code(value, lambda part: re.sub(r'(?m)^(#{1,5}) ', r'\1' + deeper + ' ', part)) if deeper else value
    for kind in ('classes', 'datatypes', 'libraries', 'globals', 'enums'):
        for path in sorted((base / kind).glob('*.yaml')):
            data = yaml.load(path.read_text(), Loader=getattr(yaml, 'CSafeLoader', yaml.SafeLoader))
            out = [words(data.get('description') or data.get('summary'), '#')]
            if data.get('inherits'): out.append('Inherits: ' + ', '.join(data['inherits']))
            if data.get('deprecation_message'): out.append('Deprecated: ' + words(data['deprecation_message']))
            if data.get('items'):
                out.append('\n'.join(f"- {item['name']} ({item.get('value')}): " + ' '.join(words(item.get('summary')).split()) for item in data['items']))
            for group in ('constructors', 'constants', 'properties', 'methods', 'functions', 'events', 'callbacks', 'math_operations'):
                for member in data.get(group) or []:
                    if group == 'math_operations':
                        out.append(f"## {member['type_a']} {member['operation']} {member['type_b']}\n\nReturns {member['return_type']}. " + words(member.get('summary')))
                        continue
                    line = member['name']
                    if 'parameters' in member:
                        line += '(' + ', '.join(f"{a['name']}: {a.get('type')}" + (f" = {a['default']}" if a.get('default') not in (None, '') else '') for a in member['parameters'] or []) + ')'
                    result = [r.get('type') for r in member.get('returns') or [] if r.get('type')]
                    if result or member.get('type'): line += ': ' + (', '.join(result) or str(member.get('type')))
                    notes = [f'`{line}`']
                    safe = member.get('security')
                    safe = ', '.join(f'{k} {v}' for k, v in safe.items() if v != 'None') if isinstance(safe, dict) else ('' if safe in (None, 'None') else str(safe))
                    if safe: notes.append('Security: ' + safe + '.')
                    if member.get('tags'): notes.append('Tags: ' + ', '.join(member['tags']) + '.')
                    if member.get('deprecation_message'):
                        out.append(f"## {member['name']} (deprecated)\n\n" + ' '.join(notes) + '\n\n' + words(member['deprecation_message']))
                        continue
                    for a in member.get('parameters') or []:
                        if (a.get('summary') or '').strip(): notes.append(f"- {a['name']}: " + ' '.join(words(a['summary']).split()))
                    for r in member.get('returns') or []:
                        if (r.get('summary') or '').strip(): notes.append('- Returns: ' + ' '.join(words(r['summary']).split()))
                    out.append(f"## {member['name']}\n\n" + '\n'.join(notes) + '\n\n' + words(member.get('description') or member.get('summary'), '##'))
            name = str(path.relative_to(ROOT / 'roblox/creator-docs'))
            yield Page(data['name'] + (' (enum)' if kind == 'enums' else ''), '\n\n'.join(o for o in out if o), changed('roblox/creator-docs', name, ''))


def mdx(text, fallback):
    def clean(part):
        return re.sub(r'</?[A-Z][\w.]*\b[^>]*>', '', re.sub(r'(?m)^(?:import|export) .*$', '', flat_tables(part)))
    return markdown(outside_code(text, clean), fallback)


def hugo(text, fallback):
    return markdown(re.sub(r'\{\{[<%].*?[>%]\}\}', '', text, flags=re.S), fallback)


def attack():
    clean = lambda s: re.sub(r'\(Citation: [^)]*\)', '', re.sub(r'</?code>', '`', s or '')).strip()
    for domain in ('enterprise', 'mobile'):
        data = json.loads((ROOT / f'mitre-attack/attack-stix-data/{domain}-attack/{domain}-attack.json').read_text())['objects']
        live = {o['id']: o for o in data if not o.get('revoked') and not o.get('x_mitre_deprecated')}
        ident = lambda o: next((r['external_id'] for r in o.get('external_references', []) if r['source_name'].startswith('mitre')), '')
        label = lambda o: f"{o['name']} ({ident(o)})"
        links = collections.defaultdict(list)
        for o in live.values():
            if o['type'] == 'relationship' and o['source_ref'] in live and o['target_ref'] in live:
                links[o['target_ref']].append(o); links[o['source_ref']].append(o)
        analytics = {k: o for k, o in live.items() if o['type'] == 'x-mitre-analytic'}
        for o in sorted((o for o in live.values() if o['type'] in ('attack-pattern', 'malware', 'tool', 'intrusion-set', 'course-of-action')), key=ident):
            out = [clean(o.get('description'))]
            if o.get('x_mitre_platforms'): out.append('Platforms: ' + ', '.join(o['x_mitre_platforms']))
            if o.get('aliases') or o.get('x_mitre_aliases'): out.append('Also known as: ' + ', '.join(o.get('aliases') or o['x_mitre_aliases']))
            if o.get('kill_chain_phases'): out.append('Tactics: ' + ', '.join(k['phase_name'].replace('-', ' ') for k in o['kill_chain_phases']))
            if o.get('x_mitre_detection'): out.append('## Detection\n\n' + clean(o['x_mitre_detection']))
            uses, mitigations, detects = [], [], []
            for r in links[o['id']]:
                other = live[r['source_ref'] if r['target_ref'] == o['id'] else r['target_ref']]
                text = clean(r.get('description'))
                if r['relationship_type'] == 'mitigates': mitigations.append(f'- {label(other)}: {text}')
                elif r['relationship_type'] == 'uses' and r['source_ref'] == o['id']: uses.append(f'- {label(other)}: {text}')
                elif r['relationship_type'] == 'detects' and r['target_ref'] == o['id']:
                    detects.append('- ' + other['name'] + ''.join('\n  - ' + clean(analytics[a].get('description')) for a in other.get('x_mitre_analytic_refs', []) if a in analytics))
            if detects: out.append('## Detection\n\n' + '\n'.join(detects))
            if mitigations: out.append('## Mitigations\n\n' + '\n'.join(sorted(mitigations)))
            if uses: out.append('## Uses\n\n' + '\n'.join(sorted(uses)))
            yield Page(label(o), '\n\n'.join(p for p in out if p))


def sigma():
    base = ROOT / 'sigmahq/sigma'
    for path in sorted(p for d in ('rules', 'rules-emerging-threats', 'rules-threat-hunting') for p in (base / d).rglob('*.yml')):
        text = path.read_text(errors='replace').strip()
        title = re.search(r'^title: (.+)$', text, re.M)
        # Whole rules, because the license asks to keep the author.
        yield Page(title[1] if title else path.stem, f'Rule: https://github.com/SigmaHQ/sigma/blob/master/{path.relative_to(base)}\n```yaml\n{text}\n```')


BY_SA = 'CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/'
BY = 'CC BY 4.0, https://creativecommons.org/licenses/by/4.0/'
APACHE = 'Apache License 2.0, https://www.apache.org/licenses/LICENSE-2.0'
MASTG = ('OWASP MASTG', 'owasp/mastg', 'The OWASP Foundation', BY_SA)

PACKS = {
    'reverse-engineering': ('Reverse engineering', [
        # Courses and walkthroughs
        ('Reversing for Everyone (course)', 'mytechnotalent/reverse-engineering-tutorial', 'Kevin Thomas', APACHE, lambda: book('mytechnotalent/reverse-engineering-tutorial', 'reversing-for-everyone.pdf', r' {4,}Part \d+ ?[:\u2013-] ?\S', ('x86', 'ARM 32-bit 1', 'ARM 32-bit 2', 'x64', 'ARM 64-bit', 'Raspberry Pi Pico'))),
        ('Embedded Hacking (course)', 'mytechnotalent/embedded-hacking', 'Kevin Thomas', APACHE, lambda: files('mytechnotalent/embedded-hacking', 'WEEK*/*.md')),
        ('Hacking Windows (course)', 'mytechnotalent/hacking-windows', 'Kevin Thomas', APACHE, lambda: book('mytechnotalent/hacking-windows', 'Hacking_Windows.pdf', r' {4,}Chapter \d+: \S')),
        ('Computing 101 (assembly course)', 'pwncollege/computing-101', 'pwn.college', 'BSD 2-Clause, text below', computing),
        ('Firmware workshop', 'emproof-com/workshop_firmware_reverse_engineering', 'emproof', 'GPL 2.0, text below', firmware),
        ('Time travel debugging (FLARE)', 'mandiant/flare-learning-hub', 'Mandiant', APACHE, lambda: files('mandiant/flare-learning-hub', 'ttd/README.md', 'macc/README.md', skip='$^')),
        ('Malware analysis notes (OALABS)', 'oalabs/research', 'OALABS', APACHE, lambda: notebooks('oalabs/research', '_notebooks/*.ipynb', 'spectre-ops|2026-06-16-compromised')),
        ('Testing handbook', 'trailofbits/testing-handbook', 'Trail of Bits', BY, lambda: files('trailofbits/testing-handbook', 'content/docs/fuzzing/**/*.md', 'content/docs/static-analysis/**/*.md', 'content/docs/languages/**/*.md', skip=r'(?i)resources|template')),
        # Tools and references
        (*MASTG, lambda: files('owasp/mastg', 'Document/0x04*.md', 'Document/0x05*.md', 'Document/0x06*.md', 'techniques/**/*.md', 'knowledge/**/*.md', 'tools/**/*.md', 'best-practices/*.md')),
        ('radare2 book', 'radareorg/radare2-book', 'The radare2 book authors', BY_SA, lambda: files('radareorg/radare2-book', 'src/**/*.md')),
        ('Ghidra', 'nationalsecurityagency/ghidra', 'National Security Agency', APACHE, lambda: itertools.chain(pdf('nationalsecurityagency/ghidra', 'GhidraDocs/GhidraClass/Advanced/improvingDisassemblyAndDecompilation.pdf', 'Improving disassembly and decompilation'), files('nationalsecurityagency/ghidra', 'GhidraDocs/languages/**/*.md', 'GhidraDocs/GhidraClass/Debugger/*.md', 'GhidraDocs/GhidraClass/**/*withNotes.html', 'GhidraDocs/GhidraClass/Intermediate/*.html', 'GhidraDocs/GhidraClass/Advanced/*.html', 'GhidraDocs/GhidraClass/AdvancedDevelopment/*.html', 'GhidraDocs/GhidraClass/BSim/*.md', 'GhidraDocs/CheatSheet.html'))),
        ('WinDbg', 'microsoftdocs/windows-driver-docs', 'Microsoft', BY, lambda: files('microsoftdocs/windows-driver-docs', 'windows-driver-docs-pr/debugger/**/*.md')),
        ('angr', 'angr/angr', 'The Regents of the University of California and others', 'BSD 2-Clause, text below', lambda: files('angr/angr', 'docs/**/*.md', 'docs/**/*.rst')),
        ('Frida', 'frida/frida-website', 'Ole André Vadla Ravnås and others', 'MIT, text below', lambda: files('frida/frida-website', '_i18n/en/_docs/**/*.md')),
        ('OWASP FSTM (firmware)', 'scriptingxss/owasp-fstm', 'Aaron Guzman and the OWASP Foundation', BY_SA, lambda: files('scriptingxss/owasp-fstm', '*.md', skip=r'(?i)contributing|license|summary')),
        ('x64dbg', 'x64dbg/docs', 'x64dbg', 'MIT, text below', lambda: files('x64dbg/docs', 'commands/**/*.md', 'commands/**/*.rst', 'introduction/*', 'gui/**/*.md', 'gui/**/*.rst', 'developers/**/*.md', 'developers/**/*.rst')),
        ('Rizin book', 'rizinorg/book', 'The Rizin book authors', BY, lambda: files('rizinorg/book', 'src/**/*.md')),
        ('Binary Ninja', 'vector35/binaryninja-api', 'Vector 35 Inc', 'MIT, text below', lambda: files('vector35/binaryninja-api', 'docs/getting-started.md', 'docs/guide/**/*.md', 'docs/dev/*.md', skip=r'(?i)enterprise|themes|documentation')),
        ('GEF', 'hugsy/gef', 'crazy rabbidz', 'MIT, text below', lambda: files('hugsy/gef', 'docs/commands/*.md', 'docs/functions/*.md', 'docs/config.md', 'docs/faq.md', 'docs/api.md')),
        ('jadx', 'skylot/jadx', 'skylot', APACHE, lambda: files('skylot/jadx', 'README.md', skip='$^')),
        ('capa', 'mandiant/capa', 'Mandiant', APACHE, lambda: files('mandiant/capa', 'doc/*.md', skip='release')),
        ('FLOSS', 'mandiant/flare-floss', 'Mandiant', APACHE, lambda: files('mandiant/flare-floss', 'doc/*.md', skip='test')),
        ('Go internals', 'golang/go', 'The Go Authors', 'BSD 3-Clause, text below', lambda: files('golang/go', 'doc/godebug.md', 'src/cmd/compile/abi-internal.md', 'src/cmd/compile/internal/ssa/README.md', 'src/runtime/HACKING.md', skip='$^')),
        ('Delve (Go debugger)', 'go-delve/delve', 'Derek Parker and contributors', 'MIT, text below', lambda: files('go-delve/delve', 'Documentation/cli/*.md', 'Documentation/usage/*.md', 'Documentation/api/*.md', 'Documentation/faq.md', skip=r'(?i)/readme')),
        ('binwalk (firmware)', 'refirmlabs/binwalk', 'ReFirmLabs', 'MIT, text below', lambda: files('refirmlabs/binwalk', 'README.md', skip='$^')),
        ('unsquashfs and mksquashfs', 'plougher/squashfs-tools', 'Phillip Lougher', 'GPL 2.0, text below', lambda: files('plougher/squashfs-tools', 'Documentation/4.7.3/USAGE*.md', 'Documentation/4.7.3/README.md')),
        ('UBI Reader (firmware)', 'onekey-sec/ubi_reader', 'Jason Pruitt and contributors', 'GPL 3.0, https://www.gnu.org/licenses/gpl-3.0.txt', lambda: files('onekey-sec/ubi_reader', 'README.md', skip='$^')),
        ('GoReSym (Go programs)', 'mandiant/goresym', 'Mandiant', 'MIT, text below', lambda: files('mandiant/goresym', 'README.md', skip='$^')),
        ('Speakeasy', 'mandiant/speakeasy', 'FireEye, Inc.', 'MIT, text below', lambda: files('mandiant/speakeasy', 'doc/*.md')),
        ('unblob (firmware extraction)', 'onekey-sec/unblob', 'ONEKEY GmbH', 'MIT, text below', lambda: files('onekey-sec/unblob', 'docs/*.md', skip='privacy|support|index')),
        ('Time travel debugging API', 'microsoft/windbg-samples', 'Microsoft', 'MIT, text below', lambda: files('microsoft/windbg-samples', 'TTD/docs/**/*.md')),
        ('Arm ABI', 'arm-software/abi-aa', 'Arm Limited and its affiliates', BY_SA, lambda: files('arm-software/abi-aa', 'aapcs32/*.rst', 'aapcs64/*.rst', 'aaelf32/*.rst', 'aaelf64/*.rst', 'cppabi64/*.rst', 'ehabi32/*.rst', 'pauthabielf64/*.rst', 'sysvabi64/*.rst')),
        ('LIEF (executable formats)', 'lief-project/lief', 'Romain Thomas and others', APACHE, lambda: files('lief-project/lief', 'doc/sphinx/formats/**/*.rst', 'doc/sphinx/formats/**/*.md', 'doc/sphinx/extended/**/*.rst', 'doc/sphinx/extended/**/*.md', 'doc/sphinx/tutorials/*.md')),
        ('YARA', 'virustotal/yara', 'The YARA Authors', 'BSD 3-Clause, text below', lambda: files('virustotal/yara', 'docs/**/*.rst')),
        ('pwndbg', 'pwndbg/pwndbg', "Dominik Czarnota and others", 'MIT, text below', lambda: files('pwndbg/pwndbg', 'docs/commands/**/*.md', 'docs/tutorials/**/*.md', 'docs/features/**/*.md')),
        ('RISC-V instruction set', 'riscv/riscv-isa-manual', 'RISC-V International and contributors', BY, lambda: files('riscv/riscv-isa-manual', 'src/unpriv/*.adoc', 'src/priv/*.adoc', 'src/debug-trace/**/*.adoc', convert=riscv)),
        ('capa rule (program capabilities)', 'mandiant/capa-rules', 'Mandiant and the authors named in each rule', APACHE, capa),
        ('MITRE MBC (malware behavior)', 'mbcproject/mbc-markdown', 'The MITRE Corporation', 'MBC terms of use, text below', lambda: files('mbcproject/mbc-markdown', '*/**/*.md', 'mbc_summary.md', skip=r'(?i)(^|/)readme|ynews|yvisual|yfaq')),
    ]),
    'security': ('Cybersecurity: attack, defense and detection', [
        ('MITRE ATT&CK', 'mitre-attack/attack-stix-data', 'The MITRE Corporation', 'ATT&CK terms of use, text below', attack),
        ('OWASP WSTG', 'owasp/wstg', 'The OWASP Foundation', BY_SA, lambda: files('owasp/wstg', 'document/**/*.md')),
        ('OWASP Cheat Sheet', 'owasp/cheatsheetseries', 'The OWASP Foundation', BY_SA, lambda: files('owasp/cheatsheetseries', 'cheatsheets/*.md')),
        ('OWASP ASVS', 'owasp/asvs', 'The OWASP Foundation', BY_SA, lambda: files('owasp/asvs', '5.0/en/0x1*.md', '5.0/en/0x2*.md', '5.0/en/0x9[023]*.md')),
        ('OWASP API Security', 'owasp/api-security', 'The OWASP Foundation', BY_SA, lambda: files('owasp/api-security', 'editions/2023/en/0x*.md', skip=r'(?i)(about-owasp|foreword|acknowledg|release-notes|toc)')),
        ('Sigma detection rule', 'sigmahq/sigma', 'the author named in each rule', 'Detection Rule License 1.1, https://github.com/SigmaHQ/Detection-Rule-License', sigma),
    ]),
    'linux': ('Linux internals', [
        ('Linux kernel', 'torvalds/linux', 'The Linux kernel authors', 'GPL 2.0, text below', lambda: files('torvalds/linux', 'Documentation/**/*.rst', skip=r'/(index|translations)')),
    ]),
    'windows': ('Windows internals', [
        ('Win32', 'microsoftdocs/win32', 'Microsoft', BY, lambda: files('microsoftdocs/win32', 'desktop-src/**/*.md')),
        ('Sysinternals', 'microsoftdocs/sysinternals', 'Microsoft', BY, lambda: files('microsoftdocs/sysinternals', 'sysinternals/**/*.md', skip=r'(?i)(^|/)(index|toc|license|community|announce)')),
    ]),
    'macos': ('macOS internals and security', [
        ('Asahi Linux (Apple Silicon)', 'asahilinux/docs', 'The Asahi Linux contributors', 'CC BY 3.0, https://creativecommons.org/licenses/by/3.0/', lambda: files('asahilinux/docs', 'docs/hw/**/*.md', 'docs/fw/**/*.md', 'docs/platform/**/*.md', skip=r'(?i)(^|/)(index|readme|feature-support)')),
        ('XNU kernel', 'apple-oss-distributions/xnu', 'Apple Inc.', 'Apple Public Source License 2.0, text below', lambda: files('apple-oss-distributions/xnu', 'doc/**/*.md')),
        ('macOS Security Compliance Project', 'usnistgov/macos_security', 'NIST and contributors', BY, macos_rules),
        ('Santa', 'northpolesec/santa', 'North Pole Security and Google', APACHE, lambda: files('northpolesec/santa', 'docs/docs/**/*.md')),
        ('macOS Security and Privacy Guide', 'drduh/macos-security-and-privacy-guide', 'drduh', 'MIT, text below', lambda: files('drduh/macos-security-and-privacy-guide', 'README.md', skip='$^')),
    ]),
    'networking': ('Computer networking and protocols', [
        ('Computer Networking: Principles, Protocols and Practice', 'cnp3/ebook', 'Olivier Bonaventure', 'CC BY-SA 3.0, https://creativecommons.org/licenses/by-sa/3.0/', lambda: files('cnp3/ebook', 'principles/*.rst', 'protocols/*.rst')),
        ('Wireshark User Guide', 'wireshark/wireshark', 'Wireshark contributors', 'GPL 2.0, text below', lambda: files('wireshark/wireshark', 'doc/wsug_src/wsug_*.adoc')),
        ('CoreDNS (DNS server)', 'coredns/coredns', 'The CoreDNS Authors', APACHE, lambda: files('coredns/coredns', 'plugin/*/README.md', skip='$^')),
    ]),
    'api': ('APIs: REST, OpenAPI, gRPC and GraphQL', [
        ('OpenAPI Specification', 'oai/openapi-specification', 'The Linux Foundation', APACHE, lambda: files('oai/openapi-specification', 'versions/3.0.4.md', 'versions/3.1.2.md', 'versions/3.2.1.md', skip='$^')),
        ('gRPC', 'grpc/grpc.io', 'The gRPC Authors', BY, lambda: files('grpc/grpc.io', 'content/en/docs/what-is-grpc/*.md', 'content/en/docs/guides/*.md', skip=r'(?i)_index')),
        ('GraphQL specification', 'graphql/graphql-spec', 'the GraphQL contributors', 'Open Web Foundation Agreement 1.0, https://www.openwebfoundation.org/the-agreements', lambda: files('graphql/graphql-spec', 'spec/*.md', skip=r'(?i)appendix|grammar|notation')),
        ('mitmproxy (inspecting and changing HTTPS traffic)', 'mitmproxy/mitmproxy', 'Aldo Cortesi and the mitmproxy contributors', 'MIT, text below', lambda: files('mitmproxy/mitmproxy', 'docs/src/content/**/*.md', convert=hugo, skip=r'(/api/|_index)')),
    ]),
    'games': ('Game reverse engineering, emulation and console hardware', [
        ('Pan Docs (Game Boy hardware)', 'gbdev/pandocs', 'gbdev contributors', 'CC0 1.0 (public domain), https://creativecommons.org/publicdomain/zero/1.0/', lambda: files('gbdev/pandocs', 'src/*.md', skip=r'(?i)(^|/)(404|About|Authors|History|SUMMARY|index)')),
        ('MAME (arcade emulator)', 'mamedev/mame', 'MAMEdev', 'GPL 2.0, text below', lambda: files('mamedev/mame', 'docs/source/debugger/*.rst', 'docs/source/tools/*.rst', 'docs/source/techspecs/*.rst', skip=r'(?i)/index')),
        ('libretro and RetroArch', 'libretro/docs', 'libretro', 'MIT, text below', lambda: files('libretro/docs', 'docs/development/*.md', 'docs/development/cores/*.md', 'docs/guides/*.md', skip=r'(?i)bounties|licenses|coding-standards')),
    ]),
    'game-modding': ('Game hacking, modding, scripting and automation', [
        ('Game Hacking Academy', 'gamehackingacademy/gamehackingacademy.github.io', 'attilathedud', APACHE, lambda: files('gamehackingacademy/gamehackingacademy.github.io', '_pages/*/*.md')),
        ('UE4SS (Lua scripting for Unreal Engine games)', 'ue4ss-re/re-ue4ss', 'Narknon and the UE4SS contributors', 'MIT, text below', lambda: files('ue4ss-re/re-ue4ss', 'docs/**/*.md', skip=r'(?i)(^|/)(summary|contributing|devlogs|readme)')),
        ('Harmony (patching .NET and Unity methods at runtime)', 'pardeike/harmony', 'Andreas Pardeike', 'MIT, text below', harmony),
        ('Reloaded-II (mod loader)', 'reloaded-project/reloaded-ii', 'Sewer56', 'GPL 3.0, text below', lambda: files('reloaded-project/reloaded-ii', 'docs/**/*.md', skip=r'(?i)(^|/)(contributing|localizing|building|linuxsetup|nugetsources|index)')),
        ('Reloaded.Hooks (function hooking for .NET)', 'reloaded-project/reloaded.hooks', 'Sewer56', 'LGPL 3.0, text below', lambda: files('reloaded-project/reloaded.hooks', 'docs/*.md', skip=r'(?i)(^|/)(index|benchmarks)')),
        ('Microsoft Detours (function interception)', 'microsoft/detours.wiki', 'Microsoft Corporation', 'MIT, text below', lambda: files('microsoft/detours.wiki', '*.md', convert=setext, skip=r'^_')),
        ('MinHook (API hooking library)', 'tsudakageyu/minhook', 'Tsuda Kageyu', 'BSD 2-Clause, text below', lambda: readme('tsudakageyu/minhook')),
        ('SafetyHook (hooking library)', 'cursey/safetyhook', 'cursey', 'Boost Software License 1.0, text below', lambda: readme('cursey/safetyhook')),
        ('PolyHook 2 (hooking library)', 'stevemk14ebr/polyhook_2_0', 'Stephen Eckels', 'MIT, text below', lambda: readme('stevemk14ebr/polyhook_2_0')),
        ('ReClass.NET (memory structure viewer)', 'reclassnet/reclass.net', 'the ReClass.NET authors', 'MIT, text below', lambda: readme('reclassnet/reclass.net')),
        ('scanmem and GameConqueror (memory scanner)', 'scanmem/scanmem', 'the scanmem authors', 'GPL 3.0, text below', lambda: readme('scanmem/scanmem')),
        ('Il2CppDumper (Unity IL2CPP)', 'perfare/il2cppdumper', 'Perfare', 'MIT, text below', lambda: readme('perfare/il2cppdumper')),
        ('MelonLoader (Unity mod loader)', 'lavagang/melonloader', 'Lava Gang', APACHE, lambda: readme('lavagang/melonloader')),
        ('REFramework (scripting for RE Engine games)', 'praydog/reframework', 'praydog', 'MIT, text below', lambda: readme('praydog/reframework')),
        ('Il2CppInterop (Unity IL2CPP from .NET)', 'bepinex/il2cppinterop', 'the BepInEx team', 'LGPL 3.0, text below', lambda: files('bepinex/il2cppinterop', 'README.md', 'Documentation/*.md', skip='$^')),
        ('Cpp2IL (Unity IL2CPP)', 'samboycoding/cpp2il', 'Sam Byass', 'MIT, text below', lambda: files('samboycoding/cpp2il', 'README.md', 'docs/*.md', 'LibCpp2IL/README.md', skip='$^')),
        ('Godot RE Tools', 'gdretools/gdsdecomp', 'bruvzg and the GDRE Tools contributors', 'MIT, text below', lambda: readme('gdretools/gdsdecomp')),
        ('decomp-toolkit (GameCube and Wii decompilation)', 'encounter/decomp-toolkit', 'Luke Street', APACHE, lambda: files('encounter/decomp-toolkit', 'README.md', 'docs/*.md', skip='$^')),
        ('splat (splitting console game binaries)', 'ethteck/splat', 'Ethan Roseman', 'MIT, text below', lambda: files('ethteck/splat', 'README.md', 'docs/*.md', skip='$^')),
        ('Recast and Detour (navigation meshes)', 'recastnavigation/recastnavigation', 'Mikko Mononen', 'zlib license, text below', lambda: files('recastnavigation/recastnavigation', 'README.md', 'Docs/_*.md', skip='Roadmap')),
        ('Lua 5.1', 'luadist/lua', 'Lua.org, PUC-Rio', 'MIT, text below', lambda: files('luadist/lua', 'doc/manual.html', skip='$^')),
        ('LuaJIT', 'luajit/luajit', 'Mike Pall', 'MIT, text below', luajit),
        ('PyAutoGUI (mouse, keyboard and screen automation)', 'asweigart/pyautogui', 'Al Sweigart', 'BSD 3-Clause, text below', lambda: files('asweigart/pyautogui', 'docs/*.rst', skip=r'(?i)(^|/)(index|roadmap|tests)\.')),
        ('Airtest (image-based automation for games and apps)', 'airtestproject/airtest', 'NetEase', APACHE, lambda: files('airtestproject/airtest', 'README.md', 'docs/README_MORE.rst', 'docs/wiki/**/*.md', skip=r'_zh\.')),
        ('Poco (UI automation for game engines)', 'airtestproject/poco', 'NetEase', APACHE, lambda: files('airtestproject/poco', 'README.rst', 'doc/**/*.rst', skip=r'(?i)(netease-internal|/index\.)')),
        ('MaaFramework (automation by image recognition)', 'maaxyz/maaframework', 'MaaXYZ', 'LGPL 3.0, text below', lambda: files('maaxyz/maaframework', 'docs/en_us/**/*.md', skip='$^')),
    ]),
    'game-methods': ('How game tools work: the methods, at reverse engineering level', [
        ('Game tool methods', 'guides/game-methods', 'VortexQ8', BY, lambda: guide('game-methods')),
    ]),
    **{f'wikipedia-{n + 1}': (f'Encyclopedia in depth, part {n + 1} of 3', [
        ('English Wikipedia', 'wikimedia/vital', 'the Wikipedia contributors', BY_SA + ' (the license of Wikipedia text)', functools.partial(english_wikipedia, n, 3)),
    ]) for n in range(3)},
    'wikipedia-computing': ('Encyclopedia of computing: security, systems, languages, networks and software', [
        ('English Wikipedia', 'neuml/wikipedia', 'the Wikipedia contributors', BY_SA + ' (the license of Wikipedia text)', computing_wikipedia),
    ]),
    **{f'encyclopedia-{n + 1}': (f'General encyclopedia, part {n + 1} of 3', [
        ('Simple English Wikipedia', 'wikimedia/simple', 'the Wikipedia contributors', BY_SA + ' (the license of Wikipedia text; the dataset card also names CC BY-SA 3.0 and the GFDL)', functools.partial(simple_wikipedia, n, 3)),
    ]) for n in range(3)},
    'command-line': ('Command line: what each command does, with examples', [
        ('tldr pages', 'tldr-pages/tldr', 'the tldr-pages team and contributors', BY, tldr),
    ]),
    'containers': ('Containers: Docker and Kubernetes', [
        ('Docker', 'docker/docs', 'Docker, Inc.', APACHE, lambda: files('docker/docs', '_vendor/github.com/moby/buildkit/frontend/dockerfile/docs/reference.md', '_vendor/github.com/moby/buildkit/frontend/dockerfile/docs/rules/*.md', '_vendor/github.com/docker/buildx/docs/bake-reference.md', 'content/manuals/engine/**/*.md', 'content/manuals/compose/**/*.md', 'content/manuals/build/**/*.md', 'content/reference/compose-file/*.md', convert=docker, skip=r'(?i)(release-notes|/releases/|prior-releases|deprecated|/cli/|migrate|/install/|/how-tos/model-runner|/_index\.md$)')),
        ('Kubernetes', 'kubernetes/website', 'The Kubernetes Authors', BY, lambda: files('kubernetes/website', 'content/en/docs/concepts/**/*.md', 'content/en/docs/tasks/**/*.md', 'content/en/docs/tutorials/**/*.md', 'content/en/docs/setup/**/*.md', 'content/en/docs/reference/glossary/*.md', convert=kubernetes, skip=r'(?i)(/_print|release-|dockershim|windows/)')),
    ]),
    'csharp': ('The C# language', [
        ('C# documentation', 'dotnet/docs', 'Microsoft and the .NET contributors', BY, lambda: dotnet('dotnet/docs', 'docs/csharp/**/*.md', skip=r'(?i)(whats-new|compiler-messages|/misc/|roslyn-sdk|/snippets/|/includes/|(^|/)(index|toc|breadcrumb)\\.|language-specification|specification/)')),
    ]),
    'machine-learning': ('Machine learning, deep learning and running local models', [
        ('scikit-learn user guide', 'scikit-learn/scikit-learn', 'the scikit-learn developers', 'BSD 3-Clause, text below', lambda: files('scikit-learn/scikit-learn', 'doc/modules/*.rst', 'doc/getting_started.rst', 'doc/glossary.rst', 'doc/faq.rst', 'doc/model_persistence.rst', 'doc/common_pitfalls.rst', convert=rst2, skip=r'(?i)(classes|array_api)\\.')),
        ('Dive into Deep Learning', 'd2l-ai/d2l-en', 'Aston Zhang, Zachary C. Lipton, Mu Li and Alexander J. Smola', BY_SA, lambda: files('d2l-ai/d2l-en', 'chapter_*/*.md', convert=d2l, skip=r'(?i)(^|/)(index|chapter_installation/|chapter_references/|chapter_notation/|chapter_appendix-tools-for-deep-learning/(aws|sagemaker|colab|selecting|contributing|utils|d2l))')),
        ('llama.cpp', 'ggml-org/llama.cpp', 'the ggml authors', 'MIT, text below', lambda: files('ggml-org/llama.cpp', 'README.md', 'docs/**/*.md', 'tools/*/README.md', 'grammars/README.md', convert=markdown2, skip=r'(?i)(docs/(android|backend|development/token|ops)|/multimodal/|CONTRIBUTING)')),
    ]),
    'electronics': ('Electronics, microcontrollers and single-board computers', [
        ('Arduino documentation', 'arduino/docs-content', 'Arduino', BY_SA, lambda: files('arduino/docs-content', 'content/learn/**/*.md', 'content/programming/**/*.md', convert=markdown2, skip=r'(?i)(contributions|videoInfo|/learn\\.md|/programming\\.md|iot-cloud-api|/assets/)')),
        ('Raspberry Pi documentation', 'raspberrypi/documentation', 'Raspberry Pi Ltd', BY_SA, lambda: files('raspberrypi/documentation', 'documentation/asciidoc/computers/**/*.adoc', 'documentation/asciidoc/microcontrollers/**/*.adoc', convert=adoc2, skip='$^')),
    ]),
    'cryptography': ('Cryptography for developers', [
        ('Practical Cryptography for Developers', 'nakov/practical-cryptography-for-developers-book', 'Svetlin Nakov', 'MIT, text below', lambda: files('nakov/practical-cryptography-for-developers-book', '**/*.md', convert=markdown2)),
    ]),
    'windows-drivers': ('Windows kernel and driver development', [
        ('Windows driver documentation', 'microsoftdocs/windows-driver-docs', 'Microsoft Corporation', BY, lambda: files('microsoftdocs/windows-driver-docs', 'windows-driver-docs-pr/gettingstarted/**/*.md', 'windows-driver-docs-pr/kernel/**/*.md', 'windows-driver-docs-pr/wdf/**/*.md', 'windows-driver-docs-pr/ifs/**/*.md', convert=markdown2)),
    ]),
    'node-react': ('Node.js and React', [
        ('Node.js API', 'nodejs/node', 'the Node.js contributors', 'MIT, https://github.com/nodejs/node/blob/main/LICENSE', lambda: files('nodejs/node', 'doc/api/*.md', convert=markdown2, skip=r'(?i)/(deprecations|documentation|index|synopsis|all)\\.')),
        ('React', 'reactjs/react.dev', 'Meta Platforms, Inc. and affiliates', BY, lambda: files('reactjs/react.dev', 'src/content/learn/**/*.md', 'src/content/reference/**/*.md', convert=mdx2, skip=r'(?i)(/legacy|/index\\.)')),
    ]),
    'swift': ('The Swift programming language', [
        ('The Swift Programming Language', 'swiftlang/swift-book', 'Apple Inc. and the Swift project authors', APACHE, lambda: files('swiftlang/swift-book', 'TSPL.docc/GuidedTour/*.md', 'TSPL.docc/LanguageGuide/*.md', 'TSPL.docc/ReferenceManual/*.md', convert=markdown2, skip=r'(?i)(AboutSwift|Compatibility|RevisionHistory|SummaryOfTheGrammar|AboutTheLanguageReference)')),
    ]),
    'freebsd': ('FreeBSD: administration and internals', [
        ('FreeBSD Handbook', 'freebsd/freebsd-doc', 'The FreeBSD Project', 'FreeBSD Documentation License, text below', lambda: files('freebsd/freebsd-doc', 'documentation/content/en/books/handbook/*/_index.adoc', convert=adoc2, skip=r'(?i)/(bibliography|colophon|mirrors|pgpkeys|eresources|preface)/')),
        ('FreeBSD Architecture Handbook', 'freebsd/freebsd-doc', 'The FreeBSD Project', 'FreeBSD Documentation License, text below', lambda: files('freebsd/freebsd-doc', 'documentation/content/en/books/arch-handbook/*/_index.adoc', convert=adoc2, skip=r'(?i)/(bibliography)/')),
        ('FreeBSD Developers Handbook', 'freebsd/freebsd-doc', 'The FreeBSD Project', 'FreeBSD Documentation License, text below', lambda: files('freebsd/freebsd-doc', 'documentation/content/en/books/developers-handbook/*/_index.adoc', convert=adoc2, skip=r'(?i)/(bibliography)/')),
    ]),
    'android': ('Android: system security, boot and root on your own device', [
        ('GrapheneOS', 'grapheneos/grapheneos.org', 'GrapheneOS', 'MIT, text below', lambda: files('grapheneos/grapheneos.org', 'static/features.html', 'static/usage.html', 'static/faq.html', 'static/build.html', convert=lambda text, fallback: web(re.sub(r'(?s)<nav\b.*?</nav>', '', text), fallback), skip='$^')),
        ('Magisk', 'topjohnwu/magisk', 'John Wu and the Magisk contributors', 'GPL 3.0, text below', lambda: files('topjohnwu/magisk', 'docs/*.md', convert=markdown2, skip=r'(?i)(changes|README)')),
    ]),
    'how-to': ('Everyday programming: how-to pages and tours of languages', [
        ('Everyday programming tasks', 'guides/everyday-tasks', 'VortexQ8', BY, lambda: tasks('everyday-tasks')),
        ('Short answers', 'guides/short-answers', 'VortexQ8', BY, lambda: tasks('short-answers')),
        ('30 seconds of code', 'chalarangelo/30-seconds-of-code', 'Angelos Chalaris and contributors', BY, seconds),
        ('Learn X in Y minutes', 'adambard/learnxinyminutes-docs', 'Adam Bard and the contributors, who are named at https://github.com/adambard/learnxinyminutes-docs', 'CC BY-SA 3.0, https://creativecommons.org/licenses/by-sa/3.0/', lambda: files('adambard/learnxinyminutes-docs', '*.md', convert=learnx, skip=r'(?i)^(readme|contributing|license)')),
        ('pure bash bible', 'dylanaraps/pure-bash-bible', 'Dylan Araps', 'MIT, text below', lambda: chapters('dylanaraps/pure-bash-bible', 'README.md', 2, markdown2, r'(?i)^(table of contents|foreword|afterword)')),
        ('git tips', 'git-tips/tips', 'Hemanth.HM and contributors', 'MIT, text below', lambda: chapters('git-tips/tips', 'README.md', 2, markdown2, r'(?i)^(git-tips|table of contents|contributors|code of conduct)', lambda title: f'Git commands for {title[0].lower()}{title[1:]}: each heading names a task, and the command for it follows.')),
        ('The Art of Command Line', 'jlevy/the-art-of-command-line', 'Joshua Levy and contributors', BY_SA, lambda: chapters('jlevy/the-art-of-command-line', 'README.md', 2, tidy_readme, r'(?i)^(meta|more resources|disclaimer|license)')),
    ]),
    'powershell': ('PowerShell: the language, a first course and scripts for administration', [
        ('PowerShell documentation', 'microsoftdocs/powershell-docs', 'Microsoft Corporation', BY, lambda: files('microsoftdocs/powershell-docs', 'reference/docs-conceptual/learn/ps101/*.md', 'reference/docs-conceptual/learn/deep-dives/*.md', 'reference/docs-conceptual/learn/shell/*.md', 'reference/docs-conceptual/samples/*.md', 'reference/7.6/Microsoft.PowerShell.Core/About/*.md', convert=markdown2, skip=r'(?i)/(overview|toc|index)\.|/About\.md$')),
    ]),
    'minecraft': ('Minecraft add-ons, mods, servers, commands and bots', [
        ('Minecraft Creator (Bedrock add-ons, commands and scripting)', 'microsoftdocs/minecraft-creator', 'Microsoft Corporation', BY, lambda: files('microsoftdocs/minecraft-creator', 'creator/Documents/**/*.md', 'creator/Commands/**/*.md', 'creator/ScriptAPI/minecraft/server/**/*.md', convert=mdx, skip=r'(?i)(^|/)(toc|index|readme)\.')),
        ('NeoForge (Java Edition mods)', 'neoforged/documentation', 'the NeoForged project', 'MIT, text below', lambda: files('neoforged/documentation', 'docs/**/*.md', 'docs/**/*.mdx', convert=mdx, skip=r'(?i)(^|/)(contributing|readme)\.')),
        ('Paper, Folia and Velocity (servers and plugins)', 'papermc/docs', 'PaperMC', 'BSD 2-Clause, text below', lambda: files('papermc/docs', 'src/content/docs/paper/**/*.md*', 'src/content/docs/folia/**/*.md*', 'src/content/docs/velocity/dev/**/*.md*', skip='$^')),
        ('Mineflayer (bots that play over the network)', 'prismarinejs/mineflayer', 'Andrew Kelley and the PrismarineJS contributors', 'MIT, text below', lambda: files('prismarinejs/mineflayer', 'docs/*.md', skip=r'(?i)(history|contribut|readme|_sidebar)')),
        ('Baritone (pathfinding bot)', 'cabaletta/baritone', 'the Baritone contributors', 'LGPL 3.0, text below', lambda: files('cabaletta/baritone', 'README.md', 'USAGE.md', 'FEATURES.md', 'SETUP.md', 'INSTALL.md', skip='$^')),
    ]),
    'roblox': ('Roblox scripting, Luau and the engine API', [
        ('Roblox Creator Docs', 'roblox/creator-docs', 'Roblox Corporation', BY, roblox_guides),
        ('Roblox engine API', 'roblox/creator-docs', 'Roblox Corporation', BY, roblox_api),
        ('Luau', 'luau-lang/site', 'Roblox Corporation', 'MIT, text below', lambda: files('luau-lang/site', 'src/content/docs/**/*.md', skip=r'(?i)(^|/)(brand|index)\.')),
    ]),
    'game-scripting': ('Plugin and scripting APIs of popular games', [
        ('Dalamud (Final Fantasy XIV plugins)', 'goatcorp/dalamud-docs', 'Goat Systems Interactive', 'MIT, text below', lambda: files('goatcorp/dalamud-docs', 'docs/**/*.md', 'docs/**/*.mdx', skip=r'(?i)(code-of-conduct|/index\.)')),
        ('FFXIVClientStructs (Final Fantasy XIV client structures)', 'aers/ffxivclientstructs', 'aers', 'MIT, text below', lambda: readme('aers/ffxivclientstructs')),
        ('CounterStrikeSharp (Counter-Strike 2 server plugins)', 'roflmuffin/counterstrikesharp', 'Roflmuffin', 'GPL 3.0, text below', lambda: docfx('roflmuffin/counterstrikesharp', 'docfx/docs/**/*.md', 'docfx/examples/*.md')),
        ('Source 2 Viewer (files of Counter-Strike 2, Dota 2 and Deadlock)', 'valveresourceformat/valveresourceformat', 'ValveResourceFormat Contributors', 'MIT, text below', lambda: files('valveresourceformat/valveresourceformat', 'docs/**/*.md', skip=r'(?i)(privacy|contributing|screenshots|reporting|mcp-server|/index\.)')),
        ('tModLoader (Terraria mods)', 'tmodloader/tmodloader.wiki', 'tModLoader Team', 'MIT, text below', lambda: files('tmodloader/tmodloader.wiki', '*.md', skip=r'(?i)^(_|home|licensing)')),
        ('SMAPI (Stardew Valley mods)', 'pathoschild/smapi', 'Pathoschild', 'LGPL 3.0, text below', lambda: files('pathoschild/smapi', 'docs/technical/*.md', 'docs/mod-build-config.md', skip='release-notes')),
        ('redscript (Cyberpunk 2077 scripts)', 'jac3km4/redscript', 'jac3km4', 'MIT, text below', lambda: files('jac3km4/redscript', 'README.md', 'docs/*.md', 'docs/types/*.md', skip=r'(?i)(future-work|investigations)')),
        ('EVE Online API (ESI)', 'esi/esi-docs', 'CCP hf.', 'MIT, text below', lambda: files('esi/esi-docs', 'docs/services/**/*.md', 'docs/guides/**/*.md', skip='$^')),
        ('ArchiSteamFarm (Steam automation)', 'justarchinet/archisteamfarm.wiki', 'JustArchiNET', APACHE, lambda: files('justarchinet/archisteamfarm.wiki', '*.md', skip=r'(?i)^(_|home|license|localization|third-party)')),
    ]),
    'wow-api': ('World of Warcraft addon API and interface programming', [
        ('Warcraft Wiki', 'warcraft.wiki.gg', 'the Warcraft Wiki contributors', BY_SA, wiki),
        ('WoW API', 'ketho/vscode-wow-api', 'Ketho', 'MIT, text below', wow_api),
    ]),
    'programming': ('Programming languages, databases and version control', [
        ('Python', 'python/cpython', 'Python Software Foundation', 'PSF License, text below', lambda: files('python/cpython', 'Doc/tutorial/*.rst', 'Doc/library/*.rst', 'Doc/reference/*.rst', 'Doc/howto/*.rst')),
        ('Rust book', 'rust-lang/book', 'The Rust Project Developers', 'MIT, text below', rust_book),
        ('Rust reference', 'rust-lang/reference', 'The Rust Project Developers', 'MIT, text below', lambda: files('rust-lang/reference', 'src/**/*.md')),
        ('Go', 'golang/website', 'The Go Authors', 'BSD 3-Clause, text below', lambda: files('golang/website', '_content/doc/**/*.md', '_content/doc/**/*.html', '_content/ref/*.md', skip=r'(?i)/(index|toc|conduct|copyright|contrib|gccgo|devel/|docs\.md|default|cmd|editors|go1\.\d)')),
        ('Kotlin', 'jetbrains/kotlin-web-site', 'JetBrains and contributors', APACHE, lambda: files('jetbrains/kotlin-web-site', 'docs/topics/**/*.md', skip=r'(?i)/(whatsnew|releases|slack-code|.*code-of-conduct|contribute)')),
        ('Dart', 'dart-lang/site-www', 'The Dart project authors', BY + ', code BSD 3-Clause, text below', lambda: files('dart-lang/site-www', 'src/content/**/*.md')),
        ('TypeScript', 'microsoft/typescript-website', 'Microsoft', BY, lambda: files('microsoft/typescript-website', 'packages/documentation/copy/en/**/*.md')),
        ('PowerShell', 'microsoftdocs/powershell-docs', 'Microsoft', BY, lambda: files('microsoftdocs/powershell-docs', 'reference/docs-conceptual/learn/**/*.md', 'reference/7.6/**/*.md')),
        ('PostgreSQL', 'postgres/postgres', 'PostgreSQL Global Development Group', 'PostgreSQL License, text below', lambda: files('postgres/postgres', 'doc/src/sgml/**/*.sgml', skip=r'(?i)/(appendix-obsolete|release|legal|biblio|filelist|postgres|bookindex|acronyms|glossary|contacts|errcodes)[^/]*$')),
        ('Git', 'git/git', 'The Git authors', 'GPL 2.0, text below', lambda: files('git/git', 'Documentation/git*.adoc', 'Documentation/config/*.adoc', 'Documentation/howto/*.adoc', 'Documentation/technical/*.adoc')),
    ]),
    'web': ('Web development: HTML, CSS and JavaScript', [
        ('MDN Web Docs', 'mdn/content', 'Mozilla Contributors', 'CC BY-SA 2.5, https://creativecommons.org/licenses/by-sa/2.5/', lambda: files('mdn/content', 'files/en-us/**/*.md', convert=mdn, skip='$^')),
    ]),
}
TERMS = {
    'dylanaraps/pure-bash-bible': 'LICENSE.md', 'git-tips/tips': 'LICENSE',
    'neoforged/documentation': 'LICENSE', 'papermc/docs': 'LICENSE', 'prismarinejs/mineflayer': 'LICENSE', 'cabaletta/baritone': 'LICENSE',
    'luau-lang/site': 'LICENSE.md', 'goatcorp/dalamud-docs': 'LICENSE', 'aers/ffxivclientstructs': 'LICENSE', 'roflmuffin/counterstrikesharp': 'LICENSE',
    'valveresourceformat/valveresourceformat': 'LICENSE', 'tmodloader/tmodloader.wiki': '../tmodloader/LICENSE', 'pathoschild/smapi': 'LICENSE.txt',
    'jac3km4/redscript': 'LICENSE', 'esi/esi-docs': 'LICENSE', 'bepinex/il2cppinterop': 'LICENSE', 'samboycoding/cpp2il': 'LICENSE',
    'gdretools/gdsdecomp': 'LICENSE', 'ethteck/splat': 'LICENSE', 'recastnavigation/recastnavigation': 'License.txt', 'mitmproxy/mitmproxy': 'LICENSE',
    'ue4ss-re/re-ue4ss': 'LICENSE', 'pardeike/harmony': 'LICENSE', 'reloaded-project/reloaded-ii': 'LICENSE.md',
    'reloaded-project/reloaded.hooks': 'LICENSE.md', 'microsoft/detours.wiki': '../detours/LICENSE.md', 'tsudakageyu/minhook': 'LICENSE.txt',
    'cursey/safetyhook': 'LICENSE', 'stevemk14ebr/polyhook_2_0': 'LICENSE', 'reclassnet/reclass.net': 'LICENSE', 'scanmem/scanmem': 'COPYING',
    'perfare/il2cppdumper': 'LICENSE', 'praydog/reframework': 'LICENSE', 'luadist/lua': 'COPYRIGHT', 'luajit/luajit': 'COPYRIGHT',
    'asweigart/pyautogui': 'LICENSE.txt', 'maaxyz/maaframework': 'LICENSE.md', 'ketho/vscode-wow-api': 'LICENSE',
    'wireshark/wireshark': 'COPYING', 'mamedev/mame': 'COPYING', 'libretro/docs': 'LICENSE',
    'golang/go': 'LICENSE', 'go-delve/delve': 'LICENSE', 'refirmlabs/binwalk': 'LICENSE', 'plougher/squashfs-tools': 'COPYING',
    'mandiant/goresym': 'LICENSE',
    'pwncollege/computing-101': 'LICENSE', 'vector35/binaryninja-api': 'LICENSE.txt', 'hugsy/gef': 'LICENSE',
    'mandiant/speakeasy': 'LICENSE.txt', 'onekey-sec/unblob': 'LICENSE', 'microsoft/windbg-samples': 'LICENSE',
    'emproof-com/workshop_firmware_reverse_engineering': 'LICENSE',
    'x64dbg/docs': 'LICENSE', 'virustotal/yara': 'COPYING', 'pwndbg/pwndbg': 'LICENSE.md',
    'apple-oss-distributions/xnu': 'APPLE_LICENSE', 'drduh/macos-security-and-privacy-guide': 'LICENSE',
    'python/cpython': 'LICENSE', 'rust-lang/book': 'LICENSE-MIT', 'rust-lang/reference': 'LICENSE-MIT',
    'golang/website': 'LICENSE', 'dart-lang/site-www': 'LICENSE', 'postgres/postgres': 'COPYRIGHT', 'git/git': 'COPYING',
    'scikit-learn/scikit-learn': 'COPYING', 'ggml-org/llama.cpp': 'LICENSE', 'nakov/practical-cryptography-for-developers-book': 'LICENSE', 'freebsd/freebsd-doc': 'COPYRIGHT',
    'grapheneos/grapheneos.org': 'LICENSE', 'topjohnwu/magisk': 'LICENSE',
    'angr/angr': 'LICENSE', 'frida/frida-website': 'COPYING', 'mbcproject/mbc-markdown': 'tou.md',
    'mitre-attack/attack-stix-data': 'LICENSE.txt', 'torvalds/linux': 'LICENSES/preferred/GPL-2.0',
    'nationalsecurityagency/ghidra': 'NOTICE',
}

# Sources that are not a git clone: where they are from, and which version.
WHERE = {
    'wikimedia/vital': ('https://en.wikipedia.org', 'the articles of 20 March 2024 on the subjects that Wikipedia lists as vital, from the dataset AMead10/lvl_5_vital_wikipedia_articles on Hugging Face; every page is the article of the same title at https://en.wikipedia.org/wiki/ with spaces written as _, where the page history lists its authors; shortened: a page gives the lead of its article and the start of each main section, and pictures, tables, references and link sections are left out'),
    'neuml/wikipedia': ('https://en.wikipedia.org', 'the articles of 1 April 2026 on computing that are read most, from the dataset NeuML/wikipedia-20260401 on Hugging Face; every page is the article of the same title at https://en.wikipedia.org/wiki/ with spaces written as _, where the page history lists its authors; shortened: a page gives the lead of its article and the start of some of its sections, and pictures, tables, references and link sections are left out'),
    'wikimedia/simple': ('https://simple.wikipedia.org', 'the articles of 1 November 2023, from the dataset wikimedia/wikipedia on Hugging Face; every page is the article of the same title at https://simple.wikipedia.org/wiki/ with spaces written as _, where the page history lists its authors; shortened: lists, date pages, short articles, pictures, tables, references and link sections are left out, and an article of more than 6,000 characters gives its lead and the start of its sections'),
}
# Packs published before long sections were split. They stay as they are.
WHOLE = {'reverse-engineering', 'security', 'windows', 'linux', 'macos', 'networking', 'api', 'games', 'game-modding', 'game-methods',
         'minecraft', 'roblox', 'game-scripting', 'wow-api', 'programming', 'web'}

if sys.argv[3:] == ['--sources']:
    # For make_manifest.py: the sources of every pack, without building anything.
    print(json.dumps({name: [dict(name=a, holder=c, license=d) for a, b, c, d, e in sources] for name, (subject, sources) in PACKS.items()}, indent=1))
    sys.exit()

OUT.mkdir(parents=True, exist_ok=True)
for name, (subject, sources) in PACKS.items():
    if sys.argv[3:] and name not in sys.argv[3:]: continue
    about, terms, pages, seen, titles = [], [], [], {}, collections.Counter()
    for source, repo, holder, license, read in sources:
        if repo in WHERE: address, commit = WHERE[repo]
        elif repo.startswith('guides/'):
            commit, address = 'written for this collection', f'{HOME if name in WHOLE else HOME_APP}/tree/knowledge-packs/{repo}'
        elif (ROOT / repo / '.git').exists():
            commit = subprocess.run(['git', '-C', ROOT / repo, 'log', '-1', '--format=%h, %cs'], capture_output=True, text=True, check=True).stdout.strip()
            address = 'https://github.com/' + (repo[:-5] + '/wiki' if repo.endswith('.wiki') else repo)
        else:
            commit, address = 'downloaded ' + json.loads((ROOT / repo / 'pages.json').read_text())['fetched'], 'https://' + repo
        found = [p for p in read() if len(p.text.split()) >= 15 and (name in WHOLE or name.startswith(ARTICLES) or (not NAMED.search(p.title) and len(plain(p.text).split()) >= 15))]
        about.append(f'- {source}: copyright {holder}. {license}. From {address} ({commit}), {len(found)} pages.')
        years = sorted(p.changed[:4] for p in found if p.changed)
        if years: about[-1] += f' Half of them changed in {years[len(years) // 2]} or later.'
        if repo in TERMS:
            words = (ROOT / repo / TERMS[repo]).read_text().strip()
            same = seen.get(' '.join(words.split()))
            terms.append(f'### {source}\n\n' + (f'The same text as for {same} above.' if same else f'```text\n{words}\n```'))
            seen.setdefault(' '.join(words.split()), source)
        def title(p):
            old = p.changed and datetime.date.today().year - int(p.changed[:4]) > OLD
            return p.title + (f' (last changed {p.changed[:4]})' if old else '')
        def body(p):
            t = re.sub(chr(10) + "{3,}", chr(10) * 2, p.text).strip()
            if len(re.findall(r'(?m)^\s*```', t)) % 2: t += '\n```'
            return t if name in WHOLE else fit(p.title, t if name.startswith(ARTICLES) else plain(t))
        for p in found:
            head = f'{source}: {title(p)}'
            titles[head] += 1
            if titles[head] > 1 and name not in WHOLE: head += f' ({titles[head]})'
            pages.append(f'# {head}\n\n{body(p)}')
        print(name, source, len(found), sum(len(p.text) for p in found))
    intro = (f'# About this pack: {subject}\n\nA collection of openly licensed references. Each page is under the license of its source. '
             'Headings were moved, and pictures and page settings were removed. No source endorses this collection.'
             + (f' Pages that did not change in the last {OLD} years have the year in their title: check those for newer versions.' if any('(last changed ' in p.split(chr(10))[0] for p in pages) else '') + '\n\n'
             + '\n'.join(about) + ('\n\n## License texts\n\n' + '\n\n'.join(terms) if terms else ''))
    # Malware samples and some examples hold live addresses and tokens of their owners.
    pages = [re.sub(r'(api/webhooks/\d+/|\bbot\d{8,}:)[\w-]{20,}|(hooks\.slack\.com/services/)[\w/]{20,}', r'\1\2(removed)', p) for p in pages]
    if name not in WHOLE:  # an example of a key reads as a leaked one to every scanner
        pages = [re.sub(r'\bSWMKEY-1-[A-Za-z0-9+/]{20,}', 'SWMKEY-1-EXAMPLE', p) for p in pages]  # the unlock key of a Docker swarm
        pages = [re.sub(r'(-----BEGIN [A-Z ]*PRIVATE KEY-----)[\sA-Za-z0-9+/=]{40,}?(-----END [A-Z ]*PRIVATE KEY-----)', r'\1 (the example key is left out) \2', p) for p in pages]
    path = OUT / f'{name}.md'
    path.write_text('\n\n'.join([intro, *pages]) + '\n')
    print(path, path.stat().st_size)
