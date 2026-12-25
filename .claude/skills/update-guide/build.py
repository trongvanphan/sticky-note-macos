#!/usr/bin/env python3
"""Builds docs/huong-dan.html from guide.html beside this file: one page that opens offline, pictures included.

    python3 .claude/skills/update-guide/build.py

{{version}}, {{diagram <name>}} and {{image <name>}} are filled in from VERSION, context/00-product/diagrams and docs/images.
The style and the script come from the page that is there now, so only title, nav and main are replaced.
"""
import base64
import pathlib
import re
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PAGE = ROOT / 'docs/huong-dan.html'


def image(name):
    """The picture as a data address: a JPEG at twice the width it is shown at is a tenth of the PNG."""
    with tempfile.TemporaryDirectory() as folder:
        small = pathlib.Path(folder) / 'small.jpg'
        subprocess.run(['sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '80', '--resampleWidth', '1800',
                        ROOT / f'docs/images/{name}.png', '--out', small], check=True, stdout=subprocess.DEVNULL)
        return 'data:image/jpeg;base64,' + base64.b64encode(small.read_bytes()).decode()


def fill(match):
    kind, _, name = match.group(1).partition(' ')
    if kind == 'version':
        return (ROOT / 'VERSION').read_text().strip()
    if kind == 'diagram':
        return (ROOT / f'context/00-product/diagrams/{name}.svg').read_text(encoding='utf-8').strip()
    return image(name)


content = re.sub(r'\{\{([^}]+)\}\}', fill, (HERE / 'guide.html').read_text(encoding='utf-8'))
page = PAGE.read_text(encoding='utf-8')
for tag in ('title', 'nav', 'main'):
    # The first <title> of the content is the page's; those after it name the diagrams.
    block = re.search(rf'<{tag}>.*?</{tag}>', content, re.S).group(0)
    page, count = re.subn(rf'<{tag}>.*?</{tag}>', lambda _: block, page, count=1, flags=re.S)
    assert count == 1, f'{PAGE} has no <{tag}>'

ids = re.findall(r'\sid="([^"]+)"', page)
problems = [f'id {i} is there twice' for i in sorted(set(ids)) if ids.count(i) > 1]
problems += [f'nothing has the id {i}' for i in sorted(set(re.findall(r'href="#([^"]+)"', page)) - set(ids))]
problems += [f'{p} is not used' for p in sorted(p.stem for p in (ROOT / 'context/00-product/diagrams').glob('*.svg'))
             if f'{{{{diagram {p}}}}}' not in (HERE / 'guide.html').read_text(encoding='utf-8')]
if problems:
    sys.exit('\n'.join(problems))
PAGE.write_text(page, encoding='utf-8')
print(f'{PAGE.relative_to(ROOT)}: {len(page) // 1024} KB')
