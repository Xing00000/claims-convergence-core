def affected23(start, pools, dependencies):
    pairs = {(a,b) for group in pools for a in group for b in group if a!=b}
    found = set(start)
    while True:
        more = {b for a,b in pairs.union(dependencies) if a in found} - found
        if not more: return found
        found.update(more)

def annual23(a):
    b = min(60, 100-a)
    return {'A':a, 'B':b, 'C':60-b}

diff23 = {k for k,v in annual23(80).items() if annual23(40)[k]!=v}
assert affected23({'A'}, [{'A','B'},{'D','E'}], {('B','C')}) == diff23 == {'A','B','C'}
assert affected23({'A'}, [], {('B','C')}) == {'A'}
