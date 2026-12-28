"""Claims-local adapter. Query and record on the same SERIALIZABLE transaction."""

from dataclasses import fields

from reference.deductibles import Context, Option, Result, adjust
from reference.lifecycle import require


class Deductibles:
    def __init__(self, db):
        self.db = db

    def context(self, run):
        row = self.db.execute(
            """
            select to_jsonb(d.option_row),d.base_minor,
               coalesce(saved.position_no,earlier.pos),coalesce(saved.prior_minor,earlier.prior)
            from adjudication.deductible_context d
            left join adjudication.deductible_runs saved using(run_id)
            cross join lateral (
             select count(*)+1 pos, coalesce(sum(x.gross_minor),0) prior
             from adjudication.ordered_deductibles x
             where x.account_key=adjudication.account_key(d) and x.review_unit_id<>d.review_unit_id
              and x.priority_key < adjudication.priority_key(d) collate "C"
            ) earlier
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

    def pending(self, policy):
        rows = list(
            self.db.execute(
                """select review_unit_id,gross_minor,adopted_revision,required_revision
            from adjudication.pending_reassessments where policy_id=%s and gross_minor is not null""",
                (policy,),
            )
        )
        require(all(a == b for _, _, a, b in rows), "new contract must be adopted")
        return {unit: gross for unit, gross, _, _ in rows}

    def snapshot(self, units):
        from reference.convergence import Exposure, Posted

        rows = self.db.execute(
            """
            with proposals as materialized (
              select d as ctx,adjudication.account_key(d) as acct from adjudication.deductible_context d
              where d.run_id is null and d.review_unit_id=any(%s) and d.period_key is not null and d.scope_id is not null
               and not exists(select from claim.gaps g where g.origin='policy_admin' and g.topic='term' and g.object_id=d.policy_id)
               and not exists(select from claim.pending_adoptions p where p.claim_id=d.claim_id)
            ), affected as (
              select acct from proposals union
              select a.scope_key from adjudication.active_deductibles x
              join adjudication.deductible_accounts a using(deductible_id)
              join adjudication.claim_calculations r using(run_id) where r.review_unit_id=any(%s)
            ), portfolio as (
              select ctx,acct,null::bigint gross,null::numeric prior,null::bigint pos,null::uuid decision,null::numeric payable from proposals
              union all
              select d,a.scope_key,x.gross_minor,x.prior_minor,x.position_no,x.decision_id,
                 p.cash_entitlement*power(10::numeric,(d.option_row).minor_digits::int)
              from affected join adjudication.deductible_accounts a on a.scope_key=affected.acct
              join adjudication.active_deductibles x using(deductible_id)
              join adjudication.deductible_context d using(run_id)
              join adjudication.claim_decisions p using(decision_id,run_id)
            )
            select (ctx).review_unit_id,acct,adjudication.priority_key(ctx),(ctx).contract_revision,
               to_jsonb((ctx).option_row),(ctx).base_minor,gross,prior,pos,decision,payable,(ctx).standing,
               (select a.decision_id from adjudication.current_awards a where a.review_unit_id=(ctx).review_unit_id)
            from portfolio
            """,
            (list(units), list(units)),
        )
        proposals, active = [], []
        for (
            unit,
            key,
            priority,
            revision,
            data,
            base,
            gross,
            prior,
            pos,
            decision,
            payable,
            standing,
            head,
        ) in rows:
            basis = Exposure(
                unit,
                key,
                tuple(priority),
                revision,
                Option(**{f.name: data[f.name] for f in fields(Option)}),
                base,
                standing,
                head,
            )
            if decision is None:
                proposals.append(basis)
            else:
                active.append(Posted(basis, gross, int(prior), pos, decision, int(payable)))
        return proposals, active

    def post(self, approvals):
        """Run ID is the durable idempotency key. Reuse only an identical sealed decision."""
        require(
            approvals and len({a.run for a in approvals}) == len(approvals),
            "duplicate or empty batch",
        )
        result = {}
        with self.db.transaction():
            enabled = self.db.execute("select claim.capabilities_v1()").fetchone()[0]
            require(
                "loss" in enabled or all(not a.losses for a in approvals), "missing loss capability"
            )
            fresh = []
            for a in sorted(approvals, key=lambda item: item.run):
                row = self.db.execute(
                    """select p.decision_id,p.prior_decision_id,x.payable*x.unit,x.evidence_id,x.unit,
                    s.sealed_at,p.decision_code,p.reviewer_ref,p.reason_code,q.outcome
                    from adjudication.run_archives h join adjudication.rule_conclusions q using(run_id)
                    left join adjudication.deductible_results x using(run_id)
                    left join adjudication.claim_decisions p using(run_id)
                    left join adjudication.decision_seals s using(decision_id) where h.run_id=%s""",
                    (a.run,),
                ).fetchone()
                require(row, "missing approved calculation")
                decision, prior, net, proof, scale, stamp, code, reviewer, reason, outcome = row
                requested = "DENIED" if a.denial is not None else "APPROVED"
                require(outcome == requested, "unapproved outcome")
                if a.denial is not None:
                    require(not a.losses and net is None and a.denial.strip(), "invalid denial")
                    net = 0
                else:
                    require(net is not None, "missing calculation")
                if decision:
                    require(
                        stamp
                        and code == requested
                        and reason == a.denial
                        and prior == a.previous
                        and reviewer == a.reviewer,
                        "conflicting decision",
                    )
                    if "loss" in enabled:
                        items = self.db.execute(
                            "select loss_id,assessed_amount from property.decision_losses where decision_id=%s order by loss_id",
                            (decision,),
                        ).fetchall()
                        require(
                            items == sorted((k, n * scale) for k, n in a.losses), "conflicting evidence"
                        )
                else:
                    decision = self.db.execute(
                        """insert into adjudication.claim_decisions
                        values(uuidv7(),%s,%s,%s,clock_timestamp(),%s,%s,%s)
                        returning decision_id""",
                        (net, a.previous, a.run, requested, a.denial, a.reviewer),
                    ).fetchone()[0]
                    self.db.execute(
                        """insert into adjudication.decision_facts
                        select %s,fact_version_id,'CURRENT',case when is_cause then %s end from adjudication.v_run_document_inputs
                        where run_id=%s""", (decision,a.cause_finding,a.run))
                    for loss, amount in a.losses:
                        self.db.execute(
                            "insert into property.decision_losses values(%s,%s,%s)",
                            (decision, loss, amount * scale),
                        )
                        self.db.execute(
                            "insert into property.loss_assessment_evidence values(%s,%s,%s)",
                            (decision, loss, proof),
                        )
                    fresh.append(decision)
                result[a.run] = decision
            # A common instant avoids a transient historical overdraw during reallocation.
            self.db.execute(
                """insert into adjudication.decision_seals
                select k,statement_timestamp() from unnest(%s::uuid[]) k""",
                (fresh,),
            )
        return result
