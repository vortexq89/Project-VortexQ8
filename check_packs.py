#!/usr/bin/env python3
"""Checks packs against the rules for the built-in library. Usage: check_packs.py FILE..."""
import pathlib, re, sys
leave = pathlib.Path(__file__).with_name('leave_out.txt')
LEAVE = re.compile('|'.join(l for l in leave.read_text().split('\n') if l.strip()) if leave.exists() else r'(?!)', re.I)
for name in sys.argv[1:]:
    t = open(name).read()
    code, pages, titles, sections, size, big, nolead, last = False, 0, [], 0, 0, 0, 0, None
    for line in t.split('\n'):
        s = line.lstrip()
        if s.startswith('```'):
            code = bool(s.strip()[3:].strip('`')) or not code
        elif not code and re.match(r'#{1,6}\s', line):
            if size > 4000: big += 1
            if last == 'page' and size < 40: nolead += 1
            if line.startswith('# '): pages += 1; titles.append(line)
            last = 'page' if line.startswith('# ') else 'section'
            sections += 1; size = 0
            continue
        size += len(line) + 1
    out = re.sub(r'(?s)```.*?```|`[^`\n]*`', '', t)
    print(f'{name.split("/")[-1]:22} {len(t)/1e6:5.1f} MB pages {pages:5} dup {len(titles)-len(set(titles)):3} sections {sections:6} over4000 {big:4} nolead {nolead:4} '
          f'html {len(re.findall(r"</?(?:div|span|img|br|table|tr|td|th|a|p|sup|sub|details|summary|iframe|picture|source|kbd|center)\b[^>]*>", out)):4} '
          f'shortcode {len(re.findall(r"\{\{[<%]|:::|\[!INCLUDE|\{%", out)):4} images {len(re.findall(r"!\[[^\]]*\]\(", out)):3} '
          f'openfence {int(code)} secrets {len(re.findall(r"api/webhooks/\d+/[\w-]{20,}|hooks\.slack\.com/services/[\w/]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----\s*\n[A-Za-z0-9+/]{40}|gh[pousr]_[A-Za-z0-9]{30,}|sk-[A-Za-z0-9]{32,}|xox[bap]-[0-9A-Za-z-]{20,}|AKIA[0-9A-Z]{16}", t))} '
          f'left out words {len(LEAVE.findall(t))}')
