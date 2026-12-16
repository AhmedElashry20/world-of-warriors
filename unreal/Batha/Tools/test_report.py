from pathlib import Path
import json,unittest,tempfile
from package import tag,digest
from report import sample,compare
BUILD='a'*32
def row(tier):
    return f'log: BATHA_SAMPLE_V1 {tier} {BUILD} 1800 30 18 22 80 345'
class TestPair(unittest.TestCase):
    def test_windows(self):
        line=row('Low')
        self.assertEqual(sample(line,'Low',BUILD)['mean_ms'],16.667)
        for bad in [line+'\n'+line, line+'\nBATHA_INVALID', '', row('High'),
                    line.replace(BUILD,'b'*32),line.replace(' 30 ',' 1 '),
                    line.replace(' 18 ',' nan '),line.replace(' 80 ',' 8 ')]:
            with self.assertRaises(ValueError):sample(bad,'Low',BUILD)
    def test_pair(self):
        with tempfile.TemporaryDirectory() as td:
            folder=Path(td)
            profiles={}
            for tier in ['Low','High']:
                fake=folder/f'Batha-{tier}.apk'
                fake.write_bytes(tier.encode())
                profiles[tier]=dict(size=len(tier),sha256=digest(fake))
                (folder/f'{tier}.log').write_text(row(tier))
            (folder/'Batha.json').write_text(json.dumps(dict(build=BUILD,profiles=profiles)))
            self.assertEqual(compare(folder)['High']['game_tick_fps'],60)
            fake.write_bytes(b'Test')
            with self.assertRaises(ValueError):compare(folder)
    def test_tag(self):
        with tempfile.TemporaryDirectory() as td:
            folder=Path(td)
            p=folder/'Content/Trial/batha.json'
            p.parent.mkdir(parents=True)
            (folder/'Config').mkdir()
            p.write_text('{"route":[1]}')
            tag(folder,'High',BUILD)
            self.assertEqual(json.loads(p.read_text()),dict(route=[1],trial_profile='High',trial_build=BUILD))
if __name__=='__main__':unittest.main()
