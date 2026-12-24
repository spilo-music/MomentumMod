from pathlib import Path
import argparse
import plistlib
import re
import xml.etree.ElementTree as ET


def extract(root):
    layout = ET.parse(root / 'layout/pages/main-menu/main-menu.xml')
    palette = (root / 'styles/config.scss').read_text()
    styles = (root / 'styles/pages/main-menu.scss').read_text()

    def buttons(panel):
        group = layout.find(f'.//*[@id="{panel}"]')
        if group is None:
            raise ValueError(f'Missing navigation panel {panel}')
        return [node.attrib['id'] for node in group.iter('RadioButton')
                if node.get('disabled') != 'true' and node.get('id')]

    def variable(text, name, pattern):
        match = re.search(rf'^\s*\${name}:\s*({pattern})(?:\s*!default)?;', text, re.M)
        if not match:
            raise ValueError(f'Unsupported SCSS value for {name}')
        return match[1]

    top = buttons('MainMenuTopButtons')
    rail = buttons('MainMenuOptionListRight')
    if 'PlayButton' not in top or 'SettingsButton' not in top or 'LobbyButton' not in rail:
        raise ValueError('Navigation identifiers changed')
    return {
        'Navigation': top,
        'Drawer': rail,
        'Dimensions': {key: int(variable(styles, key, r'[0-9]+px')[:-2])
                       for key in ('topnav-height', 'rightnav-width', 'drawer-width')},
        'Palette': {key: int(variable(palette, key, r'#[a-fA-F0-9]{6}')[1:], 16)
                    for key in ('blue', 'light-blue', 'mid-blue', 'red', 'orange', 'green')}
    }


def inventory(root):
    files = list((root / 'layout').rglob('*.xml'))
    panels = set()
    for path in files:
        markup = re.sub(r'<!--.*?-->', '', path.read_text(), flags=re.S)
        panels.update(re.findall(r'<([A-Z]\w+)', markup))
    calls = set()
    for path in (root / 'scripts').rglob('*.ts'):
        if not path.name.endswith('.d.ts'):
            calls.update(re.findall(r'\b(\w+API)\.\w+\(', path.read_text()))
    print(f'{len(files)} XML files, {len(panels)} panel tags, {len(calls)} API namespaces')
    print(', '.join(sorted(calls)))


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('source', type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    output = Path(__file__).resolve().parents[1] / 'Source/Interface/Panorama.plist'
    inventory(args.source)
    result = extract(args.source)
    if args.check:
        if result != plistlib.loads(output.read_bytes()):
            raise SystemExit('Panorama navigation or style values changed')
    else:
        output.write_bytes(plistlib.dumps(result))
