import argparse
import json
from pathlib import Path
import re
import subprocess
import xml.etree.ElementTree as ET


def selectors(rules):
    index = {}
    for number, rule in enumerate(rules):
        parts = re.findall(r'[.#]?[\w-]+', rule['selector'])
        index.setdefault(parts[-1], []).append((number, set(parts), rule['properties']))
    return index


def compile_node(element, rules):
    attrs = element.attrib
    keys = {element.tag, *('.'+item for item in attrs.get('class', '').split())}
    if 'id' in attrs:
        keys.add('#'+attrs['id'])
    matches = [rule for key in keys for rule in rules.get(key, []) if rule[1] <= keys]
    style = {}
    for _, _, declarations in sorted(matches, key=lambda rule: rule[0]):
        style.update(declarations)
    for declaration in attrs.get('style', '').split(';'):
        name, sep, value = declaration.partition(':')
        if sep:
            style[name.strip()] = value.strip()
    node = {'type': element.tag, 'style': style}
    for key in ('id', 'class', 'text', 'disabled', 'group', 'onactivate', 'name'):
        if key in attrs:
            node[key] = attrs[key]
    node['children'] = [compile_node(child, rules) for child in element if child.tag not in ('scripts', 'styles')]
    return node


def compile_panels(source, output):
    tool = Path(__file__).with_suffix('.js')
    bundle = json.loads(subprocess.check_output(['node', str(tool), str(source)]))
    rules = selectors(bundle['styles'])
    files = sorted((source / 'layout').rglob('*.xml'))
    result = {}
    for path in files:
        key = path.relative_to(source / 'layout').with_suffix('').as_posix()
        result[key] = compile_node(ET.parse(path).getroot(), rules)
    required = ('pages/main-menu/main-menu', 'pages/loading-screen', 'hud/timer')
    if not all(name in result for name in required):
        raise ValueError('Required Panorama layouts are missing')
    output.mkdir(parents=True, exist_ok=True)
    package = {'version': 1, 'layouts': result, 'loading': bundle['handler']}
    temporary = output / 'Panels.tmp'
    temporary.write_text(json.dumps(package, separators=(',', ':')))
    temporary.replace(output / 'Panels.json')
    print(f'Compiled {len(result)} XML layouts and {len(bundle["styles"])} simple SCSS selectors')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    compile_panels(args.source, args.output)
