from decimal import Decimal as D, ROUND_HALF_UP
from itertools import product
def convert21(amount, rate, scale):
    return (D(amount)*D(rate)).quantize(D(1).scaleb(-scale), rounding=ROUND_HALF_UP)
assert convert21(convert21('10000','0.00625',2),'1.10',2)==D('68.75')
assert convert21('-1.005','1',2)==D('-1.01')
assert sum(map(abs,[100,-90]))==190
def eligible21(approved, receipt, rows):
    return approved and receipt and set(rows)=={'A','B'} and len(rows)==2
assert sum(eligible21(a,r,rows) for a,r in product((False,True),repeat=2)
           for rows in [(),('A',),('B',),('A','B'),('A','A'),('A','C')])==1
def joint_names21(primary, others, sealed=False):
    names=[primary,*others]
    if sealed or not others or len(names)!=len(set(names)): return None
    return names
assert joint_names21('owner',['lender'])==['owner','lender']
assert joint_names21('owner',['owner']) is None
assert joint_names21('owner',['lender'],True) is None
def approve21(lines, ceiling, submitted, reviewer, start, decision, end):
    return submitted!=reviewer and start<=decision<end and sum(map(abs,lines))<=ceiling
assert approve21([100,-90],190,'A','B',1,1,2)
assert not approve21([100,-90],189,'A','B',1,1,2)
assert not approve21([100,-90],190,'A','A',1,1,2)
assert not approve21([100,-90],190,'A','B',1,2,2)
def earliest21(states):
    if 'missing' in states or 'both' in states: return None
    return min((day for day,state in enumerate(states,1) if state=='use'),default=None)
assert sum(earliest21(s) is not None for s in product(('missing','both','use','exclude'),repeat=4))==15
assert earliest21(('exclude','use'))==2 and earliest21(('use','use'))==1
