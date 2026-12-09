#!/usr/bin/env python3
"""
은신 감지 몹 NPC 번호 → FOA_UI/Plates.lua 의 STEALTH_NPC 표 (손으로 붙여 넣는다)
 자료: CMaNGOS classic-db (Full_DB/ClassicDB_1_12_1_*.sql.gz · https://github.com/cmangos/classic-db)
  - spell_template 에서 효과가 "은신 감지(17)" 이고 값이 양수인 주문
  - creature_template_addon · creature_addon(스폰) 의 auras, creature_ai_scripts 의 시전(11), creature_template_spells 에 그 주문이 있는 NPC
  - VMaNGOS 마이그레이션에만 있는 시장 경비(EXTRA)는 손으로 더한다 · 기계공학 폭발 양(2675)은 뺀다
 포에버 서버 자료가 아니라 고전 서버 재현 자료라서 포에버와 다를 수 있다 → FOA 는 이름표 강화 효과도 함께 본다
사용: python3 -I gen_stealth_npcs.py <ClassicDB.sql(압축 푼 것)>
"""
import re, sys, collections

WANT = {'spell_template', 'creature_template', 'creature_template_addon', 'creature_addon', 'creature',
        'creature_ai_scripts', 'creature_template_spells'}
MAP = {189: '붉은십자군 수도원', 230: '검은바위 나락', 329: '스트라솔름', 309: '줄구룹', 429: '혈투의 전장', 409: '화산 심장부',
       249: '오닉시아 둥지', 469: '검은날개 둥지', 531: '안퀴라즈 사원', 509: '안퀴라즈 폐허', 533: '낙스라마스', 90: '놈리건', 30: '알터랙 계곡'}
OVERRIDE = {10383: '스트라솔름', 16027: '낙스라마스', 16124: '낙스라마스', 16127: '낙스라마스'}  # 소환되는 몹 (스폰 자리 없음)
EXTRA = [(11190, 'Everlook Bruiser'), (4624, 'Booty Bay Bruiser'), (9460, 'Gadgetzan Bruiser'), (3502, 'Ratchet Bruiser'),
         (11822, 'Moonglade Warden')]
SKIP = {2675}
ORDER = ['화산 심장부', '오닉시아 둥지', '검은날개 둥지', '줄구룹', '안퀴라즈 폐허', '안퀴라즈 사원', '낙스라마스', '검은바위 나락',
         '스트라솔름', '혈투의 전장', '붉은십자군 수도원', '놈리건', '알터랙 계곡', '필드 · 마을 경비']


def parse_values(s):
    out, i, n = [], 0, len(s)
    while i < n:
        if s[i] != '(':
            i += 1; continue
        i += 1; rec, cur, q = [], '', False
        while True:
            c = s[i]
            if q:
                if c == '\\': cur += s[i + 1]; i += 2; continue
                if c == "'": q = False; i += 1; continue
                cur += c; i += 1; continue
            if c == "'": q = True; i += 1; continue
            if c == ',': rec.append(cur); cur = ''; i += 1; continue
            if c == ')': rec.append(cur); i += 1; break
            cur += c; i += 1
        out.append(rec)
    return out


def load(path):
    cols, rows, cur = {}, {t: [] for t in WANT}, None
    with open(path, encoding='utf-8', errors='replace') as f:
        for line in f:
            m = re.match(r'CREATE TABLE `(\w+)`', line)
            if m:
                cur = m.group(1)
                if cur in WANT: cols[cur] = []
                continue
            if cur in cols and line.startswith('  `'):
                cols[cur].append(re.match(r'  `(\w+)`', line).group(1)); continue
            m = re.match(r'INSERT INTO `(\w+)` VALUES ', line)
            if m and m.group(1) in WANT:
                rows[m.group(1)].extend(parse_values(line[m.end():]))
    return cols, rows


def main(path):
    cols, rows = load(path)
    ix = {t: {c: i for i, c in enumerate(cols[t])} for t in cols}
    S = ix['spell_template']
    det = set()
    for r in rows['spell_template']:
        for k in (1, 2, 3):
            if r[S['EffectApplyAuraName%d' % k]] == '17' and int(r[S['EffectBasePoints%d' % k]]) > 0:
                det.add(int(r[S['Id']]))
    hits = collections.defaultdict(set)
    A = ix['creature_template_addon']
    for r in rows['creature_template_addon']:
        for a in (r[A['auras']] or '').split():
            if a.isdigit() and int(a) in det: hits[int(r[A['entry']])].add(int(a))
    C = ix['creature']
    G = {int(r[C['guid']]): (int(r[C['id']]), int(r[C['map']])) for r in rows['creature']}
    D = ix['creature_addon']
    for r in rows['creature_addon']:
        for a in (r[D['auras']] or '').split():
            if a.isdigit() and int(a) in det: hits[G.get(int(r[D['guid']]), (0, 0))[0]].add(int(a))
    E = ix['creature_ai_scripts']
    for r in rows['creature_ai_scripts']:
        for k in (1, 2, 3):
            p = r[E['action%d_param1' % k]]
            if r[E['action%d_type' % k]] == '11' and p.isdigit() and int(p) in det: hits[int(r[E['creature_id']])].add(int(p))
    T = ix['creature_template_spells']
    for r in rows['creature_template_spells']:
        for c, i in T.items():
            if c.startswith('Spell') and r[i].isdigit() and int(r[i]) in det: hits[int(r[T['entry']])].add(int(r[i]))
    CT = ix['creature_template']
    name = {int(r[CT['Entry']]): r[CT['Name']] for r in rows['creature_template']}
    maps = collections.defaultdict(set)
    for e, m in G.values():
        if e in hits: maps[e].add(m)
    groups = collections.defaultdict(list)
    for e in hits:
        if e in SKIP or e == 0: continue
        inst = [m for m in maps[e] if m in MAP]
        groups[OVERRIDE.get(e) or (MAP[inst[0]] if inst else '필드 · 마을 경비')].append((e, name.get(e, '?')))
    for e, nm in EXTRA:
        if e not in hits: groups['필드 · 마을 경비'].append((e, nm))
    out, n = [], 0
    for g in ORDER:
        items = sorted(groups.get(g, []))
        if not items: continue
        n += len(items)
        out.append('\t-- %s (도시 · 마을 경비 등 %d)' % (g, len(items)) if g == '필드 · 마을 경비'
                   else '\t-- %s: %s' % (g, ', '.join(nm for _, nm in items)))
        cur = '\t'
        for e, _ in items:
            t = '[%d] = 1, ' % e
            if len(cur) + len(t) > 110: out.append(cur.rstrip()); cur = '\t'
            cur += t
        out.append(cur.rstrip())
    print('\n'.join(out))
    print('-- NPC %d · 은신 감지 주문 %s' % (n, sorted(det)), file=sys.stderr)


if __name__ == '__main__':
    main(sys.argv[1])
