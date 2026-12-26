#!/usr/bin/env bash
#
# test-gates.sh — sangse 결정론 게이트 회귀 테스트
#
# examples/ 3종(가상 건기식)을 픽스처로 삼아 다음을 고정한다:
#   1) check_cuts.py(게이트 1)가 각 예시에서 PASS(exit 0)하고 qa/check_cuts.json에 verdict=PASS를 남긴다
#   2) assemble_html.py 컷 모드가 index.html을 만들고, 컷 이미지 14장이 전부 <img>로 들어간다
#   3) check_deps.sh가 이 머신에서 exit 0 (필수 의존성 OK) — 없으면 SKIP(환경 문제, 코드 결함 아님)
#   4) SKILL.md·commands/sangse.md 프런트매터 계약: AskUserQuestion이 allowed-tools에 없다
#   5) 레퍼런스 수집 연결: 의존성 선언, insane-research-refs 호출, check_deps 없음/구버전/최신 판정
#
# 예시 폴더는 절대 건드리지 않는다 — 임시 디렉토리로 복사한 뒤 돌린다.
# Usage: bash tests/test-gates.sh
set -u

# 이 시험이 직접 읽고 찍는 자리만 UTF-8로 맞춘다. 검사할 프로그램은 python3로 그대로 띄워 제 글자 방식이 드러나게 한다
py() { python3 -X utf8 "$@"; }
# 윈도우 Git Bash의 /c/… 경로는 파이썬 코드 안에 적으면 못 연다(-W: C:/… 꼴)
native() { (cd "$1" && { pwd -W 2>/dev/null || pwd; }); }

SCRIPT_DIR="$(native "$(dirname "${BASH_SOURCE[0]}")")"
PLUGIN_DIR="$(native "$SCRIPT_DIR/..")"
SCRIPTS="$PLUGIN_DIR/skills/sangse/scripts"
EXAMPLES="$PLUGIN_DIR/examples"

T="$(mktemp -d)" && [ -n "$T" ] || exit 1  # 빈 값이면 cd ""가 지금 폴더를 가리켜, 끝날 때 그 폴더를 지우게 된다
trap 'rm -rf "$T"' EXIT
TMP="$(native "$T")" || exit 1

PASS=0; FAIL=0; SKIP=0
ok()   { PASS=$((PASS+1)); printf '  \033[0;32m✓\033[0m %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  \033[0;31m✗\033[0m %s\n     %s\n' "$1" "$2"; }
skip() { SKIP=$((SKIP+1)); printf '  \033[0;33m-\033[0m %s (skip: %s)\n' "$1" "$2"; }

command -v python3 >/dev/null 2>&1 || { echo "python3 필요"; exit 1; }

echo
echo "sangse 게이트 회귀"
echo "────────────────────────────────────────"

FIXTURES=(punggi-red-ginseng-stick gwangyang-maesil-jelly jeju-greentea-catechin)

for ex in "${FIXTURES[@]}"; do
  echo "[$ex]"
  SRC="$EXAMPLES/$ex"
  if [ ! -f "$SRC/cuts.md" ]; then bad "픽스처 존재" "$SRC/cuts.md 없음"; continue; fi
  W="$TMP/$ex"; mkdir -p "$W"; cp -R "$SRC/." "$W/"
  rm -f "$W/index.html" "$W/qa/check_cuts.json"

  # 1) 게이트 1
  python3 "$SCRIPTS/check_cuts.py" "$W" --category health_food --platform smartstore >"$W/.gate1.out" 2>"$W/.gate1.err"
  rc=$?
  if [ "$rc" -eq 0 ] && grep -q '^PASS:' "$W/.gate1.out"; then
    ok "check_cuts.py exit 0 + PASS"
  else
    bad "check_cuts.py" "exit=$rc — $(tail -1 "$W/.gate1.out" 2>/dev/null)$(tail -1 "$W/.gate1.err" 2>/dev/null)"
  fi
  if [ -f "$W/qa/check_cuts.json" ] && py -c "import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d.get('verdict')=='PASS' and d.get('fail')==0 else 1)" "$W/qa/check_cuts.json"; then
    ok "qa/check_cuts.json verdict=PASS fail=0"
  else
    bad "qa/check_cuts.json" "없거나 verdict≠PASS"
  fi

  # 2) 조립기 컷 모드
  python3 "$SCRIPTS/assemble_html.py" "$W" --platform smartstore >"$W/.asm.out" 2>"$W/.asm.err"
  rc=$?
  if [ "$rc" -eq 0 ] && [ -s "$W/index.html" ]; then
    ok "assemble_html.py exit 0 + index.html 생성"
  else
    bad "assemble_html.py" "exit=$rc — $(tail -1 "$W/.asm.err" 2>/dev/null)"
  fi
  n_cuts=$(grep -c '^## C[0-9][0-9]' "$W/cuts.md")
  n_img=$(grep -Eo '<img[^>]*src="images/c[0-9][0-9]\.(png|jpg|jpeg)"' "$W/index.html" 2>/dev/null | wc -l | tr -d ' ')
  if [ "$n_img" -eq "$n_cuts" ] && [ "$n_cuts" -ge 10 ]; then
    ok "index.html에 컷 이미지 $n_img/$n_cuts 전부 삽입"
  else
    bad "index.html 컷 이미지" "cuts=$n_cuts img=$n_img"
  fi
  if grep -q 'missing_images": \[\]' "$W/.asm.out"; then
    ok "누락 이미지 0"
  else
    bad "누락 이미지" "$(grep -A3 missing_images "$W/.asm.out" | tr -d '\n' | cut -c1-120)"
  fi
done

echo "[윤문 가드 — humanize_cuts.py, 네트워크 없음]"
HZ="$TMP/hz"; mkdir -p "$HZ"; cp -R "$EXAMPLES/punggi-red-ginseng-stick/." "$HZ/"
python3 "$SCRIPTS/humanize_cuts.py" "$HZ" --category health_food --dry-run >"$HZ/.prompt" 2>&1 \
  && grep -q '### 컷 시트 (JSON)' "$HZ/.prompt" && grep -q '"id": "C14"' "$HZ/.prompt" \
  && ok "--dry-run: 시스템 프롬프트 + 14컷 JSON 조립" || bad "--dry-run" "$(tail -1 "$HZ/.prompt")"
cat > "$HZ/gpt.json" <<'EOJ'
{"cuts":[
 {"id":"C01","meaning":"출근길 한 포","body":["홍삼차 우릴 틈 없는 아침","가방에서 꺼내 한 포","6년근 홍삼농축액 10 mL","하루 한 포면 됩니다"]},
 {"id":"C02","meaning":"x","body":["하루 99잔 커피 대신 한 포","서랍 속 홍삼정은 그만","10 mL 한 포로 끝"]},
 {"id":"C03","meaning":"x","headline":"이 헤드라인은 슬롯 한도를 훨씬 넘기도록 아주 길게 쓴 문장입니다"},
 {"id":"C04","meaning":"x","body":["피로 회복 치료제 대신 한 포"]},
 {"id":"C06","meaning":"x","unchanged":true,"note":"자연스러움"}
]}
EOJ
python3 "$SCRIPTS/humanize_cuts.py" "$HZ" --category health_food --from-json "$HZ/gpt.json" >"$HZ/.hz.out" 2>&1
rc=$?
[ "$rc" -eq 0 ] && [ -f "$HZ/cuts.humanized.md" ] && [ -f "$HZ/qa/humanize.json" ] \
  && ok "--from-json exit 0 + cuts.humanized.md + qa/humanize.json" || bad "--from-json" "exit=$rc $(tail -1 "$HZ/.hz.out")"
py - "$HZ/qa/humanize.json" <<'PY' && ok "가드 판정: C01 채택 · C02 숫자 거부 · C03 슬롯 거부 · C04 금지어 거부 · C06 미변경" || bad "가드 판정" "$(cat "$HZ/qa/humanize.json" | head -c 300)"
import json,sys
d=json.load(open(sys.argv[1]))
acc={a["id"] for a in d["accepted"]}; rej={r["id"]:" ".join(r["reasons"]) for r in d["rejected"]}; unc={u["id"] for u in d["unchanged"]}
ok = acc=={"C01"} and set(rej)=={"C02","C03","C04"} and "숫자" in rej["C02"] and "headline" in rej["C03"] and "금지어" in rej["C04"] and "C06" in unc and d["applied"] is False
sys.exit(0 if ok else 1)
PY
[ ! -f "$HZ/cuts.original.md" ] && grep -q '홍삼차 우릴 시간 없이' "$HZ/cuts.md" && ok "--apply 없이는 cuts.md 불변" || bad "cuts.md 불변" "원본이 바뀌었다"
cp "$HZ/cuts.humanized.md" "$HZ/cuts.md"
python3 "$SCRIPTS/check_cuts.py" "$HZ" --category health_food --platform smartstore >"$HZ/.g1" 2>&1 \
  && ok "윤문 결과물이 게이트 1 PASS" || bad "윤문 결과물 게이트 1" "$(tail -1 "$HZ/.g1")"

echo "[스타일 팩 — 스키마·템플릿·브랜드명 0건]"
py - "$PLUGIN_DIR" <<'PY' && ok "style-packs: 6팩 필수 필드·시퀀스 템플릿 ID 실존" || bad "style-packs 스키마/템플릿" "위 출력 참조"
import json,glob,os,sys
P=sys.argv[1]+"/skills/sangse/assets/"
sch=json.load(open(P+"style-packs/_schema.json")); T=json.load(open(P+"cut-templates.json"))["templates"]
packs=[f for f in glob.glob(P+"style-packs/*.json") if not os.path.basename(f).startswith("_")]
bad=[]
for f in packs:
    d=json.load(open(f))
    for k in sch["required"]:
        if k not in d: bad.append((os.path.basename(f),"missing",k))
    for s in d["sequence"]:
        if s["tpl"] not in T: bad.append((os.path.basename(f),"tpl",s["tpl"]))
    if d["id"]!=os.path.basename(f)[:-5]: bad.append((os.path.basename(f),"id",d["id"]))
if len(packs)<6: bad.append(("packs","count",len(packs)))
print(bad) if bad else None
sys.exit(1 if bad else 0)
PY
py - "$PLUGIN_DIR" <<'PY' && ok "style-packs: id·표시명·설명·프롬프트에 브랜드·사이트명 없음(sources 필드 제외)" || bad "style-packs 브랜드·사이트명 0건" "위 출력 참조"
import json,glob,os,sys,re
P=sys.argv[1]+"/skills/sangse/assets/style-packs/"
banned="컬리|쿠팡|정관장|무신사|올리브영|크몽|오늘의집|와디즈|텀블벅|스마트스토어|네이버|카카오|삼성|LG전자|헬로우슬립|코니|알집|하림|페스룸|아누아|롬앤|루메나|키크론|슈피겐|프릳츠|로우로우|인프런|클래스유|패스트캠퍼스|kurly|coupang|musinsa|oliveyoung|kmong|ohou|wadiz|tumblbug|naver|kakao|samsung|hellosleep|konny|alzip|harim|pethroom|anua|romand|lumena|keychron|spigen|fritz|rawrow|inflearn|classu|fastcampus|rakuten|amazon|shopify|taobao|tmall|shopee"
hits=[]
for f in glob.glob(P+"*.json"):
    if os.path.basename(f).startswith("_"): continue
    d=json.load(open(f)); d.pop("sources",None)
    m=re.findall(banned, json.dumps(d,ensure_ascii=False), re.I)
    if m: hits.append((os.path.basename(f),sorted(set(m))))
print(hits) if hits else None
sys.exit(1 if hits else 0)
PY

echo "[게이트 1 T8 — 스타일 팩 시퀀스 검사]"
T8="$TMP/t8"; mkdir -p "$T8"; cp -R "$EXAMPLES/punggi-red-ginseng-stick/." "$T8/"
py - "$T8/cuts.md" <<'PY'
import sys,re; p=sys.argv[1]; s=open(p,encoding="utf-8").read(); open(p,"w",encoding="utf-8").write(re.sub(r"^(tone:.*)$", r"\1\nstyle: proof-first", s, count=1, flags=re.M))
PY
python3 "$SCRIPTS/check_cuts.py" "$T8" --category health_food --platform smartstore --json >"$T8/.t8.json" 2>/dev/null
py - "$T8/.t8.json" <<'PY' && ok "style: proof-first 에 K 시퀀스 → T8 WARN(FAIL 아님), verdict PASS" || bad "T8 WARN" "$(head -c 200 "$T8/.t8.json")"
import json,sys; d=json.load(open(sys.argv[1])); t=[c for c in d["checks"] if c["id"]=="T8"]
sys.exit(0 if t and t[0]["status"]=="WARN" and d["verdict"]=="PASS" and d.get("style")=="proof-first" else 1)
PY
sed -i.bak 's/^style: proof-first/style: no-such-pack/' "$T8/cuts.md"
if python3 "$SCRIPTS/check_cuts.py" "$T8" --category health_food --platform smartstore >/dev/null 2>&1; then
  bad "T8 미존재 팩" "exit 0 — 없는 팩 id가 FAIL로 잡히지 않는다"
else
  ok "style: 없는 팩 id → T8 FAIL, exit 1"
fi

echo "[스타일 팩 변형 예시 — 6팩 게이트 1 + T8]"
for v in story-first:health_food:smartstore checkpoint:health_food:smartstore proof-first:health_food:smartstore lookbook:common:web spec-showcase:common:smartstore offer-first:common:web; do
  IFS=: read -r vp vc vpl <<<"$v"; VD="$TMP/var-$vp"; mkdir -p "$VD"; cp -R "$EXAMPLES/style-pack-variants/$vp/." "$VD/"
  if python3 "$SCRIPTS/check_cuts.py" "$VD" --category "$vc" --platform "$vpl" --json >"$VD/.v.json" 2>/dev/null && py -c "import json,sys;d=json.load(open(sys.argv[1]));t=[c for c in d['checks'] if c['id']=='T8'];sys.exit(0 if d['verdict']=='PASS' and t and t[0]['status']=='PASS' else 1)" "$VD/.v.json"; then
    ok "variants/$vp: 게이트 1 PASS + T8 팩 시퀀스 일치"
  else
    bad "variants/$vp" "$(py -c "import json,sys;d=json.load(open(sys.argv[1]));print([c for c in d['checks'] if c['status']!='PASS'][:2])" "$VD/.v.json" 2>/dev/null | cut -c1-200)"
  fi
done

echo "[숫자 출처 회귀]"
if py -m unittest discover -s "$PLUGIN_DIR/tests" -p 'test_numerical_provenance.py' -v; then
  ok "숫자·단위·항목 출처 회귀"
else
  bad "숫자 출처 회귀" "위 실패 출력 참조"
fi

echo "[윤문 승인 회귀]"
if py -m unittest discover -s "$PLUGIN_DIR/tests" -p 'test_humanize_approval.py' -v; then
  ok "윤문 금지어·미리보기 승인 회귀"
else
  bad "윤문 승인 회귀" "위 실패 출력 참조"
fi

if [[ "${SANGSE_RENDER_TESTS:-0}" == "1" ]]; then
  echo "[브라우저 렌더 회귀]"
  if py -m unittest discover -s "$PLUGIN_DIR/tests" -p 'test_render_contract.py' -v; then
    ok "컷 폭·CTA 지표 브라우저 회귀"
  else
    bad "브라우저 렌더 회귀" "위 실패 출력 참조"
  fi
fi

echo "[의존성 점검]"
if bash "$SCRIPTS/check_deps.sh" >"$TMP/deps.out" 2>&1; then
  ok "check_deps.sh exit 0"
else
  skip "check_deps.sh exit 0" "이 머신에 필수 의존성 누락 — $(grep '❌' "$TMP/deps.out" | head -1)"
fi

echo "[레퍼런스 수집 연결]"
deps=$(py -c "import json;print(' '.join(json.load(open('$PLUGIN_DIR/.claude-plugin/plugin.json')).get('dependencies',[])))")
for d in pumasi insane-research insane-search; do
  case " $deps " in *" $d "*) ok "plugin.json dependencies에 $d";; *) bad "plugin.json dependencies" "$d 없음 ($deps)";; esac
done
SK="$PLUGIN_DIR/skills/sangse/SKILL.md"
grep -q 'insane-research:insane-research-refs' "$SK" && ok "SKILL.md가 insane-research-refs를 이름으로 부른다" || bad "SKILL.md" "insane-research-refs 호출 없음"
grep -q 'Step 0-1' "$SK" && bad "SKILL.md" "옛 Step 0-1이 남아 있다" || ok "SKILL.md에 옛 Step 0-1 없음"
grep -q '즉석 검색으로 대신하지 않는다' "$SK" && ok "SKILL.md 미설치 폴백이 즉석 검색을 막는다" || bad "SKILL.md" "미설치 폴백 문구 없음"
# check_deps: 없음 → install 안내, 구버전(refs 스킬 없음) → update 안내, 새 버전 → OK
H="$TMP/home-none"; mkdir -p "$H"
HOME="$H" bash "$SCRIPTS/check_deps.sh" >"$TMP/d1.out" 2>&1; rc=$?
if [ $rc -ne 0 ] && grep -q '❌ plugin insane-research.*claude plugin install insane-research@gptaku-plugins' "$TMP/d1.out"; then
  ok "check_deps: insane-research 없음 → MISSING + install 명령"
else bad "check_deps 없음 케이스" "rc=$rc $(grep insane-research "$TMP/d1.out")"; fi
H="$TMP/home-old"; mkdir -p "$H/.claude/plugins/cache/gptaku-plugins/insane-research/2.10.2"
HOME="$H" bash "$SCRIPTS/check_deps.sh" >"$TMP/d2.out" 2>&1
grep -q '❌ plugin insane-research.*claude plugin update insane-research@gptaku-plugins' "$TMP/d2.out" \
  && ok "check_deps: refs 스킬 없는 구버전 → update 명령" || bad "check_deps 구버전 케이스" "$(grep insane-research "$TMP/d2.out")"
mkdir -p "$H/.claude/plugins/cache/gptaku-plugins/insane-research/2.11.0/skills/insane-research-refs"
touch "$H/.claude/plugins/cache/gptaku-plugins/insane-research/2.11.0/skills/insane-research-refs/SKILL.md"
HOME="$H" bash "$SCRIPTS/check_deps.sh" >"$TMP/d3.out" 2>&1
grep -q '✅ plugin insane-research.*2.11.0' "$TMP/d3.out" \
  && ok "check_deps: 2.11.0(refs 스킬 있음) → OK, 최신 버전 선택" || bad "check_deps 새 버전 케이스" "$(grep insane-research "$TMP/d3.out")"

echo "[프런트매터 계약]"
for f in commands/sangse.md skills/sangse/SKILL.md; do
  fm=$(awk 'NR==1&&$0!="---"{exit} NR>1&&$0=="---"{exit} NR>1{print}' "$PLUGIN_DIR/$f")
  if printf '%s\n' "$fm" | grep -q 'AskUserQuestion'; then
    bad "$f allowed-tools" "AskUserQuestion이 frontmatter에 있으면 자동 승인되어 UI가 안 뜬다"
  else
    ok "$f: frontmatter에 AskUserQuestion 없음"
  fi
done
echo "[헤더 category 폴백 · 조립기 플레이스홀더·legal 서두]"
HD="$TMP/header-fallback"
cp -R "$EXAMPLES/punggi-red-ginseng-stick" "$HD"
py - "$HD/cuts.md" <<'PY'
import sys
p = sys.argv[1]; t = open(p, encoding="utf-8").read()
open(p, "w", encoding="utf-8").write(t.replace("platform: smartstore\n", "platform: smartstore\ncategory: health_food\n", 1))
PY
python3 "$SCRIPTS/check_cuts.py" "$HD" --json >"$HD/.h.json" 2>/dev/null
if py -c "import json,sys;d=json.load(open(sys.argv[1]));sys.exit(0 if 'health_food' in d['category'] and d['platform']=='smartstore' else 1)" "$HD/.h.json" 2>/dev/null; then
  ok "check_cuts.py: --category/--platform 없으면 cuts.md 헤더 사용"
else
  bad "check_cuts.py 헤더 폴백" "$(head -c 200 "$HD/.h.json")"
fi
py - "$HD/cuts.md" <<'PY'
import sys
p = sys.argv[1]; t = open(p, encoding="utf-8").read()
open(p, "w", encoding="utf-8").write(t.replace("headline: 풍기골|홍삼 데일리스틱\n", "headline: 풍기골|홍삼 데일리스틱\nfootnote: [자료 필요: 이미지 컷 각주]\n", 1))
PY
cat > "$HD/legal.md" <<'MD'
# 파일 제목은 숨긴다

> 시안 안내 [자료 필요: 안내 근거]

## 배송·교환·환불
- [자료 필요: 배송 정책]

| 항목 | 내용 |
|---|---|
| 제조국 | [자료 필요: 제조국] |
MD
python3 "$SCRIPTS/assemble_html.py" "$HD" --platform smartstore >"$HD/.asm.json" 2>/dev/null
if py - "$HD/.asm.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
want = {"[자료 필요: 이미지 컷 각주]", "[자료 필요: 안내 근거]", "[자료 필요: 배송 정책]", "[자료 필요: 제조국]"}
sys.exit(0 if want <= set(d["placeholders"]) else 1)
PY
then
  ok "assemble_html.py: 이미지 컷·legal 인용·불릿·표의 플레이스홀더까지 집계"
else
  bad "assemble_html.py 플레이스홀더 집계" "$(head -c 300 "$HD/.asm.json")"
fi
if grep -q "<blockquote>" "$HD/index.html" && ! grep -q "파일 제목은 숨긴다" "$HD/index.html" && ! grep -q "&gt; 시안" "$HD/index.html"; then
  ok "assemble_html.py: legal 서두 '# 제목' 숨김, '> ' 안내문은 blockquote"
else
  bad "assemble_html.py legal 서두" "index.html에 제목·'>' 기호가 남았거나 blockquote 없음"
fi

echo "[자리표시 차단 체크리스트 · 리뷰 스탬프 · --final]"
if py - "$HD/qa/placeholders.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
labels = {i["label"]: i for i in d["items"]}
ok = d["unique"] == len(d["items"]) and d["total"] >= d["unique"] and "제조국" in labels \
    and "legal:배송·교환·환불" in labels["배송 정책"]["locations"] and "C01.footnote" in labels["이미지 컷 각주"]["locations"]
sys.exit(0 if ok else 1)
PY
then
  ok "assemble_html.py: qa/placeholders.json 자료별 묶음·위치 기록"
else
  bad "placeholders 체크리스트" "$(head -c 300 "$HD/qa/placeholders.json")"
fi
printf '\n## 테스트\n| 라벨없음 | [자료 필요] |\n' >>"$HD/legal.md"
printf '\n- 보관방법: 서늘한 곳\n' >>"$HD/raw-input.md"
printf '| 보관방법 | [자료 필요: 보관방법] |\n| 사용량 | [자료 필요: 1회 보관방법용량] |\n' >>"$HD/legal.md"
python3 "$SCRIPTS/assemble_html.py" "$HD" >"$HD/.asm2.json" 2>/dev/null
if py -c "import json,sys;d=json.load(open(sys.argv[1]));sys.exit(0 if d['fillable_from_input']==['보관방법'] else 1)" "$HD/.asm2.json" \
   && grep -q '라벨없음 (legal:테스트 / 라벨없음)' "$HD/qa/placeholders.md"; then
  ok "assemble_html.py: 원자료 '- 항목: 값'과 같은 이름만 fill 후보, 라벨 없는 자리표시는 표 행 이름"
else
  bad "fill 후보·표 행 이름" "$(grep -A3 fillable "$HD/.asm2.json" | tr -d '\n')"
fi
if python3 "$SCRIPTS/assemble_html.py" "$HD" --final >/dev/null 2>"$HD/.final.err"; then
  bad "--final 차단" "자리표시·스탬프 없는데 exit 0"
elif grep -q 'BLOCKED: 자리표시' "$HD/.final.err" && grep -q 'BLOCKED: 리뷰 스탬프' "$HD/.final.err"; then
  ok "--final: 자리표시 남음·리뷰 스탬프 없음 → BLOCKED exit 1"
else
  bad "--final 차단 사유" "$(cat "$HD/.final.err")"
fi
FN="$TMP/final-ok"; cp -R "$EXAMPLES/punggi-red-ginseng-stick" "$FN"
py - "$FN" <<'PY'
import re, sys
for f in ("cuts.md", "legal.md"):
    p = f"{sys.argv[1]}/{f}"; t = open(p, encoding="utf-8").read()
    open(p, "w", encoding="utf-8").write(re.sub(r"\[(자료 필요|선택|이미지 생성 실패)[^\]]*\]", "확인됨", t))
PY
mkdir -p "$FN/qa"; printf '# 규제 심사관\n위반 0\nVERDICT: PASS\n' >"$FN/qa/sim-review-r1-regulator.md"
if python3 "$SCRIPTS/review_stamp.py" "$FN" verify >/dev/null 2>&1; then bad "review_stamp 스탬프 없음" "exit 0"; else ok "review_stamp verify: 스탬프 없으면 exit 1"; fi
printf 'no verdict\n' >"$FN/qa/empty.md"
python3 "$SCRIPTS/review_stamp.py" "$FN" record --review qa/empty.md >/dev/null 2>&1 \
  && bad "review_stamp record" "VERDICT 없는 파일에 스탬프" || ok "review_stamp record: VERDICT 없는 파일 거부"
python3 "$SCRIPTS/review_stamp.py" "$FN" record --review qa/sim-review-r1-regulator.md >/dev/null
if python3 "$SCRIPTS/assemble_html.py" "$FN" --final >/dev/null 2>"$FN/.f.err"; then
  ok "--final: 자리표시 0 + 스탬프 일치 → exit 0"
else
  bad "--final 통과 케이스" "$(cat "$FN/.f.err")"
fi
sed -i.bak 's#^image: images/c02.png#image: images/c02.jpg#' "$FN/cuts.md"
python3 "$SCRIPTS/review_stamp.py" "$FN" verify >/dev/null && ok "review_stamp: image: 줄 변경은 카피 변경이 아니다" || bad "review_stamp image 무시" "$(python3 "$SCRIPTS/review_stamp.py" "$FN" verify)"
mv "$FN/cuts.md.bak" "$FN/cuts.md"
py - "$FN" <<'PY'
import re, sys
p = f"{sys.argv[1]}/cuts.md"; t = open(p, encoding="utf-8").read()
m = re.search(r"^## C03.*?^headline: ([^\n]*)$", t, re.M | re.S)
open(p, "w", encoding="utf-8").write(t[:m.start(1)] + m.group(1) + "요" + t[m.end(1):])
open(f"{sys.argv[1]}/legal.md", "a", encoding="utf-8").write("\n- 사용자 선택 반영 문장\n")
PY
out=$(python3 "$SCRIPTS/review_stamp.py" "$FN" verify); rc=$?
if [ $rc -eq 1 ] && printf '%s' "$out" | grep -q '바뀜 C03' && printf '%s' "$out" | grep -q 'legal:'; then
  ok "review_stamp verify: 리뷰 뒤 바뀐 컷·legal 섹션만 짚고 exit 1"
else
  bad "review_stamp 변경 탐지" "rc=$rc $out"
fi
python3 "$SCRIPTS/assemble_html.py" "$FN" --final >/dev/null 2>"$FN/.f2.err" \
  && bad "--final 미리뷰 변경" "exit 0" || { grep -q 'BLOCKED: 리뷰 스탬프: 바뀜 C03' "$FN/.f2.err" && ok "--final: 리뷰 뒤 수정이 있으면 BLOCKED" || bad "--final 미리뷰 사유" "$(cat "$FN/.f2.err")"; }

echo "[템플릿 레이아웃 글자 크기 — image-briefs §5와 충돌 금지]"
if small=$(py - "$PLUGIN_DIR/skills/sangse/assets/cut-templates.json" <<'PY'
import json, re, sys
T = json.load(open(sys.argv[1]))["templates"]
words = r"(headline|sub|disclaimer|lines?|bullets?|title|header|kicker|label|text|caption)"
bad = []
for k, v in T.items():
    L = v.get("layout", "")
    for m in re.finditer(words + r"[^;,()]{0,40}?\(?(\d+)px", L):
        if int(m.group(2)) < 30: bad.append(f"{k}: {m.group(0)}")
    for m in re.finditer(r"\bthin (sub|kicker|body)|grey (disclaimer|text|body)", L):
        bad.append(f"{k}: {m.group(0)}")
print("; ".join(bad)); sys.exit(1 if bad else 0)
PY
); then
  ok "cut-templates.json 레이아웃에 30px 미만·얇은·회색 글자 지시 없음"
else
  bad "템플릿 글자 크기" "$small"
fi

echo "[레퍼런스 수집 검증 — check_refs.py]"
RF="$TMP/refs"; mkdir -p "$RF/refs"
cat >"$RF/refs/manifest.json" <<'EOJ'
{"min_long": 1500, "pages": [
 {"n": 1, "domain": "a.example", "status": "ok", "found": 19, "images": [{"w": 1000, "h": 1000}, {"w": 1000, "h": 1000}]},
 {"n": 2, "domain": "b.example", "status": "ok", "found": 3, "images": [{"w": 1000, "h": 1000}, {"w": 800, "h": 26487}]},
 {"n": 3, "domain": "c.example", "status": "ok", "found": 0, "images": []},
 {"n": 4, "domain": "d.example", "status": "blocked:403", "images": []}
]}
EOJ
python3 "$SCRIPTS/check_refs.py" "$RF" --json >"$RF/.r.json"; rc=$?
if [ $rc -eq 0 ] && py - "$RF/.r.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); v = [p["verdict"] for p in d["pages"]]
sys.exit(0 if v == ["partial:thumbs", "detail", "partial:empty", "blocked:403"] and d["detail_pages"] == 1 and d["collector_ok"] == 3 and d["pages"][0]["saved"] == 2 and d["pages"][0]["found"] == 19 else 1)
PY
then
  ok "check_refs.py: 썸네일뿐인 ok → partial:thumbs, 긴 이미지 있어야 detail, 저장/발견 수 기록"
else
  bad "check_refs.py 판정" "rc=$rc $(head -c 300 "$RF/.r.json")"
fi
py - "$RF/refs/manifest.json" <<'PY'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["pages"] = [d["pages"][0]]; json.dump(d, open(p, "w"))
PY
python3 "$SCRIPTS/check_refs.py" "$RF" >"$RF/.r.out" 2>&1 && bad "check_refs.py 상세 0" "exit 0" \
  || { grep -q '상세 원본 0/1 (수집기 ok 1)' "$RF/.r.out" && ok "check_refs.py: 상세 원본 0이면 exit 1 + '상세 원본 0/1 (수집기 ok 1)'" || bad "check_refs.py 상세 0 보고" "$(tail -1 "$RF/.r.out")"; }

v_json=$(py -c "import json;print(json.load(open('$PLUGIN_DIR/.claude-plugin/plugin.json'))['version'])")
if grep -q "^## $v_json " "$PLUGIN_DIR/CHANGELOG.md"; then
  ok "CHANGELOG.md에 plugin.json 버전 $v_json 항목 존재"
else
  bad "CHANGELOG.md" "plugin.json 버전 $v_json 항목이 없다"
fi

echo
echo "────────────────────────────────────────"
echo "PASS $PASS / FAIL $FAIL / SKIP $SKIP"
[ "$FAIL" -eq 0 ] && { echo "ALL PASS"; exit 0; } || { echo "FAILED"; exit 1; }
