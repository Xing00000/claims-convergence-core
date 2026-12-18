"""641 筆靜態驗證。Python 3.11+，不連資料庫。
python -m pip install gherkin-official==32.2.0 pglast==8.9
python acceptance/verify.py
python acceptance/verify.py --output /tmp/claims-results
預設不產生檔案。--output 可另存逐案結果、約束輸入與模組檢查。
"""
from pathlib import Path
from decimal import Decimal as N, ROUND_HALF_UP
from collections import defaultdict, Counter
from functools import lru_cache
import json,re,sys,hashlib,csv,urllib.parse
from gherkin.parser import Parser
from gherkin.pickles.compiler import Compiler
from pglast import parse_sql, ast, get_postgresql_version
if get_postgresql_version()[0]!=18:raise RuntimeError("需要 PostgreSQL 18 解析器")
from pglast.enums import ConstrType as CT

D=Path(__file__).resolve().parent
import argparse
from contextlib import nullcontext
from io import StringIO
cli=argparse.ArgumentParser(description=__doc__)
cli.add_argument('--output',type=Path)
output=cli.parse_args().output
if output:output.mkdir(parents=True,exist_ok=True)
def report(name):
 return (output/name).open('w',encoding='utf-8-sig',newline='') if output else nullcontext(StringIO())
root=D.parent
files=dict(zip('ILRD',('insurance_claims_v0_1_9.md','life_claims_simple_v0_1_9.md','claims_rule_engine_review.md','claims_rule_definitions.md')))
docs={k:(root/v).read_text(encoding='utf-8') for k,v in files.items()}
refs={'GW': ['Auto Body', 'lineItems', 'payees', 'Supplement'], 'GR': ['one coverage', 'one claimant', 'auto repair'], 'GM': ['multicurrency', 'claim currency', 'reserve currency'], 'GH': ['history-events', 'CustomHistory'], 'GP': ['GET /policy/v1/policies'], 'FI': ['Disability Insurance', 'Absence'], 'DC': ['Reserve', 'payments', 'audit trails'], 'OM': ['Expense Payment', 'Loss Payment', 'Expense Reserve', 'Expense Recovery', 'Loss Payee'], 'CM': ['line or claim level adjustment', 'CARC'], 'FH': ['Claim.item 0..*', 'Claim.item.encounter 0..*', 'Claim.item.net 0..1', 'Claim.payee 0..1'], 'FR': ['ClaimResponse.item.adjudication 1..*', 'ClaimResponse.payment 0..1'], 'FP': ['PaymentReconciliation.detail 0..*', 'PaymentReconciliation.detail.payee 0..1', 'PaymentReconciliation.detail.amount 0..1', 'PaymentReconciliation.detail.response 0..1']}
def require(b,msg):
 if not b:raise ValueError(msg)
checks={}
rules="""# 代碼 對照來源 必要表.欄位、外鍵(>)、SQL字串(~)及禁止條件(!)｜另須證實的行為
policy GW policy_coverages>policies policy_coverages.component_kind coverage_benefits>policy_coverages claim_review_units.benefit_ref|不同保障及項次的適用性
term GW coverage_terms.valid_until coverage_amounts>coverage_terms run_coverage_terms coverage_effectivity|效期邊界及追溯批改
plan GW benefit_plan_versions coverage_plan_selections plan_benefit_terms|計畫及單位換算
group FI organizations group_enrollments group_coverage_units member_eligibility run_group_basis|個別成員資格與權益
id GW party_identifiers persons identity_reviews identity_review_evidence|重號及人工歸戶
obj OM insured_subjects subject_parties subject_properties coverage_subjects|保障與標的一致
incident OM incidents incident_revisions revision_causes revision_evidence run_incidents|採用哪一版事故及多因
item GW submission_items item_review_units claim_review_units.occurrence_ref coverage_benefits.benefit_ref|漏審及錯派
due FI benefit_due_events survival_checks decision_survival|無事故到期及生存認定
death OM death_findings death_finding_evidence decision_deaths decision_causes.finding_code ~PROXIMATE ~EXCLUDED ~adopt76|死亡版本、證據時序及近因採信
diagnosis FH diagnosis_versions diagnosis_sources assessment_diagnoses benefit_eligibility_assessments.result_code|診斷與各條款認定分離
assess FI assessment_cases assessment_relations.relation_type run_assessments benefit_eligibility_assessments.effective_on|同日多次認定、差額及採用版
dis FI functional_findings decision_findings qualification_intervals benefit_eligibility_periods|失能程度、持續期間及復工
metric FH assessment_metrics assessment_results assessment_observations|量表門檻與單位
stay FH medical_encounters.encounter_type ward_segments item_stays benefit_event_encounters|住院合併條件與日數
surgery FH procedures procedure_sites procedure_sessions assessment_procedures|同場同部位與限次
period OM incident_windows benefit_event_groups run_event_groups benefit_event_incidents|事故時間窗與群組
elect FH benefit_elections election_scopes run_elections|互斥、撤回及併發
calc FH calculation_items.amount calculation_steps step_operands run_basis_dates claim_decisions.cash_entitlement|金額與運算次序
award GW award_requirements run_award_bases coverage_amounts.amount ~award75|上限或倍數的條款依據
exp GW expense_documents.issuer_party_id expense_lines.line_amount expense_allocations>expense_lines item_expenses>expense_lines run_expenses>expense_allocations run_expenses.split_no ~expense82 ~Duplicate_reimbursement !run_expenses.encounter_id !expense_lines.reported_care_code|原始支出、合法性及同池重複
proof FH change_sources>evidence_records h_expense_documents run_evidence ~v_expense_evidence|原件真偽及正本資格
med FH expense_encounters>expense_allocations expense_encounters>medical_encounters h_expense_encounters ~v_receipt_care|就醫實際配對與混合分類
loss OM losses review_unit_losses item_losses decision_losses.assessed_amount loss_assessment_evidence|估損與核賠基礎
repair GW expense_losses>expense_allocations expense_losses>losses h_expense_losses|費用歸屬及損失版本
liab OM liability_shares liability_demands unit_demands affected_parties|責任比例、先賠及追償
legal OM legal_matters legal_acts legal_mandates claims_made_terms|追溯期、通知及代理權
ded FH deductible_accounts deductible_terms run_deductibles|扣除次序、自負額累計
other FH other_insurance_payments other_payment_expenses run_payment_expenses.split_no run_other_payments|他保是否實付及沖回
share OM coordination_shares other_insurance_coverages benefit_coordination_rules|順位及同順位比例
hold GW limit_holds hold_assignments limit_hold_events ~CLM78|保留轉正及取消
family FI limit_memberships run_memberships limit_scopes|家庭或團體成員有效期
limit GW limit_accounts run_limits limit_movements.delta_amount limit_bases|累計、跨年及併發限額
restore GW coverage_amount_movements coverage_amounts ~v_coverage_balances|復額及耗用時點
mort OM mortgage_rules mortgage_findings mortgage_proofs security_interests priority_settlements|受償順序與上限
prior FH calculation_prior_awards benefit_dependencies|跨項扣減、先賠互斥
event GW claim_events.occurred_at review_unit_events ~RECEIVED ~OPENED|事件時序與結案條件
doc FH document_requirements completeness_assessments claim_deadlines.due_on requirement_evidence|各受益人文件及付款期限
interest GW late_interest_calculations interest_segments interest_suspensions late_interest_decisions|起息、停息及重新分段
decision FH claim_decisions.prior_decision_id decision_seals run_reviews rule_conclusions|覆核分權與逐項准駁
review GW review_cases review_decisions review_outcomes decision_notices|申覆與送達責任
version GH fact_changes.recorded_at fact_changes.effective_on run_fact_changes run_archives run_visibility ~run_visible79|當時可見性及完整重播
impact GH ~v_impacted_units23 ~v_change_paths22 change_scopes|遲到資料與未曾採用的關聯
split GW allocation_decisions.claim_decision_id beneficiary_findings benefit_allocations.beneficiary_id allocation_seals|新舊受益權、分期及守恆
ratio GW beneficiary_designation_members allocation_terms beneficiary_shares allocation_override_evidence ~shares71|順位、比例及尾差
recipient GW benefit_recipient_assignments benefit_recipients.party_id recipient_evidence instruction_lines>benefit_recipients ~v_recipient_benefits ~bind_recipient81|代理憑證、改派及未付額
inst FI benefit_installments installment_events period_rights benefit_obligations|分期存續與停付
waiver FI premium_waivers waiver_events awarded_benefits|豁免期間與非現金履行
fund OM fund_redemptions.units fund_redemptions.valuation_on contract_value_records|淨值與贖回核對
offset GW offset_debts offset_applications decision_offsets settlement_adjustments|債權順位與未付沖減
settle GW settlements settlement_items settlement_authorizations|結算快照與扣項授權
pay GW payment_instructions instruction_lines payout_lines payouts payment_events|預占、超付及重送
request GW payment_requests payment_request_sources payment_result_events ~v_payee_benefits ~v_request_export ~match73|兩庫送達、回報順序與冪等
finance GW payables payable_lines disbursements payable_events journal_entries journal_lines ~v_payee_purposes|跨庫對帳及入帳凍結
refund GW payment_returns payment_return_lines payout_reversals|退匯拆分與原行對應
recover OM decision_recoveries recovery_sources recovery_receipts recovery_applications|追回與更正區別
reserve GR claim_reserve_lines reserve_movements reserve_reversals reserve_batches reserve_receipts|準備金授權及整批回報
rule FH model_versions decision_tables decision_rows nodes bindings|規則語意與輸出
source GH rule_benefit_inputs run_benefit_sources decision_covered_items run_covered_items|跨決定實際涵蓋款次
received GH receipt_versions receipt_payout_lines run_received_amounts|受領金額與核定額的差異
scope GH run_check_scopes run_scope_facts run_other_coverages|未命中範圍及更正反查
fx GM fx_confirmations run_expenses.rate_on run_expenses>run_evidence ~z.currency_code<>claim_ccy|逐行換算及原幣控額
pet FH encounter_objects run_object_dates|非人身就醫與契約範圍
joint GW joint_instruments instrument_copayees ~v_named_payees21|聯名收款防止重計
transfer OM entitlement_transfers period_rights|未領權利移轉

"""
for x in rules.splitlines():
 if not x.strip() or x.startswith('#'):continue
 a,b=x.split('|');k,src,*tests=a.split()
 require(k not in checks and src in refs,k)
 checks[k]=(src,tests,b)
feature=(D/'claims.feature').read_text(encoding='utf-8')
require(hashlib.sha256(feature.encode()).hexdigest()=='1645013bac4a7c32359a27607b3cf55d81e0b5fe2f1cc89899479037a68a78e5','Gherkin 基準已變更，請先審查差異')
parsed=Parser().parse(feature);parsed['uri']='claims.feature'
pickles=Compiler().compile(parsed)
metadata=[json.loads(row[4:]) for row in feature.splitlines() if row.startswith('  # {')]
specs=[]
for case,meta in zip(pickles,metadata,strict=True):
 i,*labels=[tag['name'][1:] for tag in case['tags']]
 g,w,goal=[step['text'] for step in case['steps']]
 specs.append(dict({'id':i,'labels':labels,'given':g,'when':w,'then':goal,'kind':'','args':'','out':''},**meta))
def fixed(*xs):return tuple(map(N,xs))
def shares(cap,first,a,b):
 v=cap-first
 return (v*a/(a+b),v*b/(a+b))
def equal(value,n):
 a,b=divmod(value,n)
 return tuple(a+int(i<b) for i in range(int(n)))
def quake(x,y,p,d,h):
 return sum(max(0,z*p/100-d) for z in ([x+y] if h<=72 else [x,y]))
ops=dict(daily=lambda a,b,n,m:min(a,b)*min(n,m),quota=lambda n,m:max(0,m-n),best=lambda a,*v:a*max(v)/100,
 pct=lambda a,p:a*p/100,net=lambda a,*b:max(0,a-sum(b)),double=lambda rate,n:rate*(n+max(0,n-30)),
 coord=lambda a,d,b,m:max(0,min(a-max(d,b),m-d)),duplicate=lambda f,a,d:0 if f else max(0,a-d),
 merge=lambda days,n,match:int(days<=n and bool(match)),shares=shares,dis=lambda a,b,c:max(a-b,c),
 cap=lambda m,*v:min(m,sum(v)),within=lambda n,m:int(n<=m),advance=lambda a,b,c:(a-b*c,b*c),
 under=lambda a,p,d:max(0,a*p/100-d),reinstate=lambda a,b,c,d:min(c,a-b+d),quake=quake,
 priority=lambda a,b:(min(a,b),max(0,a-b)),rent=lambda a,b,c,d:min(d,a+min(b,c)),threshold=lambda a,p,x:int(x>=a*p/100),
 over=lambda a,*v:max(0,sum(v)-a),sum=lambda *v:sum(v),multiply=lambda a,b:a*b,equal=equal,
 family=lambda a,b,c,d,x:max(0,min(a-b,c-d,x)),interest=lambda a,p,n,b:(a*p*n/100/b).quantize(N('0.0001'),rounding=ROUND_HALF_UP),
 below=lambda a,b,v:v if a<b else 0,credit=lambda a,b,p:max(0,a-b)*p/100,higher=max)


# Only parsed DDL nodes, never SQL execution. Keep document coordinates for every witness.
def blocks(k):
 return [(m[1],docs[k].count('\n',0,m.start(1))+1) for m in re.finditer(r'```sql\n(.*?)\n```',docs[k],re.S)]
# PostgreSQL 18 independent UUID keys. A foreign key must never mint its target.
public_keys={('payment_instructions','instruction_id'),('payment_request_sources','request_line_id')}
inherited={('payables','request_id'),('payable_lines','request_line_id')}
def verify_uuid_defaults(table):
 name=table.relation.relname
 columns={};primary=[];foreign=set();defaults={}
 for field in table.tableElts:
  column=isinstance(field,ast.ColumnDef)
  if column:columns[field.colname]=field
  for rule in (field.constraints or ()) if column else [field]:
   if rule.contype==CT.CONSTR_PRIMARY:
    primary=[v.sval for v in rule.keys] if rule.keys else [field.colname]
   if rule.contype==CT.CONSTR_FOREIGN:
    foreign.update([v.sval for v in rule.fk_attrs] if rule.fk_attrs else [field.colname])
   if rule.contype==CT.CONSTR_DEFAULT:defaults[field.colname]=rule.raw_expr
 counts=Counter()
 for key,field in columns.items():
  if field.typeName.names[-1].sval!='uuid':continue
  expected=None
  if primary==[key] and key not in foreign and (name,key) not in inherited:
   expected='uuidv4' if (name,key) in public_keys else 'uuidv7'
  expr=defaults.get(key)
  if expected is None:
   require(expr is None,(name,key,'must inherit or supply key'))
  else:
   require(isinstance(expr,ast.FuncCall) and [v.sval for v in expr.funcname]==[expected] and not expr.args,(name,key,expected))
   counts[expected]+=1
 return counts

catalogs={}
uuid_counts=defaultdict(Counter)
for k in 'ILRD':
 tables={}; loc={};fks=defaultdict(set);cols=defaultdict(set);pk={};literals={}
 for sql,ln in (blocks(k)[-2:] if k in 'IL' else blocks(k)):
  for nd in parse_sql(sql):
   o=nd.stmt
   if not isinstance(o,ast.CreateStmt):continue
   uuid_counts[k].update(verify_uuid_defaults(o))
   nm=o.relation.relname
   start=re.search(r'(?im)^create table (?:\w+\.)?'+nm+r' \(',sql)
   require(start,nm)
   loc[nm]=k+str(ln+sql.count('\n',0,start.start()))
   tables[nm]=sql[start.start():sql.index(';',start.start())]
   for c in o.tableElts:
    col=isinstance(c,ast.ColumnDef)
    if col:cols[nm].add(c.colname)
    for cons in (c.constraints or ()) if col else [c]:
     if cons.contype==CT.CONSTR_FOREIGN:
      fks[nm].add(cons.pktable.relname)
     if cons.contype==CT.CONSTR_PRIMARY:pk[nm]=tuple(z.sval for z in cons.keys) if cons.keys else (c.colname,)
  for i,line in enumerate(sql.splitlines(),ln):
   if not line.strip().startswith('--'):literals[k+str(i)]=line
 catalogs[k]=tables,loc,fks,cols,pk,literals
for k,internal,public in [('I',85,2),('L',72,2),('R',1,0),('D',1,0)]:
 require(uuid_counts[k]==Counter(uuidv7=internal,uuidv4=public),(k,uuid_counts[k]))
 print(k,'UUID defaults',dict(uuid_counts[k]))
@lru_cache(None)
def probe(k,token):
 if token.startswith('~'):
  q=token[1:]
  hit=next((i for i,x in catalogs[k][-1].items() if q in x or q.replace('_',' ') in x),None)
  return hit
 neg=token.startswith('!');token=token.lstrip('!')
 n=re.split('[.>]',token)[0]
 for src in (k,'R','D'):
  tables,loc,fks,cols,pk,_=catalogs[src]
  if n not in tables:continue
  ok=token.split('>')[1] in fks[n] if '>' in token else token.split('.')[1] in cols[n] if '.' in token else bool(cols[n])
  return loc[n] if bool(ok)!=neg else None
 return None
def partners(groups):
 codes=[]
 for k in groups:
  codes.append(checks[k][0])
  if k in ('policy','term','plan','group'):codes+=['GP']
  if k in ('request','recipient','pay','refund','finance','joint','split','ratio'):codes+=['FP','DC']
  if k in ('med','exp','repair','other','calc','decision'):codes+=['FH','FR','CM']
  if k in ('loss','repair','exp','reserve','liab','legal'):codes+=['OM','GR','GW']
  if k=='dis':codes+=['FI']
  if k in ('interest','event','review','decision'):codes+=['GH']
 return list(dict.fromkeys(codes))
def business(s):
 if not s['kind']:return '待驗'
 out=ops[s['kind']](*fixed(*s['args'].split()))
 actual=fixed(*out) if isinstance(out,tuple) else fixed(out)
 require(actual==fixed(*s['out'].split()),(s['id'],actual))
 return ' '.join(map(str,actual))
from pglast import parse_plpgsql
guards={}
for k in 'IL':
 q=docs[k]
 for m in re.finditer(r'(?ms)^create function (?:\w+\.)?(\w+)\(.*?\$\$;',q):
  guards[k,m[1]]=m[0],q.count('\n',0,m.start())+1
bindings="""policy:check_review_unit_policy term:verify_contract12 plan:check_run_context group:check_group_basis id:person80 obj:check_subject_subtype incident:check_run_context item:check_completion due:check_run_context death:adopt76 diagnosis:review7 assess:review7 dis:review7 metric:medical_basis22 stay:medical_basis22 surgery:session_check15 period:check_event_members13 elect:verify13 calc:reconcile_decision award:award75 exp:expense82 proof:project22 med:expense82 loss:inspect_seal repair:expense82 liab:check_pc18 legal:check_scope20 ded:guard_deductible18 other:check_expenses15 share:coordinate11 hold:hold78 family:member78 limit:check_limits restore:check_movement13 mort:mortgage_check15 prior:coordinate11 event:open77 doc:check_run_context interest:check_interest7 decision:review7 review:verify_review version:verify22 impact:check_impact22 split:shares71 ratio:shares71 recipient:assign81 inst:installment_payable waiver:verify_effect13 fund:verify_effect13 offset:check_direction settle:check_settlement14 pay:payment_guard request:submit72 finance:guard_payable refund:guard_returns15 recover:check_direction reserve:reserve21 rule:protect_rule17 source:check_inputs23 received:check_inputs23 scope:check_inputs23 fx:expense82 pet:vet83 joint:joint21 transfer:transfer14"""
binding=dict(a.split(':') for a in bindings.split())
require(binding.keys()==checks.keys(),'missing family')
def extra(s,k):
 i=s['id']; a=set(s['labels']); cases={}
 if a&{'fx','exp'}:
  cases['FX']={'expense82':['i.item_id=e.expense_item_id','z.currency_code<>claim_ccy','e.expense_rate is null','fx.received_at<=rr.knowledge_at','newer.replaces_split=e.split_no'],
   'review7':['sum(coalesce(converted_amount,recognized))'],'check_expenses15':['s.recognized<=q.converted_amount']}
  cases['DOC']={'project22':['h.external_key=new.external_key','h.issuer_party_id=new.issuer_party_id','h.receipt_ref<>new.receipt_ref']}
  cases['COR']={'check_expenses':['nxt.replaces_split=g.split_no'],'inspect_seal':['n.replaces_split=y.split_no','y.pool_ref=x.pool_ref)>l.line_amount']}
 if 'recipient' in a:
  cases['REV']={'assign81':['if new.suspended then','a.in_transit<>0 and not new.suspended','suspended assignment cannot designate recipients','recipient amounts must cover'],
    'bind_recipient81':['b.is_current and b.reconciled'],'submit72':['not b.is_current']}
 if 'pet' in a:
  cases['PET']={'vet83':['o.subject_id=subject_key','o.evidence_id','v.care_encounter_id=m.encounter_id','ps.encounter_id=m.encounter_id'],
   'check_run_context':["claim.vet83(r.run_id,e.subject_id,p.incident_party_id,'E',m.encounter_id)"],'review7':['p.incident_party_id,y.kind,y.fact_key']}
 if 'repair' in a:
  cases['LOSS']={'expense82':['ie.item_id=e.expense_item_id','join h_item_losses il using(item_id)','il.loss_id=x.loss_id','k.used_on=a.used_on and k.change_id=need.id','cur.review_unit_id=unit_key']}
 if i in ['B118','B119']:
  require('只有傷者的費用' not in docs[k] and '費用憑證、功能認定及身故僅引用自然人' not in docs[k] and '倉庫維修發票與傷者實支共用費用行' in docs[k],i)
  cases['TEXT']={'expense82':['join item_losses live']}
 if k=='L' and 'group' in a:
  cases['GROUP']={'check_group_basis':['x.party_id = e.insured_id','a.party_id = e.member_id','e.recorded_at <= r.knowledge_at','c.recorded_at > e.recorded_at','a.valid_from <= run_day']}
 if k=='L' and a&{'dis','due'}:
  cases['LIFE']={'life83':["q.check_scope in ('DECISION','BOTH')","q.check_scope in ('INSTALLMENT','BOTH')",'c.as_of_date<>i.entitlement_on','c.checked_at>ctx.knowledge_at','c.party_id<>ctx.party_id','e.received_at<=c.checked_at']}
 return cases

# Remove one required AST fact per positive probe. Cache is cleared before re-evaluating.
def remove(k,token,v):
 src=v[0]; tables,loc,fks,cols,pk,lits=catalogs[src]
 if token.startswith('~'):return False
 n=re.split('[.>]',token)[0]
 if '>' in token:bag,key=fks[n],token.split('>')[1]
 elif '.' in token:bag,key=cols[n],token.split('.')[1]
 else:bag,key=tables,n
 old=bag.pop(key) if isinstance(bag,dict) else bag.remove(key)
 try:
  return probe.__wrapped__(k,token) is None
 finally:
  if isinstance(bag,dict):bag[key]=old
  else:bag.add(key)
negative=Counter(); chosen=Counter()

ledger=[];detail=[];counts=Counter();seen=set();coverage=Counter()
for scenario,s in zip(pickles,specs):
 i=s['id']
 require([x['text'] for x in scenario['steps']]==[s['given'],s['when'],s['then']],i)
 require([x['name'][1:] for x in scenario['tags']]==[i]+s['labels'],i)
 require(i not in seen and len(scenario['steps'])==3,i);seen.add(i)
 result=business(s)
 codes=partners(s['labels'])
 require(all(c in refs and refs[c] for c in codes),i)
 for k in s['scope']:
  tkn=list(dict.fromkeys(t for x in s['labels'] for t in checks[x][1]))
  if k=='L':
   alt={'functional_findings':['benefit_checks.criterion_ref','benefit_checks.result_code','check_evidence>benefit_checks'],'decision_findings':['decision_checks>benefit_checks','decision_checks.basis_role'],'survival_checks':['benefit_checks.as_of_date','check_evidence>benefit_checks'],'decision_survival':['decision_checks>benefit_checks','installment_checks>benefit_checks'],'member_eligibility':['run_group_basis>group_enrollments','run_group_basis.exclusion_reason']}
   tkn=list(dict.fromkeys(t for a in tkn for t in alt.get(a,[a])))
  if s['given'] in ('PROGRESSION','CORRECTION','REVOCATION','CONFIRMATION','REASSESSMENT','COMPARISON'):tkn+=['~'+s['given']]
  if 'exp' in s['labels']:tkn+=['run_expenses>submission_items','run_expenses.expense_item_id','expense_documents.external_key','expense_allocations.replaces_split','run_expenses.expense_rate','run_expenses>run_evidence','h_expense_documents.external_key']
  if 'recipient' in s['labels']:tkn+=['benefit_recipient_assignments.suspended']
  if 'pet' in s['labels']:tkn+=['diagnosis_versions.care_encounter_id','h_assessments.care_encounter_id']
  if 'repair' in s['labels']:tkn+=['h_item_losses.loss_id','h_item_losses.item_id']
  if k=='L' and set(s['labels'])&{'due','dis'}:tkn+=['benefit_criteria.check_scope','benefit_checks>criterion_outcomes']
  for group,token in [('exp','run_expenses.converted_amount'),('award','run_award_bases.award_cap'),('reserve','reserve_conversions.target_amount'),('request','payment_request_sources.line_amount'),('calc','claim_calculations.suggested_amount')]:
   if group in s['labels']:tkn.append(token)
  hits={t:probe(k,t) for t in tkn}
  require(all(hits.values()),(i,k,[x for x in hits if not hits[x]]))
  neg=[]
  for t,v in hits.items():
   if t.startswith(('!','~')):continue
   require(remove(k,t,v),(k,i,t))
   neg.append(t)
  targets=extra(s,k)
  guards_seen={}
  for g in s['labels']:
   name=binding[g]
   body,ln=guards[k,name]
   guards_seen[name]=k+str(ln)
  for code,tests in targets.items():
   chosen[code]+=1
   for fn,need in tests.items():
    body,ln=guards[k,fn]; guards_seen[fn]=k+str(ln)
    for witness in need:
     require(witness in body,(i,k,fn,witness))
  if not neg:
   for t in tkn:
    if t.startswith('~'):
     lines=catalogs[k][-1]; save=lines.copy()
     try:
      for key in list(lines):
       if t[1:] in lines[key] or t[1:].replace('_',' ') in lines[key]:del lines[key]
      require(probe.__wrapped__(k,t) is None,(i,t))
      neg.append(t)
     finally:lines.clear();lines.update(save)
  require(neg,(i,k))
  if s['kind']:
   bad=dict(s,out=' '.join(str(N(z)+1) for z in s['out'].split()))
   try:business(bad)
   except ValueError:pass
   else:raise ValueError(('bad oracle',i))
  negative[k]+=len(neg)
  ext=any(v.startswith(('R','D')) for v in hits.values())
  counts[k,ext]+=1
  detail.append([i,k,s['source'],s['given'],s['when'],s['then'],'+'.join(s['labels']),'含規則擴充' if ext else '主模型',' '.join(x+'@'+v for x,v in hits.items()),' '.join(x+'@'+v for x,v in guards_seen.items()),','.join(targets),' '.join(neg),len(neg),s['kind'],s['args'],s['out'],result,'未執行資料庫','、'.join(checks[g][2] for g in s['labels'])])
require(len(specs)==len(seen)==641 and len(detail)==800 and sum(bool(s['kind']) for s in specs)==97,counts)
with report('results.csv') as f:
 w=csv.writer(f);w.writerow('情境 版本 原始來源 前提 操作 預期 群組 必要結構 證據定位 相關函式 修正檢查 逐一移除後均偵測 移除次數 演算 輸入 預期值 試算值 端到端 仍待驗證'.split());w.writerows(detail)
print('Gherkin',len(seen),'scopes',counts,'mutations',negative,'checks',chosen)

# Inspect real SQL CHECK expressions using a small three-valued interpreter.
# No SQL sent to a server. Reject unsupported forms instead of guessing.
from itertools import product
from decimal import Decimal
import operator
def value(n,row):
 if isinstance(n,ast.ColumnRef):return row[n.fields[-1].sval]
 if isinstance(n,ast.A_Const):
  x=n.val
  return x.ival if isinstance(x,ast.Integer) else x.sval if isinstance(x,ast.String) else x.boolval
 if isinstance(n,ast.TypeCast):
  x=value(n.arg,row)
  if x=='NaN':return Decimal('Infinity') # PostgreSQL numeric NaN sorts above finite cases used here
  raise ValueError(n)
 if isinstance(n,ast.NullTest):
  return (value(n.arg,row) is None) == (int(n.nulltesttype)==0)
 if isinstance(n,ast.BoolExpr):
  vals=[value(x,row) for x in n.args]
  if int(n.boolop)==2:return None if vals[0] is None else not vals[0]
  stop=int(n.boolop)==1
  return stop if stop in vals else None if None in vals else not stop
 if isinstance(n,ast.FuncCall):
  a=value(n.args[0],row)
  if a is None:return None
  if n.funcname[-1].sval=='isfinite':return a!='infinity'
  if n.funcname[-1].sval=='btrim':return a.strip()
 if isinstance(n,ast.A_Expr):
  a=value(n.lexpr,row)
  if a is None:return None
  if n.kind.name=='AEXPR_BETWEEN':return value(n.rexpr[0],row)<=a<=value(n.rexpr[1],row)
  if n.kind.name=='AEXPR_IN':return a in [value(x,row) for x in n.rexpr]
  b=value(n.rexpr,row)
  if b is None:return None
  return {'=':operator.eq,'<>':operator.ne,'>':operator.gt,'<':operator.lt,'>=':operator.ge,'<=':operator.le}[n.name[0].sval](a,b)
 raise ValueError(n)

def predicate(k,tab,part):
 t=parse_sql(catalogs[k][0][tab])[0].stmt
 choices=[]
 for col in t.tableElts:
  for c in (col.constraints or ()) if isinstance(col,ast.ColumnDef) else [col]:
   if c.contype==CT.CONSTR_CHECK and all(x in str(c.raw_expr) for x in part.split('+')):choices.append(c.raw_expr)
 require(len(choices)==1,(k,tab,part,len(choices)))
 return lambda **row:value(choices[0],row) is not False

for k in 'IL':
 sql=blocks(k)[-1][0]
 for banned in (r'\b(?:round|div|mod|power|gcd)\s*\(',r'\*\s*(?:r\.maximum_factor|expense_rate|f\.rate)',r'insert into payment_request_sources',r'gross\s*-\s*prior_total',r'paid_on\s*\+\s*m\.proof_days'):
  require(not re.search(banned,sql,re.I),(k,banned))
 for expected in ('r.suggested_amount','x.award_cap into cap','s.line_amount as amount','x.target_amount','y.target_amount','BR84: missing, unexpected or mismatched service lines','BR84: service result differs from ledger'):
  require(expected in sql,(k,expected))
grid=[]
def test(k,label,p,expected,**args):
 got=p(**args)
 require(got==expected,(label,args,expected,got))
 grid.append((k,label,json.dumps(args,ensure_ascii=False),expected,got))
for k in 'IL':
 fx=predicate(k,'run_expenses','expense_rate+rate_scale')
 for r,d,z,e in product([None,-1,0,1,32],[None,'2026-01-01','infinity'],[None,-1,0,2,4,5],[None,'proof']):
  ok=all(x is None for x in [r,d,z,e]) or (r in (1,32) and d=='2026-01-01' and z in (0,2,4) and e=='proof')
  test(k,'B074/B075 匯率欄組',fx,ok,expense_rate=r,rate_on=d,rate_scale=z,rate_evidence_id=e)
 rev=predicate(k,'benefit_recipient_assignments','suspended')
 for flag,prev,reason in product([True,False],[None,'old'],[None,'',' ','撤銷']):
  test(k,'B080 停領附加條件',rev,not flag or (prev=='old' and reason=='撤銷'),suspended=flag,prior_assignment_id=prev,reason=reason)
 cor=predicate(k,'expense_allocations','replacement_reason')
 for prev,why in product([None,1,2,3],[None,' ','修正']):
  test(k,'B073 前序與更正理由',cor,(prev is None and why is None) or (prev==1 and why=='修正'),replaces_split=prev,split_no=2,replacement_reason=why)
 amount=predicate(k,'expense_allocations','amount+replaces_split')
 for prev,n in product([None,1],[-1,0,7500]):
  test(k,'B073 零額撤回',amount,n>0 or (n==0 and prev==1),amount=n,replaces_split=prev)
 doc=predicate(k,'expense_documents','external_key')
 for token in ('',' ',' T1','T1','T1 '):
  test(k,'B072 正規原件鍵',doc,token=='T1',external_key=token)
with report('predicates.csv') as f:
 w=csv.writer(f);w.writerow(['版本','單一約束','輸入','期望允許','實際允許']);w.writerows(grid)
print('CHECK truth table',len(grid))
from pathlib import Path
from itertools import combinations
from uuid import UUID
from pglast import parser,parse_plpgsql
import re
def build_I(ddl, disabled=(), approved_rules=()):
    """回傳全新資料庫用 SQL 文字。無資料庫或網路操作。"""
    off=set(disabled)
    if not off: return ddl
    blocks=re.compile(r'^-- @module (\w+)\ncreate table (\w+)\.(\w+) \(\n([\s\S]*?)^\);\n',re.M)
    available={m[1] for m in blocks.finditer(ddl)}
    if off-available: raise ValueError('未知或本版沒有的模組')
    gone={m[3]:m[4] for m in blocks.finditer(ddl) if m[1] in off}
    for block in blocks.finditer(ddl):
        if block[3]=='encounter_objects' and 'loss' in off:
            gone[block[3]]=block[4]
    sql=blocks.sub(lambda m:'' if m[3] in gone else m[0],ddl)
    if 'loss' in off:
        sql=re.sub(r'(?m)^-- (?:6p|9p|10p|19p) .*\n','',sql)
        sql=re.sub(r'(?ms)^-- BEGIN LOSS18.*?^-- END LOSS18\n','',sql)
    if 'reserves' in off:
        sql=re.sub(r'(?ms)^-- BEGIN RES21.*?^-- END RES21\n','',sql)
        sql=re.sub(r'(?m)^-- 13b .*\n','',sql)
    if 'medical' in off:
        sql=re.sub(r'(?ms)^-- BEGIN MED22.*?^-- END MED22\n','',sql)
    if off & {'medical','loss'}:
        sql=re.sub(r'(?ms)^-- BEGIN OBJECT15.*?^-- END OBJECT15\n','',sql)
    def adapter(m):
        if m[1] not in gone: return m[0]
        fields=re.findall(r'^ +(\w+) +(uuid|text|integer|bigint|boolean|timestamptz|date|time|numeric\(\d+, *\d+\))(?= |,|\n|$)',gone[m[1]],re.M)
        if not fields: raise ValueError(m[1])
        return 'create view opt_api.'+m[1]+' with (security_invoker=true) as select '+', '.join(
            'null::'+ty+' as '+col for col,ty in fields)+' where false;'
    sql=re.sub(r'^create view opt_api\.(\w+) .*?;$',adapter,sql,flags=re.M)
    sql=re.sub(r'^create (?:unique index|index|constraint trigger|trigger) [^;]*? on (\w+)\b[^;]*;\n',
               lambda m:'' if m[1] in gone else m[0],sql,flags=re.M)
    sql=re.sub(r"^ \('(\w+)','O',[^\n]*\n",lambda m:'' if m[1] in gone else m[0],sql,flags=re.M)
    sql=sql.replace(",\n ) as manifest","\n ) as manifest")
    if set(gone).intersection(re.findall(r'\breferences (\w+)',sql)): raise ValueError('仍有外鍵引用停用表')
    rules=sorted({str(UUID(str(x))) for x in approved_rules})
    permitted='rule_version_id in ('+', '.join("'"+x+"'" for x in rules)+')' if rules else 'false'
    guards=['alter table adjudication.claim_calculations add constraint approved_profile check ('+permitted+');']
    if 'coordination' in off:
        guards.append("alter table product.benefit_coordination_rules add check (mode_code<>'EXCLUSIVE');")
    if 'finance' in off:
        guards+=["alter table entitlement.awarded_benefits add check (benefit_kind<>'WAIVER');",
                 "alter table settlement.settlement_adjustments add check (adjustment_code<>'OFFSET');",
                 "alter table settlement.settlement_authorizations add check (adjustment_code<>'OFFSET');"]
    return sql.rstrip().removesuffix('commit;')+'\n'+'\n'.join(guards)+'\ncommit;\n'

def build_L(ddl, disabled=(), approved_rules=()):
    """回傳全新資料庫用 SQL 文字。無資料庫或網路操作。"""
    off=set(disabled)
    if not off: return ddl
    blocks=re.compile(r'^-- @module (\w+)\ncreate table (\w+)\.(\w+) \(\n([\s\S]*?)^\);\n',re.M)
    available={m[1] for m in blocks.finditer(ddl)}
    if off-available: raise ValueError('未知或本版沒有的模組')
    gone={m[3]:m[4] for m in blocks.finditer(ddl) if m[1] in off}
    for block in blocks.finditer(ddl):
        if block[3]=='encounter_objects' and 'loss' in off:
            gone[block[3]]=block[4]
    sql=blocks.sub(lambda m:'' if m[3] in gone else m[0],ddl)
    if 'reserves' in off:
        sql=re.sub(r'(?ms)^-- BEGIN RES21.*?^-- END RES21\n','',sql)
        sql=re.sub(r'(?m)^-- 13b .*\n','',sql)
    if 'medical' in off:
        sql=re.sub(r'(?ms)^-- BEGIN MED22.*?^-- END MED22\n','',sql)
    def adapter(m):
        if m[1] not in gone: return m[0]
        fields=re.findall(r'^ +(\w+) +(uuid|text|integer|bigint|boolean|timestamptz|date|time|numeric\(\d+, *\d+\))(?= |,|\n|$)',gone[m[1]],re.M)
        if not fields: raise ValueError(m[1])
        return 'create view opt_api.'+m[1]+' with (security_invoker=true) as select '+', '.join(
            'null::'+ty+' as '+col for col,ty in fields)+' where false;'
    sql=re.sub(r'^create view opt_api\.(\w+) .*?;$',adapter,sql,flags=re.M)
    sql=re.sub(r'^create (?:unique index|index|constraint trigger|trigger) [^;]*? on (\w+)\b[^;]*;\n',
               lambda m:'' if m[1] in gone else m[0],sql,flags=re.M)
    sql=re.sub(r"^ \('(\w+)','O',[^\n]*\n",lambda m:'' if m[1] in gone else m[0],sql,flags=re.M)
    sql=sql.replace(",\n ) as manifest","\n ) as manifest")
    if set(gone).intersection(re.findall(r'\breferences (\w+)',sql)): raise ValueError('仍有外鍵引用停用表')
    rules=sorted({str(UUID(str(x))) for x in approved_rules})
    permitted='rule_version_id in ('+', '.join("'"+x+"'" for x in rules)+')' if rules else 'false'
    guards=['alter table adjudication.claim_calculations add constraint approved_profile check ('+permitted+');']
    if 'coordination' in off:
        guards.append("alter table product.benefit_coordination_rules add check (mode_code<>'EXCLUSIVE');")
    if 'finance' in off:
        guards+=["alter table entitlement.awarded_benefits add check (benefit_kind<>'WAIVER');",
                 "alter table settlement.settlement_adjustments add check (adjustment_code<>'OFFSET');",
                 "alter table settlement.settlement_authorizations add check (adjustment_code<>'OFFSET');"]
    return sql.rstrip().removesuffix('commit;')+'\n'+'\n'.join(guards)+'\ncommit;\n'

results=['版本,停用模組,表數,語法']
for k,fn,f in [('I',build_I,'insurance_claims_v0_1_9.md'),('L',build_L,'life_claims_simple_v0_1_9.md')]:
 txt=(root/f).read_text()
 ddl=txt.split(chr(96)*3+'sql\n')[-1].split(chr(96)*3)[0]
 modules=sorted(set(re.findall(r'^-- @module (\w+)',ddl,re.M)))
 done=set()
 for n in range(len(modules)+1):
  for off in combinations(modules,n):
   q=fn(ddl,off)
   for statement in parse_sql(q):
    if isinstance(statement.stmt,ast.CreateStmt):verify_uuid_defaults(statement.stmt)
   for g in re.findall(r'(?ims)^create (?:or replace )?function .*?\$\$;',q):
    if 'plpgsql' in g[:350] and g not in done:
     parse_plpgsql(g)
     done.add(g)
   if k=='I' and {'loss','medical'} & set(off):
    assert 'join encounter_objects o using(change_id)' not in q
   assert 'expense_rate numeric' in q and 'if new.suspended then' in q
   results.append(','.join([k,'+'.join(off) or '完整',str(q.count('create table ')),'OK']))
 print(k,modules,len(done),len(results)-1)
assert len(results)==97
if output:(output/'profiles.csv').write_text('\n'.join(results)+'\n',encoding='utf-8-sig')

# BR-84 independent service reference and acceptance checks
"""BR-84 service reference. Integer money inputs are major currency units."""
from decimal import Decimal as D, localcontext, ROUND_HALF_UP
from fractions import Fraction
from math import lcm
from datetime import timedelta

def need(ok):
    if not ok:
        raise ValueError("review required")

def dec(x):
    need(type(x) in (int, str, D))
    n = D(x)
    need(n.is_finite())
    return n

def rounded(n, scale):
    need(type(scale) is int and 0 <= scale <= 4)
    with localcontext() as c:
        c.prec = 80
        y = n.quantize(D(1).scaleb(-scale), rounding=ROUND_HALF_UP)
        need(abs(y) < 10**18)
        return y

def fx(source, rate, scale):
    with localcontext() as c:
        c.prec = 80
        amount, rate = dec(source), dec(rate)
        need(rate > 0)
        result = rounded(amount * rate, scale)
        need(amount == 0 or result != 0)
        return result

def award(base, multiple, gross, prior, mode, scale):
    need(mode in ('DIFFERENCE','HIGHEST','EXCLUSIVE','TERMINATED'))
    base, multiple, gross = map(dec, (base, multiple, gross))
    prior = [dec(x) for x in prior]
    need(base >= 0 and multiple > 0 and gross >= 0 and all(x > 0 for x in prior))
    cap = fx(base, multiple, scale)
    need(mode != 'HIGHEST' or len(prior) <= 1)
    if prior and mode in ('EXCLUSIVE','TERMINATED'):
        return cap, D(0), 'DENIED'
    net = rounded(max(D(0), gross - sum(prior)), scale)
    need(net <= cap)
    return cap, net, 'REVIEW'

def split(total, ratios, scale):
    # UUID keys. Equal shares use (1, count) for every member.
    total = dec(total)
    need(total > 0 and rounded(total, scale) == total and ratios)
    weights = {}
    for key, (n, d) in ratios.items():
        need(type(n) is int and type(d) is int and 0 < n <= d)
        weights[key] = Fraction(n, d)
    need(sum(weights.values()) == 1)
    denom = lcm(*(w.denominator for w in weights.values()))
    need(denom <= 2147483647)
    normalized = {k: (int(w * denom), denom) for k, w in weights.items()}
    units = int(total.scaleb(scale))
    exact = {k: units * w for k, w in weights.items()}
    parts = {k: int(v) for k, v in exact.items()}
    order = sorted(parts, key=lambda k: (parts[k] - exact[k], k))
    for k in order[:units - sum(parts.values())]:
        parts[k] += 1
    need(min(parts.values()) > 0)
    return normalized, {k: D(v).scaleb(-scale) for k,v in parts.items()}

def payment(lines, rate, scale):
    # Each source key denotes one nonzero principal or interest component.
    need(lines)
    with localcontext() as c:
        c.prec = 80
        running = previous = D(0)
        result = {}
        for key, value in sorted(lines.items()):
            value = dec(value)
            need(value > 0)
            running += value
            target = fx(running, rate, scale)
            need(target > previous)
            result[key] = target - previous
            previous = target
        return result, previous

def mortgage(total, rows, cure_days):
    remaining = dec(total)
    need(remaining >= 0 and cure_days > 0)
    allocations = {}
    for rank, balance, current, notice, paid in sorted(rows, key=lambda r:r[0]):
        need(rank > 0 and rank not in allocations and dec(balance) >= 0)
        eligible = current or (notice is not None and paid is not None
                               and notice <= paid <= notice + timedelta(days=cure_days))
        allocations[rank] = min(remaining, dec(balance)) if eligible else D(0)
        remaining -= allocations[rank]
    return allocations, remaining

def proof(paid, days, received):
    need(days > 0 and (received is None or received >= paid))
    due = paid + timedelta(days=days)
    return due, 'PENDING' if received is None else 'LATE' if received > due else 'TIMELY'

def reconcile(expected, proposed):
    need(proposed == expected)
    return proposed

from datetime import date
from uuid import UUID
a,b,c = [UUID(int=i) for i in (1,2,3)]
today = date(2026,1,1)
fifth = date(2026,1,6)
def reject84(fn,*args):
    try:
        fn(*args)
    except ValueError:
        return True
    return False

_, rights = split(1000000,{a:(3,5),b:(2,5)},0)
checks84 = [
    fx(100,32,0)==3200,
    fx(50,32,0)==1600,
    fx(fx(10000,'0.00625',2),'1.1',2)==D('68.75'),
    fx(-100,'0.0125',1)==D('-1.3'),
    reject84(fx,10,0,0),
    rights=={a:600000,b:400000},
    reject84(reconcile,rights,{a:500000,b:500000}),
    split(100,{c:(1,3),a:(1,3),b:(1,3)},0)[1]=={a:34,b:33,c:33},
    split(6,{a:(1,2),b:(1,6),c:(1,3)},0)[0]=={a:(3,6),b:(1,6),c:(2,6)},
    reject84(split,100,{a:(2,3),b:(2,3)},0),
    reject84(split,1,{a:(1,2),b:(1,2)},0),
    award(100,1,100,[30],'DIFFERENCE',0)==(100,70,'REVIEW'),
    award(100,1,10,[30],'DIFFERENCE',0)[1]==0,
    award(100,1,100,[30],'EXCLUSIVE',0)[2]=='DENIED',
    award(100,1,100,[30],'TERMINATED',0)[2]=='DENIED',
    reject84(award,100,1,100,[30,40],'HIGHEST',0),
    reject84(award,1000000,1,5000000,[],'DIFFERENCE',0),
    award(1000000,5,5000000,[],'DIFFERENCE',0)[1]==5000000,
    payment({a:1,b:1},'1.5',0)==({a:2,b:1},3),
    reject84(reconcile,payment({a:1,b:1},'1.5',0)[0],{a:1,b:2}),
    reject84(payment,{a:1},'0.1',0),
    mortgage(800,[(1,500,False,today,fifth)],5)==({1:500},300),
    mortgage(800,[(1,500,False,today,fifth),(2,600,True,None,None)],4)==({1:0,2:600},200),
    proof(today,5,fifth)==(fifth,'TIMELY'),
    proof(today,4,fifth)[1]=='LATE',
    proof(today,5,None)[1]=='PENDING',
]
if not all(checks84):
    raise ValueError([i for i,x in enumerate(checks84,1) if not x])
print('BR-84 service checks',len(checks84))
