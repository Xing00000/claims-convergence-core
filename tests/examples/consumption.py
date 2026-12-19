def consumption(entries, at):
    return sum(v for start,end,v in entries if start<=at and (end is None or at<end))
def cause_selected(used, recorded, pair):
    return pair in recorded and pair[0] in used
assert not cause_selected({'V1'},{('V2','C')},('V2','C'))
assert cause_selected({'V1'},{('V1','C')},('V1','C'))
def peak(entries):
    points={t for start,end,_ in entries for t in (start,end) if t is not None}
    return max([0]+[consumption(entries,t) for t in points])
backfill=[(1,5,8),(3,None,5)]
assert consumption(backfill,6)==5 and peak(backfill)==13
assert peak([(1,5,8),(5,None,10)])==10
def valid_parent(edges):
    for k in edges:
        seen=set()
        while k in edges:
            if k in seen:return False
            seen.add(k)
            k=edges[k]
    return True
assert valid_parent({2:1,3:2}) and not valid_parent({1:3,2:1,3:2})
# 同事故兩保障各損失 8、7 萬，共扣 10 萬。重審第一筆由 8 改 6，第二筆不變。
ledger=[(1,3,8),(2,None,2),(3,4,6)]
assert [consumption(ledger,t) for t in (2,3,4)]==[10,8,2]
assert 8+7-consumption(ledger,2)==5 and consumption(ledger,2)+1>10
def admissible(scope,required,adopted):
    return (bool(required) and ('NONE' not in required or len(required)==1)
            and all(q in scope for q,kind in adopted)
            and (required=={'NONE'} or bool(scope) and
                 all((q,k) in adopted for q in scope for k in required)))
assert not admissible({'A'},{'DEMAND'},{('B','DEMAND')})
assert not admissible({'A','B'},{'NOTICE'},{('A','NOTICE')})
assert not admissible(set(),{'DEMAND'},set())
assert admissible({'A'},{'DEMAND','NOTICE'},{('A','DEMAND'),('A','NOTICE')})
assert not admissible({'A'},{'NONE','NOTICE'},set())
assert not admissible({'A'},{'NONE'},{('B','NOTICE')})
# 共用程序的兩筆求償不能合併取最早日
acts=[('A',1),('B',4),('A',5)]
assert [min(t for k,t in acts if k==p) for p in ('A','B')]==[1,4]
def active(k):return max(pair for pair in [(1,True),(4,False),(7,True)] if pair[0]<=k)[1]
assert [active(k) for k in [2,4,7]]==[True,False,True]
def authorized(t,known):return 1<=t<6 and not (t>=3 and known>=5)
assert [authorized(*x) for x in [(3,4),(3,5),(2,5),(6,4)]]==[True,False,True,False]
def valid_replies(edges):return len({parent for parent,_ in edges})==len(edges)
assert not valid_replies([(1,'ACCEPT'),(1,'REJECT')])
assert valid_replies([(1,'COUNTER'),(2,'ACCEPT')])
from datetime import date
until=date(2026,2,1)
received=date(2026,2,2)
assert [(made<until,received<until) for made in (date(2026,1,30),date(2026,2,1))]==[(True,False),(False,False)]
def place(day,known):
    return max(x for x in [(1,1,'甲'),(4,5,'乙')] if x[0]<=day and x[1]<=known)[2]
assert [place(3,5),place(4,4),place(4,5)]==['甲','甲','乙']
def groups(hours,width):
    anchors=[]
    for h in sorted(hours):
        if not anchors or h>=anchors[-1]+width: anchors.append(h)
    return len(anchors)
assert [groups([0,80],width) for width in [72,168]]==[2,1]
assert groups([0,72],72)==2 and groups([0,80,150],72)==2
demand,offer,counter,judgment,limit,paid=500,200,400,350,280,0
assert min(judgment,limit)==280 and paid==0
