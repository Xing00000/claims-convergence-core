"""Claims-local adapter. Query and record on the same SERIALIZABLE transaction."""

from dataclasses import fields

from services.deductibles import Context, Option, Result, adjust
from services.lifecycle import require


class Deductibles:
    def __init__(self, db):
        self.db = db

    def context(self, run):
        row = self.db.execute(
            """
            select to_jsonb(d.option_row),d.base_minor,
               coalesce(saved.position_no,current_run.position_no,latest.next_pos,1),
               coalesce(saved.prior_minor,(
                 select sum(x.gross_minor) from adjudication.active_deductibles x
                 where x.deductible_id=a.deductible_id
                   and (current_run.position_no is null or x.position_no<current_run.position_no)),0)
            from adjudication.deductible_context d
            left join adjudication.deductible_runs saved using(run_id)
            left join adjudication.deductible_accounts a on a.policy_id=d.policy_id
                and a.scope_key=adjudication.account_key(d)
            left join lateral (
             select x.position_no from adjudication.active_deductibles x
             join adjudication.claim_calculations r using(run_id)
             where x.deductible_id=a.deductible_id and r.review_unit_id=d.review_unit_id
            ) current_run on true
            left join lateral (
             select max(x.position_no)+1 next_pos from adjudication.deductible_runs x
             join adjudication.claim_decisions p using(run_id)
             join adjudication.decision_seals s using(decision_id)
             where x.deductible_id=a.deductible_id
            ) latest on true
            where d.run_id=%s and d.period_key is not null and d.scope_id is not null""",
            (run,),
        ).fetchone()
        require(row is not None, "missing deductible scope")
        data, base, pos, prior = row
        option = Option(**{f.name: data[f.name] for f in fields(Option)})
        return Context(option, base, int(prior), pos)

    def record(self, run, term, evidence, gross, ctx):
        self.db.execute(
            "select adjudication.record_deductible(%s,%s,%s,%s,%s,%s)",
            (run, term, evidence, gross, ctx.prior_minor, ctx.position_no),
        )
        row = self.db.execute(
            """select withheld,share_reduction,limit_reduction,payable
                from adjudication.deductible_results where run_id=%s""",
            (run,),
        ).fetchone()
        return Result(*map(int, row))

    def adjust(self, run, term, evidence, gross):
        with self.db.transaction():
            return adjust(self, run, term, evidence, gross)
