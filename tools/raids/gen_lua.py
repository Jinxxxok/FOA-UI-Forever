#!/usr/bin/env python3
"""raid_bosses.json → FOA_UI/RaidBossData.lua (ns.RaidBossData, 공대장 도구 · 공략 저널 · 보스 툴팁용)
사용: python3 -I gen_lua.py raid_bosses.json ../../FOA_UI/RaidBossData.lua
"""
import json, sys

ALIAS = {  # 같은 전투에 나오는 다른 NPC (툴팁 · 보스 알아보기)
    "battalion": [263564], "council": [250082, 250083, 250084], "ravus": [259906],
}

def lua(v, ind=0):
    if v is None: return "nil"
    if isinstance(v, bool): return "true" if v else "false"
    if isinstance(v, (int, float)): return repr(v)
    if isinstance(v, str): return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, list): return "{ " + ", ".join(lua(x) for x in v) + " }"
    if isinstance(v, dict): return "{ " + ", ".join("%s = %s" % (k, lua(x)) for k, x in v.items()) + " }"
    raise TypeError(v)

def tag(b, m):
    name, what, tgt = m["name"], m.get("what", ""), m.get("target", "")
    if any(d["what"].split(" / ")[0] in name or name in d["what"] for d in b.get("dispels", [])): return "disp"
    if any(i in name for i in b.get("interrupts", [])): return "int"
    if "탱커" in tgt: return "tank"
    if any(w in what for w in ("즉사", "죽음", "폭발", "전멸")): return "risk"
    if "쫄" in what or name in ("Adds", "Foglurker", "Force of Nature"): return "add"
    return "all"

src = json.load(open(sys.argv[1], encoding="utf-8"))
out = []
out.append("-- FOA UI · 포에버 공격대 우두머리 공략 자료 (공대장 도구 · 공략 저널 · 보스 툴팁)")
out.append("-- 만든 곳: tools/raids/build_raid_bosses.py → raid_bosses.json → gen_lua.py (손으로 고치지 말 것)")
out.append("-- 기준: %s 공개 공략 · 핫픽스 반영 (체력 · 시간 값은 실제 기록으로 보정 필요)" % src["asOf"])
out.append("local _, ns = ...")
out.append("ns.RaidBossData = {")
out.append("\tasOf = %s," % lua(src["asOf"]))
out.append("\ttier = %s," % lua(src["tierTokens"]["slots"]))
out.append("\traids = {")
for r in src["raids"]:
    out.append("\t\t{ key = %s, ko = %s, en = %s, size = %s, layout = %s, bosses = {" % (lua(r["key"]), lua(r["ko"]), lua(r["en"]), lua(r["size"]), lua(r.get("layout"))))
    for b in r["bosses"]:
        d = {"key": b["key"], "en": b["en"], "npc": b["npc"]}
        if ALIAS.get(b["key"]): d["npcs"] = ALIAS[b["key"]]
        for k in ("wing", "order", "tanks", "healers", "tierToken", "health"):
            if b.get(k) is not None: d[k if k != "tierToken" else "tier"] = b[k]
        if b.get("phases"): d["phases"] = [{"at": p.get("at"), "what": p["what"]} if p.get("at") is not None else {"what": p["what"]} for p in b["phases"]]
        if b.get("mechanics"):
            d["mech"] = []
            for m in b["mechanics"]:
                e = {"name": m["name"], "what": m["what"], "tag": tag(b, m)}
                if m.get("target"): e["target"] = m["target"]
                d["mech"].append(e)
        if b.get("calls"): d["calls"] = b["calls"]
        if b.get("dispels"): d["dispels"] = [{"what": x["what"], "type": x["type"]} for x in b["dispels"]]
        if b.get("interrupts"): d["interrupts"] = b["interrupts"]
        if b.get("tankSwap"): d["swap"] = [{k: v for k, v in s.items()} for s in b["tankSwap"]]
        out.append("\t\t\t" + lua(d) + ",")
    out.append("\t\t} },")
out.append("\t},")
out.append("}")
open(sys.argv[2], "w", encoding="utf-8").write("\n".join(out) + "\n")
print("ok", sum(len(r["bosses"]) for r in src["raids"]))
