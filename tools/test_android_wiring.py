"""Run after :app:compileDebugKotlin. Flutter tests replace these channels."""
from pathlib import Path
import re
import subprocess
import unittest


def methods(name):
    root = Path(__file__).resolve().parents[1] / 'app/build'
    candidates = [p for p in root.rglob(name + '.class') if 'compileDebugKotlin' in p.parts]
    if len(candidates) != 1:
        raise RuntimeError(f'Expected one compiled debug {name}, found {candidates}')
    text = subprocess.check_output(['javap', '-p', '-c', str(candidates[0])], text=True)
    return {m.group(1): block for block in text.split('\n\n')
            if (m := re.search(r' (\w+)\([^\n]*\);\n    Code:', block))}


class AndroidWiringTest(unittest.TestCase):
    def test_lists_read_storage_instead_of_recursing(self):
        bridge = methods('HiyoriNativeBridge')
        for name, source in [('vocabularyList', 'VocabularyStore.list:'),
                             ('dictionaryList', 'DictionaryRepository.dictionaries:')]:
            with self.subTest(name=name):
                self.assertNotIn('Method ' + name + ':', bridge[name])
                self.assertIn(source, bridge[name])

    def test_settings_opens_wal_without_execsql_result_rows(self):
        pragmas = methods('DictionaryDao')['configurePragmas']
        self.assertNotIn('PRAGMA journal_mode=', pragmas)
        self.assertIn('enableWriteAheadLogging:', pragmas)

    def test_player_void_replies_convert_kotlin_unit_to_null(self):
        code = methods('HiyoriPlayerView')['onMethodCall']
        self.assertIn('kotlin/Unit.INSTANCE', code)
        self.assertRegex(code, r'(?s)kotlin/Unit.INSTANCE.*?if_acmpne.{0,70}aconst_null.{0,230}Result.success:')

    def test_pip_only_by_button(self):
        activity = methods('MainActivity')
        self.assertRegex(activity['pipParams'], r'iconst_0\s+\d+: invokevirtual.*setAutoEnterEnabled:')
        self.assertIn('enterPictureInPictureMode:', activity['enterPipMode'])
        self.assertNotIn('onUserLeaveHint', activity)


if __name__ == '__main__':
    unittest.main()
