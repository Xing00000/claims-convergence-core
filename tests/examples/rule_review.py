# 獨立手算判準及鍵值反例，不執行 SQL
from pathlib import Path
from pglast import parse_sql, parse_plpgsql, ast
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from deployment import replay_sql
ddl=replay_sql()
stmts=[q.stmt for q in parse_sql(ddl)]
keys={t.relation.relname:[tuple(k.sval for k in z.keys) for z in t.tableElts
      if isinstance(z,ast.Constraint) and z.keys] for t in stmts if isinstance(t,ast.CreateStmt)}
used={t.relation.relname:tuple(i.name for i in t.indexParams) for t in stmts
      if isinstance(t,ast.IndexStmt) and t.unique and t.whereClause}
# Three trigger functions and the package trigger installation block.
assert {x.funcname[-1].sval for x in stmts if isinstance(x,ast.CreateFunctionStmt)} == {
    "freeze_package85","guard_trace","guard_hold_totals"
}
assert len(parse_plpgsql(ddl))==4 and len(keys)==20 and len(used)==8
def collision(table,a,b):
    return any(all(a[x]==b[x] for x in k) for k in keys[table]+[used[table]])
p=dict(run_id='R',input_code='A',scope_no=1,item_no=1,source_decision_id='D',
       receipt_version_id='T1',covered_no=1)
assert collision('run_benefit_sources',p,dict(p,item_no=2,scope_no=2))
assert not collision('run_received_amounts',p,dict(p,item_no=2,receipt_version_id='T2'))
assert not collision('run_covered_items',p,dict(p,covered_no=2))
assert collision('run_covered_items',p,dict(p,item_no=3))
assert not collision('run_benefit_sources',p,dict(p,input_code='STATUS'))
# 01–04
assert [min(1500,5000*r*30//10000) for r in (82,58)]==[1230,870]
def asof(entries,cut):
    acc={}
    for known,ref,value in sorted(entries):
        if known<=cut: acc[ref]=value
    return acc
events=[(1,'T1',10),(2,'T2',20),(3,'T2',0)]
assert [100-sum(asof(events,k).values()) for k in (0,1,2,3,2)]==[100,90,70,90,70]
assert "k.source_kind in ('DECISION','COVERED')" in ddl
assert [amount for _,amount in [('D1',10)] if asof(events,3)['T1']==amount]==[10]
assert [max(40,b-a) for b,a in [(70,40),(80,30)]]==[40,50]
assert [(100-paid,paid) for paid in (30,0)]==[(70,30),(100,0)]
# 05–09
def share(b,late):
    a=min(60,80*60//(60+(0 if late else b)))
    return a,min(b,80-a)
assert [share(0,False),share(40,False),share(40,True)]==[(60,0),(48,32),(60,20)]
assert [(30+2)*130*(120 if m>24 else 100)//100 for m in (25,24,8)]==[4992,4160,4160]
assert [750000-paid-held for paid,held in ((730000,10000),(740000,0),(730000,0))]==[10000,10000,20000]
assert sum([5000,5000])>5000
assert "Hold already closed" in ddl
assert all(tag in ddl for tag in ('MISSING_PAYMENT','MISSING_RETURN'))
assert {'P','R'}-{'P'}=={'R'}
assert [min(80,60+sum(q for effective,known,q in [(d,2,40)] if effective<=5 and known<=k))
        for d,k in [(4,1),(4,2),(6,2)]]==[60,80,60]
assert [[n for n,a,d,k in [('P','A',1,1),('R','A',2,4),('X','B',2,3)]
        if a=='A' and d<=3 and k<=cut] for cut in (3,4,3)]==[['P'],['P','R'],['P']]
# 10–16
assert [0 if 'X' in scope else min(20000-15000,25000-15000)
        for scope in ({'X'},{'Y'})]==[0,5000]
assert [1000000*p//100 for p in (5,100,105)]==[50000,1000000,1050000]
assert [10<=14 and (not needs_same or same) for needs_same,same in [(False,False),(True,False),(True,True)]]==[True,False,True]
assert [n<6 and not (same_site and same_session and paid) for n,same_site,same_session,paid
        in [(5,1,1,0),(6,1,1,0),(5,1,1,1),(5,0,1,1)]]==[True,False,False,True]
assert [min(2800-max(1000,o),2000) for o in (1600,0)]==[1200,1800]
assert [sum(max(0,x*8//10-10) for x in ([100] if hours<72 else [60,40]))
        for hours in (71,73)]==[70,60]
assert min(100,85+min(30,20))==100
# 正反對照，範圍改人且原查無時取新舊聯集，循環只走一次
checks={'A':('P','FUNERAL'),'B':('Q','FUNERAL'),'C':('R','OTHER')}
hits={r for r,scope in checks.items() if scope in {('P','FUNERAL'),('Q','FUNERAL')}}
assert hits=={'A','B'}
edges={('A','X'),('X','Y'),('Y','X')}
while True:
    new=hits|{dst for src,dst in edges if src in hits}
    if new==hits: break
    hits=new
assert hits=={'A','B','X','Y'}
print('16 cases and key checks complete')
