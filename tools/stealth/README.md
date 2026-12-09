# 은신 감지 몹 (이름표 눈 표시)

FOA 이름표(`FOA_UI/Plates.lua`)가 은신을 꿰뚫어 보는 몹 위에 파란 눈을 띄운다 (전투 중엔 숨김 · 기본은 도적 · 드루이드만).

두 가지로 찾는다.

1. **NPC 번호 표 `STEALTH_NPC`** — 고전 서버 재현 자료에서 은신 감지 오라를 지닌 NPC 89개
   - 자료: [CMaNGOS classic-db](https://github.com/cmangos/classic-db) `Full_DB` (2026-12-09 받음) + [VMaNGOS](https://github.com/vmangos/core) 마이그레이션에만 있는 시장 경비 5개
   - 은신 감지 주문 = `spell_template` 에서 효과가 "은신 감지(17)" 이고 값이 양수 (8279 Stealth Detection · 18950 Invisibility and Stealth Detection …)
   - 그 주문을 오라(템플릿 · 스폰) · EventAI 시전 · 주문 칸으로 가진 NPC
   - 포에버 자료가 아니라서 포에버와 다를 수 있다
2. **이름표 대상의 강화 효과** — 위 주문 번호나 그 이름(게임 언어)이 보이면 눈 (포에버 새 몹 · 사냥꾼 Track Hidden · 지옥사냥개 Paranoia · 인간 Perception)
   - 던전 전투 중엔 효과 값이 비공개일 수 있어 그때는 1번만

다시 만들기: `zcat ClassicDB_1_12_1_*.sql.gz > db.sql && python3 -I gen_stealth_npcs.py db.sql` → 출력을 `STEALTH_NPC` 에 붙여 넣는다.
