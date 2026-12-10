#ifndef GUARD_CONFIG_START_MENU_H
#define GUARD_CONFIG_START_MENU_H

// Unbound-style graphical start menu (sprite icons drawn over the live overworld), ported
// from miriamlefae/pokeemerald-expansion branch feat/usm/upcoming (see CREDITS.md).
// FALSE restores the classic text start menu everywhere; the Union Room/link menu always
// uses the classic menu regardless. Start that closes a sign's box (Task_OpenStartMenu)
// opens the same menu as Start in the field (#1246).
// Note: SaveBlock3.usmSaved stays in the save layout in both settings, so flipping this
// never shifts save data.
#define PW_GRAPHICAL_START_MENU     TRUE

#endif // GUARD_CONFIG_START_MENU_H
