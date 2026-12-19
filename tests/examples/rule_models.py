from pathlib import Path
from pglast import parse_sql
from datetime import date,datetime,timedelta,timezone
from calendar import monthrange
from decimal import Decimal as D,ROUND_HALF_UP
from collections import defaultdict
from operator import eq,ge,lt,add,sub,mul,truediv
import re
doc=(Path(__file__).resolve().parents[2]/'claims_rule_definitions.md').read_text()
sql=re.findall(chr(96)*3+r'sql\n([\s\S]*?)'+chr(96)*3,doc)
def load(text):
    result=defaultdict(lambda:defaultdict(list))
    for st in parse_sql(text):
        s=st.stmt
        for row in s.selectStmt.valuesLists:
            m,*values=[v.val.sval if hasattr(v.val,'sval') else v.val.ival for v in row]
            result[m][s.relation.relname].append(tuple(values))
    return result
def require(x,reason):
    if not x: raise ValueError(reason)
def checked(t,x):
    require(x is not None,'missing '+t)
    if t in ('MONEY','NUMBER'):
        require(type(x) in (int,D) and D(x).is_finite(),'decimal')
        return D(x)
    if t=='INSTANT':
        require(isinstance(x,datetime) and x.utcoffset() is not None,'offset')
        return x.astimezone(timezone.utc)
    require(type(x)=={'CODE':str,'BOOLEAN':bool,'DATE':date,'ROWS':list,
                      'BENEFIT_ROWS':list,'DATE_SET':set}[t],t)
    return x
def months(d,n):
    require(n==int(n),'months')
    y,m=divmod(d.year*12+d.month-1+int(n),12)
    return date(y,m+1,min(d.day,monthrange(y,m+1)[1]))
def rounded(x,k):
    require(k==int(k) and 0<=k<=10,'scale')
    return D(x).quantize(D(1).scaleb(-int(k)),rounding=ROUND_HALF_UP)
func={'ADD':add,'SUB':sub,'MUL':mul,'DIV':truediv,'ROUND':rounded,
      'MIN':min,'MAX':max,'LT':lt,'GE':ge,'EQ':eq,'CONTAINS':lambda x,y:y in x,
      'DAYS':lambda a,b:(a-b).days,'MONTHS':months,
      'HOURS':lambda a,b:D(str((a-b).total_seconds()))/3600}
fold={'FILTER','SUM','COUNT_DISTINCT','EXISTS','GROUP_BY','GROUP_TOTAL','WINDOW_HOURS'}
def evaluate(db,mid,ctx,output='PAYABLE',active=(),permitted=(),path=()):
    require(mid not in path and mid in db,'model cycle or missing model')
    r=db[mid]
    require(r['model_versions'][0][-1]=='CORE-2','language')
    def index(t):
        z={a[0]:a[1:] for a in r[t]}
        require(len(z)==len(r[t]),'duplicate key')
        return z
    def rows(t,n):return sorted(x[1:] for x in r[t] if x[0]==n)
    I,C,O,T,F,L,U=map(index,['input_nodes','constants','operations','decision_tables',
                             'row_fields','model_calls','outputs'])
    subtypes=[I,C,O,T,F,L]
    nodes=set(index('nodes'))
    require(nodes==set().union(*subtypes) and len(nodes)==sum(map(len,subtypes)),'subtypes')
    edges={n:[] for n in nodes}
    for n,(op,) in O.items():
        args=rows('arguments',n)
        require(op in func or op in fold,'unknown operator')
        require([i for i,_ in args]==list(range(1,4 if op=='WINDOW_HOURS' else 3)),'arity')
        edges[n]=[v for i,v in args]
    for n in T:
        require(rows('decision_rows',n),'empty decision')
        edges[n]=[v for _,a,b in rows('decision_rows',n) for v in (a,b)]
    for n,(cm,out) in L.items():
        require(cm in db and out in dict(db[cm]['outputs']),'unknown callee')
        args=rows('call_arguments',n)
        require({k for k,_ in args}=={e[0] for e in db[cm]['input_nodes']},'parameter set')
        edges[n]=[v for _,v in args]
    done=set()
    def visit(n,anc):
        require(n in nodes and n not in anc,'invalid edge or cycle')
        if n in done:return
        for v in edges[n]:visit(v,anc|{n})
        done.add(n)
    for n in nodes:visit(n,set())
    require(set(active)<=set(permitted),'unauthorized endorsement')
    replacement=sorted((rank,v) for mod,rank,v in rows('output_overrides',output) if mod in active)
    require(len({k for k,v in replacement})==len(replacement),'ambiguous override')
    root=replacement[0][1] if replacement else U[output][0]
    cache={}
    for n,(src,typ) in I.items():
        filters=set(rows('benefit_inputs',n))
        require(bool(filters)==(typ=='BENEFIT_ROWS'),'missing or incompatible benefit filters')
        x=checked(typ,ctx.get(src))
        if typ in ('ROWS','BENEFIT_ROWS'):
            require(len({checked('CODE',a['id']) for a in x})==len(x),'duplicate row')
            if filters:x=[a for a in x if (a['benefit_scheme'],a['benefit_version'],a['benefit'],a['provision']) in filters]
            x=(n,x)
        cache[n]=x
    def val(n,current,scope):
        def get(k):return val(k,current,scope)
        if n in I:return scope.get(n,cache[n])
        if n in F:
            source,key,t=F[n]
            return checked(t,current[source].get(key))
        if n in C:
            typ,x=C[n]
            if typ in ('NUMBER','MONEY'):return checked(typ,D(x))
            if typ=='BOOLEAN':return {'true':True,'false':False}[x]
            if typ=='DATE':return date.fromisoformat(x)
            return checked(typ,x)
        if n in L:
            cm,out=L[n]
            env={s:get(dict(rows('call_arguments',n))[p]) for p,s,t in db[cm]['input_nodes']}
            return evaluate(db,cm,env,out,path=path+(mid,))
        if n in T:
            hits=[]
            for _,cond,res in rows('decision_rows',n):
                if checked('BOOLEAN',get(cond)):
                    hits.append(res)
                    if T[n][0]=='FIRST':break
            require(len(hits)==1,'no unique hit')
            return get(hits[0])
        op=O[n][0];args=edges[n]
        if op in func:return func[op](*(get(k) for k in args))
        source,items=get(args[0])
        if op=='GROUP_TOTAL':
            return sum((val(args[1],current,scope|{source:(source,g)}) for g in items),D(0))
        pairs=[(val(args[1],current|{source:a},scope),a) for a in items]
        if op=='FILTER':return source,[a for v,a in pairs if checked('BOOLEAN',v)]
        if op=='EXISTS':return any(checked('BOOLEAN',v) for v,a in pairs)
        if op=='SUM':return sum((checked('NUMBER',v) for v,a in pairs),D(0))
        if op=='COUNT_DISTINCT':return D(len({v for v,a in pairs}))
        if op=='GROUP_BY':
            groups=defaultdict(list)
            for v,a in pairs:groups[v].append(a)
            return source,list(groups.values())
        span=get(args[2])
        require(span>0 and span==int(span),'window')
        groups=[]
        for instant,a in sorted(pairs,key=lambda p:p[0]):
            instant=checked('INSTANT',instant)
            if not groups or instant-anchor>=timedelta(hours=int(span)):
                anchor=instant
                groups.append([])
            groups[-1].append(a)
        return source,groups
    return val(root,{},{})

db=load(sql[0])
ids={r['model_versions'][0][0]:m for m,r in db.items()}
def run(name,**values):return evaluate(db,ids[name],values)


from copy import deepcopy
def reject(fn):
    try:fn()
    except (ValueError,KeyError,ArithmeticError):return
    raise AssertionError('expected rejection')
day=date(2026,1,10)
history=[dict(id=str(i),year='Y',case_key=str(i)) for i in range(5)]
paid=dict(id='t',day=day,benefit_scheme='CORE',benefit_version='1',benefit='INPATIENT',provision='8.3.9')
def expenses(x):return [dict(id='1',day=day,self_paid=x)]
base=dict(EXPENSES=expenses(20000),OTHER_PAYMENTS=[],HISTORY=history,POLICY_YEAR='Y',
          PROCEDURE_DAY=day,PAID_PROCEDURES=[],PLAN_CODE='P1')
def op(**x):return run('OUTPATIENT',**(base|x))
assert op()==5000
assert op(EXPENSES=expenses(20000)+[dict(id='2',day=day-timedelta(days=1),self_paid=9000)])==5000
assert run('RATE',SURGERY='APPENDIX')==D('0.58')
reject(lambda:op(PLAN_CODE='P3',PAID_PROCEDURES=[paid]))
assert op(PAID_PROCEDURES=[paid])==0
assert op(PAID_PROCEDURES=[paid|{'benefit_scheme':'OTHER'}])==5000
assert op(PAID_PROCEDURES=[paid|{'benefit_version':'2'}])==5000
assert op(PAID_PROCEDURES=[paid|{'day':day-timedelta(days=1)}])==5000
assert op(PAID_PROCEDURES=[paid|{'provision':'8.3.7'}])==5000
assert op(HISTORY=history+[dict(id='6',year='Y',case_key='6')])==0
assert op(HISTORY=history+[dict(id='6',year='Y',case_key='1')])==5000
assert op(HISTORY=history+[dict(id='6',year='X',case_key='6')])==5000
assert op(PLAN_CODE='P2',EXPENSES=expenses(30000))==5000
assert op(EXPENSES=expenses(30000))==10000 and op(EXPENSES=expenses(10000))==0
assert op(OTHER_PAYMENTS=[dict(id='1',original=True,amount=18000),dict(id='2',original=False,amount=10000)])==2000
reject(lambda:op(PAID_PROCEDURES=None))
reject(lambda:op(PLAN_CODE='P3'))
reject(lambda:op(PAID_PROCEDURES=[paid,paid]))
mid=ids['OUTPATIENT']
temp=deepcopy(db)
temp[mid]['benefit_inputs']=[r for r in temp[mid]['benefit_inputs'] if r[-1]!='8.3.9']
assert evaluate(temp,mid,base|{'PAID_PROCEDURES':[paid]})==5000
temp[mid]['benefit_inputs']=[]
reject(lambda:evaluate(temp,mid,base))
assert run('SURGERY',SURGERY='APPENDIX',COST=5000)==870
assert run('SURGERY',SURGERY='GALLBLADDER',COST=5000)==1230
assert run('SURGERY',SURGERY='GALLBLADDER',COST=2000)==600
for gap,h,want in [(14,'A',True),(15,'A',False),(10,'B',False)]:
    assert run('READMIT',START=day+timedelta(days=gap),END=day,HOSPITAL_A='A',HOSPITAL_B=h)==want
for amounts,want in [([],100),([10],90),([10,20],70)]:
    items=[dict(id=str(i),recipient='A',amount=x,day=day) for i,x in enumerate(amounts)]
    assert run('DEATH',RECEIPTS=items+[dict(id='z',recipient='B',amount=5)],INSURED='A',AMOUNT=100)==want
ts=datetime(2026,1,10,tzinfo=timezone.utc)
for lag,want in [(None,60),(0,48),(1,60)]:
    items=[dict(id='p',at=ts-timedelta(days=1),face=20),dict(id='a',at=ts,face=60)]
    if lag!=None:items.append(dict(id='b',at=ts+timedelta(days=lag),face=40))
    assert run('SHARE',CONTRACTS=items,OWN=60,RANK=ts,LIMIT=100)==want
mod=db[ids['QUAKE']]['output_overrides'][0][1]
def quake(gap,*args):
    items=[dict(id='a',when=ts,loss=60),dict(id='b',when=ts+timedelta(hours=gap),loss=40)]
    return evaluate(db,ids['QUAKE'],dict(EVENTS=items,RATIO=D('0.8'),DEDUCT=10),'PAYABLE',*args)
assert quake(71)==70 and quake(73)==60
assert quake(71,[mod],[mod])==60 and quake(0,[mod],[mod])==70
reject(lambda:quake(71,[mod],[]))
temp=deepcopy(db)
qid=ids['QUAKE']
temp[qid]['output_overrides'].append(('PAYABLE','B',20,'pay'))
qctx=dict(EVENTS=[dict(id='a',when=ts,loss=60),dict(id='b',when=ts+timedelta(hours=71),loss=40)],
          RATIO=D('0.8'),DEDUCT=10)
assert evaluate(temp,qid,qctx,'PAYABLE',[mod,'B'],[mod,'B'])==60
temp[qid]['output_overrides'][-1]=('PAYABLE','B',10,'pay')
reject(lambda:evaluate(temp,qid,qctx,'PAYABLE',[mod,'B'],[mod,'B']))
temp=deepcopy(db)
temp[ids['NET']]['operations'][0]=('scaled','UNKNOWN')
reject(lambda:evaluate(temp,qid,qctx))
assert months(date(2024,1,31),1)==date(2024,2,29)
assert rounded(D('1.235'),2)==D('1.24')
assert func['HOURS'](ts+timedelta(minutes=90),ts)==D('1.5')
assert func['ADD'](D('1.1'),D('2.2'))==D('3.3')
reject(lambda:func['DIV'](D(1),D(0)))
print('CORE-2 checks passed',len(db),'models')
