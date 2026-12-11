#!/usr/bin/env python3
"""Builds the bundled offline dictionary assets for hiyori-android.

Inputs : jmdict-eng-<version>.json (inside the jmdict-simplified release zip)
Outputs:
  app/src/main/assets/dictionary/jmdict-eng.sqlite.gz   FTS4 dictionary, gzipped
  app/src/main/assets/dictionary/jmdict-eng.lexicon     memory-mapped trie (HYLX v1)
  app/src/test/resources/lexicon/sample.lexicon         small fixture, same format

The lexicon format is documented in
app/src/main/java/dev/rizurinn/hiyori/data/lexicon/Lexicon.kt.

Run: python3 build_dictionary_assets.py <zip> <assetDir> <fixtureDir>
"""
import gzip
import io
import json
import os
import sqlite3
import struct
import sys
import tempfile
import zipfile
from array import array

POS_FLAGS = {
    'noun': 0,
    'verb': 1,
    'i-adj': 2,
    'na-adj': 3,
    'adverb': 4,
    'particle': 5,
    'auxiliary': 6,
    'expression': 7,
    'prefix': 8,
    'suffix': 9,
    'counter': 10,
    'numeral': 11,
    'interjection': 12,
    'conjunction': 13,
    'symbol': 14,
    'other': 15,
}

TAG_TO_POS = {
    'n': 'noun', 'n-adv': 'noun', 'n-t': 'noun', 'n-suf': 'noun', 'n-pref': 'noun',
    'v1': 'verb', 'v5': 'verb', 'vs': 'verb', 'vk': 'verb', 'vz': 'verb', 'vi': 'verb',
    'vt': 'verb', 'vn': 'verb', 'v-unspec': 'verb',
    'adj-i': 'i-adj', 'adj-ix': 'i-adj', 'adj-na': 'na-adj',
    'adv': 'adverb', 'adv-to': 'adverb',
    'prt': 'particle', 'aux': 'auxiliary', 'aux-v': 'auxiliary', 'aux-adj': 'auxiliary',
    'exp': 'expression', 'pref': 'prefix', 'suf': 'suffix', 'ctr': 'counter',
    'num': 'numeral', 'int': 'interjection', 'conj': 'conjunction', 'sym': 'symbol',
}

FREQUENCY_TAGS = {'ichi1': 1, 'news1': 1, 'spec1': 2, 'spec2': 2, 'gai1': 2, 'gai2': 3}


def pos_for(tags):
    for tag in tags:
        if tag in TAG_TO_POS:
            return TAG_TO_POS[tag]
    return 'other'


def frequency_rank(word):
    best = 999999
    for group in ('kanji', 'kana'):
        for form in word.get(group, []):
            for tag in form.get('tags', []):
                if tag in FREQUENCY_TAGS:
                    best = min(best, FREQUENCY_TAGS[tag])
            if form.get('common'):
                best = min(best, 100)
    return best


def build_terms(words):
    terms = []
    for word in words:
        kana = [k['text'] for k in word.get('kana', []) if k.get('text')]
        if not kana:
            continue
        reading = kana[0]
        kanji = [k['text'] for k in word.get('kanji', []) if k.get('text')]
        expressions = kanji or [reading]
        senses = word.get('sense', [])
        tags = [tag for sense in senses for tag in sense.get('partOfSpeech', [])]
        pos = pos_for(tags)
        glossary = {
            'senses': [
                {
                    'pos': sense.get('partOfSpeech', []),
                    'gloss': [g['text'] for g in sense.get('gloss', []) if g.get('lang') == 'eng'],
                }
                for sense in senses
                if sense.get('gloss')
            ]
        }
        if not glossary['senses']:
            continue
        payload = json.dumps(glossary, ensure_ascii=False, separators=(',', ':'))
        rank = frequency_rank(word)
        seen = set()
        for expression in expressions:
            if expression in seen:
                continue
            seen.add(expression)
            terms.append((expression, reading, pos, None, payload, rank))
        if not kanji and reading not in seen:
            terms.append((reading, reading, pos, None, payload, rank))
    return terms


SCHEMA = """
CREATE TABLE dictionaries (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  revision TEXT,
  priority INTEGER DEFAULT 0,
  enabled INTEGER DEFAULT 1
);
CREATE TABLE terms (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  dict_id INTEGER NOT NULL,
  expression TEXT NOT NULL,
  reading TEXT NOT NULL,
  pos TEXT,
  pitch_json TEXT,
  glossary_json TEXT NOT NULL,
  frequency_rank INTEGER DEFAULT 999999,
  FOREIGN KEY(dict_id) REFERENCES dictionaries(id) ON DELETE CASCADE
);
"""


def write_sqlite(terms, version, path):
    if os.path.exists(path):
        os.remove(path)
    conn = sqlite3.connect(path)
    conn.executescript(SCHEMA)
    conn.execute(
        'INSERT INTO dictionaries(id, title, revision, priority, enabled) VALUES (1, ?, ?, 100, 1)',
        ('JMdict (English)', version),
    )
    rows = [(1, e, r, p, pi, g, f) for (e, r, p, pi, g, f) in terms]
    conn.executemany(
        'INSERT INTO terms(dict_id, expression, reading, pos, pitch_json, glossary_json, frequency_rank)'
        ' VALUES (?,?,?,?,?,?,?)',
        rows,
    )
    conn.commit()
    conn.execute(
        'CREATE INDEX idx_terms_expr ON terms(expression)'
    )
    conn.execute(
        'CREATE INDEX idx_terms_read ON terms(reading)'
    )
    conn.executescript(
        'CREATE VIRTUAL TABLE terms_fts USING fts4(expression, reading, content="terms", tokenize=unicode61);'
        'INSERT INTO terms_fts(terms_fts) VALUES ("rebuild");'
    )
    conn.commit()
    conn.execute('ANALYZE')
    conn.commit()
    conn.close()


MAGIC = 0x48594C58  # "HYLX"
HEADER_SIZE = 96


def write_lexicon(terms, path, max_key_chars=16):
    """Builds a character trie in CSR form and writes the mmap file."""
    children = [dict()]
    values = [array('I')]
    for index, term in enumerate(terms):
        key = term[0]
        node = 0
        # Java walks UTF-16 code units, so rare kanji above U+FFFF are two labels.
        raw = key.encode('utf-16-le', 'surrogatepass')
        units = struct.unpack('<%dH' % (len(raw) // 2), raw)
        for char in units:
            table = children[node]
            nxt = table.get(char)
            if nxt is None:
                nxt = len(children)
                table[char] = nxt
                children.append(dict())
                values.append(array('I'))
            node = nxt
        values[node].append(index)

    node_count = len(children)
    edge_label = array('I')
    edge_child = array('I')
    node_start = array('I')
    node_value_start = array('I')
    flat_values = array('I')

    for node in range(node_count):
        node_start.append(len(edge_label))
        node_value_start.append(len(flat_values))
        table = children[node]
        for char in sorted(table):
            edge_label.append(char)
            edge_child.append(table[char])
        flat_values.extend(values[node])
    node_start.append(len(edge_label))
    node_value_start.append(len(flat_values))

    # Term table: sqlite id, offset into an expression/reading/pitch blob.
    ids = array('I')
    offsets = array('I')
    blob = io.BytesIO()
    for index, (expression, reading, pos, pitch, _glossary, _rank) in enumerate(terms):
        ids.append(index + 1)
        offsets.append(blob.tell())
        expr = expression.encode('utf-8')
        read = reading.encode('utf-8')
        pitch_bytes = (pitch or '').encode('ascii')
        blob.write(struct.pack('<BBH', POS_FLAGS[pos], len(pitch_bytes), len(expr)))
        blob.write(expr)
        blob.write(read)
        blob.write(pitch_bytes)
    offsets.append(blob.tell())
    term_blob = blob.getvalue()

    edge_label_offset = HEADER_SIZE
    edge_child_offset = edge_label_offset + len(edge_label) * 4
    node_start_offset = edge_child_offset + len(edge_child) * 4
    node_value_start_offset = node_start_offset + len(node_start) * 4
    values_offset = node_value_start_offset + len(node_value_start) * 4
    term_id_offset = values_offset + len(flat_values) * 4
    term_offset_offset = term_id_offset + len(ids) * 4
    term_blob_offset = term_offset_offset + len(offsets) * 4

    header = struct.pack(
        '<IIIIIIqqqqqIIqqq',
        MAGIC, 1, node_count, len(edge_label), len(flat_values), max_key_chars,
        edge_label_offset, edge_child_offset, node_start_offset,
        node_value_start_offset, values_offset,
        len(terms), 0, term_id_offset, term_offset_offset, term_blob_offset,
    )
    assert len(header) == HEADER_SIZE, len(header)

    with open(path, 'wb') as handle:
        handle.write(header)
        handle.write(edge_label.tobytes())
        handle.write(edge_child.tobytes())
        handle.write(node_start.tobytes())
        handle.write(node_value_start.tobytes())
        handle.write(flat_values.tobytes())
        handle.write(ids.tobytes())
        handle.write(offsets.tobytes())
        handle.write(term_blob)
    return os.path.getsize(path), node_count


def main():
    zip_path, asset_dir, fixture_dir = sys.argv[1:4]
    with zipfile.ZipFile(zip_path) as archive:
        name = [n for n in archive.namelist() if n.endswith('.json')][0]
        with archive.open(name) as handle:
            data = json.load(io.TextIOWrapper(handle, encoding='utf-8'))
    print('jmdict version', data['version'], 'words', len(data['words']))

    terms = build_terms(data['words'])
    print('terms', len(terms))

    os.makedirs(asset_dir, exist_ok=True)
    os.makedirs(fixture_dir, exist_ok=True)

    with tempfile.TemporaryDirectory() as tmp:
        sqlite_path = os.path.join(tmp, 'jmdict.sqlite')
        write_sqlite(terms, data['version'], sqlite_path)
        print('sqlite bytes', os.path.getsize(sqlite_path))
        gz_path = os.path.join(asset_dir, 'jmdict-eng.sqlite.gz')
        with open(sqlite_path, 'rb') as source, gzip.GzipFile(
            gz_path, 'wb', compresslevel=9, mtime=0
        ) as target:
            while True:
                chunk = source.read(1 << 20)
                if not chunk:
                    break
                target.write(chunk)
        print('gzip bytes', os.path.getsize(gz_path))

    size, nodes = write_lexicon(terms, os.path.join(asset_dir, 'jmdict-eng.lexicon'))
    print('lexicon bytes', size, 'nodes', nodes)

    sample = [t for t in terms if t[0] in SAMPLE_WORDS]
    size, nodes = write_lexicon(sample, os.path.join(fixture_dir, 'sample.lexicon'))
    print('fixture bytes', size, 'nodes', nodes, 'terms', len(sample))
    with open(os.path.join(fixture_dir, 'sample.terms.json'), 'w', encoding='utf-8') as handle:
        json.dump(
            [{'expression': e, 'reading': r, 'pos': p, 'id': i + 1}
             for i, (e, r, p, _pi, _g, _f) in enumerate(sample)],
            handle, ensure_ascii=False, indent=1,
        )


SAMPLE_WORDS = ['食べる', '日本', '勉強', '行く', '高い', 'する', 'ありません', 'ない']

if __name__ == '__main__':
    main()
