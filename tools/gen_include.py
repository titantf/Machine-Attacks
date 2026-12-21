#!/usr/bin/env python3
"""Write scripting/include/ma_weapon_bans_list.inc from weapon-bans.json.

  python3 tools/gen_include.py          write the include
  python3 tools/gen_include.py --check  fail when the include is not what the JSON makes (CI)
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "weapon-bans.json"
OUT = ROOT / "scripting" / "include" / "ma_weapon_bans_list.inc"
SLOTS = {"primary": 0, "secondary": 1, "melee": 2}
CLASSES = {"Scout", "Soldier", "Pyro", "Demoman", "Heavy", "Engineer", "Medic", "Sniper", "Spy"}


def sp(s: str, limit: int) -> str:
    if len(s.encode()) >= limit:
        raise SystemExit(f"too long for {limit} bytes: {s!r}")
    if any(c in s for c in '"\\\n'):
        raise SystemExit(f"quote, backslash or newline in {s!r}")
    return f'"{s}"'


def build() -> str:
    weapons = json.loads(SRC.read_text(encoding="utf-8"))["weapons"]
    ids = [w["id"] for w in weapons]
    if not weapons or len(set(ids)) != len(ids):
        raise SystemExit("no weapons, or one id twice")
    for w in weapons:
        if not isinstance(w["id"], int) or w["class"] not in CLASSES or w["slot"] not in SLOTS:
            raise SystemExit(f"bad entry {w['name']!r}")
        if not w["source"].startswith("https://"):
            raise SystemExit(f"no source link for {w['name']!r}")

    def ints(f):
        return ", ".join(str(f(w)) for w in weapons)

    def strs(f, limit):
        return ", ".join(sp(f(w), limit) for w in weapons)

    return "\n".join([
        "// Generated from weapon-bans.json by tools/gen_include.py. Do not edit; run the script.",
        "#if defined _ma_weapon_bans_list_included",
        " #endinput",
        "#endif",
        "#define _ma_weapon_bans_list_included",
        "",
        f"#define MA_BAN_COUNT {len(weapons)}",
        "#define MA_BAN_NAME_LEN 64",
        "#define MA_BAN_REASON_LEN 192",
        "",
        f"int g_BanId[MA_BAN_COUNT] = {{{ints(lambda w: w['id'])}}};",
        f"int g_BanSlot[MA_BAN_COUNT] = {{{ints(lambda w: SLOTS[w['slot']])}}};",
        f"int g_BanStockId[MA_BAN_COUNT] = {{{ints(lambda w: w['stock']['id'])}}};",
        f"int g_BanStockClip[MA_BAN_COUNT] = {{{ints(lambda w: w['stock']['clip'])}}};",
        f"int g_BanStockAmmo[MA_BAN_COUNT] = {{{ints(lambda w: w['stock']['ammo'])}}};",
        f"char g_BanStockClass[MA_BAN_COUNT][64] = {{{strs(lambda w: w['stock']['classname'], 64)}}};",
        f"char g_BanName[MA_BAN_COUNT][MA_BAN_NAME_LEN] = {{{strs(lambda w: w['name'], 64)}}};",
        f"char g_BanClass[MA_BAN_COUNT][16] = {{{strs(lambda w: w['class'], 16)}}};",
        f"char g_BanReason[MA_BAN_COUNT][MA_BAN_REASON_LEN] = {{{strs(lambda w: w['reason'], 192)}}};",
        "",
    ])


def main() -> int:
    text = build()
    if "--check" in sys.argv[1:]:
        have = OUT.read_text(encoding="utf-8") if OUT.exists() else ""
        if have != text:
            print(f"{OUT.relative_to(ROOT)} is stale: run python3 tools/gen_include.py", file=sys.stderr)
            return 1
        print("include matches weapon-bans.json")
        return 0
    OUT.write_text(text, encoding="utf-8", newline="\n")
    print(f"wrote {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
