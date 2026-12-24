#!/usr/bin/env python3
"""Downloads the Warcraft Wiki pages that the World of Warcraft pack uses.

Usage: fetch_wiki.py SOURCES
The pages go to SOURCES/warcraft.wiki.gg. Their text is under CC BY-SA 4.0.
"""
import json, pathlib, re, sys, time, urllib.parse, urllib.request

API = 'https://warcraft.wiki.gg/api.php'
CATEGORIES = ['HOWTOs', 'UI technical details']
TITLES = '''AddOn; Lua; Lua variable scoping; Object-oriented programming; SavedVariables; UI beginner's guide; UI best practices;
User interface customization guide; World of Warcraft API; XML user interface; Macro; Macro commands; Macro FAQ; Useful patterns in macros;
InventorySlotID; Widget API; Widget script handlers; UnitId; GUID; COMBAT_LOG_EVENT; Events; Patch 12.0.0/API changes; API types'''
OUT = pathlib.Path(sys.argv[1]) / 'warcraft.wiki.gg'


def get(**query):
    request = urllib.request.Request(API + '?' + urllib.parse.urlencode({**query, 'format': 'json'}), headers={'User-Agent': 'knowledge-pack-builder/1.0'})
    time.sleep(1)
    with urllib.request.urlopen(request, timeout=60) as reply: return json.load(reply)


titles = [t.strip() for t in TITLES.replace('\n', ' ').split(';')]
for category in CATEGORIES:
    members = get(action='query', list='categorymembers', cmtitle='Category:' + category, cmlimit=500, cmnamespace=0)
    titles += [m['title'] for m in members['query']['categorymembers']]
(OUT / 'pages').mkdir(parents=True, exist_ok=True)
pages = {}
for title in sorted(set(titles)):
    try:
        parsed = get(action='parse', page=title, prop='text|revid', redirects=1, disableeditsection=1, disabletoc=1)['parse']
    except Exception as error:
        print('skipped', title, error); continue
    name = re.sub(r'[^\w.-]+', '_', parsed['title']) + '.html'
    (OUT / 'pages' / name).write_text(parsed['text']['*'])
    pages[parsed['title']] = {'file': name, 'revision': parsed['revid']}
    print(parsed['title'])
names = sorted(pages)
for start in range(0, len(names), 40):
    found = get(action='query', prop='revisions', rvprop='timestamp', titles='|'.join(names[start:start + 40]))
    for page in found['query']['pages'].values():
        if page.get('revisions') and page['title'] in pages: pages[page['title']]['changed'] = page['revisions'][0]['timestamp'][:10]
(OUT / 'pages.json').write_text(json.dumps({'fetched': time.strftime('%Y-%m-%d'), 'pages': pages}, indent=1))
