#!/usr/bin/env python3
"""Picks the computing articles out of the English Wikipedia of 1 April 2026, from the dataset
NeuML/wikipedia-20260401 on Hugging Face.

Usage: fetch_english.py OUT_FOLDER
Downloads labels.csv (a subject for each article), pageviews.sqlite (how often each article was read) and the
49 files of articles (26 GB in all), one after another, and deletes each again after reading it. An article is
kept when its label is computing, or when the names of its categories, which close its text, or its first
sentences speak of computing, and it is not about a person, a film or the like. Of each kept article the title,
the length, the label, the closing lines, the count of matching lines and the first 9,000 characters go to
OUT_FOLDER/computing.jsonl. OUT_FOLDER/views.json gives the views of these articles, and OUT_FOLDER/pages.json
says when this was done.
"""
import csv, datetime, json, pathlib, re, sqlite3, subprocess, sys
import pyarrow as pa

OUT = pathlib.Path(sys.argv[1])
BASE = 'https://huggingface.co/datasets/NeuML/wikipedia-20260401/resolve/main/'
LABELS = {'computer_science_and_technology'}
WANT = re.compile(r'(?i)\b(comput(?:er|ing|ational)|software|programming|operating systems?|unix|linux|microsoft windows|windows (?:components|nt|api|administration|architecture|technology|services|files)|macos|android \(operating system\)|malware|cryptograph|hack(?:ing|ers)|exploits?\b|vulnerabilit|internet|networking|network (?:protocols|security|architecture|management)|protocols\b|data structures|algorithms|compilers?|debugg|disassembl|reverse engineering|instruction set|instruction processing|x86|arm architecture|microprocessors?|central processing unit|file systems?|executable|virtualization|hypervisors?|memory management|embedded systems|firmware|bios\b|uefi|web (?:development|technology|browsers|servers|frameworks|applications|standards)|http|databases?|sql\b|version control|concurren|distributed|cloud|machine learning|artificial intelligence|video game (?:development|engines|cheating|design)|cheating in video games|digital rights management|copy protection|warez|forensics|authentication|access control|wireless networking|bluetooth|usb\b|computer buses|graphics (?:processing|hardware|apis|libraries)|directx|opengl|vulkan|emulat|game engines?|scripting languages|markup languages|character encoding|unicode|file formats|application programming interfaces|apis\b|cyber|botnets?|spyware|rootkits?|ransomware|denial-of-service|firewall|intrusion|antivirus|password|encryption|hash functions|public-key|peer-to-peer|file sharing|assembly languages?|linkers|libraries \(|runtime|virtual machines?|binary|bit(?:s|wise)\b|floating point|parallel|threads?\b|process \(computing\)|inter-process|system calls?|device drivers|kernels?\b|bootloaders?|booting|interrupts|input/output|serial buses|ethernet|wi-fi|tcp|ip addresses|domain name system|routing|email|world wide web|html|css|xml|json|regular expressions|formal languages|automata|type theory|type systems|object-oriented|functional programming|control flow|subroutines|memory|cache|storage|solid-state|hard disk|raid|backup|data (?:compression|transmission|security|management|types|centers|recovery|erasure)|error detection|checksum|digital electronics|logic gates|integrated circuits|fpga|microcontrollers|robotics|automation|game (?:modding|development)|mod\b|modding|bots?\b|web scraping|user interface|graphical user|command-line|shells?\b|terminal|window(?:ing)? systems?|x window|fonts|typography \(|pdf|image (?:processing|formats)|video (?:codecs|compression)|audio (?:codecs|compression)|3d graphics|rendering|shaders|simulation|speech recognition|natural language processing|search engines|information retrieval|blockchain|cryptocurrenc)')
LEAD = re.compile(r'(?i)\bin (?:computing|computer science|computer security|computer programming|computer networking|computer architecture|software engineering|cryptography|information security|computer graphics|operating systems)\b|\bis an? (?:[\w-]+ ){0,4}(?:programming language|operating system|file format|file system|software (?:tool|library|framework|package|application|program)|computer (?:program|virus|worm|protocol)|network protocol|communications? protocol|instruction set|microprocessor|malware|debugger|disassembler|decompiler|compiler|game engine|web framework|database|algorithm|data structure|system call|vulnerability|exploit)\b')
PERSON = re.compile(r'(?i)\b\d{3,4}s? (?:births|deaths)\b|\bliving people\b|\bbirths$|\bdeaths$|\bpossibly living\b|\byear of (?:birth|death)\b')
SKIP = re.compile(r'(?i)\b(?:films|albums|songs|singles|novels|television (?:series|shows|episodes)|comics|fictional|anime|manga)\b|\b\d{4} video games\b|\bvideo games (?:developed|set|about|with|featuring|based)\b|-only games\b|\bgames$|\bcompanies\b|\bbusinesspeople\b|\bpeople\b|\balumni\b|\bestablishments\b|\bdisestablishments\b|\bmergers and acquisitions\b|\bbrands\b|\bmagazines\b|\bjournals\b|\bconferences\b|\bawards\b|\borganizations\b')
TITLE = re.compile(r'(?i)^(?:lists? of |comparison of |timeline of |index of |outline of |glossary of )|\((?:disambiguation|film|album|song|novel|TV series|band|company)\)$')
CUT = re.compile(r'[.!?:;"]$|https?:|www\.|\.(?:com|org|net|edu|gov)\b| [\u2013\u2014-] |[:"\u201c\u201d|]|^\W*$|^[a-z]')  # not the name of a category


def get(name):
    path = OUT / name.split('/')[-1]
    if path.exists(): return path
    for attempt in range(6):
        if subprocess.run(['curl', '-sS', '-L', '--fail', '--retry', '3', '--retry-delay', '20', '--max-time', '1800', '-o', str(path) + '.part', BASE + name]).returncode == 0:
            pathlib.Path(str(path) + '.part').rename(path)
            return path
    sys.exit(f'could not download {name}')


with open(get('labels.csv'), newline='') as lines:
    labels = {title: label for title, label in csv.reader(lines) if label in LABELS}
count, seen, keys = 0, 0, {}
with open(OUT / 'computing.jsonl', 'w') as out:
    for n in range(49):
        path = get(f'train/data-{n:05d}-of-00049.arrow')
        for batch in pa.ipc.open_stream(path):
            for title, text in zip(batch.column('title').to_pylist(), batch.column('text').to_pylist()):
                seen += 1
                if TITLE.search(title) or len(text) < 1500: continue
                # The names of the categories close the text, one on a line; lines of links can stand among them.
                last = [l.strip() for l in text[-2500:].split('\n')[1:] if l.strip() and len(l) <= 70 and not CUT.search(l.strip())][-40:]
                if any(PERSON.search(l) for l in last): continue
                hits, skips, lead, label = sum(1 for l in last if WANT.search(l)), sum(1 for l in last if SKIP.search(l)), bool(LEAD.search(text[:500])), labels.get(title)
                by_names = (hits or lead) and not (skips >= hits and not lead) and not (hits == 1 and len(last) >= 12 and not lead)
                if not (by_names or (label and skips < 3)): continue
                out.write(json.dumps({'title': title, 'length': len(text), 'label': label, 'categories': last, 'hits': hits, 'skips': skips, 'lead': lead, 'text': text[:9000]}, ensure_ascii=False) + '\n')
                keys[title.lower().replace(' ', '_')] = title
                count += 1
        path.unlink()
        print(n, seen, count, flush=True)
views = {}
for key, number in sqlite3.connect(get('pageviews.sqlite')).execute('select title, views from pages'):
    if key in keys: views[keys[key]] = number
(OUT / 'views.json').write_text(json.dumps(views, ensure_ascii=False))
for name in ('labels.csv', 'pageviews.sqlite'): (OUT / name).unlink()
(OUT / 'pages.json').write_text(json.dumps({'fetched': str(datetime.date.today()), 'articles read': seen, 'articles kept': count}))
