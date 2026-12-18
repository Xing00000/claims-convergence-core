"""Generate and check all catalogued cases offline. Never connects to a database."""
from pathlib import Path
from decimal import Decimal as N, ROUND_HALF_UP
from collections import defaultdict, Counter
from functools import lru_cache
import json,re,sys,hashlib,csv,urllib.parse
from gherkin.parser import Parser
from gherkin.pickles.compiler import Compiler
from pglast import parse_sql, ast
from pglast.enums import ConstrType as CT

D=Path(__file__).resolve().parent
root=D.parents[1]
base='https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/'
files=dict(zip('ILRDAXPV',('insurance_claims_v0_1_9.md','life_claims_simple_v0_1_9.md','claims_rule_engine_review.md','claims_rule_definitions.md','claims_rule_engine_clause_audit.md','claims_rule_expressiveness_v0_1_6.md','claims_v0_1_5_counterexamples.md','claims_v0_1_5_PR28_revalidation.md')))
docs={k:((root if k in "ILRD" else D)/v).read_text() for k,v in files.items()}
def load(n):return (D/n).read_text()
def data(n):return [s.strip() for s in load(n).splitlines() if s.strip() and not s.startswith('#')]
def store(n,s):(D/n).write_text(s.rstrip()+'\n')
refs=json.loads(load('benchmarks.json'))
arc=json.loads(load('clauses.json'))
def require(b,msg):
 if not b:raise ValueError(msg)
def clean(x):
 x=re.sub(r'\[([^\]]+)\]\((?:https?://[^\s]*?#L\d+(?:-L\d+)?|[^ )]+)\)',r'\1',x)
 return ' '.join(x.replace('`','').replace('**','').split())
def row(x):return [clean(i) for i in x.strip().strip('|').split('|')]
checks={}
for x in data('checks.txt'):
 a,b=x.split('|');k,src,*tests=a.split()
 require(k not in checks and src in refs,k)
 checks[k]=(src,tests,b)

for name,h in {'basis.json': 'a9e7acfe1772e82ca6ff7e64ba36a39d6559412c731ca0e12c3613333b7e57ca', 'claims.feature': 'b3e26b9a0208af772c5236f39b5d3eaaba7d07c8df12b1d19de835bd1753a78b'} .items():
 require(hashlib.sha256((D/name).read_bytes()).hexdigest()==h,name)
specs=json.loads(load('basis.json'))
parsed=Parser().parse(load('claims.feature'));parsed['uri']='claims.feature'
pickles=Compiler().compile(parsed)
require(len(pickles)==len(specs),'Gherkin 漏案')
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
catalogs={}
for k in 'ILRD':
 tables={}; loc={};fks=defaultdict(set);cols=defaultdict(set);pk={};literals={}
 for sql,ln in (blocks(k)[-2:] if k in 'IL' else blocks(k)):
  for nd in parse_sql(sql):
   o=nd.stmt
   if not isinstance(o,ast.CreateStmt):continue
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
def compare(s):
 a=set(s['labels'])
 if 'pet' in a:return '未找到寵物就醫與非人標的核付的直接對照'
 if 'fx' in a:return 'GW 可設定交易幣別，未證實逐行外幣原件的換算'
 if 'exp' in a or 'repair' in a:return 'GW 有非醫療車體付款，未說明跨業務的原始憑證與分攤鍵'
 if 'recipient' in a:return 'FP 可指明對帳受款人，未說明付款前撤銷代理與改派'
 if 'med' in a:return 'FH 就醫關聯可選，未證明逐筆分攤限制'
 if 'dis' in a:return 'FI 涵蓋失能管理，未揭露認定版本外鍵'
 if 'loss' in a:return 'OM 區分損失與費用支付，未揭露逐行核付控制'
 return '僅有領域參照，無法判定相同缺陷'
def business(s):
 if not s['kind']:return '待驗'
 out=ops[s['kind']](*fixed(*s['args'].split()))
 actual=fixed(*out) if isinstance(out,tuple) else fixed(out)
 require(actual==fixed(*s['out'].split()),(s['id'],actual))
 return ' '.join(map(str,actual))
import inspect
from pglast import parse_plpgsql
from functools import partial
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
   'review7':['round(recognized*expense_rate,rate_scale)'],'check_expenses15':['round(s.receipt_amount*q.expense_rate,q.rate_scale)']}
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
 require(all(c in refs and refs[c]['terms'] for c in codes),i)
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
  current={'B074':'匯率證據完整時換算 3200，缺證據拒絕','B075':'非醫療外幣拖吊可認列 1600，原幣控額 50','B080':'允許空停領版本，拒絕原代理新請款，未付 100000 保留','B072':'開立者及正規原件鍵相同時拒絕另建','B073':'原分攤超額 500 時拒絕，先追加取代才可更正','B119':'費用開立者可為法人，獨立核對受損方','R870':'逐分攤轉案件幣，原幣分開守恆','R868':'受診者依就醫版本核對承保物件及證據'}.get(i,s['then'])
  detail.append([i,k,re.sub(r'https://github.com/Xing00000/claims-convergence-core/blob/[a-f0-9]+/(claims_(?:rule_engine_clause_audit|rule_expressiveness_v0_1_6|v0_1_5_[^#]+)\.md)',r'\1',s['source']),s['given'],s['when'],s['then'],current,'+'.join(s['labels']),'含規則擴充' if ext else '主模型',' '.join(x+'@'+v for x,v in hits.items()),' '.join(x+'@'+v for x,v in guards_seen.items()),','.join(targets),' '.join(neg),len(neg),s['kind'],s['args'],s['out'],result,'未執行資料庫','、'.join(checks[g][2] for g in s['labels'])])
require(len(specs)==len(seen)==641 and len(detail)==800 and sum(bool(s['kind']) for s in specs)==97,counts)
with (D/'results.csv').open('w',encoding='utf-8-sig',newline='') as f:
 w=csv.writer(f);w.writerow('情境 版本 原始來源 前提 操作 舊版預期 本次預期 群組 必要結構 證據定位 相關函式 修正檢查 逐一移除後均偵測 移除次數 演算 輸入 預期值 試算值 端到端 仍待驗證'.split());w.writerows(detail)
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

grid=[]
def test(k,label,p,expected,**args):
 got=p(**args)
 require(got==expected,(label,args,expected,got))
 grid.append((k,label,json.dumps(args,ensure_ascii=False),expected,got))
for k in 'IL':
 fx=predicate(k,'run_expenses','expense_rate')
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
with (D/'predicates.csv').open('w',encoding='utf-8-sig',newline='') as f:
 w=csv.writer(f);w.writerow(['版本','單一約束','輸入','期望允許','實際允許']);w.writerows(grid)
print('CHECK truth table',len(grid))
expected={r[0]:r[6] for r in detail}
require(all(expected[r[0]]==r[6] for r in detail),'different targets')
active=load('claims.feature').splitlines()
for pos,line in enumerate(active):
 if line.startswith('  Scenario: '):sid=line.split()[1]
 if line.startswith('    Then '):active[pos]='    Then '+expected[sid]
active[0]=active[0].replace('v0.1.8','v0.1.9')
text='\n'.join(active)+'\n'
doc=Parser().parse(text);doc['uri']='revised.feature'
rev=Compiler().compile(doc)
require(len(rev)==641,'missing revised')
for old,new in zip(pickles,rev):
 key=old['tags'][0]['name'][1:]
 require([t['name'] for t in old['tags']]==[t['name'] for t in new['tags']] and [st['text'] for st in new['steps']]==[st['text'] for st in old['steps'][:2]]+[expected[key]],key)
store('revised.feature',text)
with (D/'cases.md').open('w') as out:
 print('# 641 筆給付情境與逐案反查\n\nI 通用、L 壽險。數字為已攔截的結構移除次數。試算待驗表示沒有配置獨立數值斷言。所有資料庫行為仍待執行。詳細定位見 [CSV](results.csv)。',file=out)
 for case in specs:
  key=case['id'];rows=[r for r in detail if r[0]==key]
  print('\n## '+key+'\n\n* 前提　'+case['given']+'\n* 操作　'+case['when']+'\n* 預期　'+expected[key]+'\n* 試算　'+rows[0][17],file=out)
  for row in rows:print('* '+row[1]+'　'+row[8]+'　移除 '+str(row[13])+' 項均檢出　'+row[10],file=out)
  print('* 待驗　'+rows[0][-1],file=out)

