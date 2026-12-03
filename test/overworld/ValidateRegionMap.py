#!/usr/bin/env python3
"""Check region-map grids: icon rectangles, and that no grid names another region.

Exceptions preserve upstream icon adjustments. Pin the actual rectangles, not
just a count, so a new mismatch cannot replace an old one.

A grid may only name map sections from the region whose map it draws. The Johto
grid used to carry Hoenn's MAPSEC_TRAINER_HILL on empty coast near Olivine
(#1066), and the rectangle check alone could not say so, because a section on
the wrong map still has a rectangle somewhere.
"""
import json
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
DATA = ROOT / 'src/data/region_map'
FIELDS = ('x', 'y', 'width', 'height')
# Existing upstream icon adjustments.
EXCEPTIONS = {('region_map_layout.h', 'MAPSEC_MT_CHIMNEY'): ((6, 2, 1, 1), (6, 1, 2, 2)),
 ('region_map_layout.h', 'MAPSEC_ROUTE_106'): ((0, 13, 2, 1), (0, 13, 3, 1)),
 ('region_map_layout_kanto.h', 'MAPSEC_ROUTE_10'): ((18, 3, 1, 3), (18, 4, 1, 2)),
 ('region_map_layout_kanto.h', 'MAPSEC_ROUTE_4'): ((8, 3, 6, 1), (9, 3, 5, 1)),
 ('region_map_layout_sevii123.h', 'MAPSEC_BOND_BRIDGE'): ((13, 12, 4, 1), (14, 12, 4, 1)),
 ('region_map_layout_sevii45.h', 'MAPSEC_FIVE_ISLE_MEADOW'): ((17, 10, 1, 3), (17, 11, 1, 2))}


def footprints(path):
    source = re.sub(r'/\*.*?\*/|//[^\n]*', '', path.read_text(), flags=re.S)
    rows = [re.findall(r'\bMAPSEC_\w+', row) for row in re.findall(r'\{([^{}]+)\}', source)]
    if len(rows) != 15 or any(len(row) != 28 for row in rows):
        raise ValueError(f'{path.name}: expected a 28x15 grid')
    cells = defaultdict(list)
    for y, row in enumerate(rows):
        for x, section in enumerate(row):
            if section != 'MAPSEC_NONE':
                cells[section].append((x, y))
    return {section: (min(x for x, y in points), min(y for x, y in points),
                      max(x for x, y in points) - min(x for x, y in points) + 1,
                      max(y for x, y in points) - min(y for x, y in points) + 1)
            for section, points in cells.items()}


# The map each grid draws, and so the MAPSEC block its cells must come from.
LAYOUT_REGIONS = {'region_map_layout.h': 'hoenn',
                  'region_map_layout_johto.h': 'johto',
                  'region_map_layout_kanto.h': 'kanto',
                  'region_map_layout_sevii123.h': 'kanto',
                  'region_map_layout_sevii45.h': 'kanto',
                  'region_map_layout_sevii67.h': 'kanto'}


def region_of(order):
    """MAPSEC id -> region, mirroring GetRegionForSectionId in include/regions.h."""
    kanto_first, kanto_end = order.index('MAPSEC_PALLET_TOWN'), order.index('MAPSEC_SPECIAL_AREA')
    johto_first, johto_last = order.index('MAPSEC_NEW_BARK_TOWN'), order.index('MAPSEC_JOHTO_INDIGO_PLATEAU')

    def region(section):
        i = order.index(section)
        if kanto_first <= i < kanto_end:
            return 'kanto'
        if johto_first <= i <= johto_last:
            return 'johto'
        return 'hoenn'
    return region


def main():
    sections = json.loads((DATA / 'region_map_sections.json').read_text())['map_sections']
    entries = {e['id']: e for e in sections}
    region = region_of([e['id'] for e in sections])
    errors = []
    seen = set()
    layouts = sorted(DATA.glob('region_map_layout*.h'))
    if len(layouts) != 6:
        raise ValueError('expected six region layouts')
    for path in layouts:
        count = 0
        home = LAYOUT_REGIONS[path.name]
        for section, expected in footprints(path).items():
            if region(section) != home:
                errors.append(f'{path.name}: {section} is a {region(section)} section on the {home} map')
            entry = entries.get(section, {})
            actual = tuple(entry.get(f) for f in FIELDS)
            key = (path.name, section)
            if actual != expected:
                count += 1
                if EXCEPTIONS.get(key) == (actual, expected):
                    seen.add(key)
                else:
                    errors.append(f'{path.name}: {section}: icon {actual}, grid {expected}')
        print(f'{path.name}: {count} mismatches')
    errors.extend(f'stale exception: {key}' for key in EXCEPTIONS.keys() - seen)
    for error in errors:
        print(error)
    return bool(errors)


if __name__ == '__main__':
    raise SystemExit(main())
