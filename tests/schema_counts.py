"""Print physical table and column counts from disposable PostgreSQL 18 databases."""

from postgres18 import cluster
from deployment import ADAPTERS, PARTNERS, build


def counts(db):
    return db.execute("""
        select count(distinct c.oid), count(*)
        from pg_class c join pg_attribute a on a.attrelid=c.oid
        where c.relkind in ('r','p') and c.relowner=current_user::regrole
          and a.attnum>0 and not a.attisdropped
    """).fetchone()


def main():
    with cluster() as connect, connect("split") as base, connect("bundled") as db:
        base.execute(build("claims", []))
        print("claims --capabilities", *counts(base))
        previous = (0, 0)
        for module in ["claims", *(p for p in PARTNERS if p not in ADAPTERS), *ADAPTERS]:
            if module == ADAPTERS[0]:
                print("Lifecycle subtotal", *previous)
            db.execute(build(module))
            current = counts(db)
            print(module, current[0] - previous[0], current[1] - previous[1])
            previous = current
        print("Total", *previous)
        ambiguous = db.execute("""
            select c.relname, a.attname
            from pg_class c join pg_attribute a on a.attrelid=c.oid
            where c.relkind in ('r','p','v') and c.relowner=current_user::regrole
              and a.attnum>0 and not a.attisdropped
              and (a.attname ~ '(^value($|_)|_value$)'
                   or a.attname in ('rationale','denial_reason','result_text','finding_text'))
        """).fetchall()
        assert not ambiguous, ambiguous


if __name__ == "__main__":
    main()
