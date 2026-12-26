#!/usr/bin/env python3
"""Builds the two long guides, each one page that opens offline, pictures included:

    guide.html    -> docs/huong-dan.html   Vietnamese, with context/00-product/diagrams
    guide.en.html -> docs/guide.html       English, with context/00-product/diagrams/en

    python3 .claude/skills/update-guide/build.py

{{version}}, {{diagram <name>}} and {{image <name>}} are filled in from VERSION, the diagrams and docs/images. Style and
script live in docs/huong-dan.html: only title, nav and main are replaced, and the English page takes the rest from there.
"""
import base64
import pathlib
import re
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SHELL = ROOT / 'docs/huong-dan.html'
DIAGRAMS = ROOT / 'context/00-product/diagrams'


def image(name):
    """The picture as a data address: a JPEG at twice the width it is shown at is a tenth of the PNG."""
    with tempfile.TemporaryDirectory() as folder:
        small = pathlib.Path(folder) / 'small.jpg'
        subprocess.run(['sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '80', '--resampleWidth', '1800',
                        ROOT / f'docs/images/{name}.png', '--out', small], check=True, stdout=subprocess.DEVNULL)
        return 'data:image/jpeg;base64,' + base64.b64encode(small.read_bytes()).decode()


def build(language, source, diagrams, shell):
    """The finished page, and what is wrong with it."""
    def fill(match):
        kind, _, name = match.group(1).partition(' ')
        if kind == 'version':
            return (ROOT / 'VERSION').read_text().strip()
        if kind == 'diagram':
            return (diagrams / f'{name}.svg').read_text(encoding='utf-8').strip()
        return image(name)

    content = re.sub(r'\{\{([^}]+)\}\}', fill, source)
    page, count = re.subn(r'<html lang="\w+">', f'<html lang="{language}">', shell, count=1)
    assert count == 1, f'{SHELL} has no <html lang>'
    for tag in ('title', 'nav', 'main'):
        # The first <title> of the content is the page's; those after it name the diagrams.
        block = re.search(rf'<{tag}>.*?</{tag}>', content, re.S).group(0)
        page, count = re.subn(rf'<{tag}>.*?</{tag}>', lambda _: block, page, count=1, flags=re.S)
        assert count == 1, f'{SHELL} has no <{tag}>'

    ids = re.findall(r'\sid="([^"]+)"', page)
    problems = [f'id {i} is there twice' for i in sorted(set(ids)) if ids.count(i) > 1]
    problems += [f'nothing has the id {i}' for i in sorted(set(re.findall(r'href="#([^"]+)"', page)) - set(ids))]
    problems += [f'{p} is not used' for p in sorted(p.stem for p in diagrams.glob('*.svg')) if f'{{{{diagram {p}}}}}' not in source]
    return page, [f'{language}: {problem}' for problem in problems]


def outline(source):
    """What both languages must have in common, in its order: menu, sections, headings, rows, callouts, diagrams, pictures."""
    parts = re.findall(r'<a href="(#[\w-]+)"|<section id="([\w-]+)"|<(h3|tr|li|pre)>|class="(callout|card-sm|skill-card)[ "]'
                       r'|\{\{(diagram [\w-]+|image [\w-]+)', source)
    return [next(filter(None, part)) for part in parts]


def pictures(source):
    """The pictures with text in them: each has an English one beside it, named <name>-en."""
    return re.findall(r'\{\{image ([\w-]+)\}\}', source)


vietnamese, english = ((HERE / name).read_text(encoding='utf-8') for name in ('guide.html', 'guide.en.html'))
page, problems = build('vi', vietnamese, DIAGRAMS, SHELL.read_text(encoding='utf-8'))
page_en, more = build('en', english, DIAGRAMS / 'en', page)
problems += more
for name in pictures(english):
    if not name.endswith('-en'):
        problems.append(f'en: the picture {name} is the Vietnamese one')
section = 'start'
for left, right in zip(outline(vietnamese), outline(english.replace('-en}}', '}}'))):
    if left != right:
        problems.append(f'the languages differ after section {section}: {left} in Vietnamese, {right} in English')
        break
    section = left if f'id="{left}"' in vietnamese else section
else:
    if len(outline(vietnamese)) != len(outline(english)):
        problems.append('one language has more at its end than the other')
if problems:
    sys.exit('\n'.join(problems))
for path, text in ((SHELL, page), (ROOT / 'docs/guide.html', page_en)):
    path.write_text(text, encoding='utf-8')
    print(f'{path.relative_to(ROOT)}: {len(text) // 1024} KB')
