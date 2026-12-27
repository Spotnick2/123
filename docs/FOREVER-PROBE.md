# 123 — what is measured on WoW: Forever

The probe is a ForeverProbe module (#35; `References/Docs/PROBES.md`). Run it on a Warlock:
`pwsh Tools/deploy.ps1 -Probe` (through `..\ForeverProbe`'s `deploy.ps1 -Module`), `/reload`,
`/console scriptErrors 1`, then `/fp 123 <command>` (the commands below; `/fp 123` lists them).
Lines go to the ForeverProbe console (`/fp`), never to chat, and to
`WTF\Account\<id>\SavedVariables\OneTwoThreeProbe.lua` (`log`) on `/reload` or logout. Sessions
from before the migration stay under `runs`. Chat payloads are logged by shape only.

Status: **OPEN** (not measured), **MEASURED** (build + date), **PARTIAL**.

API reference: `forever-api-1.60.1.70450.md` (2026-10-17). Against 70374: +16 / -3 functions,
+6 / -2 events, none that 123 uses except `PLAYER_LEVEL_UP`, which gains `spiritDelta` (123 reads
no argument). 70374 was identical to 70338 and 70291 (6604 functions, 1810 events); the `_G` walks differ only by Blizzard UI and addons loaded at dump
time. Every global 123 uses is unchanged.

| # | Question | Probe | Issue | Status |
|---|---|---|---|---|
| 1 | Warlock spell IDs: learned ranks vs. existing IDs for demons, Fel Domination, Demonic Sacrifice, Soul Link, armors, Create Healthstone / Soulstone, Ritual of Summoning, Portal of Summoning (spell ID unknown; 402265 is only the Grimoire's "Learning" teach spell) | `book` | #1 | PARTIAL (run 2: low level) |
| 2 | Active pet: GUID NPC id, family, pet bar | `pet` | #1 | PARTIAL (run 2: Voidwalker) |
| 3 | Stones and shards: item IDs created, counts, cooldowns, item spells, cache misses | `stones` | #1 | PARTIAL (run 2) |
| 4 | Ritual of Summoning: channel start / stop / success, `INCOMING_SUMMON_CHANGED` and `IncomingSummonStatus` through accept, decline, timeout, arrival; `UNIT_SPELLCAST_SENT`'s target name (#10 reads it) | `watch on`, `summon` (guided) | #1, #10 | OPEN (needs a Warlock with Ritual) |
| 5 | Secure `unitN`: Ritual as a spell action, Soulstone as an item action, both click edges, in combat, after a roster reshuffle | `secure <unit>`, `soulstone` (guided, #5), `summon` | #2, #5, #10 | OPEN (needs Ritual or a soulstone) |
| 6 | Trade: `InitiateTrade` from a click, `TRADE_SHOW` recipient, placing a stone from the event vs. from a click; the prompt's two clicks end to end (#8) | `trade <unit>`, `tradeitem <id>`, `healthstone` (guided) | #2, #8 | PARTIAL (run 2) |
| 7 | Chat: PARTY / RAID / INSTANCE_CHAT sent typed vs. from a timer or an event (#11 sends at the ritual's start), seen by another player; incoming sender name / GUID, group and non-group whispers (#8 reads a whisper's GUID) | `say <chan>`, `watch on`, `summon`, `healthstone` | #2, #8, #11 | PARTIAL (run 1) |
| 8 | Range and position for group members (near, far, offline, instanced): `UnitPosition`, `UnitDistanceSquared`, `CheckInteractDistance`, `UnitIsVisible`, `UnitInRange`, map, spell range | `range` | #2 | PARTIAL (runs 1–2: far and near, open world) |
| 9 | Turning 123 off for one character (#39): which character form `C_AddOns.DisableAddOn` takes | `/fp steps 123 disable` | #39 | **MEASURED** (70374, 2026-10-15): the player's **GUID** (as Blizzard's AddOns list passes it) sets this character to 0 and all to 1; `EnableAddOn` restores 2/2. A name (`UnitName`, "Kaleid") is accepted and does nothing. Not used: 123 skips itself at load instead (every file stops on another class). |
| 11 | Banish and Subjugate Demon (#29): real durations (Wowhead's Forever database: Banish 20 / 30 s, Subjugate up to 5 min); `UNIT_SPELLCAST_SUCCEEDED`'s spell ID in combat; `UNIT_PET` / `UNIT_DIED` / `PET_DISMISS_START` when a subjugated demon breaks free, is dismissed or dies; the `/stopmacro [nopet][pet:...]` + `/petdismiss` right click | `control` (guided), `watch on` | #29 | OPEN (game offline until 2026-11-04) |
| 12 | Demonic Sacrifice (#20): the buff per demon (Wowhead's Forever database: Imp 18789 "Burning Shadow", Voidwalker 18790, Succubus 18791 "Touch of Fire", Felhunter 18792; the Incubus' unknown, assumed 18791), its duration, Demonic Pact 425464 known through `IsPlayerSpell` / `C_SpellBook`, which summon ends the buff with and without the talent | `sacrifice` (guided), `auras` | #20 | OPEN (needs a Demonology respec) |
| 13 | Grimoires (#59): which `MerchantFrame` this client loads (Mainline or Vanilla) and its slot button IDs; `C_SpellBook.IsSpellKnown` / `IsSpellInSpellBook` with the Pet bank for each grimoire rank, the summoned demon's lower ranks once a higher one is learned; `C_Item.GetItemSpell` against the table (DB2 70532: 59 grimoires, effect 36 LEARN_SPELL); "Already known" or red in `C_TooltipInfo.GetMerchantItem`; what fires and redraws the vendor when the demon changes; whether a demon learns ranks without a grimoire | `grimoires` (guided), `petbook` | #59 | **MEASURED** (71139, 2026-11-25): run 3 below |
| 10 | Localization (#22): `GetLocale`, the languages the client ships (`GetAvailableLocales`), and `C_CreatureInfo.GetCreatureFamilyInfo` for families 15, 16, 17, 19, 23, 302 (the wheel's demon names; the code falls back to the summon's name). On a non-English client if possible: the glass font with accents, and whether demon voices play in that language | `locale` | #22 | OPEN (game offline until 2026-11-04) |

## Run 1 — build 70334, 2026-10-09, open world, party of 2

Player in Dun Morogh, party1 in Stormwind (about 2500 yd away), both on Eastern Kingdoms, no instance.
The Warlock account's results were lost to a probe bug (fixed: results after a `/reload` went to a
table nothing saved), so rows 1–6 need a re-run (row 4 once the Warlock has Ritual).

**Range (row 8), all readable (not secret) unless noted:**
- `UnitPosition("player")` / `("party1")`: plain x, y, 0, instance 0.
- `UnitDistanceSquared("party1")`: `6380325, true`.
- `CheckInteractDistance(party1, 4)`: `false`.
- `UnitIsVisible`: `false`.
- `C_Map.GetBestMapForUnit`: player 1426 (Dun Morogh), party1 1453 (Stormwind).
- `UnitInRange`: **secret, both returns**, as GlassRaidFrames measured.
- `C_Spell.IsSpellInRange(5697, party1)`: `nil`, because that character doesn't know the spell.
- `C_IncomingSummon.IncomingSummonStatus("party1")`: `0` (None), readable.

Still open: near (same spot), offline, inside an instance.

**Chat (row 7):** `C_ChatInfo.SendChatMessage(..., "PARTY")` raised no error either typed or from a
1 s timer. Still open: whether the other player received both.
**Incoming payloads** (GlassChat's ChatProbe, item 5, in `PORTING-TBC-TO-FOREVER.md`): text, sender,
lineID and GUID are **plain** in the open world, in and out of combat, and
`C_ChatInfo.InChatMessagingLockdown()` is false. Measured on SAY and LOOT; PARTY / RAID /
INSTANCE_CHAT and inside a dungeon are still open (`/fp 123 watch on`, shapes).

## Run 2 — build 70334, 2026-10-09, low-level Warlock, open world, party of 2

**Spells (row 1).** Forever keeps Vanilla's IDs. `C_SpellBook.IsSpellKnown` and `IsPlayerSpell` agreed on every ID.
- **Known at this level:** Summon Imp 688, Summon Voidwalker 697, Demon Skin 687 and 696 (each rank is its own spellbook entry), Create Healthstone (Minor) 6201, Create Soulstone (Minor) 693, Unending Breath 5697.
- **Exist but not learned yet:**
  - Summon Succubus 712, Summon Felhunter 691, Inferno 1122, Ritual of Doom 18540
  - Fel Domination 18708, Demonic Sacrifice 18788, Soul Link 19028
  - Ritual of Summoning 698
  - Demon Armor 706 / 1086 / 11733 / 11734 / 11735
  - Create Healthstone 6202 / 5699 / 11729 / 11730
  - Create Soulstone 20752 / 20755 / 20756 / 20757
- **Fel Armor 28176 does not exist.** The armor line is Demon Skin, then Demon Armor. Fel Armor **403619** is in Forever's database (Wowhead), probably a Season of Discovery leftover, as the Grimoire's 402265 may be; it may never ship. `book` now lists it; the bar uses it only once it is measured known and castable.
- **The spellbook has a "Summon Demon" entry with a nil spell ID** (Demonology), next to the individual summons. It is probably a flyout; to be checked before the wheel relies on it.
- **Stones are unique per item** in Forever's client data (`forever-consumables-1.60.1.70009.tsv`: every healthstone and soulstone "Unique"). Still to confirm in game: creating a higher rank while carrying a lower one (#31, the stone buttons' right click; not shipped until measured). Heal values from the same data: the base stone ties the best Improved Healthstone variant (Major 1440 / 1440 / 1320).
- **Demonic Sacrifice is 18788 on Forever** (owner, 2026-10-10): with the talent taken, the wheel's right-click on the centre (spell 18788) sacrificed the demon. Its buff IDs per demon: `/123probe auras` after a sacrifice (#20).
- **Incubus (Forever):** Summon Incubus 713, level 20 from the quest "The Binding", summons NPC 185317 (Wowhead's Forever database). `book` lists 713; the NPC id is confirmed with `pet` once it is learned.
- **402265 is "Learning"**, the Grimoire's teach spell (item 216748 uses it). The Portal of Summoning spell ID itself is still unknown.

**Pet (row 2), Voidwalker "Hathnos":**
- GUID `Pet-0-...-1860-...` gives NPC 1860; `UnitCreatureFamily` returns `Voidwalker, 16`.
- `HasPetUI` returns `true, false` (not a hunter pet); `PetHasActionBar` returns true.
- Pet bar slot 5 is **Sacrifice (7812)**, the Voidwalker's own Sacrifice. Slot 4 is Torment 3716, slot 6 Consume Shadows 17767.
- So the wheel's Sacrifice pill is the Voidwalker pet action, while Demonic Sacrifice 18788 is a separate talent spell.

**Stones (row 3):**
- Minor Healthstone 5512: count 1. Soul Shard 6265: count 0.
- Item use-spells: healthstones 6262 / 6263 / 5720 / 5723 / 11732 (improved variants 23468–23477); soulstones 20707 / 20762 / 20763 / 20764 / 20765.
- `C_Container.GetItemCooldown` is readable out of combat: `0, 0, 1`, and `0, 0, 0` for the shard, which has no use.
- Still open: whether all healthstone ranks share one cooldown (needs one in use), in-combat readability, and shard consumption.

**Trade (row 6):**
- `InitiateTrade("party1")` from a click opens the trade.
- The `TRADE_SHOW` recipient is readable through the `NPC` unit: `Warthallas, Juliastus`, GUID `Player-4613-...`.
- **Placing from a click works:** `C_Container.PickupContainerItem` puts the stone on the cursor, `ClickTradeButton(1)` drops it in, and `TRADE_PLAYER_ITEM_CHANGED 1` fires.
- **Placing from `TRADE_SHOW` without a click: inconclusive.** The pickup left nothing on the cursor and the slot stayed empty, but the stone may still have been locked by the earlier trade. Re-test with a fresh trade.
- The run had no `TRADE_ACCEPT_UPDATE` before `TRADE_CLOSED`, so the trade was not accepted.

**Range (row 8), near:**
- party1 about 4.6 yd away (`UnitDistanceSquared` 21).
- `CheckInteractDistance` 4: true. `UnitIsVisible`: true. `C_Spell.IsSpellInRange(5697)`: true.
- Same map (1453). `UnitInRange` is still secret.

## Run 3 — build 71139, 2026-11-25, level 10 Warlock at a demon trainer (#59)

`/fp 123 grimoires` at Dannie Fizzwizzle (Kharanos), with the Voidwalker out, then the Imp.

- **The vendor window is the Mainline `MerchantFrame`** (it has `FilterDropdown`): 10 items a page,
  slots `MerchantItem1..10`, buttons `MerchantItem<i>ItemButton`. Blizzard's redraw sets each button's
  ID to its merchant index (0 at `MERCHANT_SHOW`, before the first `MerchantFrame_UpdateMerchantInfo`).
  The redraw runs twice on opening and on each page or purchase; `MERCHANT_UPDATE` didn't fire.
- **This trainer sells only grimoires: 38 items, 4 pages, all 38 in the table** (DB2 70532) and matching it:
  Imp (Firebolt 2-7, Blood Pact 1-5, Fire Shield 1-5, Phase Shift) and Voidwalker (Torment 2-6,
  Sacrifice 1-6, Consume Shadows 1-6, Suffering 1-4), plain gold, no extended cost.
  `GetMerchantFilter()` is 2 and filters nothing here.
- **`C_Item.GetItemSpell` gives the grimoire's own use spell** (16302 → 20270 "Firebolt"), not the pet
  spell it teaches: the item → pet spell table is needed.
- **`C_SpellBook.IsSpellKnown(petSpell, Enum.SpellBookSpellBank.Pet)` (bank 1) answers only for the summoned
  demon**: the Imp's Firebolt 2 and Blood Pact 1 read true with the Imp out, false with the Voidwalker
  out. `IsSpellInSpellBook` always agrees.
- **Only the highest rank reads known.** With Firebolt 2 learned, Firebolt 1 (3110) reads false, and the
  pet spellbook lists only `Firebolt (Rank 2)`. A grimoire is known when its rank is at or below the
  highest rank known.
- **The client gives no sign in the list**: every grimoire's icon is tinted red, known or not, usable
  or not (screenshots). Only the tooltip says `Already known` (red), and only for the summoned demon.
- **A demon change:** three `UNIT_PET player`, then one `SPELLS_CHANGED`. `PET_BAR_UPDATE` didn't fire.
  Summoning from 123's wheel closed the vendor (`MERCHANT_CLOSED`, the wheel hides the UI); reopened, the
  list looked the same.
- **Learning by levelling:** the owner has never seen a demon learn a rank without a grimoire.
- Not measured: buying and using a grimoire (the step was skipped), so what fires when a rank is learned.
  The Succubus', Incubus' and Felhunter's grimoires weren't sold here.

Already measured elsewhere (do not re-probe): see `docs/DESIGN.md` and
`C:\Projects\WoW\References\Docs\PORTING-TBC-TO-FOREVER.md`.
