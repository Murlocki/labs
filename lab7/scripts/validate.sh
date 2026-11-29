#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/../.."
for script in lab7/scripts/*.sh; do
  bash -n "$script"
done
docker compose -f lab7/compose.yml config --quiet
python3 - <<'PY'
from html.parser import HTMLParser
from pathlib import Path

class Page(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.in_heading = False
        self.headings = []
        self.language = None
        self.charset = None

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'html':
            self.language = attrs.get('lang')
        if tag == 'meta' and 'charset' in attrs:
            self.charset = attrs['charset'].lower()
        if tag == 'h1':
            self.in_heading = True

    def handle_endtag(self, tag):
        if tag == 'h1':
            self.in_heading = False

    def handle_data(self, data):
        if self.in_heading:
            self.headings.append(data.strip())

page = Page()
page.feed(Path('lab7/example/index.html').read_text(encoding='utf-8'))
assert page.language == 'ru', 'Expected Russian page language'
assert page.charset == 'utf-8', 'Expected UTF-8 charset'
assert len(page.headings) == 1 and page.headings[0], 'Expected one non-empty H1'
print('HTML and Compose validation passed; H1:', page.headings[0])
PY
