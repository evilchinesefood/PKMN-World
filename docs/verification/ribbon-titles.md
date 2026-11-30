# Ribbon titles

When a party or boxed Pokémon owns a ribbon with a title, its Summary Info page shows an A Title prompt in the footer. Press A to preview the choices. Left and Right cycle through No title and the titles for ribbons that Pokémon owns. A equips the preview. B returns to Info. The title is resolved again when the player sends the Pokémon into battle.

## Save format

Version 15 stores the selection in the existing 80-byte box record. Zero means No title. IDs 1 through 12 follow the table in `src/ribbon_title.c`. The contest rank fields have no title mapping.

| Saved ID bits | Box record location | Use in v14 |
| --- | --- | --- |
| 0–1 | Halfword at 0x1E, bits 12–13 | High bits of HP lost |
| 2 | Halfword at 0x1E, bit 15 | Unused |
| 3 | Byte at 0x13, bit 7 | Unused |

HP lost retains 12 bits. The maximum HP at level 100 is 714, or 1,428 when Dynamaxed. A compile-time assertion checks the bound against the configured maximum level. The shiny modifier keeps bit 14. All twenty regional identity bits and the encrypted, checksummed substructures keep their v14 positions. A party record is still 100 bytes.

Loading a v14 save clears the selection in the saved party, every PC box, fusion storage, and both daycare systems before restoring the live party. Saving writes v15. New Pokémon start with zero, including eggs and the extra Shedinja from a split evolution. The title travels with the record during PC moves and party backups. There is no identity-keyed allocation to reclaim on release.

## Reproduce

Build the ROM and matching symbols with `make modern`. Run `make check -j4` for flash migration and persistence, regional recall, daycare, and battle-message coverage. Run `python3 test/validate-host.py` for host validation. From the repository root, run the emulator cases against the same ROM:

```sh
for suite in RibbonTitles BoxRibbonTitles FactoryRentalStress LittleCupRules; do
    test/overworld/mgba-run.sh "test/overworld/lua/${suite}.lua" || exit 1
done
```

RibbonTitles captures the party selector and a two-title doubles introduction. BoxRibbonTitles drives the PC menus at Viridian, Violet, and Oldale with Hoenn's PokéNav gates closed. FactoryRentalStress and LittleCupRules verify the original Pokémon's title after rental and Battle Net challenges.
