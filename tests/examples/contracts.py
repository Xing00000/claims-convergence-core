from itertools import product
from hashlib import sha256
from datetime import date
from uuid import UUID

def fact_digest(rows):
    keys = sorted({(UUID(str(k)), (d-date(2000,1,1)).days) for k,d in rows})
    if not keys: return None
    raw = ','.join(f'{k}@{n}' for k,n in keys)
    return sha256(raw.encode('ascii')).hexdigest()

def verify_contracts():
    counts = {}
    def check(label, args, actual, expected):
        if actual != expected: raise ValueError((label,args,actual,expected))
        counts[label] = counts.get(label,0)+1
    for start,n in product((1,15,29,31),range(1,92)):
        end = start+n-1
        check('06',(start,end), n+max(n-30,0),
              sum(1 if day-start<30 else 2 for day in range(start,end+1)))
    for bill,excess,other in product(range(41),(10,20),range(0,41,2)):
        net = max(0,min(bill-max(excess,other),30-excess))
        left = max(0, bill-other)
        left = max(0, left-max(0,excess-other))
        check('08',(bill,excess,other),net,min(left,30-excess))
    for paid,approved,hold in product(range(0,76,5),range(0,31,5),range(0,16,5)):
        if paid+approved+hold<=75:
            balance = 75-paid-approved-hold
            check('09',(paid,approved,hold),balance,75-(paid+approved+hold))
    for first in range(0,71):
        for a,b in ((60,40),(1,1),(3,7)):
            from fractions import Fraction
            cap = min(70-first,a+b)
            split = (Fraction(cap*a,a+b),Fraction(cap*b,a+b))
            check('11',(first,a,b),(sum(split),split[0]*b),(cap,split[1]*a))
    day = date(2024,2,29)
    rows = [(UUID(int=i),day) for i in range(1,4)]
    check('version',1,fact_digest(rows[:2])==fact_digest(rows[1:]),False)
    check('version',2,fact_digest(rows),fact_digest(rows[::-1]))
    check('version',3,fact_digest([]),None)
    check('version',4,fact_digest(rows)==fact_digest([(k,day.replace(day=28)) for k,d in rows]),False)
    return counts

assert sum(verify_contracts().values())>1000
