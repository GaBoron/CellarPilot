"""Compile English EID effect markers into portable, language-independent Lua tags.

Read the installed data as text. Do not execute workshop Lua or embed descriptions.
"""
import argparse
import os
import re
from collections import defaultdict
from pathlib import Path

STEAM = Path(os.environ.get("ProgramFiles(x86)", "C:/Program Files (x86)")) / "Steam/steamapps/common"
DEFAULT_EID = STEAM / "The Binding of Isaac Rebirth/mods/external item descriptions_836319872"
SOURCES = ("ab+", "rep", "rep+", "rgon")
KINDS = {"collectibles": "item", "trinkets": "trinket", "cards": "card", "pills": "pill"}
START = re.compile(
    r"^(?:local (?:rep)?|EID\.descriptions\[languageCode\]\.)(collectibles|trinkets|cards|pills)\s*=\s*{", re.I
)
ENTRY = re.compile(r'^\s*(?:\[(\d+)\]\s*=\s*)?{\s*"(\d+)"\s*,\s*"((?:\\.|[^"\\])*)"\s*,\s*"((?:\\.|[^"\\])*)"')
DELETE = re.compile(r'^\s*\[(\d+)\]\s*=\s*""')


def extract(root):
    result = {kind: {} for kind in KINDS.values()}
    for dlc in SOURCES:
        kind = None
        source = root / "descriptions" / dlc / "en_us.lua"
        for line in source.read_text(encoding="utf-8-sig").splitlines():
            start = START.match(line)
            if start:
                kind = KINDS[start[1].lower()]
            elif line.startswith("}"):
                kind = None
            elif kind:
                entry = ENTRY.match(line)
                if entry:
                    index, num, name, description = entry.groups()
                    key = int(num)
                    if index and int(index) != key + (kind == "pill"):
                        raise ValueError(f"{source}: inconsistent {kind} index {index} vs ID {key}")
                    if name and "does not exist" not in description.lower():
                        result[kind][key] = (name, description)
                elif deleted := DELETE.match(line):
                    result[kind].pop(int(deleted[1]) - (kind == "pill"), None)
                elif line.strip() and not line.lstrip().startswith(("--", "[9999]")):
                    raise ValueError(f"{source}: unrecognized {kind} row {line[:60]}")
    return result


# Separate stat arrows from damage dealt by an attack, projectile patterns and
# item costs. Icon names alone can also denote a penalty or activation condition.
STATS = {
    "tears": r"tears|fire rate", "speed": "speed", "damage": "damage",
    "health": "heart|emptyheart|health", "shotSpeed": "shotspeed|shot speed",
    "luck": "luck", "range": "range",
}
MARKERS = {
    "heal": (
        r"rottenheart|halfheart|healingred|\bheals?\b(?! enemies)|heart pickup|"
        r"spawns? [\d-]+ (?:red )?hearts?|drops? (?:a |one |more )?(?:red )?hearts?"
    ),
    "soul": r"soul ?heart|black ?heart|bone ?heart|eternal ?heart",
    "coin": r"\b(?:coins?|penn(?:y|ies)|dimes?|nickels?)\b",
    "key": r"\bkeys?\b|goldenkey",
    "bomb": r"\bbombs?\b|goldenbomb",
    "supplies": (
        r"spawns? (?:[\w -]+ )?(?:pickups?|bag|sacks?|chests?|coins?|keys?|hearts?|runes?|cards?|pills?|"
        r"trinkets?|batter(?:y|ies)|consumables?)\b|drops? (?:\w+ )?(?:pickups?|consumables?|cards?|"
        r"pills?|runes?|trinkets?|batter(?:y|ies))\b|room clear reward|chest[s]? (?:contain|spawn)|"
        r"drops? from poop|better drops"
    ),
    "recharge": (
        r"batter(?:y|ies)\b|charges? to (?:the |held )?active|recharges? (?:the )?active|"
        r"charge needed for active|charges? active items"
    ),
    "shield": (
        r"negates the first hit|invincib|invulnerab|holy mantle|negat(?:e|es|ing) damage|"
        r"prevents? (?:the next |all )?damage"
    ),
    "resist": (
        r"reduces .* damage .* to half a heart|stops all enemy projectiles|"
        r"repels enemies and projectiles|immune|immunity|negates? (?:enemy |all |any )?(?:damage|hits?)|"
        r"takes? half (?:a heart of )?damage|damage taken|blocks? (?:incoming |enemy )?(?:projectiles|"
        r"tears|damage)|reflects? (?:enemy )?projectiles|protects? isaac"
    ),
    "blastResist": r"(?:immune|immunity) to explosions",
    "flight": r"\bflight\b|flying|walk over|fly over",
    "homing": r"\bhoming\b|tears (?:that |will )?(?:chase|seek|track|home)",
    "piercing": r"\bpierc|through enemies",
    "spectral": r"spectral|through (?:rocks|obstacles)",
    "projectile": (r"\btears?\b(?! (?:multiplier|up|down)\b)|\bshots?\b|fires? [\d\w]|shoots?|"
                   r"lasers?|beams?|projectiles?|shooting|stream of flames"),
    "beam": r"blood beam|lasers?|brimstone|beams? of light",
    "multishot": r"\d+ tears at once|\d+ directions|shotgun|extra tears?|additional tears?",
    "melee": r"throwable knife|swing a sword|melee",
    "poison": r"poison|toxic|venom",
    "burst": (
        r"turns all non-boss enemies into poop|zaps|damaging aura|deals? (?:[\w .%'-]+ )?damage|"
        r"damage[s]? (?:all |nearby |every |any )?(?:enemies|enemy)|attacks? enemies|kills? (?:all |"
        r"any |an )?(?:enemies|enemy)|brimstone|destroys? enemies|stomps?"
    ),
    "summon": (
        r"spawns a (?:sprinkler|fly that shoots)|secondary character|blue ?(?:fl(?:y|ies)|spiders?)|"
        r"attack (?:fl(?:y|ies)|spiders?)|locust|wisps?|spawns? (?:[\w -]+ )?(?:familiars?|ghosts?|"
        r"friendly|bone orbitals?|demon|soldiers?)|summons?"
    ),
    "familiar": r"familiar|follows isaac|shoots? (?:\w+ )?tears#deals|baby|orbits isaac|spawn a dead bird",
    "orbital": r"\borbitals?|orbits (?:isaac|a random enemy)",
    "slow": r"\bslow(?:s|ed|ing)?\b|slower",
    "freeze": r"grab an enemy|chains down|pauses all enemies|\bfreez|petrif|frozen|paraly|stun|confus|fear",
    "charm": r"charm|friendly|fight (?:each other|for isaac)",
    "reveal": r"reveal|mapping|map\b|shows? (?:\w+ )?(?:room|location|floor|contents)|visible|preview",
    "secrets": r"secret ?room|secret [a-z ]*door|secretroom|hidden room",
    "cleanse": r"immune to curses|removes? (?:\w+ )?curse|prevents? (?:\w+ )?curse|immunity to curses",
    "reroll": r"re-?roll|}}\s*d(?:6|8|10|12|20)(?:#|$)",
    "teleport": (
        r"teleport(?!s? back to isaac)|previous room|restarts|skips? (?:the |a )?(?:current )?floor|"
        r"restarts? (?:the |a )?(?:current )?floor|back to the beginning|go(?:es)? back (?:in time|"
        r"to the previous room)|escape route"
    ),
    "copy": (
        r"triggers the effect of the .+ without using it|\b(?:cop(?:y|ies)|duplicat\w*|double[s]?|"
        r"doubled|twice)\b"
    ),
    "revive": r"\blives\b|\+[\d ]+life|respawns? (?:as|isaac)|revi(?:ve|val)|resurrect",
    "shop": r"\bshop|discount|price",
    "angel": r"angel ?(?:rooms?|deals?|chances?|items?|pool)|angelic",
    "devil": r"devil ?(?:rooms?|deals?|chances?|items?|pool)",
    "curse": r"curse of |curses|curseroom",
    "explosion": (
        r"shoots bombs instead|missile lands|lit butt bomb|tnt barrel|large bomb below|ipecac|explosion|"
        r"explosive|exploding|explode|(?:live|lit|troll) ?bomb|kamikaze"
    ),
    "selfDamage": (
        r"drains all of isaac|(?<!not )(?<!n't )hurts? isaac|(?:half a |[0-9]+ )?hearts? of damage to isaac|"
        r"too long deals damage to isaac|cost of half a heart|kills? isaac|can hurt isaac|"
        r"can damage isaac|stomps? isaac|isaac dies|self.damage|heart of damage instead|"
        r"removes? (?:half a |[\d ]+)heart|drains? (?:isaac's )?health"
    ),
    "loss": (
        r"remove items|sacrifices? .*familiars|drops all of isaac|turns all pickups|converts pickups|"
        r"changes your character|converts? (?:all|\d+ soul|\d+ heart)|destroys? (?:all (?:items|"
        r"pickups)|isaac)|removes? (?:all of |half a |[0-9] |isaac's |an? extra )|consumes? (?:all|"
        r"isaac|the |pickups)|\b(?:spend|costs?) [0-9]+ coins?|empties|loses? (?:[\d ]+|all )|"
        r"resets? (?:isaac|all)|set[s]? isaac's (?:heart|health)|broken ?heart"
    ),
    "random": r"random|chance|occasionally|%|sometimes",
    "convert": (
        r"devolves|converts?|transforms?|changes? (?:all |every |isaac|into)|replaces?|swaps?|"
        r"turns? (?:[\w -]+ )?into"
    ),
    "contact": r"contact damage|touching|collid|touches",
    "trigger": r"on-hit|taking damage|when (?:isaac|hit)|on hit|getting hit|if hit|after being hit",
    "onHit": r"triggers? any on-hit|counts? as an individual hit",
    "repel": r"knocks? back|pushes? enemies|repels? enemies",
    "visionDown": r"pixelates|hides the map|blindfold",
    "vulnerable": r"increases all damage taken|takes? (?:double|extra) damage",
    "hasteEnemies": r"speeds up isaac and all enemies|enemies move faster",
    "quest": r"completes? .*shovel|begins the ascent|piece of a knife|parts of the key",
    "status": r"status effects|burn|bleed|shrink|weaken|magnet|knockback|creep|curse[s]? enemies|mark[s]? enemies",
    "utility": (
        r"gaps|portals?|cracked keys?|red key|key pieces?|golden door|key blocks?|unlock|travel between|"
        r"rocks?|doors? |opening|obstacle|walls? |pits? |trapdoor|trap door|bridge|rooms? (?:become|"
        r"stay|have)|buttons?|unlock|floor layout"
    ),
    "active": r"active items?|active effects?|spacebar",
    "pocket": r"\b(?:pills?|cards?|runes?|soul stones?)\b",
    "pedestal": (
        r"choose between|pedestals?|item pools?|collectible items?|spawns? (?:\w+ )?items?|"
        r"grants? (?:\w+ )?items?"
    ),
    "stats": r"\bstats?\b|size (?:up|down)|isaac's size|smaller|larger",
    "chargeShot": (
        r"chargeable|charged wave|throwable knife|holding (?:down )?(?:the |a )?(?:fire|shoot)|"
        r"charges (?:up|an attack)|holding a direction"
    ),
    "distorted": (r"tears (?:orbit around|move (?:in |quickly in )a? ?(?:spiral|angular|waves)|"
                  r"at once diagonally|to hover|can be controlled in mid-air)|shoots diagonally|"
                  r"automatically shoots tears at|controllable tear|aim a crosshair|random worm|"
                  r"blindfold|instead of shooting tears|isaac (?:cannot|can no longer) shoot"),
    "autoUse": (r"using an active item (?:drops|rerolls|teleports|triggers the effect of an additional)|"
                r"uses the active item if|automatically used|random active item effect"),
    "aim": r"direction|crosshair|\baim|throws?|launch|fires? a |shoots? a |hold (?:the |a )?(?:fire|shoot)",
    "nearby": r"nearby|close (?:to|range|enemies)|around isaac|pool of (?:yellow )?creep|puddle",
    "roomDamage": r"damage (?:to|and petrifies) (?:every enemy|all enemies)|damages all enemies",
    "timed": r"{{timer}}|\d+ seconds|for the room",
    "spawnItem": r"spawns? (?:a |one |[\d-]+ )(?:random )?(?:item|pedestal)|spawns? an item|{{collectible\d+}} .*spawn [a-z]+ when hit",
    "health": r"\+1 (?:empty )?heart container",
    "magnet": r"pickups are attracted|attracts pickups",
    "storage": r"\bstores?|collects up to",
    "poop": r"\bpoops?\b|fart",
    "chest": r"chests?",
    "treasure": r"treasure ?room",
    "machine": r"machine|restock|beggar|slot machine",
    "form": r"berserk|transformation|character|turns? (?:isaac|the player) into",
    "planetarium": r"planetarium",
    "randomEffect": r"random(?:ly grants the| [\w ]+) effect|effect of a random|glitched items",
    "glitch": r"glitched items",
    "inert": r"^no effect$|displays .*tips",
    "hazard": (
        r"can't move|increases all damage taken|slippery|shoots diagonally|hides the map|"
        r"prevents isaac from moving|increases isaac.s size|random (?:active item|item|rune|pill|"
        r"dice room) effect|forces isaac|back to the previous|champion enemies|\{\{warning\}\}|"
        r"troll ?bomb|backwards|broken ?heart|enemy projectiles move faster|"
        r"speeds up isaac and all enemies|pixelates|unidentif|destroys? (?:isaac|all)|curses? isaac|"
        r"blindfold|cannot shoot|no longer fire"
    ),
}
# The resource that triggers or pays for an effect is not the reward.
RESOURCE_COSTS = {
    "coin": re.compile(r"(?:picking up|picks up nearby|costs?|spend|using|with) (?:a |1 )?coin|"
                       r"for \d+ coins|coin, .*counts are equal|every \d+ coins|coins held|his coins|"
                       r"replaces all coin|coin value|cost coins"),
    "bomb": re.compile(r"shoots bombs|with a bomb|lit (?:butt )?bomb|troll ?bomb|large bomb below|"
                       r"bomb bum|his coins, keys or bombs|live bombs|bomb, .*counts are equal"),
    "key": re.compile(r"picks up nearby keys|using a key|his coins, keys|counts are equal"),
}
RULES = {label: re.compile(pattern) for label, pattern in MARKERS.items()}


def classify(kind, description):
    text = description.lower()
    tags = {tag for tag, rule in RULES.items() if rule.search(text)}
    for stat, pattern in STATS.items():
        for sign, suffix in (("↑", ""), ("↓", "Down")):
            if re.search(fr"{sign} (?:{{{{(?:{pattern})}}}}|[+x\d.-]+ (?:{pattern})\b)", text):
                tags.add(stat + suffix)
    if "blastResist" in tags or re.search(
        r"doesn't (?:deal damage to isaac|take damage from the explosion)|(?:where|when) they explode|"
        r"explode into (?:tears|\d)|opened with explosions|hit by explosions|turns troll bombs|"
        r"isaac's bombs explode|no longer explode|exploding bombs|enemies explode into", text
    ):
        tags.discard("explosion")
    if "turns troll bombs" in text:
        tags.add("resist")
        tags.discard("hazard")
    if "cleanse" in tags:
        tags.discard("curse")
    if "prevents active item from charging" in text or "increases all damage taken" in text:
        tags.difference_update(("recharge", "resist"))
        tags.add("hazard")
    if "hides the map" in text:
        tags.discard("reveal")
    if "drops a half or full red heart" in text:
        tags.add("heal")
    if "damages and knocks back" in text:
        tags.add("burst")
    if "key" in tags and not re.search(r"{{key}}|goldenkey", text):
        tags.discard("key")
    for tag, cost in RESOURCE_COSTS.items():
        if tag in tags and cost.search(text):
            tags.remove(tag)
            tags.add(tag + "Trigger")
            if re.search(fr"\+\d+ {tag}s?", text):
                tags.add(tag)
    if "without removing" in text or "can't kill isaac" in text or "would kill isaac" in text:
        tags.discard("selfDamage")
    if "effects permanently" in text and "trinket" in text:
        tags.discard("loss")
        tags.add("smelt")
    if re.search(r"heart containers with|heart containers into|delete items|drop one of isaac", text):
        tags.add("loss")
    if "selfDamage" in tags or "healthDown" in tags or "converts 1 heart" in text:
        tags.add("loss")
    if all(clause.startswith(("↑", "↓")) for clause in text.split("#")):
        tags.discard("projectile")
    if tags & {"selfDamage", "loss", "hazard", "explosion", "teleport", "reroll", "autoUse", "glitch"} or "↓" in text:
        tags.add("risk")
    if kind == "pill" and "curse" in tags:
        tags.add("risk")
    if kind != "trinket" and "risk" not in tags and any(pattern.search(text) for pattern in SAFE_FORMS):
        tags.add("safe")
    return tags


# Require positive evidence for autonomous use. A broadly useful family tag
# alone cannot distinguish a pickup from a payment, or a curse from a cure.
SAFE_FORMS = tuple(re.compile(r"^(?:{{[a-z0-9]+}}\s*)*(?:" + pattern + ")") for pattern in (
    r"spawns? (?:a |one |[\d-]+ )(?:random )?(?:blue (?:flies|spiders?)|cards?|pills?|trinkets?|"
    r"coins?|pickups?|familiars?|locusts?|(?:red |bone |soul )?hearts?|golden chests?|"
    r"book of virtues wisps)\b",
    r"spawns? (?:a fly that shoots|a sprinkler|a large puddle on the ground which damages enemies|"
    r"a pool of slowing creep)",
    r"spawns? \d+ beams of light near enemies|summons? \d+ .*locusts?|permanently grants a random familiar",
    r"slows? (?:enemies|down enemies)|(?:petrifies|fears|charms|devolves) all enemies",
    r"isaac farts and poisons nearby enemies|deals \d+ damage to (?:all enemies|enemies nearby)",
    r"spills a pool of creep|creates a large pool of yellow creep|chains down the nearest enemy",
    r"deals \d+ damage and petrifies all enemies|turns all non-boss enemies into poop",
    r"homing tears for the room|invincibility for|makes isaac invincible|a one-use holy mantle",
    r"heals [\d.]+ hearts?|fully heals all heart containers|full health$|\+\d+ (?:eternal heart|"
    r"soul hearts?$|fly orbital)",
    r"full mapping effect|highlights tinted and crawlspace rocks|opens all secret room entrances",
    r"reduces all damage taken|stops all enemy projectiles|knocks back nearby enemies|grants an aura that repels",
    r"two of mom's hands|enemies in the room are .*slowed|[\d]+ dead bird familiars",
    r"receive for (?:the room|[\d.]+ seconds):#(?:↑|{{invincibility}})|decreases isaac's size",
    r"↑ {{(?:tears|speed|luck|emptyheart|range|shotspeed)}} \+[\d.]+ [a-z ]+$",
))

def render(data):
    lines = [
        "-- Generated by test/catalog.py from local EID descriptions. Labels are hints.",
        "-- Keep the records immutable: all consumers share the same tag tables.",
        "local Catalog = {}",
        "local byKind = {}",
        "local unknown = {}",
        "",
        "local function group(kind, labels)",
        "    local records = {}",
        "    byKind[kind] = records",
        "    for tag, ids in pairs(labels) do",
        "        for _, id in ipairs(ids) do",
        "            if not records[id] then records[id] = {known = true} end",
        "            records[id][tag] = true",
        "        end",
        "    end",
        "end",
        "",
        "function Catalog.read(kind, id)",
        "    local records = byKind[kind]",
        "    return records and records[id] or unknown",
        "end",
    ]
    for kind, entries in data.items():
        groups = defaultdict(list)
        for key, (name, desc) in sorted(entries.items()):
            labels = classify(kind, desc)
            if not labels - {"random", "safe", "risk", "trigger", "timed", "aim", "nearby", "hazard"}:
                raise ValueError(f"no effects detected on {kind} {key} ({name})")
            for tag in labels:
                groups[tag].append(key)
        lines.extend(["", f'group("{kind}", {{'])
        for label, ids in sorted(groups.items()):
            tokens = [str(i) for i in ids]
            if len(tokens) <= 18:
                lines.append(f'    {label} = {{{", ".join(tokens)}}},')
            else:
                lines.append(f"    {label} = {{")
                for start in range(0, len(tokens), 18):
                    lines.append("        " + ", ".join(tokens[start:start+18]) + ",")
                lines.append("    },")
        lines.append("})")
    return "\n".join(lines + ["", "return Catalog", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--eid", type=Path, default=DEFAULT_EID)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    data = extract(args.eid)
    for kind, expected in (("item", 721), ("trinket", 188), ("card", 97), ("pill", 50)):
        if len(data[kind]) != expected:
            raise ValueError(f"unexpected {kind} count: {len(data[kind])}")
    output = Path(__file__).resolve().parents[1] / "cellar_pilot" / "catalog.lua"
    lua = render(data)
    if args.write:
        output.write_text(lua, encoding="utf-8", newline="\n")
    elif output.read_text(encoding="utf-8") != lua:
        raise ValueError("installed EID and checked-in catalog differ")
    print({kind: len(entries) for kind, entries in data.items()})


if __name__ == "__main__":
    main()
