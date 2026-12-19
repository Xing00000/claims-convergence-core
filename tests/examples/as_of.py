def as_of22(events, day, cutoff):
    allowed = [value for start, recorded, value in events
               if start <= day and recorded <= cutoff]
    return allowed[-1] if allowed else None

stay22 = [(1,10,5), (1,20,8)]
assert as_of22(stay22,1,15) == 5 and as_of22(stay22,1,25) == 8
link22 = [(1,10,'A'), (1,20,None), (2,25,'A')]
assert as_of22(link22,1,30) is None and as_of22(link22,2,30) == 'A'

def downstream22(initial, edges):
    reached = set(initial)
    while True:
        more = {b for a,b in edges if a in reached} - reached
        if not more: return reached
        reached.update(more)

assert downstream22({'A'}, [('A','B'),('B','C'),('A','C'),('E','F')]) == {'A','B','C'}
