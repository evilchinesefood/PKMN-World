#ifndef GUARD_CONSTANTS_JOHTO_FLAGS_H
#define GUARD_CONSTANTS_JOHTO_FLAGS_H

#include "constants/region_flags.h"

// Johto story/hide flags (region merge, always-on). These live in the reserved
// Johto flag bank (FLAG_JOHTO_BASE = 0x6000), stored in SaveBlock3.johtoFlags[]
// via GetFlagPointer()'s Johto branch, so they are isolated from Hoenn/Kanto.
// Populated during the Johto port; this header holds the starting-area slice
// (New Bark Town + Route 29 + Cherrygrove City + interiors). Append new Johto
// flags here as later maps are ported.
#define FLAG_JOHTO_SLICE(n)                  (FLAG_JOHTO_BASE + (n))

// Reserved for the removed Johto decor objects. New games still initialize this bit.
#define FLAG_HIDE_JOHTO_DECOR                FLAG_JOHTO_SLICE(0x250)

// --- Hide flags (object-event visibility) ---
#define FLAG_HIDE_SILVER_NEWBARKTOWN         FLAG_JOHTO_SLICE(0x00)
#define FLAG_HIDE_NEWBARKTOWN_LAB_AIDE       FLAG_JOHTO_SLICE(0x01)
#define FLAG_HIDE_CHIKORITABALL              FLAG_JOHTO_SLICE(0x02)
#define FLAG_HIDE_CYNDAQUILBALL              FLAG_JOHTO_SLICE(0x03)
#define FLAG_HIDE_TOTODILEBALL               FLAG_JOHTO_SLICE(0x04)
#define FLAG_HIDE_LAB_POLICEMAN              FLAG_JOHTO_SLICE(0x05)
#define FLAG_HIDE_MOMS_FRIEND                FLAG_JOHTO_SLICE(0x06)
#define FLAG_HIDE_MOMS_FRIEND2               FLAG_JOHTO_SLICE(0x07)
#define FLAG_HIDE_GUIDE_GENT_CHERRYGROVE     FLAG_JOHTO_SLICE(0x08)
#define FLAG_HIDE_SILVER_CHERRYGROVE         FLAG_JOHTO_SLICE(0x09)
#define FLAG_HIDE_CHERRYGROVE_GUIDE_GENT_HOUSE FLAG_JOHTO_SLICE(0x0A)
#define FLAG_HIDE_ROUTE_30_NPCS              FLAG_JOHTO_SLICE(0x0B)
#define FLAG_HIDE_ECRUTEAK_SILVER            FLAG_JOHTO_SLICE(0x0C)
#define FLAG_HIDE_ECRUTEAK_CITY_THEATER_NPCS FLAG_JOHTO_SLICE(0x0D)
#define FLAG_HIDE_ECRUTEAK_CITY_THEATER_KIMONOS FLAG_JOHTO_SLICE(0x0E)
#define FLAG_HIDE_OLIVINE_PORT_OAK           FLAG_JOHTO_SLICE(0x0F)
#define FLAG_HIDE_SSAQUA_1F_GRANDPA          FLAG_JOHTO_SLICE(0x10)

// --- Story progress flags ---
#define FLAG_JOHTO_ADVENTURE_STARTED               FLAG_JOHTO_SLICE(0x20)
// Region-merge: tracks that the player has chosen their JOHTO starter. The stock
// HnS scripts gated the New Bark starter on the global FLAG_SYS_POKEMON_GET, which
// is pre-set by any prior region (e.g. Kanto), locking the Johto balls ("shouldn't
// touch") in the merged game. This per-region flag mirrors the standalone behavior.
#define FLAG_JOHTO_STARTER_CHOSEN            FLAG_JOHTO_SLICE(0x38)
#define FLAG_RECEIVED_FIRST_POTION           FLAG_JOHTO_SLICE(0x21)
#define FLAG_RECEIVED_FIRST_BALLS            FLAG_JOHTO_SLICE(0x22)
#define FLAG_SHOWN_ELM_TOGEPI                FLAG_JOHTO_SLICE(0x23)
#define FLAG_MOM_VISITED                     FLAG_JOHTO_SLICE(0x24)
#define FLAG_VISITED_NEWBARK_TOWN            FLAG_JOHTO_SLICE(0x25)
#define FLAG_VISITED_CHERRYGROVE_CITY        FLAG_JOHTO_SLICE(0x26)
#define FLAG_GOT_MYSTICWATER                 FLAG_JOHTO_SLICE(0x27)
#define FLAG_GOT_SILK_SCARF                  FLAG_JOHTO_SLICE(0x28)
#define FLAG_COMPLETED_HOOH_PUZZLE           FLAG_JOHTO_SLICE(0x29)
#define FLAG_COMPLETED_AERODACTYL_PUZZLE     FLAG_JOHTO_SLICE(0x2A)
#define FLAG_COMPLETED_KABUTO_PUZZLE         FLAG_JOHTO_SLICE(0x2B)
#define FLAG_COMPLETED_OMANYTE_PUZZLE        FLAG_JOHTO_SLICE(0x2C)

// --- Encounter / item / misc flags used by slice maps ---
#define FLAG_DAY_POKEMON                     FLAG_JOHTO_SLICE(0x40)
#define FLAG_NIGHT_POKEMON                   FLAG_JOHTO_SLICE(0x41)
#define FLAG_ITEM_ROUTE_29_POTION            FLAG_JOHTO_SLICE(0x42)

// HnS feature toggle: Exp Share global on/off (story sets it during the lab event).
// Slice maps it into the Johto bank; a later pass can promote it to a global toggle.
#define FLAG_EXP_SHARE                       FLAG_JOHTO_SLICE(0x43)

// === Violet City area (Route 31/32, Ruins of Alph, Sprout Tower, Violet City) ===
// --- Hide flags ---
#define FLAG_HIDE_JOHTO_GYM_LEADERS          FLAG_JOHTO_SLICE(0x11)
#define FLAG_HIDE_SPROUT_TOWER_SILVER        FLAG_JOHTO_SLICE(0x12)
#define FLAG_HIDE_SUDOWOODO                  FLAG_JOHTO_SLICE(0x13)
#define FLAG_HIDE_TRAINER_SCHOOL_EARL        FLAG_JOHTO_SLICE(0x14)
#define FLAG_HIDE_UNION_CAVE_LAPRAS          FLAG_JOHTO_SLICE(0x15)
#define FLAG_CAUGHT_UNION_CAVE_LAPRAS        FLAG_JOHTO_SLICE(0x39)
#define FLAG_HIDE_VIOLET_CITY_AIDE           FLAG_JOHTO_SLICE(0x16)
#define FLAG_HIDE_VIOLET_CITY_EARL           FLAG_JOHTO_SLICE(0x17)
#define FLAG_HIDE_VIOLET_CITY_KIMONO_GIRL    FLAG_JOHTO_SLICE(0x18)

// --- Story progress flags ---
#define FLAG_DEFEATED_VIOLET_GYM             FLAG_JOHTO_SLICE(0x2D)
#define FLAG_VISITED_VIOLET_CITY             FLAG_JOHTO_SLICE(0x2E)
#define FLAG_RECEIVED_TOGEPI_EGG             FLAG_JOHTO_SLICE(0x2F)
#define FLAG_VIOLET_NPC_TRADE_COMPLETED      FLAG_JOHTO_SLICE(0x30)
#define FLAG_AERODACTYL_BROUGHT              FLAG_JOHTO_SLICE(0x31)
#define FLAG_HOOH_BROUGHT                    FLAG_JOHTO_SLICE(0x32)
#define FLAG_KABUTO_BROUGHT                  FLAG_JOHTO_SLICE(0x33)
#define FLAG_OMANYTE_BROUGHT                 FLAG_JOHTO_SLICE(0x34)
#define FLAG_GOT_BLACK_GLASSES               FLAG_JOHTO_SLICE(0x35)
#define FLAG_GOT_HARD_STONE                  FLAG_JOHTO_SLICE(0x36)
#define FLAG_GOT_POISON_BARB                 FLAG_JOHTO_SLICE(0x37)

// --- Ground-item pickup flags (FLAG_ITEM_*) ---
#define FLAG_ITEM_ROUTE_31_ANTIDOE           FLAG_JOHTO_SLICE(0x50)
#define FLAG_ITEM_ROUTE_31_POKEBALL          FLAG_JOHTO_SLICE(0x51)
#define FLAG_ITEM_ROUTE_32_GREATBALL         FLAG_JOHTO_SLICE(0x52)
#define FLAG_ITEM_ROUTE_32_GREATBALL2        FLAG_JOHTO_SLICE(0x53)
#define FLAG_ITEM_ROUTE_32_POTION            FLAG_JOHTO_SLICE(0x54)
#define FLAG_ITEM_ROUTE_32_SUPERPOTION       FLAG_JOHTO_SLICE(0x55)
#define FLAG_ITEM_RUINSOFALPH_CHARCOAL       FLAG_JOHTO_SLICE(0x56)
#define FLAG_ITEM_RUINSOFALPH_ENERGY_POWDER  FLAG_JOHTO_SLICE(0x57)
#define FLAG_ITEM_RUINSOFALPH_ENERGY_ROOT    FLAG_JOHTO_SLICE(0x58)
#define FLAG_ITEM_RUINSOFALPH_HEAL_POWDER_1  FLAG_JOHTO_SLICE(0x59)
#define FLAG_ITEM_RUINSOFALPH_HEAL_POWDER_2  FLAG_JOHTO_SLICE(0x5A)
#define FLAG_ITEM_RUINSOFALPH_LUM_BERRY_1    FLAG_JOHTO_SLICE(0x5B)
#define FLAG_ITEM_RUINSOFALPH_LUM_BERRY_2    FLAG_JOHTO_SLICE(0x5C)
#define FLAG_ITEM_RUINSOFALPH_MAX_REVIVE_1   FLAG_JOHTO_SLICE(0x5D)
#define FLAG_ITEM_RUINSOFALPH_MOON_STONE     FLAG_JOHTO_SLICE(0x5E)
#define FLAG_ITEM_RUINSOFALPH_ORAN_BERRY     FLAG_JOHTO_SLICE(0x5F)
#define FLAG_ITEM_RUINSOFALPH_PECHA_BERRY    FLAG_JOHTO_SLICE(0x60)
#define FLAG_ITEM_RUINSOFALPH_SACRED_ASH     FLAG_JOHTO_SLICE(0x61)
#define FLAG_ITEM_RUINSOFALPH_SITRUS_BERRY_2 FLAG_JOHTO_SLICE(0x62)
#define FLAG_ITEM_RUINSOFALPH_STARDUST       FLAG_JOHTO_SLICE(0x63)
#define FLAG_ITEM_RUINSOFALPH_STAR_PIECE     FLAG_JOHTO_SLICE(0x64)
#define FLAG_ITEM_RUINSOFALPH_WATER_STONE    FLAG_JOHTO_SLICE(0x65)
#define FLAG_ITEM_SPROUT_TOWER_ESCAPE_ROPE   FLAG_JOHTO_SLICE(0x66)
#define FLAG_ITEM_SPROUT_TOWER_PARALYZE_HEAL FLAG_JOHTO_SLICE(0x67)
#define FLAG_ITEM_SPROUT_TOWER_POTION        FLAG_JOHTO_SLICE(0x68)
#define FLAG_ITEM_SPROUT_TOWER_X_DEFEND      FLAG_JOHTO_SLICE(0x69)
#define FLAG_ITEM_VIOLET_CITY_HYPER_POTION   FLAG_JOHTO_SLICE(0x6A)
#define FLAG_ITEM_VIOLET_CITY_PECHA_BERRY    FLAG_JOHTO_SLICE(0x6B)
#define FLAG_ITEM_VIOLET_CITY_RARE_CANDY     FLAG_JOHTO_SLICE(0x6C)
#define FLAG_ITEM_DOME_FOSSIL                FLAG_JOHTO_SLICE(0x6D)
#define FLAG_ITEM_HELIX_FOSSIL               FLAG_JOHTO_SLICE(0x6E)
#define FLAG_ITEM_OLD_AMBER                  FLAG_JOHTO_SLICE(0x6F)
#define FLAG_ITEM_GS_BALL                    FLAG_JOHTO_SLICE(0x70)

// === Azalea area (Union Cave, Route 33/34, Slowpoke Well, Ilex Forest) ===
#define FLAG_HIDE_AZALEA_TOWN_SILVER         FLAG_JOHTO_SLICE(0x71)
#define FLAG_HIDE_AZALEA_TOWN_KURT           FLAG_JOHTO_SLICE(0x72)
#define FLAG_HIDE_AZALEA_TOWN_CUT_MASTER     FLAG_JOHTO_SLICE(0x73)
#define FLAG_HIDE_AZALEA_TOWN_FARFETCHD      FLAG_JOHTO_SLICE(0x74)
#define FLAG_HIDE_AZALEA_TOWN_ROCKETS        FLAG_JOHTO_SLICE(0x75)
#define FLAG_HIDE_AZALEA_TOWN_SLOWPOKE       FLAG_JOHTO_SLICE(0x76)
#define FLAG_HIDE_AZALEA_TOWN_WELL_ROCKET    FLAG_JOHTO_SLICE(0x77)
#define FLAG_HIDE_AZALEA_ARIADOS_LEFT        FLAG_JOHTO_SLICE(0x78)
#define FLAG_HIDE_AZALEA_ARIADOS_MID         FLAG_JOHTO_SLICE(0x79)
#define FLAG_HIDE_AZALEA_ARIADOS_RIGHT       FLAG_JOHTO_SLICE(0x7A)
#define FLAG_HIDE_SLOWPOKE_WELL_KURT         FLAG_JOHTO_SLICE(0x7B)
#define FLAG_HIDE_KURT_1                     FLAG_JOHTO_SLICE(0x7C)
#define FLAG_HIDE_KURT_2                     FLAG_JOHTO_SLICE(0x7D)
#define FLAG_HIDE_CELEBI                     FLAG_JOHTO_SLICE(0x7E)
#define FLAG_HIDE_ILEX_FOREST_APPRENTICE     FLAG_JOHTO_SLICE(0x7F)
#define FLAG_HIDE_ILEX_FOREST_FARFETCHD_1    FLAG_JOHTO_SLICE(0x80)
#define FLAG_HIDE_ILEX_FOREST_FARFETCHD_2    FLAG_JOHTO_SLICE(0x81)
#define FLAG_HIDE_ILEX_FOREST_FARFETCHD_3    FLAG_JOHTO_SLICE(0x82)
#define FLAG_HIDE_ILEX_FOREST_FARFETCHD_4    FLAG_JOHTO_SLICE(0x83)
#define FLAG_HIDE_ILEX_FOREST_KIMONO         FLAG_JOHTO_SLICE(0x84)
#define FLAG_HIDE_ILEX_FOREST_KURT           FLAG_JOHTO_SLICE(0x85)
#define FLAG_HIDE_ILEX_FOREST_MASTER         FLAG_JOHTO_SLICE(0x86)
#define FLAG_HIDE_ILEX_FOREST_SECOND_CELEBI  FLAG_JOHTO_SLICE(0x87)
#define FLAG_VISITED_AZALEA_TOWN             FLAG_JOHTO_SLICE(0x88)
#define FLAG_DEFEATED_AZALEA_TOWN_GYM        FLAG_JOHTO_SLICE(0x89)
#define FLAG_GET_HEADBUTT                    FLAG_JOHTO_SLICE(0x8A)
#define FLAG_GOT_CHARCOAL                    FLAG_JOHTO_SLICE(0x8C)
#define FLAG_RECEIVED_ODD_EGG                FLAG_JOHTO_SLICE(0x8D)
#define FLAG_CAUGHT_CELEBI                   FLAG_JOHTO_SLICE(0x8E)
#define FLAG_FINITE_TMS                      FLAG_JOHTO_SLICE(0x8F)
#define FLAG_ITEM_SLOWPOKE_WELL_RAIN_DANCE   FLAG_JOHTO_SLICE(0x90)


// Azalea-area hidden-item (item-ball received) flags — Johto bank.
#define FLAG_ITEM_ILEX_FOREST_ETHER                    FLAG_JOHTO_SLICE(0xA0)
#define FLAG_ITEM_ILEX_FOREST_FULL_HEAL                FLAG_JOHTO_SLICE(0xA1)
#define FLAG_ITEM_ILEX_FOREST_SUPER_POTION             FLAG_JOHTO_SLICE(0xA2)
#define FLAG_ITEM_ILEX_FOREST_TM_SUNNY_DAY             FLAG_JOHTO_SLICE(0xA3)
#define FLAG_ITEM_ROUTE34_RARECANDY                    FLAG_JOHTO_SLICE(0xA4)
#define FLAG_ITEM_ROUTE34_SOFTSAND                     FLAG_JOHTO_SLICE(0xA5)
#define FLAG_ITEM_ROUTE34_SUPERPOTION                  FLAG_JOHTO_SLICE(0xA6)
#define FLAG_ITEM_SLOWPOKE_WELL_FULL_HEAL              FLAG_JOHTO_SLICE(0xA7)
#define FLAG_ITEM_SLOWPOKE_WELL_GREAT_BALL             FLAG_JOHTO_SLICE(0xA8)
#define FLAG_ITEM_SLOWPOKE_WELL_KINGS_ROCK             FLAG_JOHTO_SLICE(0xA9)
#define FLAG_ITEM_SLOWPOKE_WELL_SUPER_POTION           FLAG_JOHTO_SLICE(0xAA)
#define FLAG_ITEM_SLOWPOKE_WELL_SUPER_POTION2          FLAG_JOHTO_SLICE(0xAB)
#define FLAG_ITEM_UNION_CAVE_AWAKENING                 FLAG_JOHTO_SLICE(0xAC)
#define FLAG_ITEM_UNION_CAVE_ETHER                     FLAG_JOHTO_SLICE(0xAD)
#define FLAG_ITEM_UNION_CAVE_GREAT_BALL                FLAG_JOHTO_SLICE(0xAE)
#define FLAG_ITEM_UNION_CAVE_HYPERPOTION               FLAG_JOHTO_SLICE(0xAF)
#define FLAG_ITEM_UNION_CAVE_MAXREVIVE                 FLAG_JOHTO_SLICE(0xB0)
#define FLAG_ITEM_UNION_CAVE_POTION                    FLAG_JOHTO_SLICE(0xB1)
#define FLAG_ITEM_UNION_CAVE_SECRET_POWER              FLAG_JOHTO_SLICE(0xB2)
#define FLAG_ITEM_UNION_CAVE_X_ATTACK                  FLAG_JOHTO_SLICE(0xB3)
#define FLAG_ITEM_UNION_CAVE_X_DEFEND                  FLAG_JOHTO_SLICE(0xB4)

// === Goldenrod area (region merge) — Goldenrod City, Routes 35-37, National Park ===
#define FLAG_COMPLETED_SWITCHES                        FLAG_JOHTO_SLICE(0xC0)
#define FLAG_DAILY_BUG_CONTEST_COMPLETED               FLAG_JOHTO_SLICE(0xC1)
#define FLAG_DAILY_HAIRCUT1_RECEIVED                   FLAG_JOHTO_SLICE(0xC2)
#define FLAG_DAILY_HAIRCUT2_RECEIVED                   FLAG_JOHTO_SLICE(0xC3)
#define FLAG_DEFEATED_GOLDENROD_CITY_GYM               FLAG_JOHTO_SLICE(0xC4)
#define FLAG_ENABLE_RADIO                              FLAG_JOHTO_SLICE(0xC5)
#define FLAG_GOLDENROD_MACHOKE_1                       FLAG_JOHTO_SLICE(0xC6)
#define FLAG_GOLDENROD_MACHOKE_2                       FLAG_JOHTO_SLICE(0xC7)
#define FLAG_GOLDENROD_MACHOKE_3                       FLAG_JOHTO_SLICE(0xC8)
#define FLAG_GOLDENROD_NPC_TRADE_COMPLETED             FLAG_JOHTO_SLICE(0xC9)
#define FLAG_GOLDENROD_SWITCH_1                        FLAG_JOHTO_SLICE(0xCA)
#define FLAG_GOLDENROD_SWITCH_2                        FLAG_JOHTO_SLICE(0xCB)
#define FLAG_GOLDENROD_SWITCH_3                        FLAG_JOHTO_SLICE(0xCC)
#define FLAG_GOLDENROD_SWITCH_ORDER                    FLAG_JOHTO_SLICE(0xCD)
#define FLAG_GOT_FRUSTRATION                           FLAG_JOHTO_SLICE(0xCE)
#define FLAG_GOT_MAGNET                                FLAG_JOHTO_SLICE(0xCF)
#define FLAG_GOT_MARY_BRIGHT_POWDER                    FLAG_JOHTO_SLICE(0xD0)
#define FLAG_GOT_QUICK_CLAW                            FLAG_JOHTO_SLICE(0xD1)
#define FLAG_GOT_RETURN                                FLAG_JOHTO_SLICE(0xD2)
#define FLAG_GOT_SKILL_SWAP                            FLAG_JOHTO_SLICE(0xD3)
#define FLAG_HIDE_BUG_CONTEST_ATTENDANT_SIDE           FLAG_JOHTO_SLICE(0xD4)
#define FLAG_HIDE_DEPTSTORE_WHITNEY                    FLAG_JOHTO_SLICE(0xD5)
#define FLAG_HIDE_GOLDENROD_BEAUTY                     FLAG_JOHTO_SLICE(0xD7)
#define FLAG_HIDE_GOLDENROD_BILL                       FLAG_JOHTO_SLICE(0xD8)
#define FLAG_HIDE_GOLDENROD_NPCS                       FLAG_JOHTO_SLICE(0xD9)
#define FLAG_HIDE_GOLDENROD_RADIOTOWER_DIRECTOR        FLAG_JOHTO_SLICE(0xDA)
#define FLAG_HIDE_GOLDENROD_RADIOTOWER_DIRECTOR_2      FLAG_JOHTO_SLICE(0xDB)
#define FLAG_HIDE_GOLDENROD_RADIOTOWER_PETREL          FLAG_JOHTO_SLICE(0xDC)
#define FLAG_HIDE_GOLDENROD_ROCKETS                    FLAG_JOHTO_SLICE(0xDD)
#define FLAG_HIDE_GOLDENROD_ROCKET_SCOUT               FLAG_JOHTO_SLICE(0xDE)
#define FLAG_HIDE_GOLDENROD_UNDERGROUND_KIMONO         FLAG_JOHTO_SLICE(0xDF)
#define FLAG_HIDE_GOLDENROD_UNDERGROUND_SILVER         FLAG_JOHTO_SLICE(0xE0)
#define FLAG_HIDE_RADIOTOWER_GATE                      FLAG_JOHTO_SLICE(0xE1)
#define FLAG_HIDE_ROCKET_GOLDENROD_RADIOTOWER_1        FLAG_JOHTO_SLICE(0xE2)
#define FLAG_KANTO_RADIO_GOT                           FLAG_JOHTO_SLICE(0xE3)
#define FLAG_RECEIVED_SQUIRTBOTTLE                     FLAG_JOHTO_SLICE(0xE6)
#define FLAG_RETURNED_MACHINE_PART                     FLAG_JOHTO_SLICE(0xE7)
#define FLAG_SYS_PC_BILL                               FLAG_JOHTO_SLICE(0xE8)
#define FLAG_UNLOCKED_GOLDENROD_UNDERGROUND_DOOR       FLAG_JOHTO_SLICE(0xE9)
#define FLAG_VISITED_GOLDENROD_CITY                    FLAG_JOHTO_SLICE(0xEA)


// Goldenrod-area hidden-item flags — Johto bank.
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_AMULET_COIN            FLAG_JOHTO_SLICE(0x119)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_ANTIDOTE               FLAG_JOHTO_SLICE(0x11A)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_COIN_CASE              FLAG_JOHTO_SLICE(0x11B)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_ETHER                  FLAG_JOHTO_SLICE(0x11C)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_EXP_SHARE              FLAG_JOHTO_SLICE(0x11D)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_MAX_ETHER              FLAG_JOHTO_SLICE(0x11E)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_MAX_POTION             FLAG_JOHTO_SLICE(0x11F)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_PARALYZE_HEAL          FLAG_JOHTO_SLICE(0x120)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_REVIVE                 FLAG_JOHTO_SLICE(0x121)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_SMOKE_BALL             FLAG_JOHTO_SLICE(0x122)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_SUPER_POTION           FLAG_JOHTO_SLICE(0x123)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_TM_CALM_MIND           FLAG_JOHTO_SLICE(0x124)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_ULTRA_BALL             FLAG_JOHTO_SLICE(0x125)
#define FLAG_ITEM_GOLDENROD_UNDERGROUND_ULTRA_BALL2            FLAG_JOHTO_SLICE(0x126)
#define FLAG_ITEM_NATIONAL_PARK_SOOTHE_BELL                    FLAG_JOHTO_SLICE(0x127)
#define FLAG_ITEM_NATIONAL_PARK_TM_DIG                         FLAG_JOHTO_SLICE(0x128)
#define FLAG_ITEM_ROUTE35_BIG_NUGGET                           FLAG_JOHTO_SLICE(0x129)
#define FLAG_ITEM_ROUTE35_PARALYZE_HEAL                        FLAG_JOHTO_SLICE(0x12A)
#define FLAG_ITEM_ROUTE35_ROCK_TOMB                            FLAG_JOHTO_SLICE(0x12B)

// === Ecruteak area (region merge) — Ecruteak City, Tin/Burned Tower, Routes 38/39, Bellchime ===
// Clean Johto-bank range above Goldenrod's highest (0xEA) to avoid collisions.
#define FLAG_AMPHAROS_HEALED                           FLAG_JOHTO_SLICE(0xEB)
#define FLAG_BEAT_KIYO                                 FLAG_JOHTO_SLICE(0xEC)
#define FLAG_CAUGHT_ENTEI                              FLAG_JOHTO_SLICE(0xED)
#define FLAG_CAUGHT_RAIKOU                             FLAG_JOHTO_SLICE(0xEE)
#define FLAG_DEFEATED_ECRUTEAK_CITY_GYM                FLAG_JOHTO_SLICE(0xEF)
#define FLAG_ENABLE_BAOBA_MATCH_CALL                   FLAG_JOHTO_SLICE(0xF0)
#define FLAG_GOT_TM_SNATCH                             FLAG_JOHTO_SLICE(0xF1)
#define FLAG_GOT_TYROGUE                               FLAG_JOHTO_SLICE(0xF2)
#define FLAG_HIDE_BELLCHIME_MORTY                      FLAG_JOHTO_SLICE(0xF3)
#define FLAG_HIDE_BURNED_TOWER_B1F_EUSINE              FLAG_JOHTO_SLICE(0xF4)
#define FLAG_HIDE_BURNED_TOWER_BEASTS                  FLAG_JOHTO_SLICE(0xF5)
#define FLAG_HIDE_BURNED_TOWER_NPCS                    FLAG_JOHTO_SLICE(0xF6)
#define FLAG_HIDE_ECRUTEAK_BILL                        FLAG_JOHTO_SLICE(0xF8)
#define FLAG_HIDE_ECRUTEAK_CITY_SAGE                   FLAG_JOHTO_SLICE(0xF9)
#define FLAG_HIDE_ECRUTEAK_CITY_THEATER_ZUKI           FLAG_JOHTO_SLICE(0xFA)
#define FLAG_HIDE_ECRUTEAK_ROCKET                      FLAG_JOHTO_SLICE(0xFB)
#define FLAG_HIDE_ROUTE39_SHADOW                       FLAG_JOHTO_SLICE(0xFC)
#define FLAG_HIDE_ROUTE42_EUSINE                       FLAG_JOHTO_SLICE(0xFD)
#define FLAG_HIDE_ROUTE42_SUICUNE                      FLAG_JOHTO_SLICE(0xFE)
#define FLAG_HIDE_TINTOWER_GUARD                       FLAG_JOHTO_SLICE(0xFF)
#define FLAG_HIDE_TIN_TOWER_KIMONO_GIRLS               FLAG_JOHTO_SLICE(0x100)
#define FLAG_HIDE_WHIRL_ISLANDS_KIMONO_GIRLS           FLAG_JOHTO_SLICE(0x101)
#define FLAG_HIDE_WHIRL_ISLANDS_TENTACRUEL             FLAG_JOHTO_SLICE(0x102)
#define FLAG_RELEASED_BEASTS                           FLAG_JOHTO_SLICE(0x103)
#define FLAG_VISITED_ECRUTEAK_CITY                     FLAG_JOHTO_SLICE(0x104)
#define FLAG_ITEM_BELLCHIME_BIG_MUSHROOM               FLAG_JOHTO_SLICE(0x105)
#define FLAG_ITEM_BURNED_TOWER_1F_ETHER                FLAG_JOHTO_SLICE(0x106)
#define FLAG_ITEM_BURNED_TOWER_1F_HP_UP                FLAG_JOHTO_SLICE(0x107)
#define FLAG_ITEM_BURNED_TOWER_B1F_TM_TAUNT            FLAG_JOHTO_SLICE(0x108)
#define FLAG_ITEM_BURNED_TOWER_B1F_ULTRA_BALL          FLAG_JOHTO_SLICE(0x109)
#define FLAG_ITEM_ECRUTEAK_RARE_CANDY                  FLAG_JOHTO_SLICE(0x10A)
#define FLAG_ITEM_ROUTE38_LAX_INCENSE                  FLAG_JOHTO_SLICE(0x10B)
#define FLAG_ITEM_ROUTE39_NUGGET                       FLAG_JOHTO_SLICE(0x10C)
#define FLAG_ITEM_ROUTE39_TM_BRICK_BREAK               FLAG_JOHTO_SLICE(0x10D)
#define FLAG_ITEM_TIN_TOWER_3F_FULL_HEAL               FLAG_JOHTO_SLICE(0x10E)
#define FLAG_ITEM_TIN_TOWER_4F_ESCAPE_ROPE             FLAG_JOHTO_SLICE(0x10F)
#define FLAG_ITEM_TIN_TOWER_4F_MAX_POTION              FLAG_JOHTO_SLICE(0x110)
#define FLAG_ITEM_TIN_TOWER_4F_ULTRA_BALL              FLAG_JOHTO_SLICE(0x111)
#define FLAG_ITEM_TIN_TOWER_5F_CARBOS                  FLAG_JOHTO_SLICE(0x112)
#define FLAG_ITEM_TIN_TOWER_5F_MAX_POTION              FLAG_JOHTO_SLICE(0x113)
#define FLAG_ITEM_TIN_TOWER_5F_RARE_CANDY              FLAG_JOHTO_SLICE(0x114)
#define FLAG_ITEM_TIN_TOWER_7F_MAX_REVIVE              FLAG_JOHTO_SLICE(0x115)
#define FLAG_ITEM_TIN_TOWER_8F_BIG_NUGGET              FLAG_JOHTO_SLICE(0x116)
#define FLAG_ITEM_TIN_TOWER_8F_FULL_RESTORE            FLAG_JOHTO_SLICE(0x117)
#define FLAG_ITEM_TIN_TOWER_8F_MAX_ELIXIR              FLAG_JOHTO_SLICE(0x118)


// === Olivine area (region merge) — Olivine City, Routes 40/41, Whirl Islands, Lighthouse ===
// Clean Johto-bank range above Goldenrod items' highest (0x12B).
#define FLAG_DEFEATED_CIANWOOD_GYM                     FLAG_JOHTO_SLICE(0x12C)
#define FLAG_DEFEATED_MAHOGANY_TOWN_GYM                FLAG_JOHTO_SLICE(0x12D)
#define FLAG_DEFEATED_OLIVINE_CITY_GYM                 FLAG_JOHTO_SLICE(0x12E)
#define FLAG_GOT_SHARP_BEAK                            FLAG_JOHTO_SLICE(0x12F)
#define FLAG_HIDE_BATTLEFRONTIER_ENGINEER              FLAG_JOHTO_SLICE(0x130)
#define FLAG_HIDE_CAFE_JASMINE                         FLAG_JOHTO_SLICE(0x131)
#define FLAG_HIDE_CIANWOOD_EUSINE                      FLAG_JOHTO_SLICE(0x132)
#define FLAG_HIDE_CIANWOOD_SUICUNE                     FLAG_JOHTO_SLICE(0x133)
#define FLAG_HIDE_LIGHTHOUSE_JASMINE                   FLAG_JOHTO_SLICE(0x136)
#define FLAG_HIDE_OLIVINE_CITY_GYM_JASMINE             FLAG_JOHTO_SLICE(0x137)
#define FLAG_HIDE_OLIVINE_SABRINA                      FLAG_JOHTO_SLICE(0x138)
#define FLAG_HIDE_OLIVINE_SILVER                       FLAG_JOHTO_SLICE(0x139)
#define FLAG_HIDE_SSAQUA_CAPTAINS_ROOM_GRANDDAUGHTER   FLAG_JOHTO_SLICE(0x13A)
#define FLAG_HIDE_SSAQUA_ROOM_SSE_GRANDDAUGHTER        FLAG_JOHTO_SLICE(0x13B)
#define FLAG_HIDE_SSAQUA_SAILOR                        FLAG_JOHTO_SLICE(0x13C)
// HnS's "beat the Kanto league" bit. KANTO is a real region here with its own
// FLAG_KANTO_CHAMPION, so this only records a second JOHTO clear and no in-game script reads
// it. Never gate player-facing content on it -- see OlivineCity_EventScript_EonTicketWoman.
#define FLAG_IS_KANTO_CHAMPION                         FLAG_JOHTO_SLICE(0x13D)
#define FLAG_NO_SHINY                                  FLAG_JOHTO_SLICE(0x13E)
#define FLAG_OLIVINE_NPC_TRADE_COMPLETED               FLAG_JOHTO_SLICE(0x13F)
#define FLAG_SAFARI_ZONE_EAST_EXPANSION                FLAG_JOHTO_SLICE(0x140)
#define FLAG_SAFARI_ZONE_WEST_EXPANSION                FLAG_JOHTO_SLICE(0x141)
#define FLAG_SYS_NO_CATCHING                           FLAG_JOHTO_SLICE(0x142)
#define FLAG_VISITED_OLIVINE_CITY                      FLAG_JOHTO_SLICE(0x143)

// Olivine-area hidden-item (item-ball received) flags — Johto bank.
#define FLAG_ITEM_LIGHTHOUSE_ETHER                     FLAG_JOHTO_SLICE(0x144)
#define FLAG_ITEM_LIGHTHOUSE_HYPER_POTION              FLAG_JOHTO_SLICE(0x145)
#define FLAG_ITEM_LIGHTHOUSE_PROTEIN                   FLAG_JOHTO_SLICE(0x146)
#define FLAG_ITEM_LIGHTHOUSE_RARE_CANDY                FLAG_JOHTO_SLICE(0x147)
#define FLAG_ITEM_OLIVINE_TM_SHOCKWAVE                 FLAG_JOHTO_SLICE(0x148)
#define FLAG_ITEM_WHIRL_ISLANDS_1F_FULL_RESTORE        FLAG_JOHTO_SLICE(0x149)
#define FLAG_ITEM_WHIRL_ISLANDS_1F_GUARD_SPEC          FLAG_JOHTO_SLICE(0x14A)
#define FLAG_ITEM_WHIRL_ISLANDS_1F_RARE_CANDY          FLAG_JOHTO_SLICE(0x14B)
#define FLAG_ITEM_WHIRL_ISLANDS_1F_ULTRA_BALL          FLAG_JOHTO_SLICE(0x14C)
#define FLAG_ITEM_WHIRL_ISLANDS_B1F_FULL_RESTORE       FLAG_JOHTO_SLICE(0x14D)
#define FLAG_ITEM_WHIRL_ISLANDS_B1F_MAX_REVIVE         FLAG_JOHTO_SLICE(0x14E)
#define FLAG_ITEM_WHIRL_ISLANDS_B1F_PP_MAX             FLAG_JOHTO_SLICE(0x14F)
#define FLAG_ITEM_WHIRL_ISLANDS_B2F_BIG_NUGGET         FLAG_JOHTO_SLICE(0x150)
#define FLAG_ITEM_WHIRL_ISLANDS_B2F_CALCIUM            FLAG_JOHTO_SLICE(0x151)
#define FLAG_ITEM_WHIRL_ISLANDS_B2F_CARBOS             FLAG_JOHTO_SLICE(0x152)
#define FLAG_ITEM_WHIRL_ISLANDS_B2F_ESCAPE_ROPE        FLAG_JOHTO_SLICE(0x153)
#define FLAG_ITEM_WHIRL_ISLANDS_B2F_FULL_RESTORE       FLAG_JOHTO_SLICE(0x154)


// === Cianwood area (region merge) — Cianwood City, Routes 47/48, Cliff Edge, Embedded Tower ===
// Clean Johto-bank range above Olivine items' highest (0x154).
// Story / hide / gym flags.
// Route 47 Embedded Tower sage (39,45). Unused so he stays visible; the championship
// gate is FLAG_JOHTO_CHAMPION at (40,45), independent of this object.
#define FLAG_HIDE_ROUTE47_SAGE                         FLAG_JOHTO_SLICE(0x156)
#define FLAG_HIDE_GROUDON                              FLAG_JOHTO_SLICE(0x157)
#define FLAG_HIDE_KYOGRE                               FLAG_JOHTO_SLICE(0x158)
#define FLAG_HIDE_RAYQUAZA                             FLAG_JOHTO_SLICE(0x159)
#define FLAG_VISITED_CIANWOOD_CITY                     FLAG_JOHTO_SLICE(0x15A)

// Cianwood-area hidden-item (item-ball received) flags — Johto bank.
#define FLAG_ITEM_LUCKY_PUNCH                          FLAG_JOHTO_SLICE(0x15C)
#define FLAG_ITEM_ROUTE47_PEARL                        FLAG_JOHTO_SLICE(0x15D)
#define FLAG_ITEM_ROUTE47_REVIVE                       FLAG_JOHTO_SLICE(0x15E)
#define FLAG_ITEM_ROUTE47_STARDUST                     FLAG_JOHTO_SLICE(0x15F)
#define FLAG_ITEM_ROUTE47_WHITE_FLUTE                  FLAG_JOHTO_SLICE(0x160)



// === Mahogany area (region merge) — Mahogany Town, Routes 42/43/44, Lake of Rage, Mt Mortar, Rocket HQ ===
// Clean Johto-bank range above Cianwood items' highest (0x160). Story/hide/got/sys flags first, hidden-item flags last.
#define FLAG_GOT_BLACK_BELT                       FLAG_JOHTO_SLICE(0x161)
#define FLAG_GOT_DRATINI                          FLAG_JOHTO_SLICE(0x162)
#define FLAG_GOT_HIDDEN_POWER                     FLAG_JOHTO_SLICE(0x163)
#define FLAG_GOT_PASSWORD_FROM_ETO                FLAG_JOHTO_SLICE(0x164)
#define FLAG_GOT_PASSWORD_FROM_GRUNTF             FLAG_JOHTO_SLICE(0x165)
#define FLAG_GOT_SPELL_TAG                        FLAG_JOHTO_SLICE(0x166)
#define FLAG_GOT_TM_FROM_MAHOGANY_COP             FLAG_JOHTO_SLICE(0x167)
#define FLAG_HIDE_DRAGONS_DEN_CAVERN_CLAIR        FLAG_JOHTO_SLICE(0x169)
#define FLAG_HIDE_DRAGONS_DEN_CAVERN_LANCE        FLAG_JOHTO_SLICE(0x16A)
#define FLAG_HIDE_DRAGONS_DEN_CAVERN_SILVER       FLAG_JOHTO_SLICE(0x16B)
#define FLAG_HIDE_DRAGONS_DEN_SHRINE_CLAIR        FLAG_JOHTO_SLICE(0x16C)
#define FLAG_HIDE_ICE_PATH_KIMONO                 FLAG_JOHTO_SLICE(0x16D)
#define FLAG_HIDE_LAKE_OF_RAGE_GYARADOS           FLAG_JOHTO_SLICE(0x16E)
#define FLAG_HIDE_LAKE_OF_RAGE_LANCE              FLAG_JOHTO_SLICE(0x16F)
#define FLAG_HIDE_LAKE_PRYCE                      FLAG_JOHTO_SLICE(0x170)
#define FLAG_HIDE_MAHOGANY_COP                    FLAG_JOHTO_SLICE(0x171)
#define FLAG_HIDE_MAHOGANY_ROCKETS                FLAG_JOHTO_SLICE(0x172)
#define FLAG_HIDE_MAHOGANY_TOWN_FATMAN            FLAG_JOHTO_SLICE(0x173)
#define FLAG_HIDE_MAHOGANY_TOWN_SHOP_NPCS         FLAG_JOHTO_SLICE(0x174)
#define FLAG_HIDE_ROCKETHIDEOUT2_ARIANA_AND_GRUNT FLAG_JOHTO_SLICE(0x175)
#define FLAG_HIDE_ROCKETHIDEOUT2_GATE             FLAG_JOHTO_SLICE(0x176)
#define FLAG_HIDE_ROCKETHIDEOUT2_LANCE_DRAGONITE  FLAG_JOHTO_SLICE(0x177)
#define FLAG_HIDE_ROCKETHIDEOUT2_MURKROWGATE      FLAG_JOHTO_SLICE(0x178)
#define FLAG_HIDE_ROCKETHIDEOUT2_MURKROWSTAIRS    FLAG_JOHTO_SLICE(0x179)
#define FLAG_HIDE_ROCKETHIDEOUT3_GATE             FLAG_JOHTO_SLICE(0x17A)
#define FLAG_HIDE_ROCKETHIDEOUT3_GIOVANNI         FLAG_JOHTO_SLICE(0x17B)
#define FLAG_HIDE_ROCKETHIDEOUT3_LANCE_DRAGONITE  FLAG_JOHTO_SLICE(0x17C)
#define FLAG_HIDE_ROCKETHIDEOUT3_MURKROW          FLAG_JOHTO_SLICE(0x17D)
#define FLAG_HIDE_ROCKETHIDEOUT3_MURKROWSTAIRS    FLAG_JOHTO_SLICE(0x17E)
#define FLAG_HIDE_ROCKETHIDEOUT3_PETREL           FLAG_JOHTO_SLICE(0x17F)
#define FLAG_HIDE_ROCKETHIDEOUT3_SILVER           FLAG_JOHTO_SLICE(0x180)
#define FLAG_HIDE_ROCKETHIDEOUT_ELECTRODE1        FLAG_JOHTO_SLICE(0x181)
#define FLAG_HIDE_ROCKETHIDEOUT_ELECTRODE2        FLAG_JOHTO_SLICE(0x182)
#define FLAG_HIDE_ROCKETHIDEOUT_ELECTRODE3        FLAG_JOHTO_SLICE(0x183)
#define FLAG_HIDE_ROCKETHIDEOUT_ROCKETS           FLAG_JOHTO_SLICE(0x184)
#define FLAG_ROCKETHIDEOUT2_BATTLE                FLAG_JOHTO_SLICE(0x185)
#define FLAG_ROCKETHIDEOUT_SWITCH                 FLAG_JOHTO_SLICE(0x186)
#define FLAG_VISITED_LAKE_OF_RAGE                 FLAG_JOHTO_SLICE(0x188)
#define FLAG_VISITED_MAHOGANY_TOWN                FLAG_JOHTO_SLICE(0x189)

// Mahogany-area hidden-item (item-ball received) flags — Johto bank.
#define FLAG_ITEM_LAKEOFRAGE_FULL_RESTORE         FLAG_JOHTO_SLICE(0x18A)
#define FLAG_ITEM_LAKEOFRAGE_MAX_REVIVE           FLAG_JOHTO_SLICE(0x18B)
#define FLAG_ITEM_LAKEOFRAGE_RED_FLUTE            FLAG_JOHTO_SLICE(0x18C)
#define FLAG_ITEM_MTMORTAR1_ELIXIR                FLAG_JOHTO_SLICE(0x18D)
#define FLAG_ITEM_MTMORTAR1_REVIVE                FLAG_JOHTO_SLICE(0x18E)
#define FLAG_ITEM_MTMORTAR2_ESCAPE_ROPE           FLAG_JOHTO_SLICE(0x18F)
#define FLAG_ITEM_MTMORTAR2_KINGS_ROCK            FLAG_JOHTO_SLICE(0x190)
#define FLAG_ITEM_MTMORTAR2_MAX_POTION            FLAG_JOHTO_SLICE(0x191)
#define FLAG_ITEM_MTMORTAR2_MAX_REPEL             FLAG_JOHTO_SLICE(0x192)
#define FLAG_ITEM_MTMORTAR2_NUGGET                FLAG_JOHTO_SLICE(0x193)
#define FLAG_ITEM_MTMORTAR2_REVIVE                FLAG_JOHTO_SLICE(0x194)
#define FLAG_ITEM_MTMORTAR2_ULTRA_BALL            FLAG_JOHTO_SLICE(0x195)
#define FLAG_ITEM_MTMORTAR3_DRAGON_SCALE          FLAG_JOHTO_SLICE(0x196)
#define FLAG_ITEM_MTMORTAR3_ELIXIR                FLAG_JOHTO_SLICE(0x197)
#define FLAG_ITEM_MTMORTAR3_ETHER                 FLAG_JOHTO_SLICE(0x198)
#define FLAG_ITEM_MTMORTAR3_IRON                  FLAG_JOHTO_SLICE(0x199)
#define FLAG_ITEM_MTMORTAR3_MAX_REVIVE            FLAG_JOHTO_SLICE(0x19A)
#define FLAG_ITEM_MTMORTAR3_RARE_CANDY            FLAG_JOHTO_SLICE(0x19B)
#define FLAG_ITEM_MTMORTAR4_CARBOS                FLAG_JOHTO_SLICE(0x19C)
#define FLAG_ITEM_MTMORTAR4_HYPER_POTION          FLAG_JOHTO_SLICE(0x19D)
#define FLAG_ITEM_MTMORTAR4_MAX_ETHER             FLAG_JOHTO_SLICE(0x19E)
#define FLAG_ITEM_MTMORTAR4_MAX_REVIVE            FLAG_JOHTO_SLICE(0x19F)
#define FLAG_ITEM_MTMORTAR4_PP_UP                 FLAG_JOHTO_SLICE(0x1A0)
#define FLAG_ITEM_ROCKETHIDEOUT1_BIG_NUGGET       FLAG_JOHTO_SLICE(0x1A1)
#define FLAG_ITEM_ROCKETHIDEOUT1_HYPER_POTION     FLAG_JOHTO_SLICE(0x1A2)
#define FLAG_ITEM_ROCKETHIDEOUT1_REVIVE           FLAG_JOHTO_SLICE(0x1A3)
#define FLAG_ITEM_ROCKETHIDEOUT2_TM_THIEF         FLAG_JOHTO_SLICE(0x1A4)
#define FLAG_ITEM_ROCKETHIDEOUT3_FULL_HEAL        FLAG_JOHTO_SLICE(0x1A5)
#define FLAG_ITEM_ROCKETHIDEOUT3_GUARD_SPEC       FLAG_JOHTO_SLICE(0x1A6)
#define FLAG_ITEM_ROCKETHIDEOUT3_HYPER_POTION     FLAG_JOHTO_SLICE(0x1A7)
#define FLAG_ITEM_ROCKETHIDEOUT3_ICE_HEAL         FLAG_JOHTO_SLICE(0x1A8)
#define FLAG_ITEM_ROCKETHIDEOUT3_PROTEIN          FLAG_JOHTO_SLICE(0x1A9)
#define FLAG_ITEM_ROUTE42_MODEST_MINT             FLAG_JOHTO_SLICE(0x1AA)
#define FLAG_ITEM_ROUTE42_SUPER_POTION            FLAG_JOHTO_SLICE(0x1AB)
#define FLAG_ITEM_ROUTE42_ULTRA_BALL              FLAG_JOHTO_SLICE(0x1AC)
#define FLAG_ITEM_ROUTE43_MAX_ETHER               FLAG_JOHTO_SLICE(0x1AD)
#define FLAG_ITEM_ROUTE44_ELIXIR                  FLAG_JOHTO_SLICE(0x1AE)
#define FLAG_ITEM_ROUTE44_MAX_REPEL               FLAG_JOHTO_SLICE(0x1AF)
#define FLAG_ITEM_ROUTE44_ULTRA_BALL              FLAG_JOHTO_SLICE(0x1B0)

// === Blackthorn area (region merge) — Blackthorn City, Routes 45/46, Ice Path, Dragon's Den, Dark Cave ===
// Clean Johto-bank range above Mahogany's highest (0x1B0). Story/hide flags first, hidden-item flag last.
#define FLAG_BLACKTHORN_NPC_TRADE_COMPLETED       FLAG_JOHTO_SLICE(0x1B1)
#define FLAG_DEFEATED_BLACKTHORN_GYM              FLAG_JOHTO_SLICE(0x1B2)
#define FLAG_HIDE_DEN_CLAIR                       FLAG_JOHTO_SLICE(0x1B3)
#define FLAG_VISITED_BLACKTHORN_CITY              FLAG_JOHTO_SLICE(0x1B5)
// Blackthorn-area hidden-item (item-ball received) flag — Johto bank.
#define FLAG_ITEM_ICEPATH4_TM_BLIZZARD            FLAG_JOHTO_SLICE(0x1B6)


// Blackthorn-area hidden-item flags (Johto bank, 0x1B7+)
#define FLAG_ITEM_DARKCAVE1_ELIXIR                 FLAG_JOHTO_SLICE(0x1b7)
#define FLAG_ITEM_DARKCAVE1_MAX_REVIVE             FLAG_JOHTO_SLICE(0x1b8)
#define FLAG_ITEM_DARKCAVE1_POTION                 FLAG_JOHTO_SLICE(0x1b9)
#define FLAG_ITEM_DARKCAVE1_REVIVE                 FLAG_JOHTO_SLICE(0x1ba)
#define FLAG_ITEM_DARKCAVE2_BLACK_FLUTE            FLAG_JOHTO_SLICE(0x1bb)
#define FLAG_ITEM_DARKCAVE2_STAR_PIECE             FLAG_JOHTO_SLICE(0x1bc)
#define FLAG_ITEM_DRAGONSDEN2_DRAGON_FANG          FLAG_JOHTO_SLICE(0x1bd)
#define FLAG_ITEM_DRAGONSDEN2_MAX_POTION           FLAG_JOHTO_SLICE(0x1be)
#define FLAG_ITEM_DRAGONSDEN2_PP_MAX               FLAG_JOHTO_SLICE(0x1bf)
#define FLAG_ITEM_ICEPATH1_HM_WATERFALL            FLAG_JOHTO_SLICE(0x1c0)
#define FLAG_ITEM_ICEPATH1_PP_UP                   FLAG_JOHTO_SLICE(0x1c1)
#define FLAG_ITEM_ICEPATH1_PROTEIN                 FLAG_JOHTO_SLICE(0x1c2)
#define FLAG_ITEM_ICEPATH2_IRON                    FLAG_JOHTO_SLICE(0x1c3)
#define FLAG_ITEM_ICEPATH2_REVIVE                  FLAG_JOHTO_SLICE(0x1c4)
#define FLAG_ITEM_ICEPATH3_CARBOS                  FLAG_JOHTO_SLICE(0x1c5)
#define FLAG_ITEM_ICEPATH3_FULL_HEAL               FLAG_JOHTO_SLICE(0x1c6)
#define FLAG_ITEM_ICEPATH3_MAX_POTION              FLAG_JOHTO_SLICE(0x1c7)
#define FLAG_ITEM_ICEPATH3_NEVER_MELT_ICE          FLAG_JOHTO_SLICE(0x1c8)
#define FLAG_ITEM_ROUTE45_ELIXIR                   FLAG_JOHTO_SLICE(0x1c9)
#define FLAG_ITEM_ROUTE45_FULL_HEAL                FLAG_JOHTO_SLICE(0x1ca)
#define FLAG_ITEM_ROUTE45_MAX_POTION               FLAG_JOHTO_SLICE(0x1cb)
#define FLAG_ITEM_ROUTE45_NUGGET                   FLAG_JOHTO_SLICE(0x1cc)
#define FLAG_ITEM_ROUTE46_REVIVE                   FLAG_JOHTO_SLICE(0x1cd)

// === Safari Zone area (region merge) ===
#define FLAG_VISITED_SAFARI_ZONE_GATE              FLAG_JOHTO_SLICE(0x1ce)

// === Mt Silver area (region merge) ===
#define FLAG_VISITED_MT_SILVER                     FLAG_JOHTO_SLICE(0x1cf)
#define FLAG_DEFEATED_RED                          FLAG_JOHTO_SLICE(0x1d0)
#define FLAG_HIDE_MTSILVER_RED                     FLAG_JOHTO_SLICE(0x1d1)
#define FLAG_GOT_TM_STEEL_WING                     FLAG_JOHTO_SLICE(0x1d2)
#define FLAG_ITEM_MTSILVER_MAXPOTION               FLAG_JOHTO_SLICE(0x1d3)
#define FLAG_ITEM_MTSILVER_FULLRESTORE             FLAG_JOHTO_SLICE(0x1d4)
#define FLAG_ITEM_MTSILVER_DIREHIT                 FLAG_JOHTO_SLICE(0x1d5)
#define FLAG_ITEM_MTSILVER_ULTRABALL               FLAG_JOHTO_SLICE(0x1d6)
#define FLAG_ITEM_MTSILVER_RARECANDY               FLAG_JOHTO_SLICE(0x1d7)
#define FLAG_ITEM_MTSILVER_NERVERMELTICE           FLAG_JOHTO_SLICE(0x1d8)
#define FLAG_ITEM_MTSILVER_SPELL_TAG               FLAG_JOHTO_SLICE(0x1d9)

// === Safari Zone review fix (region merge) ===
// Set while inside the Johto Safari Zone so the shared SafariZone exit script
// warps back to the Johto gate instead of the Hoenn Route121 entrance.
#define FLAG_IN_JOHTO_SAFARI_ZONE                  FLAG_JOHTO_SLICE(0x1da)

// === Final Johto batch (region merge) — Route 26/27 family, Route 30 houses, Tohjo Falls, Reception Gate ===
#define FLAG_DELIVERED_EGG                         FLAG_JOHTO_SLICE(0x1db)
#define FLAG_HIDE_MRPOKEMON                        FLAG_JOHTO_SLICE(0x1dc)
#define FLAG_VISITED_KANTO                         FLAG_JOHTO_SLICE(0x1dd)
#define FLAG_GOT_TM_SANDSTORM                      FLAG_JOHTO_SLICE(0x1df)
#define FLAG_GOT_BERRY_ROUTE_30_HOUSE              FLAG_JOHTO_SLICE(0x1e0)
#define FLAG_HIDE_TOHJO_GIOVANNI                   FLAG_JOHTO_SLICE(0x1e1)
#define FLAG_HIDE_ROUTE22_JANINE                   FLAG_JOHTO_SLICE(0x1e2)
#define FLAG_INDIGOJUNCTION_HIDE_KANTO_GUARD       FLAG_JOHTO_SLICE(0x1e4)
#define FLAG_INDIGOJUNCTION_HIDE_SILVER_GUARD      FLAG_JOHTO_SLICE(0x1e5)
#define FLAG_HIDE_VICTORY_ROAD_SILVER              FLAG_JOHTO_SLICE(0x1e6)
#define FLAG_HIDE_INDIGO_PLATEAU_SILVER            FLAG_JOHTO_SLICE(0x1e7)
#define FLAG_HIDE_INDIGO_PLATEAU_MARY_OAK          FLAG_JOHTO_SLICE(0x1e8)
#define FLAG_ITEM_ROUTE27_RARECANDY                FLAG_JOHTO_SLICE(0x1e9)
#define FLAG_ITEM_ROUTE27_MOONSTONE                FLAG_JOHTO_SLICE(0x1ea)
#define FLAG_ITEM_ROUTE27_SOLARBEAM                FLAG_JOHTO_SLICE(0x1eb)
#define FLAG_ITEM_ROUTE27_REVIVE                   FLAG_JOHTO_SLICE(0x1ec)
#define FLAG_ITEM_TOHJOFALLS_HEART_SCALE           FLAG_JOHTO_SLICE(0x1ed)

// === Johto Pokemon League (region merge) — Victory Road, Indigo Plateau, E4 + Lance ===
// Clean Johto-bank range above the Final batch's highest (0x1ed).
#define FLAG_ITEM_JOHTO_VROAD_1                    FLAG_JOHTO_SLICE(0x1f8)
#define FLAG_ITEM_JOHTO_VROAD_2                    FLAG_JOHTO_SLICE(0x1f9)
#define FLAG_ITEM_JOHTO_VROAD_3                    FLAG_JOHTO_SLICE(0x1fa)
#define FLAG_ITEM_JOHTO_VROAD_4                    FLAG_JOHTO_SLICE(0x1fb)
#define FLAG_ITEM_JOHTO_VROAD_5                    FLAG_JOHTO_SLICE(0x1fc)
#define FLAG_HIDE_LEAGUE_BLACKBELT                  FLAG_JOHTO_SLICE(0x1ef)
#define FLAG_VISITED_INDIGO_PLATEAU                 FLAG_JOHTO_SLICE(0x1f0)
#define FLAG_DAILY_BEAT_SILVER                      FLAG_JOHTO_SLICE(0x1f1)
#define FLAG_UNLOCK_BIRDS                           FLAG_JOHTO_SLICE(0x1f2)
#define FLAG_HIDE_LATIAS                            FLAG_JOHTO_SLICE(0x1f3)
#define FLAG_HIDE_LATIOS                            FLAG_JOHTO_SLICE(0x1f4)
#define FLAG_HIDE_ROUTE25_SUICUNE                   FLAG_JOHTO_SLICE(0x1f5)
// The two below are HnS encounters this merge does not have: KANTO's SNORLAX are the ROUTE 12 and
// ROUTE 16 pair (FLAG_HIDE_ROUTE_12_SNORLAX / _16_), and there is no MT. MOON JIRACHI at all.
// No object or script reads either, so the Hall of Fame's clear of the JIRACHI one is a no-op
// kept only to mirror HnS's list. Do not gate anything on them.
#define FLAG_HIDE_VERMILION_SNORLAX                 FLAG_JOHTO_SLICE(0x1f6)
#define FLAG_SUMMONED_MTMOON_JIRACHI                FLAG_JOHTO_SLICE(0x1f7)

// Route 25 Suicune encounter at Bill's cottage.
#define FLAG_FOUGHT_SUICUNE                         FLAG_JOHTO_SLICE(0x251)

// Johto gym TM handouts: set on a successful giveitem so a full TM pocket can
// be retried on the leader's already-defeated branch (Kanto gym pattern).
#define FLAG_GOT_TM_DOUBLE_TEAM                     FLAG_JOHTO_SLICE(0x252)
#define FLAG_GOT_TM_BULLET_SEED                     FLAG_JOHTO_SLICE(0x253)
#define FLAG_GOT_TM_ATTRACT                         FLAG_JOHTO_SLICE(0x254)
#define FLAG_GOT_TM_SHADOW_BALL                     FLAG_JOHTO_SLICE(0x255)
#define FLAG_GOT_TM_FOCUS_PUNCH                     FLAG_JOHTO_SLICE(0x256)
#define FLAG_GOT_TM_IRON_TAIL                       FLAG_JOHTO_SLICE(0x257)
#define FLAG_GOT_TM_HAIL                            FLAG_JOHTO_SLICE(0x258)
#define FLAG_GOT_TM_DRAGON_CLAW                     FLAG_JOHTO_SLICE(0x259)

// SS AQUA reunion scene must advance past state 4 even on a full bag (its
// OnFrame would loop); Grandpa re-offers the METAL COAT until this is set.
#define FLAG_GOT_METAL_COAT_SSAQUA                  FLAG_JOHTO_SLICE(0x25a)

// Kurt has two object events in Slowpoke Well: the one lying on his back at the
// entrance (FLAG_HIDE_SLOWPOKE_WELL_KURT) and the one that walks up to the
// player after Proton is beaten. The latter used to borrow FLAG_HIDE_KURT_1,
// which is Kurt's *house* object, so clearing it for the house also spawned a
// mute duplicate Kurt in the well. Give the well's standing Kurt his own flag;
// it is set in Azalea's flag heap so he stays hidden until the cutscene.
#define FLAG_HIDE_SLOWPOKE_WELL_KURT_STANDING       FLAG_JOHTO_SLICE(0x25b)

// Olivine Lighthouse TM ball. Olivine-area item ids 0x144-0x154 are packed;
// 0x25c is the next free Johto slice (no save-format bump).
#define FLAG_ITEM_LIGHTHOUSE_TM_BULK_UP             FLAG_JOHTO_SLICE(0x25c)

// One-time Cianwood Poké Center Tentacool gift (no-Surf safety net).
#define FLAG_GOT_TENTACOOL                             FLAG_JOHTO_SLICE(0x25d)

// Goldenrod Game Corner: the Voltorb Flip table has explained its clues once.
#define FLAG_VOLTORB_FLIP_EXPLAINED                 FLAG_JOHTO_SLICE(0x268)

// Bill's receipt is separate from Celadon's Kanto Eevee flag. Formerly unused.
#define FLAG_GOT_BILLS_EEVEE                        FLAG_JOHTO_SLICE(0x25e)

// Mom's savings account. OFFERED is set once she has explained it, whatever the answer.
#define FLAG_MOM_SAVINGS_OFFERED                    FLAG_JOHTO_SLICE(0x269)
#define FLAG_MOM_SAVINGS_ON                         FLAG_JOHTO_SLICE(0x26a)

// The Radio Tower Director's rescue talk. ITEM_CARD_KEY is also Silph Co.'s Kanto CARD KEY,
// so holding it cannot tell his first talk from a repeat.
#define FLAG_GOT_RADIO_TOWER_CARD_KEY               FLAG_JOHTO_SLICE(0x25f)

// A fallen boulder stays off B1F and becomes a fixed stop on the B2F ice.
#define FLAG_ICE_PATH_BOULDER_1_DROPPED             FLAG_JOHTO_SLICE(0x260)
#define FLAG_ICE_PATH_BOULDER_2_DROPPED             FLAG_JOHTO_SLICE(0x261)
#define FLAG_ICE_PATH_BOULDER_3_DROPPED             FLAG_JOHTO_SLICE(0x262)
#define FLAG_ICE_PATH_BOULDER_4_DROPPED             FLAG_JOHTO_SLICE(0x263)

// Johto route-trainer contacts (Route 30 Joey, Route 31 Wade, Route 32 Liz). The "registered"
// flags list them in the contact menu. Liz's prize waits behind its own flag while the Bag is full.
#define FLAG_CONTACT_JOEY                           FLAG_JOHTO_SLICE(0x264)
#define FLAG_CONTACT_WADE                           FLAG_JOHTO_SLICE(0x265)
#define FLAG_CONTACT_LIZ                            FLAG_JOHTO_SLICE(0x266)
#define FLAG_CONTACT_LIZ_PRIZE_WAITING              FLAG_JOHTO_SLICE(0x267)

#endif // GUARD_CONSTANTS_JOHTO_FLAGS_H
