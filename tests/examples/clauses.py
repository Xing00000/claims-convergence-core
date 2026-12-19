from datetime import date
from fractions import Fraction as F
# 金額以萬元為單位，未列條件按案例假設。
plans={1:(30,10,75),2:(30,20,50)}
def plan_on(day): return plans[1 if day<date(2026,7,1) else 2]
assert plan_on(date(2026,6,30))==(30,10,75) and plan_on(date(2026,7,1))==(30,20,50)  # 01
def active(role,age): return age < (23 if role=='child' else 80)
assert [active('child',23),active('spouse',60)]==[False,True]  # 02
def before_notice(hour): return None if hour is None else hour<12
assert list(map(before_notice,[9,12,15,None]))==[True,False,False,None]  # 03
def dementia(year,paying,premium,insured):
    return premium*F(102,100) if year==1 else insured*(1 if paying else F(105,100))
assert [dementia(y,p,10,100) for y,p in [(1,True),(2,True),(2,False)]]==[F(51,5),100,105]  # 04
def groups(days):
    gaps=[(date(2026,m,d)-date(2026,n,e)).days for m,d,n,e in [(1,15,1,5),(2,10,1,20)]]
    return 1+sum(g>days for g in gaps)
assert [groups(14),groups(90)]==[2,1]  # 05
def daily(days): return min(days,30)+2*max(days-30,0)
def elected(scope,option): return {'event-1':'daily'}.get(scope)==option
assert daily(32)==34 and elected('event-1','daily') and not elected('event-1','expense')  # 06
allowed={(session,site) for session,site in [(1,'L'),(1,'L'),(1,'R')]}
def can_pay(session,site,prior_count): return (session,site) not in allowed and prior_count<6
assert len(allowed)==2 and not can_pay(1,'L',1) and can_pay(2,'L',5) and not can_pay(2,'L',6)  # 07
def payable(cost,deductible,other,cap,eligible):
    if eligible is None: return None
    return max(0,min(cost-max(deductible,other),cap-deductible)) if eligible else 0
assert [payable(28,10,15,30,e) for e in (True,False,None)]==[13,0,None]  # 08
assert payable(28,10,0,30,True)==18 and payable(28,20,15,30,True)==8
def remaining(limit,paid,unpaid,held): return limit-paid-unpaid-held
assert remaining(75,50,10,8)==remaining(75,50,18,0)==7  # 09
def qualifies(cdr,continuous,alive): return cdr>=2 and continuous>=90 and alive
assert [qualifies(*v) for v in [(1,90,True),(2,89,True),(2,90,False),(2,90,True)]]==[False,False,False,True]  # 10
def split(total,shares): return [F(total*x,sum(shares)) for x in shares]
assert split(70-30,[60,40])==[24,16]  # 11

assert [h<72 for h in (0,71,74)]==[True,True,False]  # 12
ratio=F(600,1000)
assert 200*ratio-20==100 and (200-20)*ratio==108  # 13
def available(repaired,paid): return 1000-300-200+(500 if repaired and paid else 0)
assert [available(True,p) for p in (False,True)]==[500,1000]  # 14
priority=min(800,500)
assert (priority,800-priority)==(500,300)  # 15

assert split(1000,[30,20])==[600,400]  # 失權
def transferable(award,paid,amount): return 0<amount<=award-paid
assert transferable(100,40,60) and not transferable(100,40,100)  # 未給付部分
def offset_ok(debt,applied,request): return sum(applied)+request<=debt
assert offset_ok(8,[5],3) and not offset_ok(8,[5],4)  # 共用欠款
assert 100*F(12000,10000)==120  # 年齡更正，事故後查明且公司有責
