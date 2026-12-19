#!/usr/bin/env python3
"""포에버 공격대 우두머리 공략 자료 → raid_bosses.json (공대장 기능 준비용, 게임에 싣지 않음)
 손으로 정리한 표: 2026-12-20 기준 공개 공략(Warcraft Tavern · conquestcapped · Mobalytics · Kami Labs) + 핫픽스 12-10/15/16/17
 warn.trigger 종류 (포에버는 전투 중 보스 기술 이름 · 번호를 비공개로 보냄 → 기술 이름 대신 이것들로 알아본다)
   hp        : 보스 체력 % (UnitHealth 비율 · 비공개면 막대 값만 넘김)
   emote     : 보스 감정 표현 문구 (CHAT_MSG_MONSTER_EMOTE / RAID_BOSS_EMOTE)
   castTarget: 보스 시전 중 대상 (bossNtarget)
   debuff    : 공대원 디버프 (이름 · 중첩, 비공개일 수 있음)
   add       : 쫄 등장 (이름표 · NPC 번호)
   timer     : 풀 기준 · 반복 주기 (공략 값, 실제 기록으로 보정 필요)
사용: python3 build_raid_bosses.py > raid_bosses.json
"""
import json, sys

def B(key, en, npc, enc=None, wing=None, order=None, tanks=None, healers=None, hp=None, phases=(), mech=(), calls=(),
      swaps=(), dispels=(), interrupts=(), groups=(), warn=(), hotfix=(), tier=None, src=()):
    d = {"key": key, "en": en, "npc": npc}
    if enc: d["encounterID"] = enc
    if wing: d["wing"] = wing
    if order is not None: d["order"] = order
    if tanks: d["tanks"] = tanks
    if healers: d["healers"] = healers
    if hp: d["health"] = hp
    for k, v in (("phases", phases), ("mechanics", mech), ("calls", calls), ("tankSwap", swaps), ("dispels", dispels),
                 ("interrupts", interrupts), ("groups", groups), ("warn", warn), ("hotfix", hotfix), ("sources", src)):
        if v: d[k] = list(v)
    if tier: d["tierToken"] = tier
    return d

def M(name, what, target=None, every=None, dur=None, note=None):
    d = {"name": name, "what": what}
    if target: d["target"] = target
    if every: d["every"] = every
    if dur: d["duration"] = dur
    if note: d["note"] = note
    return d

def W(trigger, **kw):
    d = {"trigger": trigger}; d.update(kw); return d

WT = "https://www.warcrafttavern.com/forever/guides/"
KL5 = "https://kami-labs.fr/en/wow-forever/profondeurs-des-saisons-wow-forever-guide-5-boss/"
KL3 = "https://kami-labs.fr/en/wow-forever/derniers-boss-des-profondeurs-des-saisons-wow-forever/"
HF16 = "https://www.theclick.gg/wow-forever-december-16-hotfix/"

onyxia = B("onyxia", "Onyxia", 10184, 1084, tanks=2, healers=None, tier="head",
    phases=[{"at": 65, "what": "2단계 공중: 무작위 화염구 · 깊은 숨결 · 새끼용"}, {"at": 40, "what": "3단계 착지: Bellowing Roar 광역 공포 · 바닥 용암"}],
    mech=[M("Flame Breath", "앞 원뿔 화염", "탱커"), M("Tail Sweep", "뒤 꼬리 휘두르기"), M("Fireball", "2단계 무작위 대상 화염구", "무작위"),
          M("Deep Breath", "방을 가로지르는 일직선 숨결 · \"숨을 크게 들이쉽니다\" 감정 표현 뒤", "머리 앞 일직선"),
          M("Bellowing Roar", "3단계 광역 공포")],
    calls=["탱커가 고개를 공대 반대쪽으로", "근접은 옆구리만", "2단계 산개 · 숨결 방향 옆으로", "3단계 공포 대비(공포의 수호물 · 진동의 토템 · 광전사의 격노) 탱커부터", "화염 저항 · 상급 화염 보호 물약"],
    warn=[W("emote", match=["숨을 크게 들이", "deep breath"], text="깊은 숨결", sub="옆으로 피하세요 · 머리 앞 일직선", foa="0.66.60"),
          W("castTarget", spell="Fireball", text="화염구", foa="0.66.57"),
          W("hp", at=[67, 65, 42, 40], text="단계 전환")],
    hotfix=["12-16 체력 -33% · 경비병 · 새끼용 체력 -30%"], src=[HF16])

barrow = [
 B("chillhowl", "Chillhowl", 259867, wing="앞", order=1, tanks=2, healers=2,
   mech=[M("Frost stacks", "받는 피해 +2% 중첩 · 해제 불가", "탱커"), M("Snowlder Toss", "미리 정한 한 명에게 눈덩이 (체력 약 70%)", "무작위"),
         M("Pull + Blizzard", "끌어당긴 뒤 눈보라 · 얼음 바닥"), M("Stalagmite Upheaval", "종유석 솟음"), M("Rime Slam", "탱커 강타", "탱커")],
   calls=["5m 산개", "눈보라 밖으로 · 보스를 얼음 밖으로"], swaps=[{"debuff": "냉기 중첩", "at": 10}],
   warn=[W("debuff", what="탱커 중첩", at=10, text="탱커 교대"), W("castTarget", spell="Snowlder Toss", text="눈덩이")],
   hotfix=["12-10 체력 -20% · 근접 -25%", "12-16 체력 -14% · 근접 -10% · 종유석 -10% · 눈보라 -20%"], src=[KL5, HF16]),
 B("tangleclaw", "Elder Tangleclaw", 259904, wing="앞", order=2, tanks=1, healers=2,
   phases=[{"at": 30, "what": "토템 4개 한꺼번에"}, {"at": 20, "what": "다시 2개씩"}],
   mech=[M("Totems", "대지 · 불 · 바람 · 물 중 2개 무작위 (Totemic Resurgence로 다시)"), M("Chain Lightning", "체력 약 30%"),
         M("Crushing Waters", "물방울 · 시전자 침묵 · 깨야 함"), M("Raging Rumblers", "쫄")],
   calls=["토템 순서 불 → 바람 → 물 → 대지 · 불 방치 = 전멸", "원거리 5m 산개", "30% 구간 쿨"],
   warn=[W("add", what="토템 등장", text="토템: 불부터"), W("hp", at=[33, 30], text="토템 4개")],
   hotfix=["12-10 체력 -20%", "12-16 체력 -10% · 근접 -20% · 토템 체력 -20% · 연쇄 번개 -20%"], src=[KL5, HF16]),
 B("khalith", "Khalith the Dreadspinner", 259902, wing="앞", order=3, tanks=1, healers=2,
   mech=[M("Shared health", "Broodweaver Arrax(큰 거미)와 체력 공유"), M("Fixate", "작은 거미가 한 명을 쫓아 거미줄로 · Coiled Gallows 고치", "무작위"),
         M("Dreadful Pierce", "15–17초마다 탱커 강타", "탱커", every=16), M("Paralyzing Venom / Ruinous Blight", "범위 독"), M("Binding Webs", "바닥 거미줄 · 감속")],
   calls=["작은 거미는 끝까지 감속", "둘 함께 광역", "강타마다 방어 쿨 · 보호막", "자연 저항 · 독 해제"],
   dispels=[{"what": "범위 독", "type": "Poison"}],
   warn=[W("timer", every=16, text="탱커 강타"), W("castTarget", spell="fixate", text="거미가 쫓음")],
   hotfix=["12-10 체력 -10%", "12-16 체력 -10% · 아락스 근접 -30% · Dreadful Pierce -30%"], src=[KL5, HF16]),
 B("well", "Well of Sorrow", 259866, wing="앞", order=4, tanks=1, healers=2,
   phases=[{"at": 30, "what": "중첩 정리 멈추고 쿨 전부"}],
   mech=[M("Enrage", "개방 때 4분 → 12-16에 60초 늦춰짐"), M("Power Overwhelming", "세 명에게 가속 · 피해 버프, 중첩마다 주변 피해 커짐", "3명"),
         M("Corrupted Tear", "쫄 3마리 · 초록 웅덩이가 중첩 지움"), M("Merciless Flood / Hydraulic Press / Violent Swell", "광역 · 밀쳐내기")],
   calls=["근접 흩어지고 원거리 5m 간격", "2번째 사람이 눈물 도발", "웅덩이 겹치지 않게"],
   warn=[W("timer", at=[240, 300], text="광폭화"), W("debuff", what="Power Overwhelming 중첩", text="중첩 정리"), W("hp", at=[30], text="쿨 전부")],
   hotfix=["12-10 체력 -20% · Power Overwhelming -20%/중첩 · 눈물 체력 -20%", "12-16 광폭화 +60초 · 눈물 -10% · Merciless Flood · Power Overwhelming -25%"], src=[KL5, HF16]),
 B("amethrax", "Amethrax", 259907, wing="앞", order=5, tanks=2, healers=2,
   mech=[M("Geode Pulse", "2번 · 4초 치유 점검"), M("Big crystal", "주변 지속 피해 · Unstable Amethyst"),
         M("Crystal Breaker", "앞 원뿔 3번 · 넉백 · 받는 피해 증가 중첩", "탱커"), M("Jagged Wounds", "출혈 15초", "탱커")],
   calls=["맞는 탱커는 벽을 등지고 바깥 · 나머지 보스 뒤", "원뿔마다 탱커 교대", "큰 수정 생기면 즉시 멀리"],
   swaps=[{"debuff": "Crystal Breaker", "at": 1}],
   warn=[W("debuff", what="원뿔 중첩", at=1, text="탱커 교대"), W("add", what="큰 수정", text="수정에서 멀리")],
   hotfix=["12-16 체력 · 근접 -20% · 출혈 15초 · Geode Pulse -25% · Crystal Breaker -20%"], src=[KL5, HF16]),
 B("ravus", "Ravus and Darlissa", 259905, wing="뒤 (브로치 · 오른쪽)", order=6, tanks=2, healers=3, tier="hands",
   mech=[M("Ravish", "탱커 강타", "탱커", every=13), M("Primal Attraction", "한 명 매혹 · 보스로 걸어감 · 15m 안이면 Heartbreak 즉사", "무작위", every=40),
         M("Out With a Bang", "6초 폭탄 · 터진 자리에 원이 남음", "무작위", every=30, dur=6), M("Passion Nova", "30m 암흑 광역"), M("Love Crazed", "라부스 추종자 7명이면 광폭화")],
   calls=["두 보스 30m 넘게 · 방 뒤쪽", "매혹된 사람 기절 · 빙결 · 감속 (얼음 덫 + 자유의 축복)", "매혹된 사람에 지속 피해 금지", "폭탄은 벽 쪽"],
   groups=["3번째 힐러와 흑마법사가 반대 보스에서 가장 먼 자리"],
   warn=[W("castTarget", spell="Primal Attraction", text="매혹", every=40), W("debuff", what="Out With a Bang", text="폭탄 · 벽으로", dur=6), W("timer", every=13, text="Ravish")],
   hotfix=["12-16 체력 · 근접 -40% · Ravish -35% · Passion Nova -20% · 폭탄 -30% · 매혹 체력 보너스 -25%"], src=[KL3, HF16]),
 B("dellynar", "Del'lynar Songwood", 259911, wing="뒤 (브로치 · 왼쪽)", order=7, tanks=2, healers=2,
   phases=[{"at": 10, "what": "Time Stop: 12초 기절 뒤 전투 끝"}],
   mech=[M("Arcane Orb", "탱커에게 날아가며 지나간 사람마다 충전 1 감소 · 남은 충전만큼 공대 피해"), M("Arcane Vulnerability", "오브 맞은 사람 30초 비전 피해 증가", dur=30),
         M("Arcane Cascade", "분신 4 · 8m"), M("Inexorable Advance", "오브 2번마다 벽으로 순간이동"), M("Runic Tempest", "12초 룬 · 5m", "무작위", dur=12)],
   calls=["풀 전 2조 편성 · 오브는 조별로 번갈아", "탱커는 받는 조 뒤", "보스가 고른 벽의 반대 벽으로 전원", "룬 걸린 사람 혼자"],
   groups=["오브 1조 (탱커 포함)", "오브 2조"],
   warn=[W("timer", what="오브", text="오브: 1조/2조 번갈아"), W("debuff", what="Runic Tempest", text="룬 · 혼자", dur=12), W("hp", at=[12, 10], text="Time Stop 전 체력 채우기")],
   hotfix=["12-15 전투가 안 끝나던 문제 수정", "12-16 체력 · 근접 -20% · Runic Tempest -33% · 오브 -33% · 순간이동 전 지연"], src=[KL3, HF16]),
 B("sonya", "Sonya Darkhallow", 259912, wing="뒤 (브로치 · 계단 위)", order=8, tanks=2, healers=2, tier="legs",
   phases=[{"at": 75, "what": "어둠 단계"}, {"at": 50, "what": "어둠 단계"}, {"at": 25, "what": "어둠 단계"}, {"at": 20, "what": "Avatar of Vengeance: 소냐 피해 감소 · 약 1분 안에 처치"}],
   mech=[M("Shadow Strike + Forceful Kick", "방어도 감소 · 넉백", "탱커"), M("Fan of Knives", "순간이동 · 주변 피해 · 출혈"), M("Trap of Night", "6초 속박", dur=6),
         M("Shadow Barrage", "어둠 단계 3번 · 넉백 · 웅덩이"), M("Mark of the Raven", "올빼미 석상 빔이 15초 추적", "무작위", dur=15), M("Avatar of Vengeance", "약 20%")],
   calls=["일격마다 탱커 교대", "바깥 원에 서기 · 원거리 산개", "덫은 기둥 · 벽에서 떨어져", "어둠 단계: 바깥 원에 모였다가 소냐가 나타날 때마다 다 같이 앞으로 3번", "빔은 장애물 뒤", "아바타는 2번째 탱커 + 쿨 · 암흑 보호 · 집중의 오라"],
   swaps=[{"debuff": "Shadow Strike", "at": 1}],
   warn=[W("hp", at=[77, 52, 27, 22], text="어둠 단계 · 아바타 예고"), W("debuff", what="Mark of the Raven", text="빔 · 장애물 뒤로", dur=15), W("timer", what="아바타 처치", dur=60)],
   hotfix=["12-16 체력 -20% · 근접 -15% · 아바타 체력 -20% · 칼날 부채 쿨 +5초 · Deepening Shadows -50%"], src=[KL3, HF16]),
 B("umbrinoth", "Umbrinoth", 259913, wing="숨은 (소냐 시체를 되살려 말을 걸기)", order=9,
   hp="약 225만", mech=[M(n, "세부 공개 자료 적음") for n in ["Nether Tear", "Mark of the Legion / Doom / Chaos", "Pit Lord Siphoned", "Fiery Remains", "Phase Explosion", "Rain of Chaos", "Infernal Slash", "Hellfire", "Leeching Strike"]],
   warn=[W("timer", at=[510], text="광폭화 (약 8분 30초)")], hotfix=["12-16 너프에서 빠짐"]),
]

hyjal = [
 B("bandalar", "Bandalar", 249790, 3337, "뿌리 첨탑 · 시작", 1, 2, 5, hp="188만 (개방 때)",
   mech=[M("Wild Slash", "앞 15m 원뿔 자연", "탱커"), M("Entangling Roots", "5명 속박 · 자연 지속 피해", "5명"),
         M("Heaven's Wrath", "뿌리 뒤 3명 · 해제 불가 · 끝나면 10m 번개 (겹치면 즉사)", "3명"), M("Force of Nature", "긴 정신 집중 · 나무정령 7")],
   calls=["탱커만 앞", "뿌리는 마법 해제", "번개 3명 서로 · 공대와 떨어지기", "2번째 탱커가 정령 모아 광역 · 다음 소환 전 처치", "자연 저항"],
   dispels=[{"what": "Entangling Roots", "type": "Magic"}],
   warn=[W("debuff", what="Heaven's Wrath", text="번개 · 떨어지세요"), W("add", what="나무정령 7", text="정령 광역")],
   hotfix=["12-16 근접 -30% · Thorns Aura -40% · Heaven's Wrath · Wild Slash -25%"], src=[WT + "bandalar/", HF16]),
 B("decay", "Ancient of Decay", 250076, 3344, "초록 미로 (동)", 1, 2, 5,
   mech=[M("Rotting Breath", "탱커 원뿔 · 받는 치유 -25% 중첩", "탱커"), M("Mycosis", "질병 · 자연 지속 피해", "무작위"),
         M("Spore-Scarred", "자연 피해 +20% 중첩", "무작위"), M("Putrefaction", "긴 시전 · 시전 시작 자리에 버섯 폭발")],
   calls=["숨결 중첩 탱커 교대", "질병 해제", "부패 시전 시작하면 전원 즉시 이동", "자연 저항"],
   dispels=[{"what": "Mycosis", "type": "Disease"}], swaps=[{"debuff": "Rotting Breath"}],
   warn=[W("debuff", what="Rotting Breath 중첩", text="탱커 교대"), W("timer", what="Putrefaction", text="움직이세요")],
   hotfix=["12-16 체력 -35% · 근접 -30% · Mycosis -40% · 버섯 절반 · 포자 폭발 -60%"], src=[WT + "ancient-of-decay/", HF16]),
 B("battalion", "Time-Lost Battalion", 250081, 3339, "초록 미로 (동)", 2, 2, 5,
   phases=[{"at": 50, "what": "다음 보스 합류 (바엘로리안 → 바살투스 → 아스트라이아 → 다시)"}, {"at": 40, "what": "지금 보스 떠남"}],
   mech=[M("Vaelorian", "Chaos Brand(탱커 · 지옥불 바닥) · Fel Kindling(마법) · 변신 뒤 Chaotic Attack 운석"), M("Basaltus", "Boulder Toss(일직선) · Avalanche Wave(공대 · 띄움) · Curse of the Mountain(저주 · 속박)"),
         M("Astraea", "Arcane Bloom(마법 · 해제하면 폭발) · Phasic Rend(탱커 중첩 · 끝나면 공대 폭발) · Prismatic Aegis(정신 집중 보호막 · 공대 비전)"), M("Adds", "3마리씩 · 드라이어드 Poison Spear")],
   calls=["2번째 탱커 다음 보스 대기", "바엘로리안은 가장자리로 끌고 다니기", "꽃은 무리 밖에서 해제", "저주 · 마법 · 독 해제", "보호막 때 공대 치유"],
   dispels=[{"what": "Fel Kindling", "type": "Magic"}, {"what": "Curse of the Mountain", "type": "Curse"}, {"what": "Arcane Bloom", "type": "Magic"}, {"what": "Poison Spear", "type": "Poison"}],
   warn=[W("hp", at=[52, 50, 42, 40], text="보스 교대"), W("timer", what="Avalanche Wave", text="공대 피해"), W("timer", what="Prismatic Aegis", text="공대 치유")],
   hotfix=["12-16 세 보스 체력 -40% · 근접 -20% · 보호막 -40% · Boulder Toss -60% · Phasic Rend -25%"], src=[WT + "time-lost-battalion/", HF16]),
 B("sylvestris", "Sylvestris Dusksong", 257638, 3340, "초록 미로 (동) · 마지막", 3, 2, 5,
   phases=[{"at": 78, "what": "스톰레이스 착지 · 실베스트리스 무릎"}, {"at": 60, "what": "올라타 함께 싸움"}],
   mech=[M("Everlasting Bond", "스톰레이스와 체력 공유"), M("Charged Shot", "탱커 · 넉백", "탱커"), M("Rupture", "탱커 출혈"), M("Ricochet", "대상 + 주변"),
         M("Rain of Arrows", "바닥 화살비"), M("Lightning Aura", "자연 · 주변 피해", "여러 명"), M("Ruination", "저주 · 암흑 · 15초", "5명"), M("Storm Leap", "돌진 · 10m 감속")],
   calls=["넉백 뒤 2번째 탱커가 받기", "저주 해제 담당", "산개 · 번개 오라는 떨어지기", "자연 저항"],
   dispels=[{"what": "Ruination", "type": "Curse"}],
   warn=[W("hp", at=[80, 62, 60], text="단계 전환"), W("debuff", what="Ruination", text="저주 해제")],
   hotfix=["12-16 체력 -30% · Ricochet -40% · Storm Leap -30% · Ruination 15초 · 5명 · 30–35초"], src=[WT + "sylvestris-dusksong/", HF16]),
 B("gloomlurker", "Old Gloomlurker", 250070, 3338, "숲속 지하 (북)", 1, 2, 5,
   mech=[M("Unnerving Mist", "가까이 와야 보임 · 물속에서 시작"), M("Beseech the Mists", "Mist-Forgotten Horror 무작위 위치"), M("Writhing Agony", "공포체가 죽을 때까지 공대 자연 피해"),
         M("Knockback", "탱커를 시야 밖으로", "탱커"), M("Foglurker", "강한 쫄")],
   calls=["탱커 먼저 입수 · 물 밖으로 나가면 초기화", "공포체 찾는 담당 지정 후 집중", "쫄 전담 탱커 + 힐", "핑으로 위치 공유", "자연 저항"],
   warn=[W("add", what="Mist-Forgotten Horror", text="공포체 찾기"), W("add", what="Foglurker", text="쫄 탱커")],
   hotfix=["12-16 근접 -30% · 공포체 체력 -30% · Writhing Agony 3초 간격"], src=[WT + "old-gloomlurker/", HF16]),
 B("gharalis", "Gharalis the Abyssal", 250075, 3345, "숲속 지하 (북)", 2, 2, 5,
   phases=[{"at": None, "what": "진주 단계: 엘룬의 진주를 받침대에 (드루이드 수중 형상)"}, {"at": 0, "what": "카트리스 등장 → 60%까지"}, {"at": None, "what": "가랄리스 부활 (받는 피해 +20%) → 다시 0% → 카트리스 40%"}],
   mech=[M("Vicious Bite", "출혈 20초", "탱커", dur=20), M("Boiling Scream", "공대 30초 출혈 · 반복", dur=30), M("Reeking Miasma", "감속 · 주변 자연 · 물에 뛰어들면 해제", "무작위"),
         M("Rotting Spit", "보라 웅덩이"), M("Unstable Possession", "부활 뒤 받는 피해 +20%")],
   calls=["가장자리에서 시작", "물 가까이", "부활 뒤 쿨 몰아 쓰기"], swaps=[{"debuff": "Vicious Bite"}],
   warn=[W("debuff", what="Reeking Miasma", text="물로 뛰어드세요"), W("hp", what="카트리스", at=[62, 60, 42, 40], text="카트리스 단계")],
   hotfix=["12-16 근접 · Boiling Scream -30% · Vicious Bite -40/-50% · 카트리스 피해 -25%"], src=[WT + "gharalis-the-abyssal/", HF16]),
 B("kathris", "Kathris the Haunted", 250077, 3346, "숲속 지하 (북) · 마지막", 3, 1, 4, tier="shoulders",
   phases=[{"at": 40, "what": "전투 시작"}, {"at": 30, "what": "Soul Tether 5명"}, {"at": 20, "what": "Soul Tether 8명"}, {"at": 10, "what": "Soul Tether 10명"}],
   mech=[M("Soul Tether", "방 가운데로 순간이동 · 정신 집중 · 끝나면 웅덩이 + 혼령이 보스로"), M("Malady", "혼령이 닿으면 공대 암흑 중첩 5초"),
         M("Shrouding Bolt", "탱커 · 중첩마다 다음 화살 +100%", "탱커"), M("Aura of Fear", "여러 명 공포"), M("Shriek", "6초 침묵 · 차단", dur=6), M("Haunt", "짧은 시전 · 공대 암흑")],
   calls=["순간이동 전 탱커가 가장자리로", "혼령은 감속 · 기절 후 광역", "비명 차단 순서", "진동의 토템 · 공포의 수호물", "암흑 저항", "3번째 묶임은 쿨 몰아 끝내기도 가능"],
   interrupts=["Shriek"],
   warn=[W("hp", at=[32, 30, 22, 20, 12, 10], text="Soul Tether"), W("timer", what="Shriek", text="차단"), W("debuff", what="Shrouding Bolt 중첩", text="탱커")],
   hotfix=["12-16 체력 -20% · Haunt 쿨 +15초 · Shriek · Shrouding Bolt 쿨 +5초 · 혼령 체력 -80%"], src=[WT + "kathris-the-haunted/", HF16]),
 B("anara", "Anara Chillwind", 249787, 3341, "남쪽 봉우리 (남)", 1, 2, 5,
   phases=[{"at": None, "what": "달(비전) ↔ 그림자(암흑) 반복 · 끝에 Lunar Cascade 또는 Singularity"}],
   mech=[M("Lunar / Umbral Fire", "탱커 · 끝나거나 해제되면 20m 피해 (12-16에 10m)", "탱커"), M("Lunar / Umbral Mark", "해제하면 Collapsing Star(감속) / Umbral Collapse(끌어당김)", "3명"),
         M("Starfall", "비전 광역"), M("Bulwark", "단계 전환 전 보호막 · 치면 마나 소진"), M("Lunar Cascade", "정신 집중 · 넉백 3번"), M("Singularity", "가운데 블랙홀 · 빨려 들면 즉사")],
   calls=["표식은 바깥 가장자리에서 해제", "탱커 교대 · 디버프는 무리 밖", "보호막 땐 딜 멈춤", "큰 기술은 경사로 아래 시야 차단", "암흑 저항"],
   dispels=[{"what": "Lunar / Umbral Mark", "type": "Magic", "where": "바깥 가장자리"}],
   warn=[W("debuff", what="Mark", text="가장자리에서 해제"), W("timer", what="Bulwark", text="딜 멈춤"), W("timer", what="Singularity", text="블랙홀 · 멀리")],
   hotfix=["12-16 Lunar Mark 3명 · Expulsion 10m · Starfall -30% · Singularity 1초 간격"], src=[WT + "anara-chillwind/", HF16]),
 B("minderel", "Elder Minderel", 253861, 3342, "남쪽 봉우리 (남)", 2, 2, 5,
   phases=[{"at": None, "what": "1단계: 보스 무적(Thorns Aura) · 곰 알라로를 꽉 채워 치유"}, {"at": None, "what": "2단계: 보스 합류 (여사냥꾼 둘 먼저 처치)"}],
   mech=[M("Huntresses", "Strength of the Moon · Lucent Beam · 50%에 Lunar Rage"), M("Druid of the Talon", "알라로에 Debilitate"), M("Druid of the Claw", "곰 · 강함"),
         M("Faerie Fire", "탱커 방어도 감소", "탱커"), M("Moonfire", "공대 비전 지속 피해"), M("Prismatic Affliction", "여러 명 해제 가능 지속 피해 (독 · 저주 등)", "4명"), M("Cyclone", "보스 앞 방향 회오리")],
   calls=["여사냥꾼 먼저", "발톱 드루이드 묶고 끌기", "얼음 발판에 모아 광역", "요정의 불꽃 탱커 교대", "해제 담당", "마나 관리"],
   swaps=[{"debuff": "Faerie Fire"}], dispels=[{"what": "Prismatic Affliction", "type": "Poison/Curse/..."}],
   warn=[W("add", what="Huntress 50%", text="Lunar Rage · 멀리"), W("timer", what="Cyclone", text="보스 앞 피하기"), W("debuff", what="Faerie Fire", text="탱커 교대")],
   hotfix=["12-16 알라로 · 보스 체력 -20% · Prismatic 쿨 +15초 · Moonfire -20/-35% · Cyclone 쿨 +20초"], src=[WT + "elder-minderel/", HF16]),
 B("stillwind", "Tracker Stillwind", 250074, 3343, "남쪽 봉우리 (남) · 마지막", 3, 2, 5, tier="feet",
   phases=[{"at": 15, "what": "광폭화"}],
   mech=[M("Pierce Armor", "방어도 -75% 15초", "탱커", dur=15), M("Chilling Blade", "냉기 중첩 · 감속", "탱커"), M("Serrated Barb", "5명 강타 + 12초 출혈", "5명", dur=12),
         M("Multi-Shot", "조준 원뿔"), M("Burning Blade", "탱커 + 주변 화염"), M("Freezing Arrow", "무작위 3명 발밑 얼음 덫", "3명"), M("Howling Wind", "밀어내기 2번")],
   calls=["보스 뒤에 모이기", "다중 사격 오면 함께 이동", "밀어내기는 가운데로 (절벽)", "탱커 교대", "쿨은 15%에", "냉기 저항"],
   swaps=[{"debuff": "Pierce Armor", "dur": 15}],
   warn=[W("timer", what="Howling Wind", text="가운데로"), W("hp", at=[17, 15], text="광폭화 · 쿨"), W("debuff", what="Pierce Armor", text="탱커 교대")],
   hotfix=["12-16 체력 -30% · 근접 -15% · Thrash · Biting Chill 삭제 · Serrated Barb 5명 · 쿨 +15초 · Multi-Shot -30%"], src=[WT + "tracker-stillwind/", HF16]),
 B("council", "Council of Thorns", 250080, 3347, "뿌리 첨탑 · 마지막 1", 1, 3, 4,
   mech=[M("Shared health", "4명 체력 공유"), M("Mave Whisperwind", "Tranquility(치유 · 최우선 차단) · Rejuvenation(해제) · Lunar Guidance · Sunfire"),
         M("Baelin Ashleaf", "30초마다 표범/곰 · 곰 끝나면 10초 기절 · 받는 피해 +25% · Tiger's Fury · Empowering Roar"),
         M("Lady Starsong", "20m Astral Influence · Moonfire(해제하면 웅덩이) · Mass Insect Swarm(독 5명)"), M("Elder Sendariel", "20m 치유 감소 오라 · 나무정령 6 · Barkskin · Hurricane")],
   calls=["평온 1순위 차단", "회복 · 달빛 · 독 해제 · 마법 정화", "사냥꾼 평정 사격으로 호랑이의 분노", "보스끼리 20m 넘게", "보호기사가 정령", "탱커 2–4 (흑마법사가 스타송 원거리 탱킹 가능)"],
   interrupts=["Tranquility"], dispels=[{"what": "Rejuvenation", "type": "Magic (offensive)"}, {"what": "Moonfire", "type": "Magic"}, {"what": "Mass Insect Swarm", "type": "Poison"}],
   warn=[W("timer", every=30, text="바엘린 형상 교대 · 곰 끝나면 10초 딜 구간"), W("timer", what="Tranquility", text="차단!"), W("add", what="나무정령", text="정령 광역")],
   hotfix=["12-16 체력 -15% · 정령 -50% · Hurricane 쿨 +15초 · Mass Insect Swarm 5명 · Empowering Roar 5% · 시야 차단 불가로 변경"], src=[WT + "council-of-thorns/", HF16]),
 B("nythus", "Nythus the Dreambound", 250078, 3348, "뿌리 첨탑 · 마지막 2", 2, 2, 6,
   phases=[{"at": None, "what": "기력 가득 → Unstable Dream (날개 · 공대 큰 피해 · 마나 회복 · 가속) → 약 10초 기절 · 받는 피해 2배"}],
   mech=[M("Breath of Decay", "탱커 원뿔 중첩", "탱커"), M("Emerald Lightning", "튈수록 세지는 연쇄 · 기력이 찰 때까지 반복"),
         M("Crushing Brambles", "사람을 가둠 · 25초 시전 끝나면 죽음 · 기절 안 됨", dur=25), M("Unstable Dream", "기력 가득")],
   calls=["2중첩마다 탱커 교대", "2–3명 소조로 넓게 산개", "근접은 조 사이에 서지 않기", "가시덤불 즉시 처치", "기절 10초에 물약 · 쿨 · 장신구"],
   swaps=[{"debuff": "Breath of Decay", "at": 2}], groups=["2–3명 소조 여럿 · 조 사이 간격 넓게"],
   warn=[W("debuff", what="Breath of Decay", at=2, text="탱커 교대"), W("add", what="Crushing Brambles", text="덤불 처치 (25초)", dur=25), W("timer", what="기절", dur=10, text="쿨 · 물약")],
   hotfix=["12-10 너프", "12-16 체력 -20% · 근접 -25% · 번개 -40% · 덤불 체력 -30% · 시전 25초", "12-17 12-16 피해 감소는 되돌림"], src=["https://conquestcapped.com/guides/wow-forever/nythus-the-dreambound/", HF16]),
 B("wildking", "The Wild King", 250079, 3349, "뿌리 첨탑 · 마지막 3", 3, 2, 5, tier="chest",
   phases=[{"at": 85, "what": "Dreamfall/Skyfall 공대 자연 지속 피해 시작"}, {"at": 65, "what": "Convoke the Spirits: 8초마다 영혼이 한 명 추적 · 닿으면 10m 폭발"}, {"at": 45, "what": "15초 시전 → Wild Form (Assimilation 웅덩이 3 · 보스 치유)"}],
   mech=[M("Spider Form", "Silken Tomb 5명 고치 · Malignancy 독 5명 30초"), M("Dread Raven Form", "Dreadful Screech 5명 공포 10초 · Dire Laceration(탱커 · 받는 치유 -50% 30초)"),
         M("Thunder Lizard Form", "Savage Slam 3초 시전 돌진 · 주변 기절 · Chain Lightning"), M("Forms", "30초마다 무작위 · 같은 형상 연속 없음"),
         M("Convoke the Spirits", "Wild Spirit 추적 · 폭발"), M("Assimilation", "초록 웅덩이 · 피해 + 보스 치유")],
   calls=["열상마다 탱커 교대", "거미 땐 보스에 모여 고치 광역 (65% 뒤 고블린 폭파 장치)", "도마뱀 땐 원거리 · 힐러 보스 뒤, 근접 · 탱커 옆 최대 거리", "연쇄 번개는 탱커에게만 (마법흡수 토템)", "마법흡수 · 진동 · 독 정화 토템 주술사를 탱커 조에 (조 한정 토템)", "영혼은 보스를 지나치게 끌기", "웅덩이 밖 · Wild Form에 쿨"],
   swaps=[{"debuff": "Dire Laceration", "at": 1}], dispels=[{"what": "Malignancy", "type": "Poison"}],
   warn=[W("timer", every=30, text="형상 교대"), W("castTarget", spell="Savage Slam", text="돌진 대상"), W("hp", at=[87, 85, 67, 65, 47, 45], text="단계 전환"),
         W("add", what="Wild Spirit", every=8, text="영혼 · 추적 대상"), W("debuff", what="Dire Laceration", text="탱커 교대")],
   hotfix=["12-16 체력 -40% · 근접 -30% · Dreamfall -60% · 열상 -35/-40% · 고치 체력 -30% · 영혼 체력 -25% · 폭발 -50%"],
   src=["https://conquestcapped.com/guides/wow-forever/the-wild-king/", "https://mobalytics.gg/wow-forever/raids/wild-king-boss-guide", HF16]),
]

out = {
  "asOf": "2026-12-20",
  "note": "공대장 기능 준비용 자료. 게임에 싣지 않는다. 체력 · 시간 값은 공략 기준 (핫픽스 뒤 실제 기록으로 보정).",
  "secretNote": "포에버는 전투 중 보스 시전 이름 · 기술 번호를 비공개로 보냄 (FOA bossProbe: secretName). 경보는 체력 % · 감정 표현 · 시전 대상 · 디버프 · 쫄 등장 · 시간으로 만든다.",
  "tierTokens": {"groups": {"Warden": ["HUNTER", "MAGE", "DRUID"], "Sentinel": ["PALADIN", "ROGUE", "PRIEST"], "Harbinger": ["WARRIOR", "SHAMAN", "WARLOCK"]},
                 "vendor": "Loren Ravenlock (Mount Hyjal)", "slots": {"head": "onyxia", "shoulders": "kathris", "chest": "wildking", "hands": "ravus", "legs": "sonya", "feet": "stillwind"}},
  "raids": [
    {"key": "onyxia", "en": "Onyxia's Lair", "ko": "오닉시아의 둥지", "instanceID": 249, "size": 40, "bosses": [onyxia]},
    {"key": "barrow", "en": "Barrow Deeps", "ko": "지하굴", "size": 10, "achievement": 62035,
     "layout": "앞 5마리(조각) → 감시관의 브로치로 보르다나르 감옥 → 라부스와 다를리사(오른쪽) · 델리나르(왼쪽) · 소냐(계단 위) → 숨은 움브리노스", "bosses": barrow},
    {"key": "hyjal", "en": "Hyjal Summit", "ko": "하이잘 정상", "size": 20, "achievement": 62034,
     "layout": "반달라르 → 날개 3곳 순서 자유 (초록 미로 동 · 숲속 지하 북 · 남쪽 봉우리 남, 각 3마리) → 가시 평의회 → 나이서스 → 야생의 왕", "bosses": hyjal},
  ],
}
json.dump(out, sys.stdout, ensure_ascii=False, indent=1)
print()
