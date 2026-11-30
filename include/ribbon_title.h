#ifndef GUARD_RIBBON_TITLE_H
#define GUARD_RIBBON_TITLE_H

struct BoxPokemon;

// Saved IDs are one-based. Zero clears the title.
#define RIBBON_TITLE_COUNT 12
const u8 *GetRibbonTitle(struct BoxPokemon *mon, u32 id);

#endif
